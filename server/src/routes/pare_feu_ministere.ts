import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import {
  auditLog,
  generateChurchCode,
  generateMatricule,
  hashPassword,
  normalizePhone,
  registerSchema,
  seedCatalogues,
  tirerCodeFideleLibre,
} from "../auth.js";
import { creerEssai } from "../lecture_seule.js";
import { sendMail } from "../mailer.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import {
  evaluerPareFeuDepuisBase,
  reponseBlocagePareFeu,
} from "../pare_feu_ministere.js";
import { deduirePaysFacturation } from "../pays_facturation.js";
import {
  configurationOrganisation,
  normaliserTypeOrganisation,
} from "../organisations.js";
import { exigerDroitPlateforme } from "./plateforme.js";
import {
  envoyerCourrielsQuota,
  lireQuotaAbonnement,
  quotaJson,
  reponseQuotaDemandeur,
  reponseQuotaMere,
  verifierQuotaAvantAjout,
  type AlerteQuota,
} from "../quota_abonnement.js";

/**
 * Pare-feu intelligent ministère, demandes et décision Plateforme.
 * POST /auth/pare-feu/demandes — même payload que /auth/register,
 *   plus type annexe|distincte, mere_id, membres_estimes, preuves[],
 *   document { nom, base64 } de 2 Mo maximum. Revalidation du blocage,
 *   aucun compte créé, demande en_attente, délai annoncé 48 h.
 * GET /plateforme/pare-feu et /plateforme/pare-feu/:id — super_admin
 *   ou aide avec le droit assistance. Détail avec signaux, preuves,
 *   document_nom et compteur de l'ensemble mère plus annexes.
 *   Jamais l'empreinte du mot de passe ni le contenu du document.
 * POST /plateforme/pare-feu/:id/decision — super_admin seulement,
 *   accepter crée église, admin, membre fondateur et catalogues ;
 *   annexe rattachée à la mère sans essai propre, compteur commun ;
 *   distincte en essai gratuit. Refuser ne crée rien, motif requis.
 *   Courriel de décision, audit, statut final rejoué en 409.
 */

const TAILLE_DOCUMENT_MAX = 2 * 1024 * 1024;

const demandeSchema = registerSchema.extend({
  type: z.enum(["annexe", "distincte"]),
  mere_id: z.string().uuid().optional(),
  membres_estimes: z.number().int().min(0).max(1_000_000).optional(),
  preuves: z.array(z.string().min(1).max(1000)).max(20).default([]),
  document: z
    .object({
      nom: z.string().min(1).max(200),
      base64: z.string().min(1).max(3_000_000),
    })
    .optional(),
  document_nom: z.string().min(1).max(200).optional(),
  document_base64: z.string().min(1).max(3_000_000).optional(),
});

const decisionSchema = z.object({
  decision: z.enum(["accepter", "refuser"]).optional(),
  action: z.enum(["accepter", "refuser"]).optional(),
  motif: z.string().max(1000).optional(),
});

interface LigneDemande {
  id: string;
  type: "annexe" | "distincte";
  statut: "en_attente" | "acceptee" | "refusee";
  mere_id: string | null;
  mere_nom: string | null;
  mere_ville: string | null;
  mere_pays: string | null;
  niveau: string;
  signaux: string[];
  affiliation: string;
  eglise_nom: string;
  type_organisation: string;
  nom_ministere: string | null;
  nom_temple: string | null;
  ville: string;
  pays: string | null;
  pays_iso: string | null;
  adresse: string | null;
  telephone_eglise: string | null;
  courriel_eglise: string | null;
  admin_nom: string;
  admin_email: string;
  admin_telephone: string | null;
  membres_estimes: number | null;
  preuves: string[];
  document_nom: string | null;
  document_taille: number | null;
  motif_refus: string | null;
  decide_par: string | null;
  decide_le: string | null;
  eglise_creee_id: string | null;
  created_at: string;
  updated_at: string;
}

