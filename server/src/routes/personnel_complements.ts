import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { invalidInput } from "../crud.js";
import { chargerLogo } from "../logo_pdf.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { formaterMontant, genererRapportPdf } from "../pdf.js";
import { niveauPersonnel, requirePersonnel } from "../personnel_acces.js";

/**
 * Personnel, contenu manquant. Accès nommé lecture ou gestion,
 * révocation et historique, congés sans solde inventé, documents
 * archivés en accès gestion, règles pays déclarées par l'église,
 * rapport annuel aux totaux réels. Périmètre église de session.
 * Aucune écriture lors d'une lecture. Aucun taux, aucun organisme,
 * aucune loi ajoutés par la plateforme.
 */

const uuid = z.string().uuid();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;

const dateValide = z
  .string()
  .regex(dateRe, "Date AAAA-MM-JJ.")
  .refine((v) => {
    const d = new Date(`${v}T00:00:00Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === v;
  }, "Date réelle requise.");

function conflit(reply: FastifyReply, message: string): void {
  reply.code(409).send({ error: "conflict", message });
}
function introuvable(reply: FastifyReply, message: string): void {
  reply.code(404).send({ error: "not_found", message });
}

const SELECT_ACCES = `
  SELECT a.*, u.full_name AS utilisateur_nom, u.email AS utilisateur_email,
         cu.role AS utilisateur_role,
         p.full_name AS attribue_par_nom,
         r.full_name AS revoque_par_nom
    FROM acces_personnel a
    JOIN users u ON u.id = a.user_id
    LEFT JOIN church_users cu
      ON cu.user_id = a.user_id AND cu.church_id = a.church_id
    LEFT JOIN users p ON p.id = a.attribue_par
    LEFT JOIN users r ON r.id = a.revoque_par`;

const SELECT_CONGE = `
  SELECT c.*, p.nom AS personnel_nom, p.fonction AS personnel_fonction,
         (c.date_fin - c.date_debut + 1)::int AS jours
    FROM conges_personnel c
    JOIN personnel p ON p.id = c.personnel_id`;

const SELECT_DOCUMENT = `
  SELECT d.*, p.nom AS personnel_nom
    FROM documents_personnel d
    JOIN personnel p ON p.id = d.personnel_id`;

function dateIso(v: unknown): string {
  if (v instanceof Date) return v.toISOString().slice(0, 10);
  return String(v).slice(0, 10);
}

async function personnelDansEglise(
  db: Pool,
  personnelId: string,
  churchId: string,
): Promise<boolean> {
  const { rows } = await db.query(
    `SELECT id FROM personnel WHERE id = $1 AND church_id = $2`,
    [personnelId, churchId],
  );
  return rows.length > 0;
}

interface RapportAnnuel {
  annee: number;
  effectif_actif: number;
  employes: number;
  prestataires: number;
  benevoles: number;
  paies_payees: number;
  paies_validees: number;
  paies_brouillon: number;
  masse_brute_payee_fcfa: number;
  total_avantages_payes_fcfa: number;
  total_retenues_payees_fcfa: number;
  masse_nette_payee_fcfa: number;
  reste_valide_a_payer_fcfa: number;
  declarations_a_preparer: number;
  declarations_preparees: number;
  declarations_deposees: number;
  conges_approuves: number;
  jours_conges_approuves: number;
  documents_actifs: number;
  documents_archives: number;
  mois: {
    periode: string;
    paies_payees: number;
    masse_nette_payee_fcfa: number;
  }[];
}

async function rapportAnnuel(
  db: Pool,
  churchId: string,
  annee: number,
): Promise<RapportAnnuel> {
  const debut = `${annee}-01-01`;
  const fin = `${annee}-12-31`;
  const { rows } = await db.query(
    `SELECT
       (SELECT count(*)::int FROM personnel
         WHERE church_id = $1 AND actif) AS effectif_actif,
       (SELECT count(*)::int FROM personnel
         WHERE church_id = $1 AND actif AND statut_contrat = 'employe') AS employes,
       (SELECT count(*)::int FROM personnel
         WHERE church_id = $1 AND actif AND statut_contrat = 'prestataire') AS prestataires,
       (SELECT count(*)::int FROM personnel
         WHERE church_id = $1 AND actif AND statut_contrat = 'benevole') AS benevoles,
       count(pa.id) FILTER (WHERE pa.statut = 'payee')::int AS paies_payees,
       count(pa.id) FILTER (WHERE pa.statut = 'validee')::int AS paies_validees,
       count(pa.id) FILTER (WHERE pa.statut = 'brouillon')::int AS paies_brouillon,
       coalesce(sum(pa.salaire_brut_fcfa) FILTER (WHERE pa.statut = 'payee'), 0)::bigint AS masse_brute_payee_fcfa,
       coalesce(sum(pa.total_avantages_fcfa) FILTER (WHERE pa.statut = 'payee'), 0)::bigint AS total_avantages_payes_fcfa,
       coalesce(sum(pa.total_retenues_fcfa) FILTER (WHERE pa.statut = 'payee'), 0)::bigint AS total_retenues_payees_fcfa,
       coalesce(sum(pa.net_a_payer_fcfa) FILTER (WHERE pa.statut = 'payee'), 0)::bigint AS masse_nette_payee_fcfa,
       coalesce(sum(pa.net_a_payer_fcfa) FILTER (WHERE pa.statut = 'validee'), 0)::bigint AS reste_valide_a_payer_fcfa,
       (SELECT count(*)::int FROM declarations_personnel
         WHERE church_id = $1 AND periode LIKE $4 AND statut = 'a_preparer') AS declarations_a_preparer,
       (SELECT count(*)::int FROM declarations_personnel
         WHERE church_id = $1 AND periode LIKE $4 AND statut = 'preparee') AS declarations_preparees,
       (SELECT count(*)::int FROM declarations_personnel
         WHERE church_id = $1 AND periode LIKE $4 AND statut = 'deposee') AS declarations_deposees,
       (SELECT count(*)::int FROM conges_personnel
         WHERE church_id = $1 AND statut = 'approuve'
           AND date_debut <= $3::date AND date_fin >= $2::date) AS conges_approuves,
       (SELECT coalesce(sum(least(date_fin, $3::date) - greatest(date_debut, $2::date) + 1), 0)::int
          FROM conges_personnel
         WHERE church_id = $1 AND statut = 'approuve'
           AND date_debut <= $3::date AND date_fin >= $2::date) AS jours_conges_approuves,
       (SELECT count(*)::int FROM documents_personnel
         WHERE church_id = $1 AND NOT archive) AS documents_actifs,
       (SELECT count(*)::int FROM documents_personnel
         WHERE church_id = $1 AND archive) AS documents_archives
     FROM paies_personnel pa
    WHERE pa.church_id = $1 AND pa.periode LIKE $4 AND pa.statut <> 'annulee'`,
    [churchId, debut, fin, `${annee}%`],
  );
  const mois = await db.query(
    `SELECT periode,
            count(*) FILTER (WHERE statut = 'payee')::int AS paies_payees,
            coalesce(sum(net_a_payer_fcfa) FILTER (WHERE statut = 'payee'), 0)::bigint
              AS masse_nette_payee_fcfa
       FROM paies_personnel
      WHERE church_id = $1 AND periode LIKE $2 AND statut <> 'annulee'
      GROUP BY periode ORDER BY periode`,
    [churchId, `${annee}%`],
  );
  const r = rows[0] as Record<string, unknown>;
  const nombre = (k: string) => Number(r[k] ?? 0);
  return {
    annee,
    effectif_actif: nombre("effectif_actif"),
    employes: nombre("employes"),
    prestataires: nombre("prestataires"),
    benevoles: nombre("benevoles"),
    paies_payees: nombre("paies_payees"),
    paies_validees: nombre("paies_validees"),
    paies_brouillon: nombre("paies_brouillon"),
    masse_brute_payee_fcfa: nombre("masse_brute_payee_fcfa"),
    total_avantages_payes_fcfa: nombre("total_avantages_payes_fcfa"),
    total_retenues_payees_fcfa: nombre("total_retenues_payees_fcfa"),
    masse_nette_payee_fcfa: nombre("masse_nette_payee_fcfa"),
    reste_valide_a_payer_fcfa: nombre("reste_valide_a_payer_fcfa"),
    declarations_a_preparer: nombre("declarations_a_preparer"),
    declarations_preparees: nombre("declarations_preparees"),
    declarations_deposees: nombre("declarations_deposees"),
    conges_approuves: nombre("conges_approuves"),
    jours_conges_approuves: nombre("jours_conges_approuves"),
    documents_actifs: nombre("documents_actifs"),
    documents_archives: nombre("documents_archives"),
    mois: (mois.rows as Record<string, unknown>[]).map((m) => ({
      periode: String(m.periode),
      paies_payees: Number(m.paies_payees),
      masse_nette_payee_fcfa: Number(m.masse_nette_payee_fcfa),
    })),
  };
}

export function registerPersonnelComplementsRoutes(
  app: FastifyInstance,
  db: Pool,
): void {
  const lecture = [requireAuth(db), requirePersonnel(db)];
  const gestion = [requireAuth(db), requirePersonnel(db, true)];
  const admin = [requireAuth(db), requireRole("admin_eglise")];

  // -- Accès nommé : mon niveau, liste et historique admin, candidats ----
  app.get("/personnel/acces", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const niveau = await niveauPersonnel(db, req.session);
      const peutGerer =
        req.session.role === "admin_eglise" || req.session.role === "super_admin";
      if (!peutGerer) {
        return reply.send({
          mon_niveau: niveau,
          peut_gerer_acces: false,
          acces: [],
          candidats: [],
        });
      }
      const acces = await db.query(
        `${SELECT_ACCES} WHERE a.church_id = $1
          ORDER BY a.statut, a.created_at DESC`,
        [req.session.churchId],
      );
      const candidats = await db.query(
        `SELECT cu.user_id, cu.role, u.full_name, u.email
           FROM church_users cu
           JOIN users u ON u.id = cu.user_id
          WHERE cu.church_id = $1 AND cu.role <> 'super_admin'
          ORDER BY u.full_name, u.email`,
        [req.session.churchId],
      );
      return reply.send({
        mon_niveau: niveau,
        peut_gerer_acces: true,
        acces: acces.rows,
        candidats: candidats.rows,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/acces", { preHandler: admin }, async (req, reply) => {
    const schema = z.object({
      user_id: uuid,
      niveau: z.enum(["lecture", "gestion"]),
      motif: z.string().trim().max(300).nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const cible = await client.query<{ role: string }>(
        `SELECT role FROM church_users
          WHERE user_id = $1 AND church_id = $2 FOR UPDATE`,
        [d.user_id, req.session.churchId],
      );
      if (cible.rows.length === 0) {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "invalid_reference",
          message: "Personne introuvable dans cette église.",
        });
      }
      if (["admin_eglise", "tresorier", "super_admin"].includes(cible.rows[0].role)) {
        await client.query("ROLLBACK");
        return conflit(reply, "Ce rôle a déjà la gestion Personnel.");
      }
      // Ancien accès actif révoqué, ligne gardée dans l'historique.
      await client.query(
        `UPDATE acces_personnel
            SET statut = 'revoque', revoque_par = $1, revoque_le = now(),
                updated_at = now()
          WHERE church_id = $2 AND user_id = $3 AND statut = 'actif'`,
        [req.session.userId, req.session.churchId, d.user_id],
      );
      const { rows } = await client.query(
        `INSERT INTO acces_personnel
           (church_id, user_id, niveau, motif, attribue_par)
         VALUES ($1,$2,$3,$4,$5) RETURNING id`,
        [
          req.session.churchId,
          d.user_id,
          d.niveau,
          d.motif ?? null,
          req.session.userId,
        ],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.acces_attribue",
        details: { acces_id: rows[0].id, user_id: d.user_id, niveau: d.niveau },
      });
      await client.query("COMMIT");
      const cree = await db.query(`${SELECT_ACCES} WHERE a.id = $1`, [rows[0].id]);
      return reply.code(201).send(cree.rows[0]);
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.patch(
    "/personnel/acces/:id/revoquer",
    { preHandler: admin },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) return introuvable(reply, "Accès introuvable.");
      try {
        const { rows } = await db.query(
          `UPDATE acces_personnel
              SET statut = 'revoque', revoque_par = $1, revoque_le = now(),
                  updated_at = now()
            WHERE id = $2 AND church_id = $3 AND statut = 'actif'
            RETURNING id, user_id, niveau`,
          [req.session.userId, id, req.session.churchId],
        );
        if (rows.length === 0) {
          const ex = await db.query(
            `SELECT statut FROM acces_personnel WHERE id = $1 AND church_id = $2`,
            [id, req.session.churchId],
          );
          if (ex.rows.length === 0) return introuvable(reply, "Accès introuvable.");
          return conflit(reply, "Accès déjà révoqué.");
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "personnel.acces_revoque",
          details: { acces_id: id, user_id: rows[0].user_id, niveau: rows[0].niveau },
        });
        const maj = await db.query(`${SELECT_ACCES} WHERE a.id = $1`, [id]);
        return reply.send(maj.rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Congés : registre, validation, chevauchement refusé ----------------
  app.get("/personnel/conges", { preHandler: lecture }, async (req, reply) => {
    try {
      const q = req.query as { annee?: string; personnel_id?: string; statut?: string };
      const params: unknown[] = [req.session.churchId];
      let where = "WHERE c.church_id = $1";
      if (q.annee && /^\d{4}$/.test(q.annee)) {
        params.push(`${q.annee}-01-01`, `${q.annee}-12-31`);
        where += ` AND c.date_debut <= $${params.length}::date
                   AND c.date_fin >= $${params.length - 1}::date`;
      }
      if (q.personnel_id && uuid.safeParse(q.personnel_id).success) {
        params.push(q.personnel_id);
        where += ` AND c.personnel_id = $${params.length}`;
      }
      if (q.statut && ["demande", "approuve", "refuse", "annule"].includes(q.statut)) {
        params.push(q.statut);
        where += ` AND c.statut = $${params.length}`;
      }
      const { rows } = await db.query(
        `${SELECT_CONGE} ${where} ORDER BY c.date_debut DESC, p.nom`,
        params,
      );
      return reply.send({ conges: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/conges", { preHandler: gestion }, async (req, reply) => {
    const schema = z.object({
      personnel_id: uuid,
      libelle: z.string().trim().min(1, "Libellé requis.").max(120),
      date_debut: dateValide,
      date_fin: dateValide,
      motif: z.string().trim().max(500).nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    if (d.date_fin < d.date_debut) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "La date de fin précède la date de début.",
      });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const pers = await client.query(
        `SELECT id FROM personnel WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [d.personnel_id, req.session.churchId],
      );
      if (pers.rows.length === 0) {
        await client.query("ROLLBACK");
        return introuvable(reply, "Personnel introuvable.");
      }
      const chevauche = await client.query(
        `SELECT id FROM conges_personnel
          WHERE church_id = $1 AND personnel_id = $2
            AND statut IN ('demande','approuve')
            AND date_debut <= $4::date AND date_fin >= $3::date`,
        [req.session.churchId, d.personnel_id, d.date_debut, d.date_fin],
      );
      if (chevauche.rows.length > 0) {
        await client.query("ROLLBACK");
        return conflit(
          reply,
          "Chevauchement refusé. Un congé couvre déjà ces dates.",
        );
      }
      const { rows } = await client.query(
        `INSERT INTO conges_personnel
           (church_id, personnel_id, libelle, date_debut, date_fin, motif, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [
          req.session.churchId,
          d.personnel_id,
          d.libelle,
          d.date_debut,
          d.date_fin,
          d.motif ?? null,
          req.session.userId,
        ],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.conge_demande",
        details: { conge_id: rows[0].id, personnel_id: d.personnel_id },
      });
      await client.query("COMMIT");
      const cree = await db.query(`${SELECT_CONGE} WHERE c.id = $1`, [rows[0].id]);
      return reply.code(201).send(cree.rows[0]);
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.patch("/personnel/conges/:id/statut", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Congé introuvable.");
    const schema = z.object({
      statut: z.enum(["approuve", "refuse", "annule"]),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const cible = parsed.data.statut;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: avant } = await client.query(
        `SELECT * FROM conges_personnel
          WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [id, req.session.churchId],
      );
      if (avant.length === 0) {
        await client.query("ROLLBACK");
        return introuvable(reply, "Congé introuvable.");
      }
      const c = avant[0] as Record<string, unknown>;
      const permis =
        (cible === "approuve" && c.statut === "demande") ||
        (cible === "refuse" && c.statut === "demande") ||
        (cible === "annule" && (c.statut === "demande" || c.statut === "approuve"));
      if (!permis) {
        await client.query("ROLLBACK");
        return conflit(reply, `Congé déjà au statut ${c.statut}.`);
      }
      if (cible === "approuve") {
        await client.query(
          `SELECT id FROM personnel WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [c.personnel_id, req.session.churchId],
        );
        const chevauche = await client.query(
          `SELECT id FROM conges_personnel
            WHERE church_id = $1 AND personnel_id = $2 AND id <> $3
              AND statut = 'approuve'
              AND date_debut <= $5::date AND date_fin >= $4::date`,
          [
            req.session.churchId,
            c.personnel_id,
            id,
            dateIso(c.date_debut),
            dateIso(c.date_fin),
          ],
        );
        if (chevauche.rows.length > 0) {
          await client.query("ROLLBACK");
          return conflit(
            reply,
            "Chevauchement refusé. Un congé approuvé couvre ces dates.",
          );
        }
      }
      await client.query(
        `UPDATE conges_personnel
            SET statut = $1, decide_par = $2, decide_le = now(), updated_at = now()
          WHERE id = $3 AND church_id = $4`,
        [cible, req.session.userId, id, req.session.churchId],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.conge_statut",
        details: { conge_id: id, statut: cible },
      });
      await client.query("COMMIT");
      const maj = await db.query(`${SELECT_CONGE} WHERE c.id = $1`, [id]);
      return reply.send(maj.rows[0]);
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // -- Documents personne : archivage, accès gestion seulement -----------
  app.get("/personnel/documents", { preHandler: gestion }, async (req, reply) => {
    try {
      const q = req.query as { personnel_id?: string; archives?: string };
      const params: unknown[] = [req.session.churchId];
      let where = "WHERE d.church_id = $1";
      if (q.personnel_id && uuid.safeParse(q.personnel_id).success) {
        params.push(q.personnel_id);
        where += ` AND d.personnel_id = $${params.length}`;
      }
      if (q.archives === "1") where += " AND d.archive";
      if (q.archives === "0") where += " AND NOT d.archive";
      const { rows } = await db.query(
        `${SELECT_DOCUMENT} ${where}
          ORDER BY d.archive, d.created_at DESC`,
        params,
      );
      return reply.send({ documents: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/documents", { preHandler: gestion }, async (req, reply) => {
    const schema = z.object({
      personnel_id: uuid,
      titre: z.string().trim().min(1, "Titre requis.").max(160),
      categorie: z.string().trim().min(1).max(80).default("Autre"),
      reference: z.string().trim().max(160).nullable().optional(),
      date_document: dateValide.nullable().optional(),
      notes: z.string().trim().max(500).nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    try {
      if (!(await personnelDansEglise(db, d.personnel_id, req.session.churchId))) {
        return introuvable(reply, "Personnel introuvable.");
      }
      const { rows } = await db.query(
        `INSERT INTO documents_personnel
           (church_id, personnel_id, titre, categorie, reference,
            date_document, notes, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING id`,
        [
          req.session.churchId,
          d.personnel_id,
          d.titre,
          d.categorie,
          d.reference ?? null,
          d.date_document ?? null,
          d.notes ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.document_ajoute",
        details: { document_id: rows[0].id, personnel_id: d.personnel_id },
      });
      const cree = await db.query(`${SELECT_DOCUMENT} WHERE d.id = $1`, [rows[0].id]);
      return reply.code(201).send(cree.rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch(
    "/personnel/documents/:id/archivage",
    { preHandler: gestion },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) return introuvable(reply, "Document introuvable.");
      const schema = z.object({ archive: z.boolean() });
      const parsed = schema.safeParse(req.body);
      if (!parsed.success) return invalidInput(reply, parsed.error);
      try {
        const { rows } = await db.query(
          `UPDATE documents_personnel
              SET archive = $1,
                  archive_par = CASE WHEN $1 THEN $2::uuid ELSE NULL END,
                  archive_le = CASE WHEN $1 THEN now() ELSE NULL END,
                  updated_at = now()
            WHERE id = $3 AND church_id = $4
            RETURNING id`,
          [parsed.data.archive, req.session.userId, id, req.session.churchId],
        );
        if (rows.length === 0) return introuvable(reply, "Document introuvable.");
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: parsed.data.archive
            ? "personnel.document_archive"
            : "personnel.document_desarchive",
          details: { document_id: id },
        });
        const maj = await db.query(`${SELECT_DOCUMENT} WHERE d.id = $1`, [id]);
        return reply.send(maj.rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Règles pays déclarées par l'église, aucune loi inventée ------------
  app.get("/personnel/regles-pays", { preHandler: lecture }, async (req, reply) => {
    try {
      const q = req.query as { pays?: string; actif?: string };
      const params: unknown[] = [req.session.churchId];
      let where = "WHERE church_id = $1";
      if (q.pays?.trim()) {
        params.push(`%${q.pays.trim()}%`);
        where += ` AND pays ILIKE $${params.length}`;
      }
      if (q.actif === "1") where += " AND actif";
      if (q.actif === "0") where += " AND NOT actif";
      const { rows } = await db.query(
        `SELECT * FROM regles_pays_personnel ${where}
          ORDER BY actif DESC, pays, titre`,
        params,
      );
      return reply.send({ regles: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/personnel/regles-pays", { preHandler: gestion }, async (req, reply) => {
    const schema = z.object({
      pays: z.string().trim().min(1, "Pays requis.").max(80),
      titre: z.string().trim().min(1, "Titre requis.").max(160),
      description: z.string().trim().min(1, "Description requise.").max(2000),
      reference_declaree: z.string().trim().max(300).nullable().optional(),
      date_effet: dateValide.nullable().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    try {
      const { rows } = await db.query(
        `INSERT INTO regles_pays_personnel
           (church_id, pays, titre, description, reference_declaree,
            date_effet, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
        [
          req.session.churchId,
          d.pays,
          d.titre,
          d.description,
          d.reference_declaree ?? null,
          d.date_effet ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.regle_pays_declaree",
        details: { regle_id: rows[0].id, pays: d.pays },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.patch("/personnel/regles-pays/:id", { preHandler: gestion }, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    if (!uuid.safeParse(id).success) return introuvable(reply, "Règle introuvable.");
    const schema = z.object({
      pays: z.string().trim().min(1).max(80).optional(),
      titre: z.string().trim().min(1).max(160).optional(),
      description: z.string().trim().min(1).max(2000).optional(),
      reference_declaree: z.string().trim().max(300).nullable().optional(),
      date_effet: dateValide.nullable().optional(),
      actif: z.boolean().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const d = parsed.data;
    const champs: Record<string, unknown> = {
      pays: d.pays,
      titre: d.titre,
      description: d.description,
      reference_declaree: d.reference_declaree,
      date_effet: d.date_effet,
      actif: d.actif,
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
        `UPDATE regles_pays_personnel
            SET ${sets.join(", ")}, updated_at = now()
          WHERE id = $${params.length - 1} AND church_id = $${params.length}
          RETURNING *`,
        params,
      );
      if (rows.length === 0) return introuvable(reply, "Règle introuvable.");
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "personnel.regle_pays_corrigee",
        details: { regle_id: id, champs: Object.keys(d) },
      });
      return reply.send(rows[0]);
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Rapport annuel chiffres et PDF, totaux réels ------------------------
  app.get("/personnel/rapport-annuel", { preHandler: lecture }, async (req, reply) => {
    try {
      const q = req.query as { annee?: string };
      const annee =
        q.annee && /^\d{4}$/.test(q.annee)
          ? Number(q.annee)
          : new Date().getUTCFullYear();
      return reply.send(
        await rapportAnnuel(db, req.session.churchId, annee),
      );
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get(
    "/personnel/rapport-annuel.pdf",
    { preHandler: lecture },
    async (req, reply) => {
      try {
        const q = req.query as { annee?: string };
        const annee =
          q.annee && /^\d{4}$/.test(q.annee)
            ? Number(q.annee)
            : new Date().getUTCFullYear();
        const rapport = await rapportAnnuel(db, req.session.churchId, annee);
        const { rows } = await db.query(
          `SELECT name, logo_url FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        const eglise = rows[0] as Record<string, unknown> | undefined;
        const montant = (n: number) => `${formaterMontant(n)} FCFA`;
        const logo = await chargerLogo(
          (eglise?.logo_url as string | null) ?? null,
          db,
        );
        const pdf = genererRapportPdf({
          titre: `Rapport annuel Personnel ${annee}`,
          egliseNom: String(eglise?.name ?? ""),
          logo,
          lignesMeta: [
            `Année ${annee}`,
            "Totaux réels des paies enregistrées, lignes déclarées par l'église.",
          ],
          sections: [
            {
              titre: "Effectif actif",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Nombre", largeur: 150, alignerDroite: true },
              ],
              lignes: [
                ["Effectif actif", String(rapport.effectif_actif)],
                ["Employés", String(rapport.employes)],
                ["Prestataires", String(rapport.prestataires)],
                ["Bénévoles", String(rapport.benevoles)],
              ],
            },
            {
              titre: "Paies payées",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Montant", largeur: 150, alignerDroite: true },
              ],
              lignes: [
                ["Paies payées", String(rapport.paies_payees)],
                ["Masse brute payée", montant(rapport.masse_brute_payee_fcfa)],
                [
                  "Avantages déclarés payés",
                  montant(rapport.total_avantages_payes_fcfa),
                ],
                [
                  "Retenues déclarées payées",
                  montant(rapport.total_retenues_payees_fcfa),
                ],
                ["Reste validé à payer", montant(rapport.reste_valide_a_payer_fcfa)],
              ],
              total: ["Masse nette payée", montant(rapport.masse_nette_payee_fcfa)],
            },
            {
              titre: "Mois par mois",
              colonnes: [
                { titre: "Période", largeur: 170 },
                { titre: "Paies payées", largeur: 150, alignerDroite: true },
                { titre: "Net payé", largeur: 175, alignerDroite: true },
              ],
              lignes: rapport.mois.map((m) => [
                m.periode,
                String(m.paies_payees),
                montant(m.masse_nette_payee_fcfa),
              ]),
              messageVide: "Aucune paie cette année.",
            },
            {
              titre: "Suivi",
              colonnes: [
                { titre: "Libellé", largeur: 345 },
                { titre: "Nombre", largeur: 150, alignerDroite: true },
              ],
              lignes: [
                ["Déclarations à préparer", String(rapport.declarations_a_preparer)],
                ["Déclarations préparées", String(rapport.declarations_preparees)],
                ["Déclarations déposées", String(rapport.declarations_deposees)],
                ["Congés approuvés", String(rapport.conges_approuves)],
                ["Jours de congés approuvés", String(rapport.jours_conges_approuves)],
                ["Documents actifs", String(rapport.documents_actifs)],
                ["Documents archivés", String(rapport.documents_archives)],
              ],
            },
          ],
          pied: "Aucun taux légal calculé par la plateforme.",
        });
        return reply
          .type("application/pdf")
          .header(
            "Content-Disposition",
            `attachment; filename="rapport-personnel-${annee}.pdf"`,
          )
          .send(pdf);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
