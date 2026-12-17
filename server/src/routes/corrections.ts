import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import {
  ENTITES_CORRECTION,
  diffCorrection,
  normaliserHistorique,
} from "../corrections_commun.js";
import type { EntiteCorrection } from "../corrections_commun.js";

export { ENTITES_CORRECTION, diffCorrection, normaliserHistorique };
export type { EntiteCorrection };
import { invalidInput } from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import {
  creerNotificationsActivite,
  envoyerPushNotificationActivite,
  type ActiviteNotifiable,
  type NotificationActiviteCreee,
} from "../notifications_activites.js";

/**
 * Lot 8, correction des erreurs par l'église.
 *
 * Audit des routes existantes (ace9e38) :
 * - membre : PATCH et DELETE /membres/:id existent, sans motif, et
 *   l'audit ne garde que l'identifiant, sans avant ni après.
 * - finances : PATCH et DELETE /depenses/:id existent par le CRUD
 *   générique, sans motif ni avant après. Une contribution n'a ni
 *   correction de montant ni suppression, seulement statut et campagne.
 * - présence : PATCH et DELETE /presences/:id existent par le CRUD
 *   générique, sans motif ni avant après.
 * - acte : POST /attestations/:id/corriger existe déjà, motif
 *   obligatoire, nouvelle attestation numérotée, ancienne annulée.
 *   Aucune suppression d'acte n'existait.
 * - activité : PATCH et DELETE /activites/:id existent par le CRUD
 *   générique, sans motif ni avant après.
 * - historique : GET /audit existe, admin seulement, isolé par église,
 *   mais sans filtre par entité et sans avant après.
 *
 * Routes ajoutées, les seules manquantes :
 * POST   /corrections/:entite/:id/corriger
 *        Corps { motif, champs }. Motif obligatoire, 2 à 500 caractères.
 *        Seuls les champs en liste blanche de l'entité changent.
 *        L'audit garde entité, identifiant, motif, avant et après.
 * POST   /corrections/:entite/:id/supprimer
 *        Corps { motif, confirmation: true }. Motif et confirmation
 *        obligatoires. L'audit garde l'avant complet.
 * GET    /corrections/:entite/:id/historique
 *        Admin de l'église seulement. Isolation stricte par church_id
 *        de la session. Avant, après, motif, auteur et date par ligne.
 *
 * Entités : membre, contribution, depense, presence, acte, activite.
 * Aucune migration n'est requise par le code : audit_logs.details est
 * déjà en JSONB. La migration 064 ajoute seulement un index, elle
 * n'est pas appliquée par ce lot.
 *
 * Règles métier gardées :
 * - contribution confirmée : le montant corrigé ajuste l'écriture de
 *   caisse liée, dans la même transaction. Période clôturée : refus,
 *   l'erreur se corrige par une écriture de la période en cours.
 * - dépense payée : même ajustement de caisse, même refus si clôturé.
 * - suppression d'une contribution confirmée ou d'une dépense payée :
 *   l'écriture de caisse liée est retirée dans la même transaction,
 *   l'avant complet reste dans l'historique.
 * - acte : jamais supprimé physiquement, le numéro reste. Supprimer
 *   annule l'acte. Corriger passe par la route existante des
 *   attestations, qui crée un nouvel acte numéroté.
 * - membre lié à un transfert : suppression refusée, comme la route
 *   existante.
 */

const uuid = z.string().uuid();
const dateJour = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Date au format AAAA-MM-JJ.");

/** Motif obligatoire, même règle que la correction d'attestation. */
export const motifCorrectionSchema = z
  .string()
  .trim()
  .min(2, "Motif obligatoire, 2 caractères au minimum.")
  .max(500, "Motif trop long, 500 caractères au maximum.");

