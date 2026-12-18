import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { invalidInput } from "../crud.js";
import { sendMail } from "../mailer.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Personnel et paie — pasteurs, employés, prestataires, bénévoles.
 * Maquette validée par Axel le 18 décembre 2026.
 * Salaires confidentiels : admin_eglise, super_admin et tresorier
 * seulement, sur toutes les routes, lecture comprise. Aucun autre
 * rôle ne voit ni les fiches ni les montants.
 * Aucun taux inventé : base, avantages et retenues sont saisis par
 * l'église, les règles du pays aussi. Rien n'est calculé à partir
 * d'un taux, d'un organisme ou d'une échéance supposés.
 * Paie validée : une seule écriture Finances (depenses, poste
 * « Personnel et paie », coût total base + avantages). La caisse est
 * écrite une seule fois, quand toutes les lignes sont payées.
 * Validation de la paie : admin_eglise ou super_admin. Le trésorier
 * prépare, ajuste les lignes et marque les paiements.
 * Isolation stricte par l'église de la session, audit de chaque
 * consultation et de chaque écriture.
 */

const ROLES = ["admin_eglise", "super_admin", "tresorier"] as const;
const ROLES_VALIDATION = ["admin_eglise", "super_admin"] as const;
const TYPES = ["pasteur", "employe", "prestataire", "benevole"] as const;
const MODES = ["especes", "wave", "orange_money", "mtn_momo", "virement", "cheque"] as const;
const AVANTAGES_CONNUS = ["Logement", "Transport", "Téléphone", "Santé", "Retraite", "Formation", "Repas"];

