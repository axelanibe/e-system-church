import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import {
  invalidInput,
  registerCrud,
  WRITE_ADMIN,
  WRITE_FINANCES,
} from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { echeanceRapport, modeleEglise, rappelsEcheance } from "../modele_pays.js";
import { deduirePaysFacturation } from "../pays_facturation.js";

/**
 * Dépôt SYCEBNL (tranche dépôt SYCEBNL, migration 043).
 *
 * Quatre registres qui rendent les états SYCEBNL complets
 * (immobilisations, dettes, créances, notes annexes), le seuil et
 * l'échéance du dépôt, et le suivi du dépôt par église et par exercice.
 *
 * Il n'existe pas d'API DGI : le dépôt se fait par l'église sur
 * e-impots.gouv.ci avec son NCC. L'application prépare, exporte et
 * suit, elle ne dépose pas elle-même, et chaque écran le dit. Le
 * statut « déposé » ne se met que par un geste explicite de l'admin,
 * jamais automatiquement.
 *
 * Ressources annuelles de l'exercice civil : contributions confirmées
 * (dîmes, offrandes, dons, cotisations). Seuil de dépôt : 50 000 000
 * FCFA. Échéance : 30 mai de l'année suivante ; premier dépôt le
 * 30 mai 2027 pour l'exercice 2026. En dessous du seuil, aucun dépôt
 * fiscal SYCEBNL n'est imposé.
 */

export const SEUIL_DEPOT_SYCEBNL = 50000000;

const dateSchema = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, "Date au format AAAA-MM-JJ.");


/** Échéances déterministes seulement, mêmes règles que le client.
 * Aucune date inventée pour les modèles conditionnels. */
const ECHEANCES_DEPOT: Record<string, [number, number]> = {
  canada_t3010: [6, 30],
  royaume_uni_annual_return: [10, 31],
  espagne_modelo_200: [7, 25],
  portugal_modelo_22: [5, 31],
  pays_bas_anbi_eglise: [6, 30],
  irlande_annual_report: [10, 31],
  pologne_cit8: [3, 31],
  danemark_oplysningsskema: [6, 30],
  finlande_veroilmoitus_6c: [4, 30],
  mexique_declaration_annuelle: [2, 15],
  chili_formulario_22_1945: [4, 30],
  japon_personne_morale_religieuse: [4, 30],
  philippines_bir_1702: [4, 15],
  indonesie_spt_badan: [4, 30],
  australie_acnc_ais: [6, 30],
  nouvelle_zelande_annual_return: [6, 30],
};

export function echeanceDepotRapport(
  modele: string,
  paysIso: string,
  exercice: number,
): Date | null {
  if (modele === "sycebnl") {
    return paysIso === "CI" ? new Date(Date.UTC(exercice + 1, 4, 30)) : null;
  }
  if (modele === "grece_formulaire_n") {
    const d = new Date(Date.UTC(exercice + 1, 5, 30));
    while (d.getUTCDay() === 0 || d.getUTCDay() === 6) d.setUTCDate(d.getUTCDate() - 1);
    return d;
  }
  if (modele === "bresil_ecf_sped") {
    const d = new Date(Date.UTC(exercice + 1, 6, 31));
    while (d.getUTCDay() === 0 || d.getUTCDay() === 6) d.setUTCDate(d.getUTCDate() - 1);
    return d;
  }
  if (modele === "republique_dominicaine_isfl01") {
    return new Date(Date.UTC(exercice + 1, 3, 30));
  }
  const md = ECHEANCES_DEPOT[modele];
  return md ? new Date(Date.UTC(exercice + 1, md[0] - 1, md[1])) : null;
}

function nomCourtModele(modele: string): string {
  if (modele === "canada_t3010") return "T3010";
  if (modele === "sycebnl") return "SYCEBNL";
  return modele.replaceAll("_", " ");
}

/** Rappels J-30, J-7, J-1, admin et trésorier, dédupliqués.
 * Rapport déposé, aucun rappel. Annulation, rappels reprogrammés. */