interface ConfigEntite {
  table: string;
  /** Rôles qui corrigent et suppriment, alignés sur les routes existantes. */
  roles: string[];
  /** Colonnes lues pour l'avant et l'après, jamais plus. */
  colonnes: string[];
  /** Schéma des champs corrigeables, liste blanche stricte. */
  champs: z.ZodObject<z.ZodRawShape>;
  /** Préfixe des actions d'audit existantes, pour l'historique. */
  prefixeAudit: string;
  /** Clés d'identifiant déjà utilisées dans audit_logs.details. */
  clesIdAudit: string[];
}

export const CONFIG_CORRECTIONS: Record<EntiteCorrection, ConfigEntite> = {
  membre: {
    table: "members",
    roles: ["admin_eglise", "responsable_culte"],
    colonnes: [
      "id", "matricule", "full_name", "phone", "email", "birth_date",
      "sexe", "department", "fonction", "poste", "cell_group", "status",
      "date_mariage", "date_conversion",
    ],
    champs: z.object({
      full_name: z.string().trim().min(2).max(200).optional(),
      phone: z.string().trim().min(8).max(30).nullable().optional(),
      email: z.string().trim().email().max(254).nullable().optional(),
      birth_date: dateJour.nullable().optional(),
      sexe: z.string().trim().max(20).nullable().optional(),
      department: z.string().trim().min(2).max(120).nullable().optional(),
      fonction: z.string().trim().min(2).max(120).nullable().optional(),
      poste: z.string().trim().min(2).max(120).nullable().optional(),
      cell_group: z.string().trim().min(2).max(120).nullable().optional(),
      status: z.enum(["actif", "nouveau_converti", "inactif"]).optional(),
      date_mariage: dateJour.nullable().optional(),
      date_conversion: dateJour.nullable().optional(),
    }),
    prefixeAudit: "membre",
    clesIdAudit: ["membre_id", "member_id"],
  },
  contribution: {
    table: "contributions",
    roles: ["admin_eglise", "tresorier"],
    colonnes: [
      "id", "member_id", "type", "amount_fcfa", "payment_method",
      "payment_ref", "status", "note", "recu_numero", "campagne_id",
      "date_contribution", "lieu_collecte", "lieu_collecte_id",
      "created_at",
    ],
    champs: z.object({
      member_id: uuid.nullable().optional(),
      type: z
        .enum(["dime", "offrande", "don", "depense", "cotisation", "engagement", "appel_fonds", "don_nature"])
        .optional(),
      amount_fcfa: z.number().int().positive().max(100_000_000).optional(),
      payment_method: z
        .enum(["wave", "orange_money", "mtn_momo", "especes", "virement", "cheque", "en_nature", "mobile_money"])
        .optional(),
      payment_ref: z.string().trim().max(120).nullable().optional(),
      note: z.string().trim().max(500).nullable().optional(),
      date_contribution: dateJour.optional(),
      lieu_collecte: z
        .enum(["culte", "cellule", "campagne", "bureau", "autre"])
        .nullable()
        .optional(),
      lieu_collecte_id: uuid.nullable().optional(),
    }),
    prefixeAudit: "contribution",
    clesIdAudit: ["contribution_id"],
  },
  depense: {
    table: "depenses",
    roles: ["admin_eglise", "tresorier"],
    colonnes: [
      "id", "poste_id", "montant_fcfa", "motif", "justificatif_ref",
      "statut", "date_depense", "reference", "mode_paiement",
      "fournisseur_beneficiaire",
    ],
    champs: z.object({
      poste_id: uuid.nullable().optional(),
      montant_fcfa: z.number().int().positive().max(100_000_000).optional(),
      motif: z.string().trim().min(2).max(500).optional(),
      justificatif_ref: z.string().trim().max(120).nullable().optional(),
      date_depense: dateJour.optional(),
      fournisseur_beneficiaire: z.string().trim().max(200).nullable().optional(),
    }),
    prefixeAudit: "depense",
    clesIdAudit: ["depense_id"],
  },
  presence: {
    table: "presences",
    roles: ["admin_eglise", "responsable_culte"],
    colonnes: ["id", "event_id", "culte_id", "member_id", "statut", "mode", "pointe_at"],
    champs: z.object({
      statut: z.enum(["present", "absent", "excuse"]).optional(),
      mode: z.enum(["manuel", "liste", "scan_qr"]).optional(),
      member_id: uuid.optional(),
    }),
    prefixeAudit: "presence",
    clesIdAudit: ["presence_id"],
  },
  acte: {
    table: "attestations",
    roles: ["admin_eglise", "tresorier"],
    colonnes: [
      "id", "member_id", "type", "annee", "numero", "total_fcfa",
      "nb_dons", "statut", "remplace_id", "date_emission",
    ],
    // Aucun champ direct. La correction d'un acte crée un nouvel acte
    // numéroté par POST /attestations/:id/corriger, déjà en place.
    champs: z.object({}),
    prefixeAudit: "attestation",
    clesIdAudit: ["attestation_id", "ancienne_id", "nouvelle_id"],
  },
  activite: {
    table: "activites",
    roles: ["admin_eglise"],
    colonnes: ["id", "church_id", "titre", "description", "date_heure", "lieu", "responsable", "statut"],
    champs: z.object({
      titre: z.string().trim().min(2).max(200).optional(),
      description: z.string().trim().max(1000).nullable().optional(),
      date_heure: z.string().trim().min(10).max(40).optional(),
      lieu: z.string().trim().max(200).nullable().optional(),
      responsable: z.string().trim().max(200).nullable().optional(),
      statut: z.enum(["brouillon", "publié"]).optional(),
    }),
    prefixeAudit: "activite",
    clesIdAudit: ["activite_id"],
  },
  departement: {
    table: "departements",
    roles: ["admin_eglise", "responsable_culte"],
    colonnes: ["id", "nom", "description", "responsable_member_id"],
    champs: z.object({
      nom: z.string().trim().min(2).max(120).optional(),
      description: z.string().trim().max(500).nullable().optional(),
      responsable_member_id: uuid.nullable().optional(),
    }),
    prefixeAudit: "departement",
    clesIdAudit: ["id"],
  },
  famille: {
    table: "familles",
    roles: ["admin_eglise", "responsable_culte"],
    colonnes: ["id", "nom", "chef_famille_id", "adresse", "telephone"],
    champs: z.object({
      nom: z.string().trim().min(2).max(200).optional(),
      chef_famille_id: uuid.nullable().optional(),
      adresse: z.string().trim().max(300).nullable().optional(),
      telephone: z.string().trim().min(8).max(30).nullable().optional(),
    }),
    prefixeAudit: "famille",
    clesIdAudit: ["id"],
  },
  cellule: {
    table: "cellules",
    roles: ["admin_eglise", "responsable_culte"],
    colonnes: [
      "id", "nom", "quartier", "responsable_member_id",
      "jour_reunion", "heure_reunion",
    ],
    champs: z.object({
      nom: z.string().trim().min(2).max(120).optional(),
      quartier: z.string().trim().max(120).nullable().optional(),
      responsable_member_id: uuid.nullable().optional(),
      jour_reunion: z.string().trim().max(30).nullable().optional(),
      heure_reunion: z.string().trim().max(10).nullable().optional(),
    }),
    prefixeAudit: "cellule",
    clesIdAudit: ["id"],
  },
};