const COLONNES_DEMANDE = `
  d.id, d.type, d.statut, d.mere_id,
  COALESCE(m.nom_ministere, m.name) AS mere_nom,
  m.city AS mere_ville, COALESCE(m.country, m.pays) AS mere_pays,
  d.niveau, d.signaux, d.affiliation, d.eglise_nom, d.type_organisation,
  d.nom_ministere,
  d.nom_temple, d.ville, d.pays, d.pays_iso, d.adresse,
  d.telephone_eglise, d.courriel_eglise, d.admin_nom, d.admin_email,
  d.admin_telephone, d.membres_estimes, d.preuves, d.document_nom,
  d.document_taille, d.motif_refus, d.decide_par, d.decide_le,
  d.eglise_creee_id, d.created_at, d.updated_at`;

function demandeJson(d: LigneDemande) {
  return {
    id: d.id,
    type: d.type,
    statut: d.statut,
    mere_id: d.mere_id,
    mere:
      d.mere_id === null
        ? null
        : { id: d.mere_id, nom: d.mere_nom, ville: d.mere_ville, pays: d.mere_pays },
    niveau: d.niveau,
    signaux: d.signaux,
    affiliation: d.affiliation,
    eglise: {
      name: d.eglise_nom,
      type_organisation: normaliserTypeOrganisation(d.type_organisation),
      nom_ministere: d.nom_ministere,
      nom_temple: d.nom_temple,
      city: d.ville,
      ville: d.ville,
      pays: d.pays,
      pays_iso: d.pays_iso,
      adresse: d.adresse,
      phone: d.telephone_eglise,
      email: d.courriel_eglise,
    },
    admin: { full_name: d.admin_nom, email: d.admin_email, phone: d.admin_telephone },
    membres_estimes: d.membres_estimes,
    preuves: d.preuves,
    document_nom: d.document_nom,
    document_taille: d.document_taille,
    motif_refus: d.motif_refus,
    decide_par: d.decide_par,
    decide_le: d.decide_le,
    eglise_creee_id: d.eglise_creee_id,
    delai_heures: 48,
    created_at: d.created_at,
    updated_at: d.updated_at,
  };
}

/**
 * Compteur de l'ensemble mère plus annexes : membres actuels,
 * estimation de la demande, total et plafond du plan de la mère
 * (50 en gratuit, repli 50 sans ligne d'abonnement).
 */
async function compteurEnsemble(
  db: Pool | PoolClient,
  mereId: string | null,
  membresEstimes: number | null,
) {
  if (!mereId) return null;
  const { rows } = await db.query<{
    annexes: number;
    membres_actuels: number;
    plafond: number | null;
  }>(
    `WITH RECURSIVE ensemble AS (
       SELECT id FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id FROM churches c JOIN ensemble e ON c.parent_church_id = e.id
     )
     SELECT
       GREATEST((SELECT count(*) FROM ensemble) - 1, 0)::int AS annexes,
       (SELECT count(*) FROM members m
         WHERE m.church_id IN (SELECT id FROM ensemble)
           AND m.status IN ('actif', 'nouveau_converti'))::int AS membres_actuels,
       (SELECT membres_max FROM abonnements WHERE church_id = $1) AS plafond`,
    [mereId],
  );
  const ligne = rows[0];
  if (!ligne) return null;
  const estimes = membresEstimes ?? 0;
  const plafond = ligne.plafond === null ? 50 : Number(ligne.plafond);
  const total = ligne.membres_actuels + estimes;
  const quota = await lireQuotaAbonnement(db, mereId);
  return {
    mere_id: mereId,
    annexes: ligne.annexes,
    annexes_max: quota?.annexes_max ?? null,
    quota_annexes_plein: quota !== null && quota.annexes_max !== null &&
      quota.annexes >= quota.annexes_max,
    membres_actuels: ligne.membres_actuels,
    membres_max: quota?.membres_max ?? plafond,
    membres_estimes: membresEstimes,
    total_estime: total,
    plafond,
    depasse_plafond: total > plafond,
    quota: quota ? quotaJson(quota) : null,
  };
}