export async function programmerRappelsDepotRapport(
  db: Pool,
  maintenant: Date = new Date(),
  churchId?: string,
): Promise<number> {
  const { rows } = await db.query(
    `SELECT c.id AS church_id, c.pays, c.pays_facturation_iso,
            c.modele_financier, cu.user_id
       FROM churches c
       JOIN church_users cu ON cu.church_id = c.id
        AND cu.role IN ('admin_eglise', 'tresorier')
      WHERE ($1::uuid IS NULL OR c.id = $1)`,
    [churchId ?? null],
  );
  let creees = 0;
  const jour = Date.UTC(
    maintenant.getUTCFullYear(), maintenant.getUTCMonth(), maintenant.getUTCDate(),
  );
  for (const r of rows) {
    const brut = String(r.pays_facturation_iso ?? r.pays ?? "").trim();
    const iso = /^[A-Za-z]{2}$/.test(brut) ? brut.toUpperCase() : "";
    const modele = (iso
      ? deduirePaysFacturation(iso)?.modele_financier
      : null) ?? String(r.modele_financier ?? "generique");
    for (const exercice of [maintenant.getUTCFullYear() - 1, maintenant.getUTCFullYear()]) {
      const echeance = echeanceDepotRapport(modele, iso, exercice);
      if (!echeance || echeance.getTime() < jour) continue;
      const { rows: suivi } = await db.query(
        `SELECT statut FROM depots_sycebnl
          WHERE church_id = $1 AND exercice = $2`,
        [r.church_id, exercice],
      );
      if (suivi[0]?.statut === "depose") continue;
      const joursRestants = Math.round((echeance.getTime() - jour) / 86400000);
      // Rappel seulement quand J-30, J-7 ou J-1 est atteint.
      // Aucune notification future ne pollue la boîte avant l’heure.
      if (joursRestants > 30) continue;
      const avant = joursRestants > 7 ? 30 : joursRestants > 1 ? 7 : 1;
      const cle = `rapport_depot:${r.church_id}:${exercice}:${avant}`;
      const ins = await db.query(
        `INSERT INTO notifications
           (church_id,user_id,canal,titre,message,statut,type,envoyer_le,cle_dedoublonnage)
         VALUES ($1,$2,'application',$3,$4,'en_attente','rapport_depot',$5,$6)
         ON CONFLICT DO NOTHING RETURNING id`,
        [
          r.church_id,
          r.user_id,
          `Rapport ${nomCourtModele(modele)} ${exercice}`,
          `Dépôt avant ${echeance.toISOString().slice(0, 10)}, ${joursRestants} jour${joursRestants > 1 ? "s" : ""} restant${joursRestants > 1 ? "s" : ""}. Marquez Rapport déposé une fois fait.`,
          maintenant.toISOString(),
          cle,
        ],
      );
      creees += ins.rowCount ?? 0;
    }
  }
  return creees;
}

let rappelsDepotDemarres = false;
function demarrerRappelsDepot(db: Pool) {
  if (rappelsDepotDemarres || process.env.RAPPELS_DEPOT === "off") return;
  rappelsDepotDemarres = true;
  const lancer = () => {
    void programmerRappelsDepotRapport(db).catch(() => undefined);
  };
  lancer();
  setInterval(lancer, 60 * 60 * 1000).unref?.();
}

