import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { invalidInput } from "../crud.js";
import { chargerLogo } from "../logo_pdf.js";
import { dbError, requireAuth } from "../middleware.js";
import { formaterMontant, genererRapportPdf } from "../pdf.js";
import { niveauPersonnel, requirePersonnel } from "../personnel_acces.js";

/**
 * Personnel et paie — pasteurs déclarés et payés par l'église.
 * Statuts : employé, prestataire, bénévole. Contrat, salaire,
 * avantages et retenues déclarés par l'église, pays de déclaration.
 * Aucun taux, aucune retenue, aucun calcul légal inventé : le net
 * vaut brut + avantages déclarés - retenues déclarées, rien d'autre.
 * Paie payée = dépense Finances catégorie Personnel + sortie caisse,
 * en transaction, jamais deux fois. Bulletin PDF numéroté.
 * Accès confidentiel : admin_eglise, tresorier et accès nommé
 * lecture ou gestion. Le membre ne voit que ses bulletins.
 * Isolation par église de session.
 */

const uuid = z.string().uuid();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;
const periodeRe = /^\d{4}-(0[1-9]|1[0-2])$/;
const CANAUX = ["especes", "wave", "orange_money", "mtn_momo", "virement", "cheque"] as const;
const LIBELLES_CANAL: Record<string, string> = {
  especes: "Espèces",
  wave: "Wave",
  orange_money: "Orange Money",
  mtn_momo: "MTN MoMo",
  virement: "Virement",
  cheque: "Chèque",
};
const LIBELLES_STATUT: Record<string, string> = {
  employe: "Employé",
  prestataire: "Prestataire",
  benevole: "Bénévole",
};

const ligneSchema = z.object({
  libelle: z.string().trim().min(1, "Libellé de ligne requis.").max(80),
  montant: z.number().int("Montant entier requis.").min(0).max(1_000_000_000),
});
type Ligne = z.infer<typeof ligneSchema>;

const personnelSchema = z.object({
  nom: z.string().trim().min(1, "Nom requis.").max(120),
  fonction: z.string().trim().min(1).max(80).default("Pasteur"),
  statut_contrat: z.enum(["employe", "prestataire", "benevole"]).default("employe"),
  member_id: uuid.nullable().optional(),
  pays: z.string().trim().max(80).nullable().optional(),
  identifiant_declaration: z.string().trim().max(80).nullable().optional(),
  date_entree: z.string().regex(dateRe, "Date d'entrée AAAA-MM-JJ.").nullable().optional(),
  date_sortie: z.string().regex(dateRe, "Date de sortie AAAA-MM-JJ.").nullable().optional(),
  actif: z.boolean().optional(),
  notes: z.string().trim().max(500).nullable().optional(),
});

const contratSchema = z.object({
  type_contrat: z.enum(["cdi", "cdd", "prestation", "benevolat", "autre"]).default("cdi"),
  date_debut: z.string().regex(dateRe, "Date de début AAAA-MM-JJ."),
  date_fin: z.string().regex(dateRe, "Date de fin AAAA-MM-JJ.").nullable().optional(),
  salaire_brut_fcfa: z.number().int().min(0).max(1_000_000_000).default(0),
  devise: z.string().trim().min(1).max(10).default("FCFA"),
  periodicite: z.enum(["mensuelle", "hebdomadaire", "ponctuelle"]).default("mensuelle"),
  avantages: z.array(ligneSchema).max(30).default([]),
  retenues: z.array(ligneSchema).max(30).default([]),
  notes: z.string().trim().max(500).nullable().optional(),
});

function somme(lignes: Ligne[]): number {
  return lignes.reduce((s, l) => s + l.montant, 0);
}

function lignesValides(brut: unknown): Ligne[] {
  if (!Array.isArray(brut)) return [];
  return brut
    .filter(
      (l): l is Ligne =>
        !!l &&
        typeof l === "object" &&
        typeof (l as Ligne).libelle === "string" &&
        Number.isFinite(Number((l as Ligne).montant)),
    )
    .map((l) => ({ libelle: String(l.libelle), montant: Math.trunc(Number(l.montant)) }));
}

function conflit(reply: FastifyReply, message: string): void {
  reply.code(409).send({ error: "conflict", message });
}
function introuvable(reply: FastifyReply, message: string): void {
  reply.code(404).send({ error: "not_found", message });
}