const paramsSchema = z.object({
  entite: z.enum(ENTITES_CORRECTION),
  id: uuid,
});

const corrigerSchema = z.object({
  motif: motifCorrectionSchema,
  champs: z.record(z.string(), z.unknown()),
});

const supprimerSchema = z.object({
  motif: motifCorrectionSchema,
  confirmation: z.literal(true, {
    errorMap: () => ({ message: "Confirmation de suppression obligatoire." }),
  }),
});

class RefusCorrection extends Error {
  readonly statut: number;
  readonly code: string;
  constructor(statut: number, code: string, message: string) {
    super(message);
    this.statut = statut;
    this.code = code;
  }
}

/** Vrai si l'écriture de caisse liée tombe dans un mois clôturé. */
async function caisseEnPeriodeCloturee(
  client: PoolClient,
  churchId: string,
  source: string,
  sourceId: string,
): Promise<boolean> {
  const { rows } = await client.query(
    `SELECT 1 FROM caisse_mouvements cm
      JOIN clotures_caisse cc
        ON cc.church_id = cm.church_id
       AND cc.periode = to_char(cm.created_at, 'YYYY-MM')
     WHERE cm.church_id = $1 AND cm.source = $2 AND cm.source_id = $3`,
    [churchId, source, sourceId],
  );
  return rows.length > 0;
}