function decoderDocument(
  nom: string | undefined,
  base64: string | undefined,
): { nom: string; contenu: Buffer } | { erreur: string } | null {
  if (nom === undefined && base64 === undefined) return null;
  if (!nom || !base64) {
    return { erreur: "Document incomplet : nom et base64 sont requis ensemble." };
  }
  const nettoye = base64.replace(/^data:[^;]+;base64,/, "").replace(/\s/g, "");
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(nettoye) || nettoye.length % 4 === 1) {
    return { erreur: "Document invalide : contenu base64 illisible." };
  }
  const contenu = Buffer.from(nettoye, "base64");
  if (contenu.length === 0 || contenu.toString("base64").replace(/=+$/, "") !== nettoye.replace(/=+$/, "")) {
    return { erreur: "Document invalide : contenu base64 illisible." };
  }
  if (contenu.length > TAILLE_DOCUMENT_MAX) {
    return { erreur: "Document trop volumineux : 2 Mo maximum." };
  }
  return { nom, contenu };
}

export function registerPareFeuMinistereRoutes(app: FastifyInstance, db: Pool) {
  app.post(
    "/auth/pare-feu/demandes",
    // Base64 d'un document de 2 Mo, plus le reste du payload.
    { bodyLimit: 4 * 1024 * 1024 },
    async (req, reply) => {
      const parsed = demandeSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Demande invalide : vérifiez église, admin, type et mere_id.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      const demande = parsed.data;
      const { eglise, admin } = demande;
      if (demande.type === "annexe" && !demande.mere_id) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "mere_id requis pour une demande annexe.",
        });
      }
      const document = decoderDocument(
        demande.document?.nom ?? demande.document_nom,
        demande.document?.base64 ?? demande.document_base64,
      );
      if (document && "erreur" in document) {
        return reply.code(400).send({ error: "invalid_input", message: document.erreur });
      }
      const emailNorm = admin.email.toLowerCase();
      const eglisePhone = eglise.phone ? normalizePhone(eglise.phone) : null;
      if (eglise.phone && !eglisePhone) {
        return reply.code(400).send({ error: "invalid_input", message: "Téléphone d'église invalide." });
      }
      const adminPhone = admin.phone ? normalizePhone(admin.phone) : null;
      if (admin.phone && !adminPhone) {
        return reply.code(400).send({ error: "invalid_input", message: "Téléphone admin invalide." });
      }
      try {
        // Revalidation : le blocage doit toujours exister et viser la
        // mère déclarée. Sinon inscription directe, ou correction.
        const blocage = await evaluerPareFeuDepuisBase(db, {
          noms: [eglise.nom_ministere, eglise.name],
          telephones: [eglisePhone, adminPhone],
          courriels: [eglise.email, emailNorm],
          pasteur: admin.full_name,
          adresse: eglise.adresse ?? eglise.address ?? null,
          ville: eglise.city,
        });
        if (!blocage) {
          return reply.code(409).send({
            error: "pare_feu_non_requis",
            message: "Aucun blocage détecté : inscrivez-vous directement.",
          });
        }
        if (demande.mere_id && demande.mere_id !== blocage.ministere.id) {
          return reply.code(409).send(reponseBlocagePareFeu(blocage));
        }
        const mereId = demande.mere_id ?? blocage.ministere.id;

        const utilisateur = await db.query(
          `SELECT id FROM users WHERE lower(email) = $1`,
          [emailNorm],
        );
        if ((utilisateur.rowCount ?? 0) > 0) {
          return reply.code(409).send({ error: "email_taken", message: "Cet e-mail est déjà utilisé." });
        }
        if (adminPhone) {
          const telephone = await db.query(`SELECT id FROM users WHERE phone = $1`, [adminPhone]);
          if ((telephone.rowCount ?? 0) > 0) {
            return reply.code(409).send({ error: "phone_taken", message: "Ce numéro de téléphone est déjà utilisé." });
          }
        }
        const enAttente = await db.query(
          `SELECT id FROM demandes_pare_feu_ministere
            WHERE lower(admin_email) = $1 AND statut = 'en_attente'`,
          [emailNorm],
        );
        if ((enAttente.rowCount ?? 0) > 0) {
          return reply.code(409).send({
            error: "doublon_demande",
            message: "Une demande est déjà en attente pour cet e-mail.",
            demande_id: enAttente.rows[0].id,
          });
        }

        // Quota avant demande annexe : mère pleine, aucune demande
        // inutile, mère avertie, demandeur message neutre.
        if (demande.type === "annexe") {
          const alerte = await verifierQuotaAvantAjout(db, mereId, "annexes") ??
            await verifierQuotaAvantAjout(db, mereId, "membres");
          if (alerte) {
            await envoyerCourrielsQuota(alerte);
            return reply.code(409).send(reponseQuotaDemandeur());
          }
        }

        const motDePasseHash = await hashPassword(admin.password);
        const { rows } = await db.query<{ id: string; statut: string; type: string; created_at: string }>(
          `INSERT INTO demandes_pare_feu_ministere
             (type, mere_id, niveau, signaux, affiliation, eglise_nom,
              type_organisation,
              nom_ministere, nom_temple, ville, pays, pays_iso, adresse,
              telephone_eglise, courriel_eglise, admin_nom, admin_email,
              admin_telephone, mot_de_passe_hash, membres_estimes, preuves,
              document_nom, document_contenu, document_taille)
           VALUES ($1,$2,$3,$4,$5,$6,$24,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,
                   $17,$18,$19,$20,$21,$22,$23)
           RETURNING id, statut, type, created_at`,
          [
            demande.type,
            mereId,
            blocage.niveau,
            JSON.stringify(blocage.signaux),
            eglise.affiliation ?? (demande.type === "annexe" ? "annexe" : "inconnu"),
            eglise.name,
            eglise.nom_ministere ?? null,
            eglise.nom_temple ?? null,
            eglise.city,
            eglise.country ?? null,
            eglise.pays?.trim().toUpperCase() ?? null,
            eglise.adresse ?? eglise.address ?? null,
            eglisePhone,
            eglise.email ?? null,
            admin.full_name,
            emailNorm,
            adminPhone,
            motDePasseHash,
            demande.membres_estimes ?? null,
            JSON.stringify(demande.preuves),
            document?.nom ?? null,
            document?.contenu ?? null,
            document?.contenu.length ?? null,
            eglise.type_organisation,
          ],
        );
        const creee = rows[0];
        return reply.code(201).send({
          demande: {
            id: creee.id,
            statut: creee.statut,
            type: creee.type,
            mere_id: mereId,
            delai_heures: 48,
            delai: "48 h",
            created_at: creee.created_at,
          },
          id: creee.id,
          statut: creee.statut,
          type: creee.type,
          delai_heures: 48,
          message: "Demande reçue. Réponse sous 48 h.",
        });
      } catch (e) {
        const err = e as { code?: string; constraint?: string };
        if (err?.code === "23505" && err?.constraint?.includes("pare_feu")) {
          return reply.code(409).send({
            error: "doublon_demande",
            message: "Une demande est déjà en attente pour cet e-mail.",
          });
        }
        return dbError(reply, e);
      }
    },
  );

  const lecturePlateforme = {
    preHandler: [
      requireAuth(db),
      requireRole("super_admin", "aide_plateforme"),
      exigerDroitPlateforme(db, "assistance"),
    ],
  };

  app.get("/plateforme/pare-feu", lecturePlateforme, async (req, reply) => {
    const statut = (req.query as { statut?: string } | undefined)?.statut;
    if (statut !== undefined && !["en_attente", "acceptee", "refusee"].includes(statut)) {
      return reply.code(400).send({ error: "invalid_input", message: "Statut inconnu." });
    }
    try {
      const { rows } = await db.query<LigneDemande>(
        `SELECT ${COLONNES_DEMANDE}
           FROM demandes_pare_feu_ministere d
           LEFT JOIN churches m ON m.id = d.mere_id
          WHERE ($1::text IS NULL OR d.statut = $1)
          ORDER BY d.created_at DESC
          LIMIT 200`,
        [statut ?? null],
      );
      const items = [];
      for (const ligne of rows) {
        items.push({
          ...demandeJson(ligne),
          compteur: await compteurEnsemble(db, ligne.mere_id, ligne.membres_estimes),
        });
      }
      return reply.send({ items, demandes: items });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get("/plateforme/pare-feu/:id", lecturePlateforme, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!z.string().uuid().safeParse(id).success) {
      return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
    }
    try {
      const { rows } = await db.query<LigneDemande>(
        `SELECT ${COLONNES_DEMANDE}
           FROM demandes_pare_feu_ministere d
           LEFT JOIN churches m ON m.id = d.mere_id
          WHERE d.id = $1`,
        [id],
      );
      if (!rows[0]) {
        return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
      }
      const demande = demandeJson(rows[0]);
      return reply.send({
        demande: {
          ...demande,
          compteur: await compteurEnsemble(db, rows[0].mere_id, rows[0].membres_estimes),
        },
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post(
    "/plateforme/pare-feu/:id/decision",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!z.string().uuid().safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
      }
      const parsed = decisionSchema.safeParse(req.body ?? {});
      const decision = parsed.success
        ? (parsed.data.decision ?? parsed.data.action)
        : undefined;
      if (!parsed.success || !decision) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Décision requise : accepter ou refuser.",
        });
      }
      const motif = parsed.data.motif?.trim() ?? "";
      if (decision === "refuser" && motif.length < 3) {
        return reply.code(400).send({
          error: "motif_requis",
          message: "Motif de refus requis.",
        });
      }

      const client = await db.connect();
      let courriel: { to: string; subject: string; text: string } | null = null;
      let alerteQuota: AlerteQuota | null = null;
      let reponse: Record<string, unknown> | null = null;
      try {
        await client.query("BEGIN");
        const { rows } = await client.query<LigneDemande & { mot_de_passe_hash: string }>(
          `SELECT ${COLONNES_DEMANDE}, d.mot_de_passe_hash
             FROM demandes_pare_feu_ministere d
             LEFT JOIN churches m ON m.id = d.mere_id
            WHERE d.id = $1
            FOR UPDATE OF d`,
          [id],
        );
        const demande = rows[0];
        if (!demande) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
        }
        if (demande.statut !== "en_attente") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "deja_decidee",
            message: "Cette demande a déjà été tranchée.",
            demande: demandeJson(demande),
          });
        }

        if (decision === "refuser") {
          const { rows: maj } = await client.query<LigneDemande>(
            `UPDATE demandes_pare_feu_ministere
                SET statut = 'refusee', motif_refus = $2,
                    decide_par = $3, decide_le = now(), updated_at = now()
              WHERE id = $1
              RETURNING id, type, statut, mere_id, niveau, signaux,
                        affiliation, eglise_nom, type_organisation, nom_ministere, nom_temple,
                        ville, pays, pays_iso, adresse, telephone_eglise,
                        courriel_eglise, admin_nom, admin_email,
                        admin_telephone, membres_estimes, preuves,
                        document_nom, document_taille, motif_refus,
                        decide_par, decide_le, eglise_creee_id,
                        created_at, updated_at,
                        NULL AS mere_nom, NULL AS mere_ville, NULL AS mere_pays`,
            [id, motif, req.session.userId],
          );
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "pare_feu.demande_refusee",
            details: { demande_id: id, type: demande.type, mere_id: demande.mere_id },
          });
          courriel = {
            to: demande.admin_email,
            subject: "e-System Church : décision sur votre demande",
            text:
              `Bonjour ${demande.admin_nom},\n\n` +
              `Votre demande ${demande.type} pour « ${demande.eglise_nom} » a été refusée.\n` +
              `Motif : ${motif}\n\n` +
              "Aucun compte n'a été créé. Vous pouvez répondre à ce courriel pour plus d'informations.",
          };
          reponse = { demande: demandeJson({ ...maj[0], mere_nom: demande.mere_nom, mere_ville: demande.mere_ville, mere_pays: demande.mere_pays }), eglise: null };
        } else {
          const utilisateur = await client.query(
            `SELECT id FROM users WHERE lower(email) = $1`,
            [demande.admin_email],
          );
          if ((utilisateur.rowCount ?? 0) > 0) {
            await client.query("ROLLBACK");
            return reply.code(409).send({ error: "email_taken", message: "Cet e-mail est déjà utilisé." });
          }
          if (demande.admin_telephone) {
            const telephone = await client.query(
              `SELECT id FROM users WHERE phone = $1`,
              [demande.admin_telephone],
            );
            if ((telephone.rowCount ?? 0) > 0) {
              await client.query("ROLLBACK");
              return reply.code(409).send({ error: "phone_taken", message: "Ce numéro de téléphone est déjà utilisé." });
            }
          }
          let parentId: string | null = null;
          if (demande.type === "annexe") {
            const mere = await client.query(
              `SELECT id FROM churches
                WHERE id = $1 AND parent_church_id IS NULL AND status = 'active'
                FOR UPDATE`,
              [demande.mere_id],
            );
            if (!mere.rows[0]) {
              await client.query("ROLLBACK");
              return reply.code(409).send({
                error: "mere_invalide",
                message: "L'église mère visée n'est plus une racine active.",
              });
            }
            parentId = demande.mere_id;
            // Quota revérifié acceptation. Plein, demande gardée
            // en attente, aucun compte, mère avertie.
            alerteQuota = await verifierQuotaAvantAjout(client, demande.mere_id!, "annexes") ??
              await verifierQuotaAvantAjout(client, demande.mere_id!, "membres");
            if (alerteQuota) {
              await client.query("COMMIT");
              await envoyerCourrielsQuota(alerteQuota);
              return reply.code(409).send(reponseQuotaMere(alerteQuota));
            }
          }

          let code = "";
          for (let attempt = 0; attempt < 50; attempt++) {
            code = generateChurchCode(demande.type_organisation);
            const clash = await client.query(
              `SELECT 1 FROM churches WHERE right(code, 4) = $1 OR right(code_fidele, 4) = $1`,
              [code.slice(-4)],
            );
            if (clash.rowCount === 0) break;
            if (attempt === 49) throw new Error("Impossible de générer un code d'église unique.");
          }
          const codeFidele = await tirerCodeFideleLibre(
            (sql, params) => client.query(sql, params),
            demande.type_organisation,
          );
          const modele = demande.pays_iso
            ? (deduirePaysFacturation(demande.pays_iso)?.modele_financier ?? "generique")
            : null;
          const { rows: egliseRows } = await client.query<{
            id: string; code: string; code_fidele: string; name: string;
            parent_church_id: string | null; status: string;
            type_organisation: string; niveau_organisation: string;
          }>(
            `INSERT INTO churches
               (code, code_fidele, name, city, phone, email, status,
                parent_church_id, pays, country, modele_financier,
                nom_ministere, nom_temple, affiliation_declaree, address,
                type_organisation, niveau_organisation)
             VALUES ($1,$2,$3,$4,$5,$6,'active',$7,$8,
                     COALESCE($9, 'Côte d’Ivoire'),$10,$11,$12,$13,$14,$15,$16)
             RETURNING id, code, code_fidele, name, parent_church_id, status,
                       type_organisation, niveau_organisation`,
            [
              code, codeFidele, demande.eglise_nom, demande.ville,
              demande.telephone_eglise, demande.courriel_eglise, parentId,
              demande.pays_iso, demande.pays, modele, demande.nom_ministere,
              demande.nom_temple,
              demande.type === "annexe" ? "annexe" : "independante",
              demande.adresse,
              normaliserTypeOrganisation(demande.type_organisation),
              parentId ? "satellite" : "racine",
            ],
          );
          const eglise = egliseRows[0];
          // Distincte : essai gratuit propre. Annexe : aucun essai,
          // le compteur et l'abonnement sont ceux de la mère.
          if (demande.type === "distincte") await creerEssai(client, eglise.id);
          await seedCatalogues(client, eglise.id);

          const { rows: userRows } = await client.query<{ id: string }>(
            `INSERT INTO users (email, password_hash, full_name, phone)
             VALUES ($1,$2,$3,$4) RETURNING id`,
            [demande.admin_email, demande.mot_de_passe_hash, demande.admin_nom, demande.admin_telephone],
          );
          const userId = userRows[0].id;
          await client.query(
            `INSERT INTO church_users (user_id, church_id, role)
             VALUES ($1,$2,'admin_eglise')`,
            [userId, eglise.id],
          );
          const configuration = configurationOrganisation(
            eglise.type_organisation,
            eglise.niveau_organisation,
            eglise.parent_church_id,
          );
          const matricule = await generateMatricule(client, demande.admin_nom, null, null);
          const { rows: membreRows } = await client.query<{ id: string }>(
            `INSERT INTO members
               (church_id, user_id, matricule, full_name, phone, email,
                department, fonction, status)
             VALUES ($1,$2,$3,$4,$5,$6,$7,$8,'actif')
             RETURNING id`,
            [eglise.id, userId, matricule, demande.admin_nom, demande.admin_telephone, demande.admin_email,
             configuration.departement_fondateur, configuration.fonction_fondateur],
          );
          await client.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [userId, membreRows[0].id]);
          await client.query(
            `INSERT INTO membre_departements (church_id, member_id, departement_id)
             SELECT $1, $2, id FROM departements
              WHERE church_id = $1 AND nom = $3
             ON CONFLICT DO NOTHING`,
            [eglise.id, membreRows[0].id, configuration.departement_fondateur],
          );

          const { rows: maj } = await client.query<LigneDemande>(
            `UPDATE demandes_pare_feu_ministere
                SET statut = 'acceptee', motif_refus = NULL,
                    decide_par = $2, decide_le = now(),
                    eglise_creee_id = $3, updated_at = now()
              WHERE id = $1
              RETURNING id, type, statut, mere_id, niveau, signaux,
                        affiliation, eglise_nom, type_organisation, nom_ministere, nom_temple,
                        ville, pays, pays_iso, adresse, telephone_eglise,
                        courriel_eglise, admin_nom, admin_email,
                        admin_telephone, membres_estimes, preuves,
                        document_nom, document_taille, motif_refus,
                        decide_par, decide_le, eglise_creee_id,
                        created_at, updated_at,
                        NULL AS mere_nom, NULL AS mere_ville, NULL AS mere_pays`,
            [id, req.session.userId, eglise.id],
          );
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "pare_feu.demande_acceptee",
            details: {
              demande_id: id,
              type: demande.type,
              mere_id: demande.mere_id,
              eglise_id: eglise.id,
            },
          });
          courriel = {
            to: demande.admin_email,
            subject: "e-System Church : votre demande est acceptée",
            text:
              `Bonjour ${demande.admin_nom},\n\n` +
              `Votre demande ${demande.type} pour « ${demande.eglise_nom} » est acceptée.\n` +
              `Votre église est créée, code ${eglise.code}. ` +
              "Connectez-vous avec le courriel et le mot de passe de votre demande.",
          };
          reponse = {
            demande: demandeJson({ ...maj[0], mere_nom: demande.mere_nom, mere_ville: demande.mere_ville, mere_pays: demande.mere_pays }),
            eglise: {
              id: eglise.id,
              code: eglise.code,
              code_fidele: eglise.code_fidele,
              name: eglise.name,
              nom: eglise.name,
              parent_church_id: eglise.parent_church_id,
              status: eglise.status,
              type_organisation: eglise.type_organisation,
              niveau_organisation: eglise.niveau_organisation,
            },
          };
        }
        await client.query("COMMIT");
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
      const courrielEnvoye = courriel
        ? await sendMail(courriel.to, courriel.subject, courriel.text).catch(() => false)
        : false;
      return reply.send({ ...reponse, courriel_envoye: courrielEnvoye });
    },
  );
}