const SELECT_PERSONNEL = `
  SELECT p.*,
         m.full_name AS membre_nom, m.matricule AS membre_matricule,
         c.id AS contrat_actif_id, c.type_contrat AS contrat_type,
         c.salaire_brut_fcfa AS contrat_salaire_brut_fcfa,
         c.devise AS contrat_devise, c.periodicite AS contrat_periodicite,
         c.date_debut AS contrat_date_debut, c.date_fin AS contrat_date_fin
    FROM personnel p
    LEFT JOIN members m ON m.id = p.member_id
    LEFT JOIN contrats_personnel c
      ON c.personnel_id = p.id AND c.statut = 'actif'`;

const SELECT_PAIE = `
  SELECT pa.*, p.nom AS personnel_nom, p.fonction AS personnel_fonction,
         p.statut_contrat AS personnel_statut, p.member_id AS personnel_member_id
    FROM paies_personnel pa
    JOIN personnel p ON p.id = pa.personnel_id`;

export function registerPersonnelPaieRoutes(app: FastifyInstance, db: Pool): void {
  // Lecture nommée pour GET, gestion pour toute écriture.
  const gestion = [requireAuth(db), requirePersonnel(db)];

  // -- Résumé chiffres de la période ---------------------------------------
  app.get("/personnel/resume", { preHandler: gestion }, async (req, reply) => {
    try {
      const q = req.query as { periode?: string };
      const periode =
        q.periode && periodeRe.test(q.periode)
          ? q.periode
          : new Date().toISOString().slice(0, 7);
      const churchId = req.session.churchId;
      const { rows } = await db.query(
        `SELECT
           (SELECT count(*)::int FROM personnel
             WHERE church_id = $1 AND actif) AS effectif,
           (SELECT count(*)::int FROM personnel
             WHERE church_id = $1 AND actif AND statut_contrat = 'employe') AS employes,
           (SELECT count(*)::int FROM personnel
             WHERE church_id = $1 AND actif AND statut_contrat = 'prestataire') AS prestataires,
           (SELECT count(*)::int FROM personnel
             WHERE church_id = $1 AND actif AND statut_contrat = 'benevole') AS benevoles,
           coalesce(sum(pa.salaire_brut_fcfa), 0)::bigint AS masse_brute_fcfa,
           coalesce(sum(pa.total_retenues_fcfa), 0)::bigint AS total_retenues_fcfa,
           coalesce(sum(pa.net_a_payer_fcfa), 0)::bigint AS masse_nette_fcfa,
           coalesce(sum(pa.net_a_payer_fcfa) FILTER (WHERE pa.statut IN ('brouillon','validee')), 0)::bigint AS a_payer_fcfa,
           count(pa.id) FILTER (WHERE pa.statut = 'brouillon')::int AS paies_brouillon,
           count(pa.id) FILTER (WHERE pa.statut = 'validee')::int AS paies_validees,
           count(pa.id) FILTER (WHERE pa.statut = 'payee')::int AS paies_payees,
           (SELECT count(*)::int FROM declarations_personnel
             WHERE church_id = $1 AND statut = 'a_preparer') AS declarations_a_preparer
         FROM paies_personnel pa
        WHERE pa.church_id = $1 AND pa.periode = $2 AND pa.statut <> 'annulee'`,
        [churchId, periode],
      );
      const r = rows[0] as Record<string, unknown>;
      for (const k of Object.keys(r)) r[k] = Number(r[k]);
      return reply.send({ periode, ...r });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Personnel : liste, création, détail, correction ----------------------
  app.get("/personnel", { preHandler: gestion }, async (req, reply) => {
    try {
      const q = req.query as { q?: string; statut?: string; actif?: string };
      const params: unknown[] = [req.session.churchId];
      let where = "WHERE p.church_id = $1";
      if (q.q?.trim()) {
        params.push(`%${q.q.trim()}%`);
        where += ` AND (p.nom ILIKE $${params.length} OR p.fonction ILIKE $${params.length})`;
      }
      if (q.statut && ["employe", "prestataire", "benevole"].includes(q.statut)) {
        params.push(q.statut);
        where += ` AND p.statut_contrat = $${params.length}`;
      }
      if (q.actif === "1") where += " AND p.actif";
      if (q.actif === "0") where += " AND NOT p.actif";
      const { rows } = await db.query(
        `${SELECT_PERSONNEL} ${where} ORDER BY p.actif DESC, p.nom`,
        params,
      );
      return reply.send({ personnel: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel", { preHandler: gestion }, async (req, reply) => {
    const parsed = personnelSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    if (d.date_entree && d.date_sortie && d.date_sortie < d.date_entree) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "La date de sortie précède la date d'entrée.",
      });
    }
    try {
      if (d.member_id) {
        const { rows } = await db.query(
          `SELECT id FROM members WHERE id = $1 AND church_id = $2`,
          [d.member_id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(400).send({
            error: "invalid_reference",
            message: "Membre introuvable dans cette église.",
          });
        }
      }
      const { rows } = await db.query(
        `INSERT INTO personnel
           (church_id, member_id, nom, fonction, statut_contrat, pays,
            identifiant_declaration, date_entree, date_sortie, actif, notes, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
         RETURNING *`,
        [
          req.session.churchId,
          d.member_id ?? null,
          d.nom,
          d.fonction,
          d.statut_contrat,
          d.pays ?? null,
          d.identifiant_declaration ?? null,
          d.date_entree ?? null,
          d.date_sortie ?? null,
          d.actif ?? true,
          d.notes ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.cree",
        details: { personnel_id: rows[0].id, statut_contrat: d.statut_contrat },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get("/personnel/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Personnel introuvable.");
    try {
      const { rows } = await db.query(
        `${SELECT_PERSONNEL} WHERE p.id = $1 AND p.church_id = $2`,
        [id, req.session.churchId],
      );
      if (rows.length === 0) return introuvable(reply, "Personnel introuvable.");
      const contrats = await db.query(
        `SELECT * FROM contrats_personnel
          WHERE personnel_id = $1 AND church_id = $2
          ORDER BY date_debut DESC, created_at DESC`,
        [id, req.session.churchId],
      );
      const paies = await db.query(
        `${SELECT_PAIE} WHERE pa.personnel_id = $1 AND pa.church_id = $2
          ORDER BY pa.periode DESC, pa.created_at DESC LIMIT 24`,
        [id, req.session.churchId],
      );
      return reply.send({ ...rows[0], contrats: contrats.rows, paies: paies.rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Personnel introuvable.");
    const parsed = personnelSchema.partial().safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    const champs: Record<string, unknown> = {
      nom: d.nom,
      fonction: d.fonction,
      statut_contrat: d.statut_contrat,
      member_id: d.member_id,
      pays: d.pays,
      identifiant_declaration: d.identifiant_declaration,
      date_entree: d.date_entree,
      date_sortie: d.date_sortie,
      actif: d.actif,
      notes: d.notes,
    };
    const sets: string[] = [];
    const params: unknown[] = [];
    for (const [k, v] of Object.entries(champs)) {
      if (v !== undefined) {
        params.push(v);
        sets.push(`${k} = $${params.length}`);
      }
    }
    if (sets.length === 0) {
      return reply.code(400).send({ error: "invalid_input", message: "Rien à corriger." });
    }
    try {
      if (d.member_id) {
        const { rows } = await db.query(
          `SELECT id FROM members WHERE id = $1 AND church_id = $2`,
          [d.member_id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(400).send({
            error: "invalid_reference",
            message: "Membre introuvable dans cette église.",
          });
        }
      }
      params.push(id, req.session.churchId);
      const { rows } = await db.query(
        `UPDATE personnel SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $${params.length - 1} AND church_id = $${params.length}
          RETURNING *`,
        params,
      );
      if (rows.length === 0) return introuvable(reply, "Personnel introuvable.");
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.corrige",
        details: { personnel_id: id, champs: Object.keys(d) },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Contrats --------------------------------------------------------------
  app.post("/personnel/:id/contrats", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Personnel introuvable.");
    const parsed = contratSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    if (d.date_fin && d.date_fin < d.date_debut) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "La date de fin précède la date de début.",
      });
    }
    const net = d.salaire_brut_fcfa + somme(d.avantages) - somme(d.retenues);
    if (net < 0) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Les retenues déclarées dépassent le brut et les avantages.",
      });
    }
    try {
      const pers = await db.query(
        `SELECT id FROM personnel WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (pers.rows.length === 0) return introuvable(reply, "Personnel introuvable.");
      const actif = await db.query(
        `SELECT id FROM contrats_personnel
          WHERE personnel_id = $1 AND church_id = $2 AND statut = 'actif'`,
        [id, req.session.churchId],
      );
      if (actif.rows.length > 0) {
        return conflit(
          reply,
          "Un contrat actif existe déjà. Terminez-le avant le nouveau contrat.",
        );
      }
      const { rows } = await db.query(
        `INSERT INTO contrats_personnel
           (church_id, personnel_id, type_contrat, date_debut, date_fin,
            salaire_brut_fcfa, devise, periodicite, avantages, retenues, notes, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,$10::jsonb,$11,$12)
         RETURNING *`,
        [
          req.session.churchId,
          id,
          d.type_contrat,
          d.date_debut,
          d.date_fin ?? null,
          d.salaire_brut_fcfa,
          d.devise,
          d.periodicite,
          JSON.stringify(d.avantages),
          JSON.stringify(d.retenues),
          d.notes ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.contrat_cree",
        details: { personnel_id: id, contrat_id: rows[0].id, type_contrat: d.type_contrat },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel/contrats/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Contrat introuvable.");
    const schema = contratSchema.partial().extend({
      statut: z.enum(["actif", "suspendu", "termine"]).optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    try {
      const { rows: avant } = await db.query(
        `SELECT * FROM contrats_personnel WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (avant.length === 0) return introuvable(reply, "Contrat introuvable.");
      const c = avant[0] as Record<string, unknown>;
      const brut = d.salaire_brut_fcfa ?? Number(c.salaire_brut_fcfa);
      const avantages = d.avantages ?? lignesValides(c.avantages);
      const retenues = d.retenues ?? lignesValides(c.retenues);
      if (brut + somme(avantages) - somme(retenues) < 0) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Les retenues déclarées dépassent le brut et les avantages.",
        });
      }
      const champs: Record<string, unknown> = {
        type_contrat: d.type_contrat,
        date_debut: d.date_debut,
        date_fin: d.date_fin,
        salaire_brut_fcfa: d.salaire_brut_fcfa,
        devise: d.devise,
        periodicite: d.periodicite,
        avantages: d.avantages ? JSON.stringify(d.avantages) : undefined,
        retenues: d.retenues ? JSON.stringify(d.retenues) : undefined,
        statut: d.statut,
        notes: d.notes,
      };
      const sets: string[] = [];
      const params: unknown[] = [];
      for (const [k, v] of Object.entries(champs)) {
        if (v !== undefined) {
          params.push(v);
          sets.push(
            k === "avantages" || k === "retenues"
              ? `${k} = $${params.length}::jsonb`
              : `${k} = $${params.length}`,
          );
        }
      }
      if (sets.length === 0) {
        return reply.code(400).send({ error: "invalid_input", message: "Rien à corriger." });
      }
      params.push(id, req.session.churchId);
      const { rows } = await db.query(
        `UPDATE contrats_personnel SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $${params.length - 1} AND church_id = $${params.length}
          RETURNING *`,
        params,
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.contrat_corrige",
        details: { contrat_id: id, champs: Object.keys(d) },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Paies : liste, génération, correction, validation, paiement ----------
  app.get("/personnel/paies", { preHandler: gestion }, async (req, reply) => {
    try {
      const q = req.query as { periode?: string; statut?: string };
      const periode =
        q.periode && periodeRe.test(q.periode)
          ? q.periode
          : new Date().toISOString().slice(0, 7);
      const params: unknown[] = [req.session.churchId, periode];
      let where = "WHERE pa.church_id = $1 AND pa.periode = $2";
      if (q.statut && ["brouillon", "validee", "payee", "annulee"].includes(q.statut)) {
        params.push(q.statut);
        where += ` AND pa.statut = $${params.length}`;
      }
      const { rows } = await db.query(
        `${SELECT_PAIE} ${where} ORDER BY p.nom`,
        params,
      );
      return reply.send({ periode, paies: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/paies/generer", { preHandler: gestion }, async (req, reply) => {
    const schema = z.object({
      periode: z.string().regex(periodeRe, "Période AAAA-MM."),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const { periode } = parsed.data;
    const debut = `${periode}-01`;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const contrats = await client.query(
        `SELECT c.*, p.nom AS personnel_nom
           FROM contrats_personnel c
           JOIN personnel p ON p.id = c.personnel_id
          WHERE c.church_id = $1 AND c.statut = 'actif' AND p.actif
            AND c.date_debut <= ($2::date + interval '1 month' - interval '1 day')::date
            AND (c.date_fin IS NULL OR c.date_fin >= $2::date)
          ORDER BY p.nom`,
        [req.session.churchId, debut],
      );
      let creees = 0;
      let ignorees = 0;
      const paies: unknown[] = [];
      for (const c of contrats.rows as Record<string, unknown>[]) {
        const avantages = lignesValides(c.avantages);
        const retenues = lignesValides(c.retenues);
        const brut = Number(c.salaire_brut_fcfa);
        const totalAv = somme(avantages);
        const totalRet = somme(retenues);
        const net = brut + totalAv - totalRet;
        if (net < 0) {
          ignorees++;
          continue;
        }
        const ins = await client.query(
          `INSERT INTO paies_personnel
             (church_id, personnel_id, contrat_id, periode, salaire_brut_fcfa,
              total_avantages_fcfa, total_retenues_fcfa, net_a_payer_fcfa,
              devise, lignes, created_by)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10::jsonb,$11)
           ON CONFLICT (church_id, personnel_id, periode)
             WHERE statut <> 'annulee' DO NOTHING
           RETURNING *`,
          [
            req.session.churchId,
            c.personnel_id,
            c.id,
            periode,
            brut,
            totalAv,
            totalRet,
            net,
            c.devise,
            JSON.stringify({ avantages, retenues }),
            req.session.userId,
          ],
        );
        if (ins.rows.length > 0) {
          creees++;
          paies.push({ ...ins.rows[0], personnel_nom: c.personnel_nom });
        } else {
          ignorees++;
        }
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.paies_generees",
        details: { periode, creees, ignorees },
      });
      await client.query("COMMIT");
      return reply.send({ periode, creees, ignorees, paies });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.patch("/personnel/paies/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Paie introuvable.");
    const schema = z.object({
      salaire_brut_fcfa: z.number().int().min(0).max(1_000_000_000).optional(),
      avantages: z.array(ligneSchema).max(30).optional(),
      retenues: z.array(ligneSchema).max(30).optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    try {
      const { rows: avant } = await db.query(
        `SELECT * FROM paies_personnel WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (avant.length === 0) return introuvable(reply, "Paie introuvable.");
      const pa = avant[0] as Record<string, unknown>;
      if (pa.statut !== "brouillon") {
        return conflit(reply, "Seule une paie en brouillon se corrige.");
      }
      const lignesAvant = (pa.lignes ?? {}) as Record<string, unknown>;
      const brut = parsed.data.salaire_brut_fcfa ?? Number(pa.salaire_brut_fcfa);
      const avantages = parsed.data.avantages ?? lignesValides(lignesAvant.avantages);
      const retenues = parsed.data.retenues ?? lignesValides(lignesAvant.retenues);
      const totalAv = somme(avantages);
      const totalRet = somme(retenues);
      const net = brut + totalAv - totalRet;
      if (net < 0) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Les retenues déclarées dépassent le brut et les avantages.",
        });
      }
      const { rows } = await db.query(
        `UPDATE paies_personnel
            SET salaire_brut_fcfa = $1, total_avantages_fcfa = $2,
                total_retenues_fcfa = $3, net_a_payer_fcfa = $4,
                lignes = $5::jsonb, updated_at = now()
          WHERE id = $6 AND church_id = $7 AND statut = 'brouillon'
          RETURNING *`,
        [
          brut,
          totalAv,
          totalRet,
          net,
          JSON.stringify({ avantages, retenues }),
          id,
          req.session.churchId,
        ],
      );
      if (rows.length === 0) return conflit(reply, "Paie déjà traitée.");
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.paie_corrigee",
        details: { paie_id: id },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/paies/:id/valider", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Paie introuvable.");
    try {
      const { rows } = await db.query(
        `UPDATE paies_personnel
            SET statut = 'validee', valide_par = $1, updated_at = now()
          WHERE id = $2 AND church_id = $3 AND statut = 'brouillon'
          RETURNING *`,
        [req.session.userId, id, req.session.churchId],
      );
      if (rows.length === 0) {
        const { rows: ex } = await db.query(
          `SELECT statut FROM paies_personnel WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (ex.length === 0) return introuvable(reply, "Paie introuvable.");
        return conflit(reply, `Paie déjà au statut ${ex[0].statut}.`);
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.paie_validee",
        details: { paie_id: id },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/paies/:id/annuler", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Paie introuvable.");
    try {
      const { rows } = await db.query(
        `UPDATE paies_personnel SET statut = 'annulee', updated_at = now()
          WHERE id = $1 AND church_id = $2 AND statut IN ('brouillon','validee')
          RETURNING *`,
        [id, req.session.churchId],
      );
      if (rows.length === 0) {
        const { rows: ex } = await db.query(
          `SELECT statut FROM paies_personnel WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (ex.length === 0) return introuvable(reply, "Paie introuvable.");
        return conflit(reply, "Une paie payée ne s'annule pas ici.");
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.paie_annulee",
        details: { paie_id: id },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Paiement : dépense Finances payée + sortie caisse, transaction unique.
  // Net zéro (bénévole) : paie marquée payée sans écriture argent.
  app.post("/personnel/paies/:id/payer", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Paie introuvable.");
    const schema = z.object({
      mode_paiement: z.enum(CANAUX).default("virement"),
      date_paiement: z.string().regex(dateRe).optional(),
    });
    const parsed = schema.safeParse(req.body ?? {});
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `${SELECT_PAIE} WHERE pa.id = $1 AND pa.church_id = $2 FOR UPDATE OF pa`,
        [id, req.session.churchId],
      );
      if (rows.length === 0) {
        await client.query("ROLLBACK");
        return introuvable(reply, "Paie introuvable.");
      }
      const pa = rows[0] as Record<string, unknown>;
      if (pa.statut === "payee") {
        await client.query("ROLLBACK");
        return conflit(reply, "Paie déjà payée, aucun second paiement.");
      }
      if (pa.statut !== "validee") {
        await client.query("ROLLBACK");
        return conflit(reply, "Validez la paie avant le paiement.");
      }
      const net = Number(pa.net_a_payer_fcfa);
      const datePaiement =
        parsed.data.date_paiement ?? new Date().toISOString().slice(0, 10);
      const annee = String(pa.periode).slice(0, 4);
      const seq = await client.query(
        `SELECT count(*)::int AS n FROM paies_personnel
          WHERE church_id = $1 AND bulletin_numero LIKE $2`,
        [req.session.churchId, `BUL-${annee}-%`],
      );
      const bulletin = `BUL-${annee}-${String(Number(seq.rows[0].n) + 1).padStart(4, "0")}`;
      let depenseId: string | null = null;
      if (net > 0) {
        const motif = `Paie ${pa.personnel_nom} ${pa.periode}`;
        const dep = await client.query(
          `INSERT INTO depenses
             (church_id, montant_fcfa, motif, statut, demande_par, valide_par,
              date_depense, reference, mode_paiement, fournisseur_beneficiaire,
              responsable_depense, devise)
           VALUES ($1,$2,$3,'payee',$4,$4,$5,$6,$7,$8,'Personnel et paie',$9)
           RETURNING id`,
          [
            req.session.churchId,
            net,
            motif,
            req.session.userId,
            datePaiement,
            bulletin,
            parsed.data.mode_paiement === "mtn_momo"
              ? "mtn_money"
              : parsed.data.mode_paiement,
            pa.personnel_nom,
            pa.devise ?? "FCFA",
          ],
        );
        depenseId = dep.rows[0].id as string;
        await client.query(
          `INSERT INTO caisse_mouvements
             (church_id, type, montant_fcfa, motif, reference, source, source_id, canal)
           VALUES ($1,'sortie',$2,$3,$4,'depense',$5,$6)`,
          [
            req.session.churchId,
            net,
            `Dépense payée — ${motif} (${bulletin})`,
            bulletin,
            depenseId,
            parsed.data.mode_paiement,
          ],
        );
      }
      const maj = await client.query(
        `UPDATE paies_personnel
            SET statut = 'payee', mode_paiement = $1, date_paiement = $2,
                bulletin_numero = $3, depense_id = $4, paye_par = $5,
                updated_at = now()
          WHERE id = $6 AND church_id = $7 AND statut = 'validee'
          RETURNING *`,
        [
          parsed.data.mode_paiement,
          datePaiement,
          bulletin,
          depenseId,
          req.session.userId,
          id,
          req.session.churchId,
        ],
      );
      if (maj.rows.length === 0) {
        await client.query("ROLLBACK");
        return conflit(reply, "Paie déjà traitée.");
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.paie_payee",
        details: { paie_id: id, bulletin_numero: bulletin, net_a_payer_fcfa: net },
      });
      await client.query("COMMIT");
      return reply.send({ ...maj.rows[0], personnel_nom: pa.personnel_nom });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // -- Bulletins : gestion, ou membre pour les siens seulement --------------
  app.get("/personnel/mes-bulletins", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const { rows: u } = await db.query<{ member_id: string | null }>(
        `SELECT member_id FROM users WHERE id = $1`,
        [req.session.userId],
      );
      const memberId = u[0]?.member_id ?? null;
      if (!memberId) return reply.send({ bulletins: [] });
      const { rows } = await db.query(
        `${SELECT_PAIE}
          WHERE pa.church_id = $1 AND p.member_id = $2 AND pa.statut = 'payee'
          ORDER BY pa.periode DESC LIMIT 36`,
        [req.session.churchId, memberId],
      );
      return reply.send({ bulletins: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get(
    "/personnel/paies/:id/bulletin.pdf",
    { preHandler: [requireAuth(db)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) return introuvable(reply, "Paie introuvable.");
      try {
        const { rows } = await db.query(
          `SELECT pa.*, p.nom AS personnel_nom, p.fonction AS personnel_fonction,
                  p.statut_contrat AS personnel_statut, p.member_id AS personnel_member_id,
                  p.identifiant_declaration, p.pays AS personnel_pays,
                  ch.name AS eglise_nom, ch.country AS eglise_pays,
                  ch.logo_url AS eglise_logo_url
             FROM paies_personnel pa
             JOIN personnel p ON p.id = pa.personnel_id
             JOIN churches ch ON ch.id = pa.church_id
            WHERE pa.id = $1 AND pa.church_id = $2`,
          [id, req.session.churchId],
        );
        if (rows.length === 0) return introuvable(reply, "Paie introuvable.");
        const pa = rows[0] as Record<string, unknown>;
        const role = req.session.role;
        const niveau = await niveauPersonnel(db, req.session);
        if (niveau !== null) {
          // Admin, trésorier ou accès nommé, lecture comprise.
        } else if (role === "membre") {
          const { rows: u } = await db.query<{ member_id: string | null }>(
            `SELECT member_id FROM users WHERE id = $1`,
            [req.session.userId],
          );
          if (!u[0]?.member_id || u[0].member_id !== pa.personnel_member_id) {
            return reply.code(403).send({
              error: "forbidden",
              message: "Ce bulletin n'est pas le vôtre.",
            });
          }
        } else {
          return reply.code(403).send({ error: "forbidden", message: "Accès refusé." });
        }
        if (pa.statut !== "payee" || !pa.bulletin_numero) {
          return conflit(reply, "Bulletin émis seulement après paiement.");
        }
        const lignes = (pa.lignes ?? {}) as Record<string, unknown>;
        const avantages = lignesValides(lignes.avantages);
        const retenues = lignesValides(lignes.retenues);
        const devise = String(pa.devise ?? "FCFA");
        const montant = (n: unknown) => `${formaterMontant(Number(n))} ${devise}`;
        const logo = await chargerLogo((pa.eglise_logo_url as string | null) ?? null, db);
        const pdf = genererRapportPdf({
          titre: "Bulletin de paie",
          egliseNom: String(pa.eglise_nom),
          logo,
          lignesMeta: [
            `Bulletin ${pa.bulletin_numero} — période ${pa.periode}`,
            `${pa.personnel_nom} — ${pa.personnel_fonction} — ${LIBELLES_STATUT[String(pa.personnel_statut)] ?? pa.personnel_statut}`,
            ...(pa.identifiant_declaration
              ? [`Identifiant déclaration : ${pa.identifiant_declaration}`]
              : []),
            `Pays : ${pa.personnel_pays ?? pa.eglise_pays ?? ""}`,
            `Payé le ${String(pa.date_paiement).slice(0, 10)} — ${LIBELLES_CANAL[String(pa.mode_paiement)] ?? pa.mode_paiement ?? ""}`,
          ],
          sections: [
            {
              titre: "Gains déclarés",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Montant", largeur: 150, alignerDroite: true },
              ],
              lignes: [
                ["Salaire brut", montant(pa.salaire_brut_fcfa)],
                ...avantages.map((l) => [l.libelle, montant(l.montant)]),
              ],
              total: [
                "Total gains",
                montant(Number(pa.salaire_brut_fcfa) + Number(pa.total_avantages_fcfa)),
              ],
            },
            {
              titre: "Retenues déclarées par l'église",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Montant", largeur: 150, alignerDroite: true },
              ],
              lignes: retenues.map((l) => [l.libelle, montant(l.montant)]),
              total: ["Total retenues", montant(pa.total_retenues_fcfa)],
              messageVide: "Aucune retenue déclarée.",
            },
            {
              titre: "Net à payer",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Montant", largeur: 150, alignerDroite: true },
              ],
              lignes: [["Net payé", montant(pa.net_a_payer_fcfa)]],
            },
          ],
          pied: "Lignes déclarées par l'église. Aucun taux légal calculé par la plateforme.",
        });
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "personnel.bulletin_pdf",
          details: { paie_id: id, bulletin_numero: pa.bulletin_numero },
        });
        return reply
          .type("application/pdf")
          .header(
            "Content-Disposition",
            `attachment; filename="bulletin-${pa.bulletin_numero}.pdf"`,
          )
          .send(pdf);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Déclarations par pays : suivi, totaux instantanés, aucun taux --------
  app.get("/personnel/declarations", { preHandler: gestion }, async (req, reply) => {
    try {
      const q = req.query as { annee?: string };
      const params: unknown[] = [req.session.churchId];
      let where = "WHERE church_id = $1";
      if (q.annee && /^\d{4}$/.test(q.annee)) {
        params.push(`${q.annee}%`);
        where += ` AND periode LIKE $${params.length}`;
      }
      const { rows } = await db.query(
        `SELECT * FROM declarations_personnel ${where}
          ORDER BY periode DESC, type_declaration`,
        params,
      );
      return reply.send({ declarations: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/declarations", { preHandler: gestion }, async (req, reply) => {
    const schema = z.object({
      periode: z.string().regex(/^\d{4}(-(0[1-9]|1[0-2]))?$/, "Période AAAA ou AAAA-MM."),
      pays: z.string().trim().min(1, "Pays requis.").max(80).optional(),
      type_declaration: z.string().trim().min(1, "Type de déclaration requis.").max(120),
      date_limite: z.string().regex(dateRe).nullable().optional(),
      notes: z.string().trim().max(500).nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    try {
      let pays = d.pays;
      if (!pays) {
        const { rows } = await db.query<{ country: string }>(
          `SELECT country FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        pays = rows[0]?.country ?? "Côte d’Ivoire";
      }
      const tot = await db.query(
        `SELECT count(*)::int AS effectif,
                coalesce(sum(salaire_brut_fcfa),0)::bigint AS masse_brute_fcfa,
                coalesce(sum(total_avantages_fcfa),0)::bigint AS total_avantages_fcfa,
                coalesce(sum(total_retenues_fcfa),0)::bigint AS total_retenues_fcfa,
                coalesce(sum(net_a_payer_fcfa),0)::bigint AS masse_nette_fcfa
           FROM paies_personnel
          WHERE church_id = $1 AND statut IN ('validee','payee')
            AND periode LIKE $2`,
        [req.session.churchId, `${d.periode}%`],
      );
      const t = tot.rows[0] as Record<string, unknown>;
      const totaux = {
        effectif: Number(t.effectif),
        masse_brute_fcfa: Number(t.masse_brute_fcfa),
        total_avantages_fcfa: Number(t.total_avantages_fcfa),
        total_retenues_fcfa: Number(t.total_retenues_fcfa),
        masse_nette_fcfa: Number(t.masse_nette_fcfa),
      };
      const { rows } = await db.query(
        `INSERT INTO declarations_personnel
           (church_id, periode, pays, type_declaration, date_limite, totaux, notes, created_by)
         VALUES ($1,$2,$3,$4,$5,$6::jsonb,$7,$8)
         RETURNING *`,
        [
          req.session.churchId,
          d.periode,
          pays,
          d.type_declaration,
          d.date_limite ?? null,
          JSON.stringify(totaux),
          d.notes ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.declaration_creee",
        details: { declaration_id: rows[0].id, periode: d.periode, pays },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel/declarations/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Déclaration introuvable.");
    const schema = z.object({
      statut: z.enum(["a_preparer", "preparee", "deposee"]).optional(),
      date_limite: z.string().regex(dateRe).nullable().optional(),
      date_depot: z.string().regex(dateRe).nullable().optional(),
      reference: z.string().trim().max(120).nullable().optional(),
      notes: z.string().trim().max(500).nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    if (d.statut === "deposee" && !d.date_depot) {
      d.date_depot = new Date().toISOString().slice(0, 10);
    }
    const champs: Record<string, unknown> = {
      statut: d.statut,
      date_limite: d.date_limite,
      date_depot: d.date_depot,
      reference: d.reference,
      notes: d.notes,
    };
    const sets: string[] = [];
    const params: unknown[] = [];
    for (const [k, v] of Object.entries(champs)) {
      if (v !== undefined) {
        params.push(v);
        sets.push(`${k} = $${params.length}`);
      }
    }
    if (sets.length === 0) {
      return reply.code(400).send({ error: "invalid_input", message: "Rien à corriger." });
    }
    try {
      params.push(id, req.session.churchId);
      const { rows } = await db.query(
        `UPDATE declarations_personnel SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $${params.length - 1} AND church_id = $${params.length}
          RETURNING *`,
        params,
      );
      if (rows.length === 0) return introuvable(reply, "Déclaration introuvable.");
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.declaration_corrigee",
        details: { declaration_id: id, statut: d.statut ?? null },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });
}