const MESSAGE_CLOTURE =
  "Cette écriture est dans un mois clôturé. Elle ne se corrige plus. Corrigez par une écriture de la période en cours.";

export function registerCorrectionsRoutes(app: FastifyInstance, db: Pool) {
  const rolesEcriture = [
    "admin_eglise",
    "tresorier",
    "responsable_culte",
  ];

  // -- Corriger une erreur, motif obligatoire, avant après tracés. -----
  app.post(
    "/corrections/:entite/:id/corriger",
    { preHandler: [requireAuth(db), requireRole(...rolesEcriture)] },
    async (req, reply) => {
      const params = paramsSchema.safeParse(req.params);
      const corps = corrigerSchema.safeParse(req.body);
      if (!params.success || !corps.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Motif obligatoire et champs à corriger requis.",
          details: [
            ...(params.success ? [] : params.error.issues.map((i) => i.message)),
            ...(corps.success ? [] : corps.error.issues.map((i) => i.message)),
          ],
        });
      }
      const { entite, id } = params.data;
      const config = CONFIG_CORRECTIONS[entite];
      if (!config.roles.includes(req.session.role)) {
        return reply.code(403).send({
          error: "forbidden",
          message: "Votre rôle ne corrige pas cette donnée.",
        });
      }
      if (entite === "acte") {
        return reply.code(409).send({
          error: "acte_route_existante",
          message:
            "Un acte se corrige par un nouvel acte numéroté. Utilisez Corriger sur l'acte, motif obligatoire.",
        });
      }
      const champsParsed = config.champs.safeParse(corps.data.champs);
      if (!champsParsed.success) {
        invalidInput(reply, champsParsed.error);
        return;
      }
      const champs = champsParsed.data as Record<string, unknown>;
      const cles = Object.keys(champs).filter((c) => champs[c] !== undefined);
      if (cles.length === 0) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Aucun champ à corriger.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `SELECT ${config.colonnes.join(", ")} FROM ${config.table}
            WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [id, req.session.churchId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "not_found",
            message: "Donnée introuvable dans votre église.",
          });
        }
        const avantLigne = rows[0] as Record<string, unknown>;
        const { avant, apres } = diffCorrection(
          avantLigne,
          Object.fromEntries(cles.map((c) => [c, champs[c]])),
        );
        if (Object.keys(apres).length === 0) {
          await client.query("ROLLBACK");
          return reply.code(400).send({
            error: "aucun_changement",
            message: "Aucune valeur ne change.",
          });
        }
        // Références dans la même église, jamais une autre.
        if (typeof apres.member_id === "string") {
          const m = await client.query(
            `SELECT 1 FROM members WHERE id = $1 AND church_id = $2`,
            [apres.member_id, req.session.churchId],
          );
          if (m.rows.length === 0) {
            throw new RefusCorrection(400, "invalid_reference", "Ce membre n'appartient pas à votre église.");
          }
        }
        if (typeof apres.poste_id === "string") {
          const p = await client.query(
            `SELECT 1 FROM postes_budgetaires WHERE id = $1 AND church_id = $2`,
            [apres.poste_id, req.session.churchId],
          );
          if (p.rows.length === 0) {
            throw new RefusCorrection(400, "invalid_reference", "Ce poste n'appartient pas à votre église.");
          }
        }
        if (entite === "contribution" && avantLigne.status === "annule") {
          throw new RefusCorrection(409, "conflict", "Une contribution annulée ne se corrige plus.");
        }
        // Finances confirmées ou payées : caisse ajustée, sauf clôture.
        const sourceCaisse =
          entite === "contribution" && avantLigne.status === "confirme"
            ? "contribution"
            : entite === "depense" && avantLigne.statut === "payee"
              ? "depense"
              : null;
        if (sourceCaisse) {
          if (await caisseEnPeriodeCloturee(client, req.session.churchId, sourceCaisse, id)) {
            throw new RefusCorrection(409, "periode_cloturee", MESSAGE_CLOTURE);
          }
        }
        const clesMaj = Object.keys(apres);
        const sets = clesMaj.map((c, i) => `${c} = $${i + 3}`).join(", ");
        const maj = await client.query(
          `UPDATE ${config.table} SET ${sets}
            WHERE id = $1 AND church_id = $2
            RETURNING ${config.colonnes.join(", ")}`,
          [id, req.session.churchId, ...clesMaj.map((c) => apres[c])],
        );
        if (sourceCaisse) {
          const nouveauMontant =
            entite === "contribution"
              ? (maj.rows[0].amount_fcfa as number)
              : (maj.rows[0].montant_fcfa as number);
          await client.query(
            `UPDATE caisse_mouvements SET montant_fcfa = $3
              WHERE church_id = $1 AND source = $2 AND source_id = $4`,
            [req.session.churchId, sourceCaisse, nouveauMontant, id],
          );
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: `${config.prefixeAudit}.corrige`,
          details: {
            entite,
            entite_id: id,
            motif: corps.data.motif,
            avant,
            apres,
          },
        });
        // Même règle que le CRUD activité. Cloche dans la transaction,
        // push après commit seulement.
        let notificationActivite: NotificationActiviteCreee | null = null;
        if (entite === "activite") {
          notificationActivite = await creerNotificationsActivite(
            client,
            avantLigne as unknown as ActiviteNotifiable,
            maj.rows[0] as unknown as ActiviteNotifiable,
          );
        }
        await client.query("COMMIT");
        await envoyerPushNotificationActivite(db, notificationActivite);
        return reply.send({ ok: true, entite, id, avant, apres, ligne: maj.rows[0] });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        if (e instanceof RefusCorrection) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Supprimer une erreur, motif et confirmation obligatoires. ------
  app.post(
    "/corrections/:entite/:id/supprimer",
    { preHandler: [requireAuth(db), requireRole(...rolesEcriture)] },
    async (req, reply) => {
      const params = paramsSchema.safeParse(req.params);
      const corps = supprimerSchema.safeParse(req.body);
      if (!params.success || !corps.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Motif et confirmation de suppression obligatoires.",
          details: [
            ...(params.success ? [] : params.error.issues.map((i) => i.message)),
            ...(corps.success ? [] : corps.error.issues.map((i) => i.message)),
          ],
        });
      }
      const { entite, id } = params.data;
      const config = CONFIG_CORRECTIONS[entite];
      if (!config.roles.includes(req.session.role)) {
        return reply.code(403).send({
          error: "forbidden",
          message: "Votre rôle ne supprime pas cette donnée.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `SELECT ${config.colonnes.join(", ")} FROM ${config.table}
            WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [id, req.session.churchId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "not_found",
            message: "Donnée introuvable dans votre église.",
          });
        }
        const avant = rows[0] as Record<string, unknown>;
        let apres: Record<string, unknown> | null = null;
        if (entite === "membre") {
          const transferts = await client.query(
            `SELECT 1 FROM transferts_membre WHERE membre_id = $1 LIMIT 1`,
            [id],
          );
          if (transferts.rows.length > 0) {
            throw new RefusCorrection(
              409,
              "membre_lie_transfert",
              "Ce membre est lié à un transfert entre églises et ne peut pas être supprimé.",
            );
          }
        }
        const sourceCaisse =
          entite === "contribution" && avant.status === "confirme"
            ? "contribution"
            : entite === "depense" && avant.statut === "payee"
              ? "depense"
              : null;
        if (sourceCaisse) {
          if (await caisseEnPeriodeCloturee(client, req.session.churchId, sourceCaisse, id)) {
            throw new RefusCorrection(409, "periode_cloturee", MESSAGE_CLOTURE);
          }
          await client.query(
            `DELETE FROM caisse_mouvements
              WHERE church_id = $1 AND source = $2 AND source_id = $3`,
            [req.session.churchId, sourceCaisse, id],
          );
        }
        if (entite === "acte") {
          // Acte numéroté : annulation, jamais suppression physique.
          if (avant.statut !== "emise") {
            throw new RefusCorrection(409, "conflict", "Cet acte est déjà annulé.");
          }
          const maj = await client.query(
            `UPDATE attestations SET statut = 'annulee'
              WHERE id = $1 AND church_id = $2
              RETURNING ${config.colonnes.join(", ")}`,
            [id, req.session.churchId],
          );
          apres = maj.rows[0] as Record<string, unknown>;
        } else if (entite === "contribution" && avant.status === "confirme") {
          // Reçu numéroté : annulation, le numéro reste dans l'historique.
          const maj = await client.query(
            `UPDATE contributions SET status = 'annule'
              WHERE id = $1 AND church_id = $2
              RETURNING ${config.colonnes.join(", ")}`,
            [id, req.session.churchId],
          );
          apres = maj.rows[0] as Record<string, unknown>;
        } else {
          await client.query(
            `DELETE FROM ${config.table} WHERE id = $1 AND church_id = $2`,
            [id, req.session.churchId],
          );
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: `${config.prefixeAudit}.supprime_correction`,
          details: {
            entite,
            entite_id: id,
            motif: corps.data.motif,
            confirmation: true,
            avant,
            apres,
          },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, entite, id, avant, apres });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        if (e instanceof RefusCorrection) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        if ((e as { code?: string }).code === "23503" && entite === "membre") {
          return reply.code(409).send({
            error: "membre_lie_transfert",
            message: "Ce membre est lié à un transfert entre églises et ne peut pas être supprimé.",
          });
        }
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Historique d'une donnée, admin seulement, isolé par église. ----
  app.get(
    "/corrections/:entite/:id/historique",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const params = paramsSchema.safeParse(req.params);
      if (!params.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Entité ou identifiant invalide.",
        });
      }
      const { entite, id } = params.data;
      const config = CONFIG_CORRECTIONS[entite];
      try {
        // Lignes du lot 8, entite et entite_id, plus les anciennes
        // lignes d'audit de la même entité, clés d'identifiant
        // historiques. church_id de la session dans tous les cas.
        const cles = ["entite_id", ...config.clesIdAudit, "id"];
        const conditionsId = cles
          .map((cle, i) => `a.details->>'${cle}' = $${i + 3}`)
          .join(" OR ");
        const { rows } = await db.query(
          `SELECT a.id, a.action, a.details, u.full_name AS user_nom,
                  a.created_at
             FROM audit_logs a
             LEFT JOIN users u ON u.id = a.user_id
            WHERE a.church_id = $1
              AND a.action LIKE $2
              AND (${conditionsId})
            ORDER BY a.seq DESC
            LIMIT 100`,
          [
            req.session.churchId,
            `${config.prefixeAudit}.%`,
            ...cles.map(() => id),
          ],
        );
        return reply.send({
          entite,
          id,
          items: rows.map((r) =>
            normaliserHistorique({
              id: r.id as string,
              action: r.action as string,
              details: (r.details as Record<string, unknown> | null) ?? null,
              user_nom: (r.user_nom as string | null) ?? null,
              created_at: String(r.created_at),
            }),
          ),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