export function registerDepotSycebnlRoutes(app: FastifyInstance, db: Pool) {
  demarrerRappelsDepot(db);
  // Écriture réservée à l'admin de l'église ; lecture admin et
  // trésorier, comme les états SYCEBNL. Les membres ne voient pas ces
  // registres financiers.
  registerCrud(app, db, {
    base: "/immobilisations",
    table: "immobilisations",
    columns: [
      "libelle",
      "date_acquisition",
      "valeur_acquisition",
      "amortissement_cumule",
    ],
    createSchema: z.object({
      libelle: z.string().min(2).max(200),
      date_acquisition: dateSchema,
      valeur_acquisition: z.number().int().positive().max(10000000000),
      amortissement_cumule: z.number().int().min(0).default(0),
    }),
    readRoles: WRITE_FINANCES,
    writeRoles: WRITE_ADMIN,
    audit: "immobilisation",
    searchColumn: "libelle",
    orderBy: "date_acquisition DESC, created_at DESC",
    validate: async (_db2, _churchId, data) => {
      const valeur = data.valeur_acquisition as number | undefined;
      const amortissement = data.amortissement_cumule as number | undefined;
      if (
        valeur !== undefined &&
        amortissement !== undefined &&
        amortissement > valeur
      ) {
        return "L’amortissement cumulé ne peut pas dépasser la valeur d’acquisition.";
      }
      return null;
    },
    validateUpdate: async (_db2, _churchId, id, data) => {
      const { rows } = await _db2.query(
        `SELECT valeur_acquisition, amortissement_cumule
           FROM immobilisations WHERE id = $1 AND church_id = $2`,
        [id, _churchId],
      );
      if (rows.length === 0) return null;
      const valeur =
        (data.valeur_acquisition as number | undefined) ??
        Number(rows[0].valeur_acquisition);
      const amortissement =
        (data.amortissement_cumule as number | undefined) ??
        Number(rows[0].amortissement_cumule);
      if (amortissement > valeur) {
        return "L’amortissement cumulé ne peut pas dépasser la valeur d’acquisition.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/dettes",
    table: "dettes",
    columns: ["libelle", "montant", "echeance", "statut"],
    createSchema: z.object({
      libelle: z.string().min(2).max(200),
      montant: z.number().int().positive().max(10000000000),
      echeance: dateSchema.optional(),
      statut: z.enum(["en_cours", "soldee"]).default("en_cours"),
    }),
    readRoles: WRITE_FINANCES,
    writeRoles: WRITE_ADMIN,
    audit: "dette",
    filters: { statut: "statut" },
    searchColumn: "libelle",
    orderBy: "echeance ASC NULLS LAST, created_at DESC",
  });

  registerCrud(app, db, {
    base: "/creances",
    table: "creances",
    columns: ["libelle", "montant", "echeance", "statut"],
    createSchema: z.object({
      libelle: z.string().min(2).max(200),
      montant: z.number().int().positive().max(10000000000),
      echeance: dateSchema.optional(),
      statut: z.enum(["en_cours", "soldee"]).default("en_cours"),
    }),
    readRoles: WRITE_FINANCES,
    writeRoles: WRITE_ADMIN,
    audit: "creance",
    filters: { statut: "statut" },
    searchColumn: "libelle",
    orderBy: "echeance ASC NULLS LAST, created_at DESC",
  });

  registerCrud(app, db, {
    base: "/notes-annexes",
    table: "notes_annexes",
    columns: ["titre", "contenu", "exercice"],
    createSchema: z.object({
      titre: z.string().min(2).max(200),
      contenu: z.string().min(1).max(5000),
      exercice: z.number().int().min(2000).max(2100),
    }),
    readRoles: WRITE_FINANCES,
    writeRoles: WRITE_ADMIN,
    audit: "note_annexe",
    filters: { exercice: "exercice" },
    searchColumn: "titre",
    orderBy: "exercice DESC, created_at DESC",
  });

  const depotQuerySchema = z.object({
    annee: z.coerce.number().int().min(2000).max(2100).optional(),
  });

  // -- Dépôt : ressources, seuil, échéance, suivi --------------------------
  app.get(
    "/sycebnl/depot",
    { preHandler: [requireAuth(db), requireRole(...WRITE_FINANCES)] },
    async (req, reply) => {
      const parsed = depotQuerySchema.safeParse(req.query);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const year = parsed.data.annee ?? new Date().getFullYear();
      try {
        const { rows: ressourcesRows } = await db.query(
          `SELECT coalesce(sum(amount_fcfa), 0)::int AS total
             FROM contributions
            WHERE church_id = $1 AND status = 'confirme'
              AND type IN ('dime', 'offrande', 'don', 'cotisation')
              AND created_at >= $2::date
              AND created_at < ($2::date + interval '1 year')`,
          [req.session.churchId, `${year}-01-01`],
        );
        const ressources = Number(ressourcesRows[0]?.total ?? 0);
        const { rows: suiviRows } = await db.query(
          `SELECT exercice, statut,
                  to_char(date_depot, 'YYYY-MM-DD') AS date_depot,
                  reference
             FROM depots_sycebnl
            WHERE church_id = $1 AND exercice = $2`,
          [req.session.churchId, year],
        );
        const { rows: historiqueRows } = await db.query(
          `SELECT exercice, statut,
                  to_char(date_depot, 'YYYY-MM-DD') AS date_depot,
                  reference
             FROM depots_sycebnl
            WHERE church_id = $1
            ORDER BY exercice DESC`,
          [req.session.churchId],
        );
        return reply.send({
          annee: year,
          ressources,
          seuil: SEUIL_DEPOT_SYCEBNL,
          requis: ressources >= SEUIL_DEPOT_SYCEBNL,
          echeance: `${year + 1}-05-30`,
          suivi: suiviRows[0] ?? null,
          historique: historiqueRows,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  const depotSuiviSchema = z.object({
    annee: z.number().int().min(2000).max(2100),
    statut: z.enum(["a_preparer", "pret", "depose"]),
    date_depot: dateSchema.optional(),
    reference: z.string().max(100).optional(),
  });

  app.patch(
    "/sycebnl/depot",
    { preHandler: [requireAuth(db), requireRole(...WRITE_ADMIN)] },
    async (req, reply) => {
      const parsed = depotSuiviSchema.safeParse(req.body);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const { annee, statut, date_depot, reference } = parsed.data;
      if (statut === "depose" && !date_depot) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Indiquez la date du dépôt pour marquer l’exercice comme déposé.",
        });
      }
      try {
        const { rows } = await db.query(
          `INSERT INTO depots_sycebnl
               (church_id, exercice, statut, date_depot, reference)
             VALUES ($1, $2, $3, $4, $5)
             ON CONFLICT (church_id, exercice) DO UPDATE SET
               statut = EXCLUDED.statut,
               date_depot = CASE
                 WHEN EXCLUDED.statut = 'depose'
                   THEN COALESCE(EXCLUDED.date_depot, depots_sycebnl.date_depot)
                 ELSE EXCLUDED.date_depot
               END,
               reference = EXCLUDED.reference
             RETURNING exercice, statut,
               to_char(date_depot, 'YYYY-MM-DD') AS date_depot, reference`,
          [
            req.session.churchId,
            annee,
            statut,
            date_depot ?? null,
            reference ?? null,
          ],
        );
        if (statut === "depose") {
          await db.query(
            `DELETE FROM notifications
              WHERE church_id = $1 AND type = 'rapport_depot'
                AND statut = 'en_attente'
                AND cle_dedoublonnage LIKE $2`,
            [req.session.churchId, `rapport_depot:${req.session.churchId}:${annee}:%`],
          );
        } else {
          await programmerRappelsDepotRapport(
            db, new Date(), req.session.churchId,
          ).catch(() => undefined);
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "depot.sycebnl.maj",
          details: { exercice: annee, statut },
        });
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Dépôt rapport modèle pays propre ---------------------------------
  app.get("/rapports/depot", { preHandler: [requireAuth(db), requireRole(...WRITE_FINANCES)] }, async (req, reply) => {
    const parsed = depotQuerySchema.safeParse(req.query);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const year = parsed.data.annee ?? new Date().getFullYear();
    try {
      const modele = await modeleEglise(db, req.session.churchId);
      const { rows } = await db.query(
        `SELECT exercice, statut, to_char(date_depot,'YYYY-MM-DD') AS date_depot,
                reference, pays_iso, modele_code,
                to_char(fin_exercice,'YYYY-MM-DD') AS fin_exercice
           FROM depots_sycebnl WHERE church_id=$1 AND exercice=$2`,
        [req.session.churchId, year]);
      const suivi = rows[0] ?? null;
      const echeance = echeanceRapport(modele.code, year, suivi?.fin_exercice ?? null);
      const depose = suivi?.statut === "depose";
      const jours = echeance && !depose
        ? Math.ceil((Date.parse(echeance) - Date.parse(new Date().toISOString().slice(0,10))) / 86400000)
        : null;
      const { rows: historique } = await db.query(
        `SELECT exercice, pays_iso, modele_code, statut,
                to_char(date_depot,'YYYY-MM-DD') AS date_depot, reference,
                to_char(fin_exercice,'YYYY-MM-DD') AS fin_exercice, created_at
           FROM depots_rapport_historique
          WHERE church_id=$1 AND exercice=$2 ORDER BY created_at DESC LIMIT 20`,
        [req.session.churchId, year]);
      return reply.send({ annee: year, pays_iso: modele.pays, modele_code: modele.code,
        nom_court: modele.nomCourt, echeance, jours_restants: jours,
        rappels: rappelsEcheance(echeance, depose), suivi, historique });
    } catch (e) { return dbError(reply, e); }
  });

  const depotRapportSchema = z.object({
    annee: z.number().int().min(2000).max(2100),
    statut: z.enum(["a_preparer", "pret", "depose"]),
    date_depot: dateSchema.optional().nullable(),
    reference: z.string().max(100).optional().nullable(),
    fin_exercice: dateSchema.optional().nullable(),
  });
  app.patch("/rapports/depot", { preHandler: [requireAuth(db), requireRole(...WRITE_ADMIN)] }, async (req, reply) => {
    const parsed = depotRapportSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const { annee, statut, date_depot, reference, fin_exercice } = parsed.data;
    if (statut === "depose" && !date_depot) {
      return reply.code(400).send({ error: "invalid_input",
        message: "Indiquez la date du dépôt pour marquer Rapport déposé." });
    }
    try {
      const modele = await modeleEglise(db, req.session.churchId);
      const annulation = statut !== "depose";
      const { rows } = await db.query(
        `INSERT INTO depots_sycebnl
           (church_id, exercice, statut, date_depot, reference, pays_iso, modele_code, fin_exercice)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
         ON CONFLICT (church_id, exercice) DO UPDATE SET
           statut=EXCLUDED.statut,
           date_depot=CASE WHEN $9 THEN NULL ELSE EXCLUDED.date_depot END,
           reference=CASE WHEN $9 THEN NULL ELSE COALESCE(EXCLUDED.reference, depots_sycebnl.reference) END,
           pays_iso=EXCLUDED.pays_iso, modele_code=EXCLUDED.modele_code,
           fin_exercice=COALESCE(EXCLUDED.fin_exercice, depots_sycebnl.fin_exercice)
         RETURNING exercice, statut, to_char(date_depot,'YYYY-MM-DD') AS date_depot,
           reference, pays_iso, modele_code,
           to_char(fin_exercice,'YYYY-MM-DD') AS fin_exercice`,
        [req.session.churchId, annee, statut, date_depot ?? null, reference ?? null,
         modele.pays, modele.code, fin_exercice ?? null, annulation]);
      await db.query(
        `INSERT INTO depots_rapport_historique
           (church_id, exercice, pays_iso, modele_code, statut, date_depot, reference, fin_exercice, auteur_id)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
        [req.session.churchId, annee, modele.pays, modele.code, statut,
         rows[0].date_depot, rows[0].reference, rows[0].fin_exercice, req.session.userId]);
      await auditLog(db, { churchId: req.session.churchId, userId: req.session.userId,
        action: "depot.rapport.maj", details: { exercice: annee, statut, modele: modele.code } });
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });
}