const dateTexte = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/, "Date au format AAAA-MM-JJ.")
  .refine((v) => {
    const d = new Date(`${v}T00:00:00Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === v;
  }, "Date invalide.");
const montant = z.number().int().min(0).max(1_000_000_000);
const texte = (max: number) => z.string().trim().max(max);

const documentSchema = z.object({
  titre: texte(120).min(1),
  statut: texte(60).default("À recevoir"),
  recu: z.boolean().default(false),
});

const personnelSchema = z.object({
  nom: texte(160).min(2),
  type: z.enum(TYPES),
  fonction: texte(120).default(""),
  email: z.string().trim().email().max(200).nullable().optional(),
  telephone: texte(40).nullable().optional(),
  member_id: z.string().uuid().nullable().optional(),
  contrat_type: texte(80).default(""),
  contrat_statut: z
    .enum(["a_signer", "signe", "a_renouveler", "facture_recue", "termine"])
    .default("a_signer"),
  contrat_debut: dateTexte.nullable().optional(),
  contrat_fin: dateTexte.nullable().optional(),
  temps: texte(60).default(""),
  lieu: texte(120).default(""),
  declaration: texte(120).default(""),
  mode_paiement: z.enum(MODES).nullable().optional(),
  base_fcfa: montant.default(0),
  avantages_fcfa: montant.default(0),
  retenues_fcfa: montant.default(0),
  avantages: z.array(z.enum(AVANTAGES_CONNUS as [string, ...string[]])).max(AVANTAGES_CONNUS.length).default([]),
  documents: z.array(documentSchema).max(20).default([]),
  conges_restants: z.number().int().min(0).max(366).default(0),
  actif: z.boolean().default(true),
});
const personnelPatchSchema = personnelSchema.partial();

type Personnel = z.infer<typeof personnelSchema>;

function reglesPersonnel(p: Partial<Personnel>): string | null {
  if (p.type === "benevole" && (p.base_fcfa ?? 0) > 0) {
    return "Un bénévole est sans salaire : seuls les frais remboursés entrent en avantages.";
  }
  const base = p.base_fcfa ?? 0;
  const avantages = p.avantages_fcfa ?? 0;
  const retenues = p.retenues_fcfa ?? 0;
  if (retenues > base + avantages) {
    return "Les retenues dépassent le brut saisi. Corrigez les montants.";
  }
  if (p.contrat_debut && p.contrat_fin && p.contrat_fin < p.contrat_debut) {
    return "La fin du contrat précède son début.";
  }
  return null;
}

const CHAMPS_PERSONNEL = `
  id, church_id, member_id, nom, type, fonction, email, telephone,
  contrat_type, contrat_statut,
  to_char(contrat_debut, 'YYYY-MM-DD') AS contrat_debut,
  to_char(contrat_fin, 'YYYY-MM-DD') AS contrat_fin,
  temps, lieu, declaration, mode_paiement,
  base_fcfa, avantages_fcfa, retenues_fcfa,
  (base_fcfa + avantages_fcfa - retenues_fcfa) AS net_fcfa,
  avantages, documents, conges_restants, actif, created_at, updated_at`;

const CHAMPS_PAIE = `
  id, church_id, annee, mois, statut,
  to_char(date_paie, 'YYYY-MM-DD') AS date_paie,
  depense_id, validee_par, validee_le, created_at, updated_at`;

const CHAMPS_LIGNE = `
  id, paie_id, personnel_id, nom, type, fonction, mode_paiement,
  base_fcfa, avantages_fcfa, retenues_fcfa, net_fcfa,
  paye, paye_le, bulletin_envoye_le`;

interface Totaux {
  personnes: number;
  base_fcfa: number;
  avantages_fcfa: number;
  retenues_fcfa: number;
  cout_total_fcfa: number;
  net_total_fcfa: number;
  paye_fcfa: number;
  payees: number;
}

async function totauxPaie(db: Pool | PoolClient, paieId: string): Promise<Totaux> {
  const { rows } = await db.query<Record<string, string>>(
    `SELECT count(*)::text AS personnes,
            coalesce(sum(base_fcfa), 0)::text AS base_fcfa,
            coalesce(sum(avantages_fcfa), 0)::text AS avantages_fcfa,
            coalesce(sum(retenues_fcfa), 0)::text AS retenues_fcfa,
            coalesce(sum(net_fcfa), 0)::text AS net_total_fcfa,
            coalesce(sum(net_fcfa) FILTER (WHERE paye), 0)::text AS paye_fcfa,
            count(*) FILTER (WHERE paye)::text AS payees
       FROM paie_lignes WHERE paie_id = $1`,
    [paieId],
  );
  const r = rows[0];
  const base = Number(r.base_fcfa);
  const avantages = Number(r.avantages_fcfa);
  return {
    personnes: Number(r.personnes),
    base_fcfa: base,
    avantages_fcfa: avantages,
    retenues_fcfa: Number(r.retenues_fcfa),
    cout_total_fcfa: base + avantages,
    net_total_fcfa: Number(r.net_total_fcfa),
    paye_fcfa: Number(r.paye_fcfa),
    payees: Number(r.payees),
  };
}

async function paieComplete(db: Pool | PoolClient, churchId: string, paieId: string) {
  const { rows } = await db.query(
    `SELECT ${CHAMPS_PAIE} FROM paies_mensuelles WHERE id = $1 AND church_id = $2`,
    [paieId, churchId],
  );
  if (!rows[0]) return null;
  const { rows: lignes } = await db.query(
    `SELECT ${CHAMPS_LIGNE} FROM paie_lignes WHERE paie_id = $1 ORDER BY nom`,
    [paieId],
  );
  let ecritureFinances = null;
  if (rows[0].depense_id) {
    const { rows: dep } = await db.query(
      `SELECT d.id, d.montant_fcfa, d.motif, d.statut, d.reference,
              to_char(d.date_depense, 'YYYY-MM-DD') AS date_depense,
              d.justificatif_ref, p.nom AS poste
         FROM depenses d
         LEFT JOIN postes_budgetaires p ON p.id = d.poste_id
        WHERE d.id = $1 AND d.church_id = $2`,
      [rows[0].depense_id, churchId],
    );
    ecritureFinances = dep[0] ?? null;
  }
  return { ...rows[0], lignes, totaux: await totauxPaie(db, paieId), ecriture_finances: ecritureFinances };
}

/** Instantané des personnes actives dans les lignes d'un brouillon. */
async function remplirLignes(client: PoolClient, churchId: string, paieId: string): Promise<number> {
  const { rowCount } = await client.query(
    `INSERT INTO paie_lignes
       (paie_id, church_id, personnel_id, nom, type, fonction, mode_paiement,
        base_fcfa, avantages_fcfa, retenues_fcfa, net_fcfa)
     SELECT $1, church_id, id, nom, type, fonction, mode_paiement,
            base_fcfa, avantages_fcfa, retenues_fcfa,
            base_fcfa + avantages_fcfa - retenues_fcfa
       FROM personnel_paie
      WHERE church_id = $2 AND actif
     ON CONFLICT (paie_id, personnel_id) DO NOTHING`,
    [paieId, churchId],
  );
  return rowCount ?? 0;
}

const MOIS_FR = [
  "janvier", "février", "mars", "avril", "mai", "juin",
  "juillet", "août", "septembre", "octobre", "novembre", "décembre",
];

function bulletinTexte(
  eglise: string,
  annee: number,
  mois: number,
  ligne: Record<string, unknown>,
): string {
  const fmt = (n: unknown) => `${String(n).replace(/\B(?=(\d{3})+(?!\d))/g, " ")} FCFA`;
  const baseLibelle =
    ligne.type === "prestataire" ? "Honoraires" : ligne.type === "benevole" ? "Salaire" : "Salaire de base";
  return [
    eglise,
    `Bulletin de paie, ${MOIS_FR[mois - 1]} ${annee}`,
    `Nom, ${ligne.nom}`,
    `Fonction, ${ligne.fonction || ""}`,
    `${baseLibelle}, ${fmt(ligne.base_fcfa)}`,
    `Avantages et frais, + ${fmt(ligne.avantages_fcfa)}`,
    `Retenues, - ${fmt(ligne.retenues_fcfa)}`,
    `Net à payer, ${fmt(ligne.net_fcfa)}`,
    `Paiement, ${ligne.mode_paiement ?? "à définir"}`,
    "Document confidentiel. Remis à la personne seulement.",
  ].join("\n");
}

export function registerPersonnelPaieRoutes(app: FastifyInstance, db: Pool): void {
  const garde = [requireAuth(db), requireRole(...ROLES)];
  const gardeValidation = [requireAuth(db), requireRole(...ROLES_VALIDATION)];

  async function auditer(req: FastifyRequest, action: string, details: unknown = {}): Promise<void> {
    await auditLog(db, {
      churchId: req.session.churchId,
      userId: req.session.userId,
      action: `personnel_paie.${action}`,
      details,
    });
  }

  // -- Résumé : chiffres, alertes contrats, déclarations à faire -----------
  app.get("/personnel-paie/resume", { preHandler: garde }, async (req, reply) => {
    try {
      const churchId = req.session.churchId;
      const { rows } = await db.query<Record<string, string>>(
        `SELECT count(*) FILTER (WHERE actif)::text AS personnes,
                coalesce(sum(base_fcfa + avantages_fcfa - retenues_fcfa)
                  FILTER (WHERE actif), 0)::text AS net_mensuel_fcfa,
                count(*) FILTER (WHERE actif AND
                  (contrat_statut = 'a_renouveler'
                   OR (contrat_fin IS NOT NULL
                       AND contrat_fin <= CURRENT_DATE + INTERVAL '60 days'
                       AND contrat_statut <> 'termine')))::text AS contrats_alerte
           FROM personnel_paie WHERE church_id = $1`,
        [churchId],
      );
      const { rows: decl } = await db.query<{ n: string }>(
        `SELECT count(*)::text AS n FROM paie_declarations
          WHERE church_id = $1 AND statut = 'a_faire'`,
        [churchId],
      );
      const { rows: paies } = await db.query(
        `SELECT ${CHAMPS_PAIE} FROM paies_mensuelles
          WHERE church_id = $1 ORDER BY annee DESC, mois DESC LIMIT 1`,
        [churchId],
      );
      return reply.send({
        personnes: Number(rows[0].personnes),
        net_mensuel_fcfa: Number(rows[0].net_mensuel_fcfa),
        contrats_alerte: Number(rows[0].contrats_alerte),
        declarations_a_faire: Number(decl[0].n),
        derniere_paie: paies[0] ?? null,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Personnel ------------------------------------------------------------
  app.get("/personnel-paie/personnel", { preHandler: garde }, async (req, reply) => {
    try {
      const q = req.query as { type?: string; q?: string; actif?: string };
      const conditions = ["church_id = $1"];
      const params: unknown[] = [req.session.churchId];
      if (q.type && (TYPES as readonly string[]).includes(q.type)) {
        params.push(q.type);
        conditions.push(`type = $${params.length}`);
      }
      if (q.actif !== "tous") conditions.push("actif");
      if (q.q?.trim()) {
        params.push(`%${q.q.trim()}%`);
        conditions.push(`(nom ILIKE $${params.length} OR fonction ILIKE $${params.length})`);
      }
      const { rows } = await db.query(
        `SELECT ${CHAMPS_PERSONNEL} FROM personnel_paie
          WHERE ${conditions.join(" AND ")} ORDER BY actif DESC, nom`,
        params,
      );
      await auditer(req, "consultation_personnel", { nombre: rows.length });
      return reply.send({ personnel: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  async function membreValide(churchId: string, memberId: string | null | undefined): Promise<boolean> {
    if (!memberId) return true;
    const { rows } = await db.query(
      "SELECT 1 FROM members WHERE id = $1 AND church_id = $2",
      [memberId, churchId],
    );
    return rows.length > 0;
  }

  app.post("/personnel-paie/personnel", { preHandler: garde }, async (req, reply) => {
    const parsed = personnelSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const erreur = reglesPersonnel(parsed.data);
    if (erreur) return reply.code(400).send({ error: "invalid_input", message: erreur });
    try {
      if (!(await membreValide(req.session.churchId, parsed.data.member_id))) {
        return reply.code(400).send({ error: "invalid_input", message: "Membre introuvable dans votre église." });
      }
      const p = parsed.data;
      const { rows } = await db.query(
        `INSERT INTO personnel_paie
           (church_id, member_id, nom, type, fonction, email, telephone,
            contrat_type, contrat_statut, contrat_debut, contrat_fin,
            temps, lieu, declaration, mode_paiement,
            base_fcfa, avantages_fcfa, retenues_fcfa,
            avantages, documents, conges_restants, actif)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,
                 $16,$17,$18,$19::jsonb,$20::jsonb,$21,$22)
         RETURNING ${CHAMPS_PERSONNEL}`,
        [
          req.session.churchId, p.member_id ?? null, p.nom, p.type, p.fonction,
          p.email ?? null, p.telephone ?? null, p.contrat_type, p.contrat_statut,
          p.contrat_debut ?? null, p.contrat_fin ?? null, p.temps, p.lieu,
          p.declaration, p.mode_paiement ?? null, p.base_fcfa, p.avantages_fcfa,
          p.retenues_fcfa, JSON.stringify(p.avantages), JSON.stringify(p.documents),
          p.conges_restants, p.actif,
        ],
      );
      await auditer(req, "personnel_cree", { personnel_id: rows[0].id, type: p.type });
      return reply.code(201).send({ personne: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get("/personnel-paie/personnel/:id", { preHandler: garde }, async (req, reply) => {
    try {
      const id = (req.params as { id: string }).id;
      const { rows } = await db.query(
        `SELECT ${CHAMPS_PERSONNEL} FROM personnel_paie WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Personne introuvable." });
      const { rows: historique } = await db.query(
        `SELECT l.id, l.net_fcfa, l.paye, l.paye_le, p.annee, p.mois, p.statut AS paie_statut
           FROM paie_lignes l JOIN paies_mensuelles p ON p.id = l.paie_id
          WHERE l.personnel_id = $1 AND l.church_id = $2
          ORDER BY p.annee DESC, p.mois DESC LIMIT 24`,
        [id, req.session.churchId],
      );
      const { rows: conges } = await db.query(
        `SELECT id, to_char(debut, 'YYYY-MM-DD') AS debut,
                to_char(fin, 'YYYY-MM-DD') AS fin, motif, statut, created_at
           FROM paie_conges WHERE personnel_id = $1 AND church_id = $2
          ORDER BY debut DESC LIMIT 24`,
        [id, req.session.churchId],
      );
      await auditer(req, "consultation_fiche", { personnel_id: id });
      return reply.send({ personne: rows[0], historique_paie: historique, conges });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel-paie/personnel/:id", { preHandler: garde }, async (req, reply) => {
    const parsed = personnelPatchSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const id = (req.params as { id: string }).id;
    try {
      const { rows: actuelles } = await db.query(
        `SELECT ${CHAMPS_PERSONNEL} FROM personnel_paie WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (!actuelles[0]) return reply.code(404).send({ error: "not_found", message: "Personne introuvable." });
      const fusion = { ...actuelles[0], ...parsed.data } as Partial<Personnel>;
      const erreur = reglesPersonnel(fusion);
      if (erreur) return reply.code(400).send({ error: "invalid_input", message: erreur });
      if (!(await membreValide(req.session.churchId, parsed.data.member_id))) {
        return reply.code(400).send({ error: "invalid_input", message: "Membre introuvable dans votre église." });
      }
      const champs: Record<string, unknown> = { ...parsed.data };
      const sets: string[] = [];
      const params: unknown[] = [id, req.session.churchId];
      for (const [cle, valeur] of Object.entries(champs)) {
        if (valeur === undefined) continue;
        params.push(cle === "avantages" || cle === "documents" ? JSON.stringify(valeur) : valeur);
        sets.push(`${cle} = $${params.length}${cle === "avantages" || cle === "documents" ? "::jsonb" : ""}`);
      }
      if (sets.length === 0) return reply.send({ personne: actuelles[0] });
      const { rows } = await db.query(
        `UPDATE personnel_paie SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $1 AND church_id = $2 RETURNING ${CHAMPS_PERSONNEL}`,
        params,
      );
      await auditer(req, "personnel_modifie", { personnel_id: id, champs: Object.keys(champs) });
      return reply.send({ personne: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  const renouvelerSchema = z.object({ contrat_fin: dateTexte });
  app.post("/personnel-paie/personnel/:id/renouveler", { preHandler: garde }, async (req, reply) => {
    const parsed = renouvelerSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const id = (req.params as { id: string }).id;
    try {
      const { rows } = await db.query(
        `UPDATE personnel_paie
            SET contrat_fin = $3, contrat_statut = 'signe', actif = TRUE, updated_at = now()
          WHERE id = $1 AND church_id = $2 RETURNING ${CHAMPS_PERSONNEL}`,
        [id, req.session.churchId, parsed.data.contrat_fin],
      );
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Personne introuvable." });
      await auditer(req, "contrat_renouvele", { personnel_id: id, contrat_fin: parsed.data.contrat_fin });
      return reply.send({ personne: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Congés et absences -----------------------------------------------------
  const congeSchema = z.object({
    debut: dateTexte,
    fin: dateTexte,
    motif: texte(300).default(""),
  });
  app.post("/personnel-paie/personnel/:id/conges", { preHandler: garde }, async (req, reply) => {
    const parsed = congeSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    if (parsed.data.fin < parsed.data.debut) {
      return reply.code(400).send({ error: "invalid_input", message: "La fin précède le début." });
    }
    const id = (req.params as { id: string }).id;
    try {
      const { rows: personne } = await db.query(
        "SELECT type FROM personnel_paie WHERE id = $1 AND church_id = $2",
        [id, req.session.churchId],
      );
      if (!personne[0]) return reply.code(404).send({ error: "not_found", message: "Personne introuvable." });
      if (personne[0].type === "prestataire" || personne[0].type === "benevole") {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Congés non applicables aux prestataires et bénévoles.",
        });
      }
      const { rows } = await db.query(
        `INSERT INTO paie_conges (church_id, personnel_id, debut, fin, motif)
         VALUES ($1,$2,$3,$4,$5)
         RETURNING id, to_char(debut, 'YYYY-MM-DD') AS debut,
                   to_char(fin, 'YYYY-MM-DD') AS fin, motif, statut`,
        [req.session.churchId, id, parsed.data.debut, parsed.data.fin, parsed.data.motif],
      );
      await auditer(req, "conge_demande", { personnel_id: id, conge_id: rows[0].id });
      return reply.code(201).send({ conge: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  const decisionCongeSchema = z.object({ statut: z.enum(["valide", "refuse"]) });
  app.patch("/personnel-paie/conges/:id", { preHandler: gardeValidation }, async (req, reply) => {
    const parsed = decisionCongeSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const id = (req.params as { id: string }).id;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `UPDATE paie_conges SET statut = $3, decide_par = $4
          WHERE id = $1 AND church_id = $2 AND statut = 'demande'
          RETURNING id, personnel_id, debut, fin, statut`,
        [id, req.session.churchId, parsed.data.statut, req.session.userId],
      );
      if (!rows[0]) {
        await client.query("ROLLBACK");
        return reply.code(409).send({ error: "conflict", message: "Demande introuvable ou déjà décidée." });
      }
      if (parsed.data.statut === "valide") {
        const jours =
          Math.round(
            (new Date(rows[0].fin).getTime() - new Date(rows[0].debut).getTime()) / 86_400_000,
          ) + 1;
        await client.query(
          `UPDATE personnel_paie
              SET conges_restants = GREATEST(0, conges_restants - $2), updated_at = now()
            WHERE id = $1 AND church_id = $3`,
          [rows[0].personnel_id, jours, req.session.churchId],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: `personnel_paie.conge_${parsed.data.statut}`,
        details: { conge_id: id },
      });
      await client.query("COMMIT");
      return reply.send({ conge: rows[0] });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // -- Paie du mois -----------------------------------------------------------
  app.get("/personnel-paie/paies", { preHandler: garde }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT ${CHAMPS_PAIE} FROM paies_mensuelles
          WHERE church_id = $1 ORDER BY annee DESC, mois DESC LIMIT 36`,
        [req.session.churchId],
      );
      const paies = [];
      for (const p of rows) paies.push({ ...p, totaux: await totauxPaie(db, p.id) });
      return reply.send({ paies });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  const preparerSchema = z.object({
    annee: z.number().int().min(2000).max(2100),
    mois: z.number().int().min(1).max(12),
  });
  app.post("/personnel-paie/paies", { preHandler: garde }, async (req, reply) => {
    const parsed = preparerSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `INSERT INTO paies_mensuelles (church_id, annee, mois)
         VALUES ($1,$2,$3)
         ON CONFLICT (church_id, annee, mois) DO NOTHING
         RETURNING id`,
        [req.session.churchId, parsed.data.annee, parsed.data.mois],
      );
      let paieId = rows[0]?.id as string | undefined;
      if (!paieId) {
        const { rows: existante } = await client.query(
          "SELECT id FROM paies_mensuelles WHERE church_id = $1 AND annee = $2 AND mois = $3",
          [req.session.churchId, parsed.data.annee, parsed.data.mois],
        );
        paieId = existante[0].id as string;
      } else {
        await remplirLignes(client, req.session.churchId, paieId);
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "personnel_paie.paie_preparee",
          details: { paie_id: paieId, annee: parsed.data.annee, mois: parsed.data.mois },
        });
      }
      await client.query("COMMIT");
      return reply.send({
        paie: await paieComplete(db, req.session.churchId, paieId as string),
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.get("/personnel-paie/paies/:id", { preHandler: garde }, async (req, reply) => {
    try {
      const id = (req.params as { id: string }).id;
      const paie = await paieComplete(db, req.session.churchId, id);
      if (!paie) return reply.code(404).send({ error: "not_found", message: "Paie introuvable." });
      await auditer(req, "consultation_paie", { paie_id: id });
      return reply.send({ paie });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel-paie/paies/:id/rafraichir", { preHandler: garde }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        "SELECT statut FROM paies_mensuelles WHERE id = $1 AND church_id = $2 FOR UPDATE",
        [id, req.session.churchId],
      );
      if (!rows[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Paie introuvable." });
      }
      if (rows[0].statut !== "brouillon") {
        await client.query("ROLLBACK");
        return reply.code(409).send({ error: "conflict", message: "Paie déjà validée, lignes figées." });
      }
      await client.query("DELETE FROM paie_lignes WHERE paie_id = $1", [id]);
      await remplirLignes(client, req.session.churchId, id);
      await client.query("COMMIT");
      return reply.send({ paie: await paieComplete(db, req.session.churchId, id) });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  const ligneSchema = z.object({
    base_fcfa: montant.optional(),
    avantages_fcfa: montant.optional(),
    retenues_fcfa: montant.optional(),
    mode_paiement: z.enum(MODES).nullable().optional(),
  });
  app.patch("/personnel-paie/paies/:id/lignes/:ligneId", { preHandler: garde }, async (req, reply) => {
    const parsed = ligneSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const { id, ligneId } = req.params as { id: string; ligneId: string };
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: paies } = await client.query(
        "SELECT statut FROM paies_mensuelles WHERE id = $1 AND church_id = $2 FOR UPDATE",
        [id, req.session.churchId],
      );
      if (!paies[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Paie introuvable." });
      }
      if (paies[0].statut !== "brouillon") {
        await client.query("ROLLBACK");
        return reply.code(409).send({ error: "conflict", message: "Paie déjà validée, lignes figées." });
      }
      const { rows: lignes } = await client.query(
        `SELECT ${CHAMPS_LIGNE} FROM paie_lignes
          WHERE id = $1 AND paie_id = $2 AND church_id = $3 FOR UPDATE`,
        [ligneId, id, req.session.churchId],
      );
      if (!lignes[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Ligne introuvable." });
      }
      const base = parsed.data.base_fcfa ?? lignes[0].base_fcfa;
      const avantages = parsed.data.avantages_fcfa ?? lignes[0].avantages_fcfa;
      const retenues = parsed.data.retenues_fcfa ?? lignes[0].retenues_fcfa;
      if (retenues > base + avantages) {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "invalid_input",
          message: "Les retenues dépassent le brut saisi. Corrigez les montants.",
        });
      }
      const { rows } = await client.query(
        `UPDATE paie_lignes
            SET base_fcfa = $2, avantages_fcfa = $3, retenues_fcfa = $4,
                net_fcfa = $2::int + $3::int - $4::int,
                mode_paiement = $5, updated_at = now()
          WHERE id = $1 RETURNING ${CHAMPS_LIGNE}`,
        [
          ligneId, base, avantages, retenues,
          parsed.data.mode_paiement === undefined
            ? lignes[0].mode_paiement
            : parsed.data.mode_paiement,
        ],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel_paie.ligne_modifiee",
        details: { paie_id: id, ligne_id: ligneId },
      });
      await client.query("COMMIT");
      return reply.send({ ligne: rows[0], totaux: await totauxPaie(db, id) });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  const validerSchema = z.object({ date_paie: dateTexte.optional() });
  app.post("/personnel-paie/paies/:id/valider", { preHandler: gardeValidation }, async (req, reply) => {
    const parsed = validerSchema.safeParse(req.body ?? {});
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const id = (req.params as { id: string }).id;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: paies } = await client.query(
        `SELECT id, annee, mois, statut, depense_id FROM paies_mensuelles
          WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [id, req.session.churchId],
      );
      if (!paies[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Paie introuvable." });
      }
      if (paies[0].statut !== "brouillon" || paies[0].depense_id) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "conflict",
          message: "Paie déjà validée. Une seule écriture Finances par paie.",
        });
      }
      const totaux = await totauxPaie(client, id);
      if (totaux.personnes === 0) {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "invalid_input",
          message: "Aucune personne active dans cette paie.",
        });
      }
      const { annee, mois } = paies[0] as { annee: number; mois: number };
      const datePaie =
        parsed.data.date_paie ??
        new Date(Date.UTC(annee, mois, 0)).toISOString().slice(0, 10);
      const reference = `PAIE-${annee}-${String(mois).padStart(2, "0")}`;
      let depenseId: string | null = null;
      if (totaux.cout_total_fcfa > 0) {
        const { rows: categories } = await client.query<{ id: string }>(
          "SELECT id FROM categories_depenses WHERE code = '04'",
        );
        const { rows: postes } = await client.query<{ id: string }>(
          `INSERT INTO postes_budgetaires (church_id, nom, categorie, categorie_id)
           VALUES ($1, 'Personnel et paie', 'depense', $2)
           ON CONFLICT (church_id, nom) DO UPDATE SET categorie_id = EXCLUDED.categorie_id
           RETURNING id`,
          [req.session.churchId, categories[0]?.id ?? null],
        );
        const { rows: depenses } = await client.query<{ id: string }>(
          `INSERT INTO depenses
             (church_id, poste_id, montant_fcfa, motif, statut, demande_par,
              valide_par, date_depense, reference, fournisseur_beneficiaire,
              justificatif_ref)
           VALUES ($1,$2,$3,$4,'validee_pasteur',$5,$5,$6,$7,$8,$9)
           RETURNING id`,
          [
            req.session.churchId, postes[0].id, totaux.cout_total_fcfa,
            `Paie du personnel, ${MOIS_FR[mois - 1]} ${annee}`,
            req.session.userId, datePaie, reference,
            `Personnel, ${totaux.personnes} personne${totaux.personnes > 1 ? "s" : ""}`,
            `${totaux.personnes} bulletin${totaux.personnes > 1 ? "s" : ""} de paie`,
          ],
        );
        depenseId = depenses[0].id;
      }
      await client.query(
        `UPDATE paies_mensuelles
            SET statut = 'validee', date_paie = $2, depense_id = $3,
                validee_par = $4, validee_le = now(), updated_at = now()
          WHERE id = $1`,
        [id, datePaie, depenseId, req.session.userId],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel_paie.paie_validee",
        details: {
          paie_id: id, annee, mois, depense_id: depenseId,
          cout_total_fcfa: totaux.cout_total_fcfa,
          net_total_fcfa: totaux.net_total_fcfa,
          retenues_fcfa: totaux.retenues_fcfa,
        },
      });
      await client.query("COMMIT");
      return reply.send({ paie: await paieComplete(db, req.session.churchId, id) });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  const payerSchema = z.object({ paye: z.boolean() });
  app.post(
    "/personnel-paie/paies/:id/lignes/:ligneId/payer",
    { preHandler: garde },
    async (req, reply) => {
      const parsed = payerSchema.safeParse(req.body);
      if (!parsed.success) return invalidInput(reply, parsed.error);
      const { id, ligneId } = req.params as { id: string; ligneId: string };
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows: paies } = await client.query(
          `SELECT statut, depense_id, annee, mois FROM paies_mensuelles
            WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [id, req.session.churchId],
        );
        if (!paies[0]) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Paie introuvable." });
        }
        if (paies[0].statut !== "validee") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "conflict",
            message: "Validez la paie avant de marquer les paiements.",
          });
        }
        if (!parsed.data.paye && paies[0].depense_id) {
          const { rows: dep } = await client.query(
            "SELECT statut FROM depenses WHERE id = $1 AND church_id = $2",
            [paies[0].depense_id, req.session.churchId],
          );
          if (dep[0]?.statut === "payee") {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "conflict",
              message: "Écriture Finances déjà payée en caisse. Corrigez par une écriture dans Finances.",
            });
          }
        }
        const { rows: lignes } = await client.query(
          `UPDATE paie_lignes
              SET paye = $4, paye_le = CASE WHEN $4 THEN now() ELSE NULL END,
                  updated_at = now()
            WHERE id = $1 AND paie_id = $2 AND church_id = $3
            RETURNING ${CHAMPS_LIGNE}`,
          [ligneId, id, req.session.churchId, parsed.data.paye],
        );
        if (!lignes[0]) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Ligne introuvable." });
        }
        // Toutes les lignes payées : l'écriture Finances unique passe
        // payée et la caisse est écrite une seule fois, même transaction.
        const totaux = await totauxPaie(client, id);
        if (
          parsed.data.paye &&
          paies[0].depense_id &&
          totaux.personnes > 0 &&
          totaux.payees === totaux.personnes
        ) {
          const { rows: dep } = await client.query(
            `UPDATE depenses SET statut = 'payee', valide_par = $3
              WHERE id = $1 AND church_id = $2 AND statut = 'validee_pasteur'
              RETURNING montant_fcfa, motif, reference`,
            [paies[0].depense_id, req.session.churchId, req.session.userId],
          );
          if (dep[0]) {
            await client.query(
              `INSERT INTO caisse_mouvements
                 (church_id, type, montant_fcfa, motif, reference, source, source_id)
               VALUES ($1, 'sortie', $2, $3, $4, 'depense', $5)
               ON CONFLICT DO NOTHING`,
              [
                req.session.churchId, dep[0].montant_fcfa,
                `Dépense payée — ${dep[0].motif} (${dep[0].reference})`,
                dep[0].reference, paies[0].depense_id,
              ],
            );
          }
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: parsed.data.paye
            ? "personnel_paie.ligne_payee"
            : "personnel_paie.ligne_rouverte",
          details: { paie_id: id, ligne_id: ligneId },
        });
        await client.query("COMMIT");
        return reply.send({ paie: await paieComplete(db, req.session.churchId, id) });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Bulletins --------------------------------------------------------------
  async function ligneBulletin(churchId: string, paieId: string, ligneId: string) {
    const { rows } = await db.query(
      `SELECT l.id, l.nom, l.type, l.fonction, l.mode_paiement,
              l.base_fcfa, l.avantages_fcfa, l.retenues_fcfa, l.net_fcfa,
              l.paye, l.bulletin_envoye_le, p.annee, p.mois,
              to_char(p.date_paie, 'YYYY-MM-DD') AS date_paie,
              c.name AS eglise, pp.email
         FROM paie_lignes l
         JOIN paies_mensuelles p ON p.id = l.paie_id
         JOIN churches c ON c.id = l.church_id
         LEFT JOIN personnel_paie pp ON pp.id = l.personnel_id
        WHERE l.id = $1 AND l.paie_id = $2 AND l.church_id = $3`,
      [ligneId, paieId, churchId],
    );
    return rows[0] ?? null;
  }

  app.get(
    "/personnel-paie/paies/:id/lignes/:ligneId/bulletin",
    { preHandler: garde },
    async (req, reply) => {
      try {
        const { id, ligneId } = req.params as { id: string; ligneId: string };
        const ligne = await ligneBulletin(req.session.churchId, id, ligneId);
        if (!ligne) return reply.code(404).send({ error: "not_found", message: "Bulletin introuvable." });
        await auditer(req, "bulletin_consulte", { paie_id: id, ligne_id: ligneId });
        const { email: _email, ...publique } = ligne;
        return reply.send({
          bulletin: publique,
          texte: bulletinTexte(ligne.eglise, ligne.annee, ligne.mois, ligne),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/personnel-paie/paies/:id/lignes/:ligneId/bulletin/envoyer",
    { preHandler: garde },
    async (req, reply) => {
      try {
        const { id, ligneId } = req.params as { id: string; ligneId: string };
        const ligne = await ligneBulletin(req.session.churchId, id, ligneId);
        if (!ligne) return reply.code(404).send({ error: "not_found", message: "Bulletin introuvable." });
        if (!ligne.email) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Aucun courriel sur la fiche. Ajoutez-le ou remettez le bulletin en main propre.",
          });
        }
        const texte = bulletinTexte(ligne.eglise, ligne.annee, ligne.mois, ligne);
        const envoye = await sendMail(
          ligne.email,
          `Bulletin de paie, ${MOIS_FR[ligne.mois - 1]} ${ligne.annee}`,
          texte,
        );
        if (!envoye) {
          return reply.code(503).send({
            error: "mail_unavailable",
            message: "Envoi courriel non configuré. Téléchargez le bulletin et transmettez-le.",
          });
        }
        await db.query(
          "UPDATE paie_lignes SET bulletin_envoye_le = now() WHERE id = $1 AND church_id = $2",
          [ligneId, req.session.churchId],
        );
        await auditer(req, "bulletin_envoye", { paie_id: id, ligne_id: ligneId });
        return reply.send({ envoye: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Déclarations et règles du pays -----------------------------------------
  const reglesSchema = z.object({
    pays: texte(80).default(""),
    devise: texte(12).default("FCFA"),
    organisme_social: texte(160).default(""),
    impot_libelle: texte(160).default(""),
    comptable_email: z.string().trim().email().max(200).nullable().optional(),
    notes: texte(1000).default(""),
  });
  app.get("/personnel-paie/regles", { preHandler: garde }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT pays, devise, organisme_social, impot_libelle, comptable_email, notes
           FROM paie_regles_pays WHERE church_id = $1`,
        [req.session.churchId],
      );
      const { rows: eglise } = await db.query(
        "SELECT country FROM churches WHERE id = $1",
        [req.session.churchId],
      );
      return reply.send({
        regles: rows[0] ?? {
          pays: eglise[0]?.country ?? "",
          devise: "FCFA",
          organisme_social: "",
          impot_libelle: "",
          comptable_email: null,
          notes: "",
        },
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.put("/personnel-paie/regles", { preHandler: garde }, async (req, reply) => {
    const parsed = reglesSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    try {
      const r = parsed.data;
      const { rows } = await db.query(
        `INSERT INTO paie_regles_pays
           (church_id, pays, devise, organisme_social, impot_libelle, comptable_email, notes)
         VALUES ($1,$2,$3,$4,$5,$6,$7)
         ON CONFLICT (church_id) DO UPDATE SET
           pays = EXCLUDED.pays, devise = EXCLUDED.devise,
           organisme_social = EXCLUDED.organisme_social,
           impot_libelle = EXCLUDED.impot_libelle,
           comptable_email = EXCLUDED.comptable_email,
           notes = EXCLUDED.notes, updated_at = now()
         RETURNING pays, devise, organisme_social, impot_libelle, comptable_email, notes`,
        [
          req.session.churchId, r.pays, r.devise, r.organisme_social,
          r.impot_libelle, r.comptable_email ?? null, r.notes,
        ],
      );
      await auditer(req, "regles_pays_modifiees", { pays: r.pays });
      return reply.send({ regles: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  const declarationSchema = z.object({
    type: z.enum(["personnel", "cotisations", "impots", "rapport_annuel", "autre"]),
    titre: texte(160).min(2),
    periode: texte(60).default(""),
    statut: z.enum(["a_faire", "fait", "pret"]).default("a_faire"),
    echeance: dateTexte.nullable().optional(),
    organisme: texte(160).default(""),
    note: texte(1000).default(""),
  });
  const CHAMPS_DECLARATION = `
    id, type, titre, periode, statut,
    to_char(echeance, 'YYYY-MM-DD') AS echeance,
    organisme, note, fait_le, created_at, updated_at`;

  app.get("/personnel-paie/declarations", { preHandler: garde }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT ${CHAMPS_DECLARATION} FROM paie_declarations
          WHERE church_id = $1
          ORDER BY (statut = 'a_faire') DESC, echeance NULLS LAST, created_at DESC`,
        [req.session.churchId],
      );
      return reply.send({ declarations: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel-paie/declarations", { preHandler: garde }, async (req, reply) => {
    const parsed = declarationSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    try {
      const d = parsed.data;
      const { rows } = await db.query(
        `INSERT INTO paie_declarations
           (church_id, type, titre, periode, statut, echeance, organisme, note, fait_le)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8, CASE WHEN $5 = 'a_faire' THEN NULL ELSE now() END)
         RETURNING ${CHAMPS_DECLARATION}`,
        [
          req.session.churchId, d.type, d.titre, d.periode, d.statut,
          d.echeance ?? null, d.organisme, d.note,
        ],
      );
      await auditer(req, "declaration_creee", { declaration_id: rows[0].id, type: d.type });
      return reply.code(201).send({ declaration: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel-paie/declarations/:id", { preHandler: garde }, async (req, reply) => {
    const parsed = declarationSchema.partial().safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const id = (req.params as { id: string }).id;
    try {
      const sets: string[] = [];
      const params: unknown[] = [id, req.session.churchId];
      for (const [cle, valeur] of Object.entries(parsed.data)) {
        if (valeur === undefined) continue;
        params.push(valeur);
        sets.push(`${cle} = $${params.length}`);
      }
      if (parsed.data.statut !== undefined) {
        sets.push(
          parsed.data.statut === "a_faire" ? "fait_le = NULL" : "fait_le = now()",
        );
      }
      if (sets.length === 0) {
        const { rows } = await db.query(
          `SELECT ${CHAMPS_DECLARATION} FROM paie_declarations WHERE id = $1 AND church_id = $2`,
          params,
        );
        if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Déclaration introuvable." });
        return reply.send({ declaration: rows[0] });
      }
      const { rows } = await db.query(
        `UPDATE paie_declarations SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $1 AND church_id = $2 RETURNING ${CHAMPS_DECLARATION}`,
        params,
      );
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Déclaration introuvable." });
      await auditer(req, "declaration_modifiee", { declaration_id: id, statut: rows[0].statut });
      return reply.send({ declaration: rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.delete("/personnel-paie/declarations/:id", { preHandler: garde }, async (req, reply) => {
    try {
      const id = (req.params as { id: string }).id;
      const { rowCount } = await db.query(
        "DELETE FROM paie_declarations WHERE id = $1 AND church_id = $2",
        [id, req.session.churchId],
      );
      if (!rowCount) return reply.code(404).send({ error: "not_found", message: "Déclaration introuvable." });
      await auditer(req, "declaration_supprimee", { declaration_id: id });
      return reply.send({ supprimee: true });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  async function rapportAnnuel(churchId: string, annee: number) {
    const { rows } = await db.query(
      `SELECT l.personnel_id, l.nom, l.type,
              count(*)::int AS mois,
              sum(l.base_fcfa)::int AS base_fcfa,
              sum(l.avantages_fcfa)::int AS avantages_fcfa,
              sum(l.retenues_fcfa)::int AS retenues_fcfa,
              sum(l.net_fcfa)::int AS net_fcfa
         FROM paie_lignes l
         JOIN paies_mensuelles p ON p.id = l.paie_id
        WHERE l.church_id = $1 AND p.annee = $2 AND p.statut = 'validee'
        GROUP BY l.personnel_id, l.nom, l.type
        ORDER BY l.nom`,
      [churchId, annee],
    );
    const totaux = rows.reduce(
      (acc, r) => ({
        base_fcfa: acc.base_fcfa + r.base_fcfa,
        avantages_fcfa: acc.avantages_fcfa + r.avantages_fcfa,
        retenues_fcfa: acc.retenues_fcfa + r.retenues_fcfa,
        net_fcfa: acc.net_fcfa + r.net_fcfa,
      }),
      { base_fcfa: 0, avantages_fcfa: 0, retenues_fcfa: 0, net_fcfa: 0 },
    );
    return { annee, lignes: rows, totaux };
  }

  app.get("/personnel-paie/rapport-annuel", { preHandler: garde }, async (req, reply) => {
    try {
      const annee = Number((req.query as { annee?: string }).annee) || new Date().getFullYear();
      if (!Number.isInteger(annee) || annee < 2000 || annee > 2100) {
        return reply.code(400).send({ error: "invalid_input", message: "Année invalide." });
      }
      return reply.send({ rapport: await rapportAnnuel(req.session.churchId, annee) });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  const comptableSchema = z.object({
    annee: z.number().int().min(2000).max(2100).optional(),
  });
  app.post("/personnel-paie/comptable/envoyer", { preHandler: garde }, async (req, reply) => {
    const parsed = comptableSchema.safeParse(req.body ?? {});
    if (!parsed.success) return invalidInput(reply, parsed.error);
    try {
      const annee = parsed.data.annee ?? new Date().getFullYear();
      const { rows: regles } = await db.query(
        "SELECT comptable_email, pays FROM paie_regles_pays WHERE church_id = $1",
        [req.session.churchId],
      );
      const { rows: eglise } = await db.query(
        "SELECT name FROM churches WHERE id = $1",
        [req.session.churchId],
      );
      const rapport = await rapportAnnuel(req.session.churchId, annee);
      const fmt = (n: number) => `${String(n).replace(/\B(?=(\d{3})+(?!\d))/g, " ")} FCFA`;
      const dossier = [
        `${eglise[0]?.name ?? "Église"}, personnel et paie ${annee}`,
        `Pays déclaré, ${regles[0]?.pays || "à configurer"}`,
        "Totaux des paies validées seulement. Aucun taux calculé par la plateforme.",
        ...rapport.lignes.map(
          (r: Record<string, unknown>) =>
            `${r.nom}, ${r.mois} mois, base ${fmt(r.base_fcfa as number)}, avantages ${fmt(r.avantages_fcfa as number)}, retenues ${fmt(r.retenues_fcfa as number)}, net ${fmt(r.net_fcfa as number)}`,
        ),
        `Total église, base ${fmt(rapport.totaux.base_fcfa)}, avantages ${fmt(rapport.totaux.avantages_fcfa)}, retenues ${fmt(rapport.totaux.retenues_fcfa)}, net ${fmt(rapport.totaux.net_fcfa)}`,
      ].join("\n");
      const email = regles[0]?.comptable_email as string | null | undefined;
      if (!email) {
        return reply.send({
          envoye: false,
          message: "Aucun courriel comptable configuré. Dossier prêt à transmettre.",
          dossier,
        });
      }
      const envoye = await sendMail(email, `Personnel et paie ${annee}, ${eglise[0]?.name ?? ""}`, dossier);
      if (!envoye) {
        return reply.send({
          envoye: false,
          message: "Envoi courriel non configuré. Dossier prêt à transmettre.",
          dossier,
        });
      }
      await auditer(req, "dossier_comptable_envoye", { annee });
      return reply.send({ envoye: true, dossier });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Accès confidentiel -------------------------------------------------------
  app.get("/personnel-paie/acces", { preHandler: garde }, async (req, reply) => {
    try {
      const { rows: personnes } = await db.query(
        `SELECT u.id, u.full_name, u.email, cu.role
           FROM church_users cu JOIN users u ON u.id = cu.user_id
          WHERE cu.church_id = $1 AND cu.role IN ('admin_eglise','super_admin','tresorier')
          ORDER BY cu.role, u.full_name`,
        [req.session.churchId],
      );
      const { rows: historique } = await db.query(
        `SELECT a.action, a.details, a.created_at, u.full_name AS auteur
           FROM audit_logs a LEFT JOIN users u ON u.id = a.user_id
          WHERE a.church_id = $1 AND a.action LIKE 'personnel_paie.%'
          ORDER BY a.seq DESC LIMIT 50`,
        [req.session.churchId],
      );
      await auditer(req, "consultation_acces", {});
      return reply.send({
        roles_autorises: [
          { role: "admin_eglise", libelle: "Admin église, pasteur principal", acces: "Voit tout. Valide la paie." },
          { role: "super_admin", libelle: "Super admin plateforme", acces: "Voit tout. Valide la paie." },
          { role: "tresorier", libelle: "Trésorier", acces: "Voit les salaires. Prépare la paie." },
        ],
        roles_sans_acces: [
          { role: "responsable_culte", libelle: "Responsable culte", acces: "Aucun accès au personnel." },
          { role: "membre", libelle: "Fidèles", acces: "Aucun accès au personnel." },
        ],
        personnes,
        historique,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });
}
