import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { WRITE_FINANCES, invalidInput } from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Comptabilité mondiale partie double, logiciel e-System (migration 110).
 * Comptes, périodes, écritures immuables, contrepassation, reprise
 * idempotente des contributions confirmées et dépenses payées,
 * rapprochement de relevé ligne par ligne, clôture de période,
 * balance, grand livre, bilan, résultat, rapports par modèle pays.
 * Lecture finances détaillée, écriture admin et trésorier seulement.
 * Isolation église stricte, audit de chaque écriture.
 * Aucun taux de taxe inventé, aucun dépôt officiel automatique.
 */

const LECTURE_FINANCES = ["admin_eglise", "tresorier", "responsable_culte"];
const dateRe = /^\d{4}-\d{2}-\d{2}$/;
const montant = z.number().finite().min(0).max(1_000_000_000);

export interface LigneSaisie {
  compte_id: string;
  debit: number;
  credit: number;
  libelle?: string;
}

/** Arrondi monétaire deux décimales, jamais de flottant affiché brut. */
export function arrondirMontant(v: number): number {
  return Math.round((v + Number.EPSILON) * 100) / 100;
}

/** Équilibre partie double, message d'erreur ou null si équilibré. */
export function validerEquilibre(lignes: LigneSaisie[]): string | null {
  if (lignes.length < 2) return "Deux lignes au minimum, débit et crédit.";
  let td = 0;
  let tc = 0;
  for (const l of lignes) {
    if (l.debit < 0 || l.credit < 0) return "Montant négatif refusé.";
    if (l.debit > 0 && l.credit > 0) {
      return "Une ligne porte débit ou crédit, jamais les deux.";
    }
    if (l.debit === 0 && l.credit === 0) return "Ligne à zéro refusée.";
    td += l.debit;
    tc += l.credit;
  }
  if (arrondirMontant(td) !== arrondirMontant(tc)) {
    return `Écriture déséquilibrée, débit ${arrondirMontant(td)} contre crédit ${arrondirMontant(tc)}.`;
  }
  if (td <= 0) return "Total nul refusé.";
  return null;
}

export interface LigneBalance {
  compte_id: string;
  code: string;
  libelle: string;
  nature: string;
  debit: number;
  credit: number;
}

/** Bilan et résultat depuis la balance, résultat exercice inclus au bilan. */
export function calculerRapports(balance: LigneBalance[]) {
  const somme = (nature: string, sens: "debit" | "credit") =>
    arrondirMontant(
      balance
        .filter((l) => l.nature === nature)
        .reduce(
          (s, l) => s + (sens === "debit" ? l.debit - l.credit : l.credit - l.debit),
          0,
        ),
    );
  const actif = somme("actif", "debit");
  const passif = somme("passif", "credit");
  const capitaux = somme("capitaux", "credit");
  const produits = somme("produit", "credit");
  const charges = somme("charge", "debit");
  const resultat = arrondirMontant(produits - charges);
  const passifCapitauxResultat = arrondirMontant(passif + capitaux + resultat);
  return {
    bilan: {
      actif,
      passif,
      capitaux,
      resultat_exercice: resultat,
      passif_capitaux_resultat: passifCapitauxResultat,
      equilibre: actif === passifCapitauxResultat,
      ecart: arrondirMontant(actif - passifCapitauxResultat),
    },
    resultat: { produits, charges, resultat },
  };
}

/** Solde progressif du grand livre, sens débit moins crédit. */
export function soldesProgressifs<T extends { debit: number; credit: number }>(
  lignes: T[],
): (T & { solde: number })[] {
  let solde = 0;
  return lignes.map((l) => {
    solde = arrondirMontant(solde + l.debit - l.credit);
    return { ...l, solde };
  });
}

/**
 * Rapprochement, montant relevé positif égale débit trésorerie,
 * négatif égale crédit trésorerie, valeurs absolues égales.
 */
export function montantRapprochable(
  montantReleve: number,
  debit: number,
  credit: number,
): boolean {
  if (montantReleve > 0) return arrondirMontant(debit) === arrondirMontant(montantReleve) && credit === 0;
  if (montantReleve < 0) return arrondirMontant(credit) === arrondirMontant(-montantReleve) && debit === 0;
  return false;
}

const ligneSchema = z.object({
  compte_id: z.string().uuid(),
  debit: montant.default(0),
  credit: montant.default(0),
  libelle: z.string().max(300).optional(),
});

const ecritureSchema = z.object({
  date_ecriture: z.string().regex(dateRe),
  libelle: z.string().min(2).max(300),
  reference: z.string().max(120).optional(),
  lignes: z.array(ligneSchema).min(2).max(100),
});

const compteSchema = z.object({
  code: z.string().min(1).max(20),
  libelle: z.string().min(2).max(160),
  classe: z.number().int().min(1).max(8),
  nature: z.enum(["actif", "passif", "capitaux", "produit", "charge"]),
  sens_normal: z.enum(["debit", "credit"]),
});

const periodeSchema = z.object({
  annee: z.number().int().min(2000).max(2100),
  mois: z.number().int().min(0).max(12),
});

const releveSchema = z.object({
  compte_id: z.string().uuid(),
  libelle: z.string().min(2).max(200),
  date_debut: z.string().regex(dateRe),
  date_fin: z.string().regex(dateRe),
  solde_initial: z.number().finite(),
  solde_final: z.number().finite(),
  lignes: z
    .array(
      z.object({
        date_ligne: z.string().regex(dateRe),
        libelle: z.string().min(1).max(300),
        montant: z.number().finite().refine((v) => v !== 0, "Montant nul refusé."),
        reference: z.string().max(120).optional(),
      }),
    )
    .max(1000)
    .default([]),
});

const anneeMoisQuery = z.object({
  annee: z.coerce.number().int().min(2000).max(2100).optional(),
  mois: z.coerce.number().int().min(1).max(12).optional(),
  limite: z.coerce.number().int().min(1).max(500).default(200),
});

function erreurMetier(reply: FastifyReply, e: unknown): void {
  const err = e as { code?: string; detail?: string; message?: string };
  if (err?.code === "P0001" && err.detail) {
    const statut = err.detail.includes("cloturee") || err.detail.includes("immuable")
      ? 409
      : 400;
    reply.code(statut).send({ error: err.detail, message: err.message });
    return;
  }
  dbError(reply, e);
}

async function egliseModele(db: Pool | PoolClient, churchId: string) {
  const { rows } = await db.query(
    `SELECT coalesce(modele_financier, 'generique') AS modele_financier,
            coalesce(devise, 'FCFA') AS devise,
            pays, pays_facturation_iso
       FROM churches WHERE id = $1`,
    [churchId],
  );
  return rows[0] as
    | {
        modele_financier: string;
        devise: string;
        pays: string | null;
        pays_facturation_iso: string | null;
      }
    | undefined;
}

/** Numéro EC-AAAA-NNNNNN séquentiel par église et année, verrou ligne. */
async function prochainNumero(
  client: PoolClient,
  churchId: string,
  annee: number,
): Promise<string> {
  const { rows } = await client.query(
    `INSERT INTO compta_compteurs (church_id, annee, dernier)
     VALUES ($1, $2, 1)
     ON CONFLICT (church_id, annee)
       DO UPDATE SET dernier = compta_compteurs.dernier + 1
     RETURNING dernier`,
    [churchId, annee],
  );
  return `EC-${annee}-${String(rows[0].dernier).padStart(6, "0")}`;
}

export function registerComptabiliteMondialeRoutes(app: FastifyInstance, db: Pool) {
  const lecture = [requireAuth(db), requireRole(...LECTURE_FINANCES)];
  const ecriture = [requireAuth(db), requireRole(...WRITE_FINANCES)];

  app.get("/comptabilite-mondiale/etat", { preHandler: lecture }, async (req, reply) => {
    try {
      const modele = await egliseModele(db, req.session.churchId);
      const { rows } = await db.query(
        `SELECT
           (SELECT count(*)::int FROM compta_comptes WHERE church_id = $1) AS comptes,
           (SELECT count(*)::int FROM compta_periodes WHERE church_id = $1) AS periodes,
           (SELECT count(*)::int FROM compta_ecritures WHERE church_id = $1) AS ecritures,
           (SELECT coalesce(sum(debit),0) FROM compta_lignes WHERE church_id = $1) AS total_debit,
           (SELECT coalesce(sum(credit),0) FROM compta_lignes WHERE church_id = $1) AS total_credit,
           (SELECT max(cloture_le) FROM compta_periodes
             WHERE church_id = $1 AND statut = 'cloturee') AS derniere_cloture`,
        [req.session.churchId],
      );
      const r = rows[0];
      return reply.send({
        ...modele,
        comptes: r.comptes,
        periodes: r.periodes,
        ecritures: r.ecritures,
        total_debit: Number(r.total_debit),
        total_credit: Number(r.total_credit),
        equilibre: Number(r.total_debit) === Number(r.total_credit),
        derniere_cloture: r.derniere_cloture,
        plan_installe: r.comptes > 0,
      });
    } catch (e) {
      return erreurMetier(reply, e);
    }
  });

  app.post("/comptabilite-mondiale/plan", { preHandler: ecriture }, async (req, reply) => {
    const parsed = z.object({ modele_financier: z.string().max(60).optional() })
      .safeParse(req.body ?? {});
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const modele = await egliseModele(client, req.session.churchId);
      const cible = parsed.data.modele_financier ?? modele?.modele_financier ?? "generique";
      const { rows: existants } = await client.query(
        `SELECT DISTINCT modele_financier FROM compta_comptes
          WHERE church_id = $1 AND systeme AND modele_financier IS NOT NULL`,
        [req.session.churchId],
      );
      if (existants.length > 0 && existants[0].modele_financier !== cible) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "plan_deja_installe",
          message: `Plan ${existants[0].modele_financier} déjà installé, changement refusé pour garder l'historique.`,
        });
      }
      const { rows } = await client.query(
        `SELECT compta_seed_plan($1, $2) AS comptes`,
        [req.session.churchId, cible],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.plan.installe",
        details: { modele_financier: cible, comptes: rows[0].comptes },
      });
      await client.query("COMMIT");
      return reply.send({ modele_financier: cible, comptes: rows[0].comptes });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return erreurMetier(reply, e);
    } finally {
      client.release();
    }
  });

  app.get("/comptabilite-mondiale/comptes", { preHandler: lecture }, async (req, reply) => {
    const { rows } = await db.query(
      `SELECT id, code, libelle, classe, nature, sens_normal, role,
              modele_financier, systeme, actif
         FROM compta_comptes WHERE church_id = $1
        ORDER BY classe, code`,
      [req.session.churchId],
    );
    return reply.send({ items: rows });
  });

  app.post("/comptabilite-mondiale/comptes", { preHandler: ecriture }, async (req, reply) => {
    const parsed = compteSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    try {
      const { rows } = await db.query(
        `INSERT INTO compta_comptes
           (church_id, code, libelle, classe, nature, sens_normal)
         VALUES ($1,$2,$3,$4,$5,$6)
         RETURNING id, code, libelle, classe, nature, sens_normal, actif`,
        [
          req.session.churchId,
          parsed.data.code.trim(),
          parsed.data.libelle.trim(),
          parsed.data.classe,
          parsed.data.nature,
          parsed.data.sens_normal,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.compte.cree",
        details: { compte_id: rows[0].id, code: rows[0].code },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return erreurMetier(reply, e);
    }
  });

  app.patch(
    "/comptabilite-mondiale/comptes/:id",
    { preHandler: ecriture },
    async (req, reply) => {
      const parsed = z
        .object({
          libelle: z.string().min(2).max(160).optional(),
          actif: z.boolean().optional(),
        })
        .safeParse(req.body);
      if (!parsed.success) return invalidInput(reply, parsed.error);
      const { rows } = await db.query(
        `UPDATE compta_comptes
            SET libelle = coalesce($3, libelle), actif = coalesce($4, actif)
          WHERE id = $1 AND church_id = $2
          RETURNING id, code, libelle, actif`,
        [
          (req.params as { id: string }).id,
          req.session.churchId,
          parsed.data.libelle ?? null,
          parsed.data.actif ?? null,
        ],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Compte introuvable." });
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.compte.maj",
        details: { compte_id: rows[0].id, actif: rows[0].actif },
      });
      return reply.send(rows[0]);
    },
  );

  app.get("/comptabilite-mondiale/periodes", { preHandler: lecture }, async (req, reply) => {
    const { rows } = await db.query(
      `SELECT p.id, p.annee, p.mois, p.debut, p.fin, p.statut, p.cloture_le,
              (SELECT count(*)::int FROM compta_ecritures e
                WHERE e.periode_id = p.id) AS ecritures
         FROM compta_periodes p WHERE p.church_id = $1
        ORDER BY p.annee DESC, p.mois DESC`,
      [req.session.churchId],
    );
    return reply.send({ items: rows });
  });

  app.post("/comptabilite-mondiale/periodes", { preHandler: ecriture }, async (req, reply) => {
    const parsed = periodeSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const { annee, mois } = parsed.data;
    const debut = mois === 0 ? `${annee}-01-01` : `${annee}-${String(mois).padStart(2, "0")}-01`;
    const finDate =
      mois === 0
        ? new Date(Date.UTC(annee, 11, 31))
        : new Date(Date.UTC(annee, mois, 0));
    const fin = finDate.toISOString().slice(0, 10);
    try {
      const { rows } = await db.query(
        `INSERT INTO compta_periodes (church_id, annee, mois, debut, fin)
         VALUES ($1,$2,$3,$4,$5)
         ON CONFLICT (church_id, annee, mois) DO NOTHING
         RETURNING id, annee, mois, debut, fin, statut`,
        [req.session.churchId, annee, mois, debut, fin],
      );
      if (rows.length === 0) {
        return reply.code(409).send({
          error: "duplicate",
          message: "Période déjà présente, jamais recréée.",
        });
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.periode.creee",
        details: { annee, mois },
      });
      return reply.code(201).send(rows[0]);
    } catch (e) {
      return erreurMetier(reply, e);
    }
  });

  app.post(
    "/comptabilite-mondiale/periodes/:id/cloturer",
    { preHandler: ecriture },
    async (req, reply) => {
      const parsed = z.object({ confirmation: z.literal(true) }).safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "confirmation_requise",
          message: "Clôture définitive, confirmation explicite exigée.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `UPDATE compta_periodes
              SET statut = 'cloturee', cloture_par = $3, cloture_le = now()
            WHERE id = $1 AND church_id = $2 AND statut = 'ouverte'
            RETURNING id, annee, mois, debut, fin, statut, cloture_le`,
          [(req.params as { id: string }).id, req.session.churchId, req.session.userId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "periode_cloturee",
            message: "Période introuvable ou déjà clôturée.",
          });
        }
        const { rows: totaux } = await client.query(
          `SELECT coalesce(sum(l.debit),0) AS total_debit,
                  coalesce(sum(l.credit),0) AS total_credit,
                  count(DISTINCT e.id)::int AS ecritures
             FROM compta_ecritures e
             LEFT JOIN compta_lignes l ON l.ecriture_id = e.id
            WHERE e.periode_id = $1 AND e.church_id = $2`,
          [rows[0].id, req.session.churchId],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "comptabilite.periode.cloturee",
          details: {
            periode_id: rows[0].id,
            annee: rows[0].annee,
            mois: rows[0].mois,
            ecritures: totaux[0].ecritures,
          },
        });
        await client.query("COMMIT");
        return reply.send({
          ...rows[0],
          ecritures: totaux[0].ecritures,
          total_debit: Number(totaux[0].total_debit),
          total_credit: Number(totaux[0].total_credit),
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return erreurMetier(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.get("/comptabilite-mondiale/journal", { preHandler: lecture }, async (req, reply) => {
    const parsed = anneeMoisQuery.safeParse(req.query);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const { rows } = await db.query(
      `SELECT e.id, e.numero, e.date_ecriture, e.libelle, e.reference,
              e.source, e.source_id, e.contrepassation_de, e.devise,
              p.annee, p.mois, p.statut AS periode_statut,
              coalesce(json_agg(json_build_object(
                'id', l.id, 'compte_id', l.compte_id, 'code', c.code,
                'compte', c.libelle, 'debit', l.debit, 'credit', l.credit,
                'libelle', l.libelle) ORDER BY l.ordre)
                FILTER (WHERE l.id IS NOT NULL), '[]') AS lignes
         FROM compta_ecritures e
         JOIN compta_periodes p ON p.id = e.periode_id
         LEFT JOIN compta_lignes l ON l.ecriture_id = e.id
         LEFT JOIN compta_comptes c ON c.id = l.compte_id
        WHERE e.church_id = $1
          AND ($2::int IS NULL OR extract(year FROM e.date_ecriture) = $2)
          AND ($3::int IS NULL OR extract(month FROM e.date_ecriture) = $3)
        GROUP BY e.id, p.annee, p.mois, p.statut
        ORDER BY e.date_ecriture DESC, e.created_at DESC
        LIMIT $4`,
      [
        req.session.churchId,
        parsed.data.annee ?? null,
        parsed.data.mois ?? null,
        parsed.data.limite,
      ],
    );
    return reply.send({ items: rows });
  });

  app.post("/comptabilite-mondiale/ecritures", { preHandler: ecriture }, async (req, reply) => {
    const parsed = ecritureSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const lignes = parsed.data.lignes.map((l) => ({
      compte_id: l.compte_id,
      debit: arrondirMontant(l.debit),
      credit: arrondirMontant(l.credit),
      libelle: l.libelle,
    }));
    const desequilibre = validerEquilibre(lignes);
    if (desequilibre) {
      return reply.code(400).send({ error: "ecriture_desequilibree", message: desequilibre });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const modele = await egliseModele(client, req.session.churchId);
      const { rows: periodeRows } = await client.query(
        `SELECT compta_periode_mois($1, $2::date) AS id`,
        [req.session.churchId, parsed.data.date_ecriture],
      );
      const periodeId = periodeRows[0].id as string;
      const { rows: statutRows } = await client.query(
        `SELECT statut FROM compta_periodes WHERE id = $1 FOR UPDATE`,
        [periodeId],
      );
      if (statutRows[0]?.statut === "cloturee") {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "periode_cloturee",
          message: "Période clôturée, écriture refusée. Corriger dans la période ouverte.",
        });
      }
      const annee = Number(parsed.data.date_ecriture.slice(0, 4));
      const numero = await prochainNumero(client, req.session.churchId, annee);
      const { rows } = await client.query(
        `INSERT INTO compta_ecritures
           (church_id, periode_id, numero, date_ecriture, libelle, reference,
            source, devise, cree_par)
         VALUES ($1,$2,$3,$4,$5,$6,'manuelle',$7,$8)
         RETURNING id, numero, date_ecriture, libelle, reference, source, devise`,
        [
          req.session.churchId,
          periodeId,
          numero,
          parsed.data.date_ecriture,
          parsed.data.libelle.trim(),
          parsed.data.reference ?? null,
          modele?.devise ?? "FCFA",
          req.session.userId,
        ],
      );
      for (const [i, l] of lignes.entries()) {
        await client.query(
          `INSERT INTO compta_lignes
             (ecriture_id, church_id, compte_id, debit, credit, libelle, ordre)
           VALUES ($1,$2,$3,$4,$5,$6,$7)`,
          [rows[0].id, req.session.churchId, l.compte_id, l.debit, l.credit, l.libelle ?? null, i + 1],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.ecriture.creee",
        details: { ecriture_id: rows[0].id, numero, lignes: lignes.length },
      });
      await client.query("COMMIT");
      return reply.code(201).send({ ...rows[0], lignes });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return erreurMetier(reply, e);
    } finally {
      client.release();
    }
  });

  app.post(
    "/comptabilite-mondiale/ecritures/:id/contrepasser",
    { preHandler: ecriture },
    async (req, reply) => {
      const parsed = z
        .object({
          date_ecriture: z.string().regex(dateRe).optional(),
          libelle: z.string().min(2).max(300).optional(),
        })
        .safeParse(req.body ?? {});
      if (!parsed.success) return invalidInput(reply, parsed.error);
      const date = parsed.data.date_ecriture ?? new Date().toISOString().slice(0, 10);
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows: originales } = await client.query(
          `SELECT * FROM compta_ecritures WHERE id = $1 AND church_id = $2`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (originales.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Écriture introuvable." });
        }
        const originale = originales[0];
        if (originale.source === "contrepassation") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "contrepassation_refusee",
            message: "Une contrepassation ne se contrepasse pas, saisir une écriture manuelle.",
          });
        }
        const { rows: deja } = await client.query(
          `SELECT id FROM compta_ecritures WHERE contrepassation_de = $1`,
          [originale.id],
        );
        if (deja.length > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "deja_contrepassee",
            message: "Écriture déjà contrepassée, doublon refusé.",
          });
        }
        const { rows: lignes } = await client.query(
          `SELECT compte_id, debit, credit, libelle, ordre
             FROM compta_lignes WHERE ecriture_id = $1 ORDER BY ordre`,
          [originale.id],
        );
        const { rows: periodeRows } = await client.query(
          `SELECT compta_periode_mois($1, $2::date) AS id`,
          [req.session.churchId, date],
        );
        const { rows: statutRows } = await client.query(
          `SELECT statut FROM compta_periodes WHERE id = $1 FOR UPDATE`,
          [periodeRows[0].id],
        );
        if (statutRows[0]?.statut === "cloturee") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "periode_cloturee",
            message: "Période de contrepassation clôturée, choisir une date ouverte.",
          });
        }
        const numero = await prochainNumero(
          client,
          req.session.churchId,
          Number(date.slice(0, 4)),
        );
        const { rows } = await client.query(
          `INSERT INTO compta_ecritures
             (church_id, periode_id, numero, date_ecriture, libelle, reference,
              source, contrepassation_de, devise, cree_par)
           VALUES ($1,$2,$3,$4,$5,$6,'contrepassation',$7,$8,$9)
           RETURNING id, numero, date_ecriture, libelle, source, contrepassation_de`,
          [
            req.session.churchId,
            periodeRows[0].id,
            numero,
            date,
            parsed.data.libelle ?? `Contrepassation ${originale.numero}, ${originale.libelle}`,
            originale.reference,
            originale.id,
            originale.devise,
            req.session.userId,
          ],
        );
        for (const l of lignes) {
          await client.query(
            `INSERT INTO compta_lignes
               (ecriture_id, church_id, compte_id, debit, credit, libelle, ordre)
             VALUES ($1,$2,$3,$4,$5,$6,$7)`,
            [
              rows[0].id,
              req.session.churchId,
              l.compte_id,
              l.credit,
              l.debit,
              l.libelle,
              l.ordre,
            ],
          );
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "comptabilite.ecriture.contrepassee",
          details: { originale_id: originale.id, contrepassation_id: rows[0].id, numero },
        });
        await client.query("COMMIT");
        return reply.code(201).send(rows[0]);
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return erreurMetier(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/comptabilite-mondiale/reprise-ancien",
    { preHandler: ecriture },
    async (req, reply) => {
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `SELECT compta_reprendre_ancien($1) AS resultat`,
          [req.session.churchId],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "comptabilite.reprise_ancien",
          details: rows[0].resultat,
        });
        await client.query("COMMIT");
        return reply.send(rows[0].resultat);
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return erreurMetier(reply, e);
      } finally {
        client.release();
      }
    },
  );

  async function chargerBalance(churchId: string, annee?: number, mois?: number) {
    const { rows } = await db.query(
      `SELECT c.id AS compte_id, c.code, c.libelle, c.classe, c.nature,
              c.sens_normal, c.actif,
              coalesce(sum(l.debit),0) AS debit,
              coalesce(sum(l.credit),0) AS credit
         FROM compta_comptes c
         LEFT JOIN compta_lignes l ON l.compte_id = c.id
           AND ($2::int IS NULL OR EXISTS (
             SELECT 1 FROM compta_ecritures e WHERE e.id = l.ecriture_id
               AND extract(year FROM e.date_ecriture) = $2
               AND ($3::int IS NULL OR extract(month FROM e.date_ecriture) = $3)))
        WHERE c.church_id = $1
        GROUP BY c.id
        ORDER BY c.classe, c.code`,
      [churchId, annee ?? null, mois ?? null],
    );
    return rows.map((r) => {
      const debit = Number(r.debit);
      const credit = Number(r.credit);
      return {
        compte_id: r.compte_id as string,
        code: r.code as string,
        libelle: r.libelle as string,
        classe: r.classe as number,
        nature: r.nature as string,
        sens_normal: r.sens_normal as string,
        actif: r.actif as boolean,
        debit,
        credit,
        solde_debiteur: arrondirMontant(Math.max(debit - credit, 0)),
        solde_crediteur: arrondirMontant(Math.max(credit - debit, 0)),
      };
    });
  }

  app.get("/comptabilite-mondiale/balance", { preHandler: lecture }, async (req, reply) => {
    const parsed = anneeMoisQuery.safeParse(req.query);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const items = await chargerBalance(req.session.churchId, parsed.data.annee, parsed.data.mois);
    return reply.send({
      items,
      total_debit: arrondirMontant(items.reduce((s, l) => s + l.debit, 0)),
      total_credit: arrondirMontant(items.reduce((s, l) => s + l.credit, 0)),
    });
  });

  app.get("/comptabilite-mondiale/grand-livre", { preHandler: lecture }, async (req, reply) => {
    const parsed = anneeMoisQuery
      .extend({ compte_id: z.string().uuid() })
      .safeParse(req.query);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const { rows: comptes } = await db.query(
      `SELECT id, code, libelle, nature FROM compta_comptes
        WHERE id = $1 AND church_id = $2`,
      [parsed.data.compte_id, req.session.churchId],
    );
    if (comptes.length === 0) {
      return reply.code(404).send({ error: "not_found", message: "Compte introuvable." });
    }
    const { rows } = await db.query(
      `SELECT l.id, e.numero, e.date_ecriture, e.libelle, e.reference,
              l.debit, l.credit, l.libelle AS ligne_libelle
         FROM compta_lignes l
         JOIN compta_ecritures e ON e.id = l.ecriture_id
        WHERE l.compte_id = $1 AND l.church_id = $2
          AND ($3::int IS NULL OR extract(year FROM e.date_ecriture) = $3)
        ORDER BY e.date_ecriture, e.created_at, l.ordre
        LIMIT $4`,
      [parsed.data.compte_id, req.session.churchId, parsed.data.annee ?? null, parsed.data.limite],
    );
    const items = soldesProgressifs(
      rows.map((r) => ({ ...r, debit: Number(r.debit), credit: Number(r.credit) })),
    );
    return reply.send({ compte: comptes[0], items });
  });

  app.get("/comptabilite-mondiale/rapports", { preHandler: lecture }, async (req, reply) => {
    const parsed = anneeMoisQuery.safeParse(req.query);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const modele = await egliseModele(db, req.session.churchId);
    const balance = await chargerBalance(req.session.churchId, parsed.data.annee);
    const rapports = calculerRapports(balance);
    return reply.send({
      ...modele,
      annee: parsed.data.annee ?? null,
      ...rapports,
      balance,
      note:
        "Préparation depuis les écritures partie double. Dépôt officiel par l'église sur le portail de son pays, aucun taux inventé.",
    });
  });

  app.post("/comptabilite-mondiale/releves", { preHandler: ecriture }, async (req, reply) => {
    const parsed = releveSchema.safeParse(req.body);
    if (!parsed.success) return invalidInput(reply, parsed.error);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: comptes } = await client.query(
        `SELECT id, role FROM compta_comptes WHERE id = $1 AND church_id = $2`,
        [parsed.data.compte_id, req.session.churchId],
      );
      if (comptes.length === 0) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Compte introuvable." });
      }
      const modele = await egliseModele(client, req.session.churchId);
      const { rows } = await client.query(
        `INSERT INTO compta_releves
           (church_id, compte_id, libelle, date_debut, date_fin,
            solde_initial, solde_final, devise, cree_par)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
         RETURNING id, compte_id, libelle, date_debut, date_fin,
                   solde_initial, solde_final, devise`,
        [
          req.session.churchId,
          parsed.data.compte_id,
          parsed.data.libelle.trim(),
          parsed.data.date_debut,
          parsed.data.date_fin,
          parsed.data.solde_initial,
          parsed.data.solde_final,
          modele?.devise ?? "FCFA",
          req.session.userId,
        ],
      );
      for (const l of parsed.data.lignes) {
        await client.query(
          `INSERT INTO compta_releve_lignes
             (releve_id, church_id, date_ligne, libelle, montant, reference)
           VALUES ($1,$2,$3,$4,$5,$6)`,
          [
            rows[0].id,
            req.session.churchId,
            l.date_ligne,
            l.libelle.trim(),
            arrondirMontant(l.montant),
            l.reference ?? null,
          ],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.releve.cree",
        details: { releve_id: rows[0].id, lignes: parsed.data.lignes.length },
      });
      await client.query("COMMIT");
      return reply.code(201).send({ ...rows[0], lignes: parsed.data.lignes.length });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return erreurMetier(reply, e);
    } finally {
      client.release();
    }
  });

  app.get("/comptabilite-mondiale/releves", { preHandler: lecture }, async (req, reply) => {
    const { rows } = await db.query(
      `SELECT r.id, r.compte_id, c.code AS compte_code, c.libelle AS compte,
              r.libelle, r.date_debut, r.date_fin, r.solde_initial,
              r.solde_final, r.devise,
              (SELECT count(*)::int FROM compta_releve_lignes rl
                WHERE rl.releve_id = r.id) AS lignes,
              (SELECT count(*)::int FROM compta_releve_lignes rl
                WHERE rl.releve_id = r.id AND rl.statut = 'rapprochee') AS rapprochees,
              (SELECT count(*)::int FROM compta_releve_lignes rl
                WHERE rl.releve_id = r.id AND rl.statut = 'a_rapprocher') AS a_rapprocher
         FROM compta_releves r
         JOIN compta_comptes c ON c.id = r.compte_id
        WHERE r.church_id = $1
        ORDER BY r.date_fin DESC, r.created_at DESC`,
      [req.session.churchId],
    );
    return reply.send({
      items: rows.map((r) => ({
        ...r,
        solde_initial: Number(r.solde_initial),
        solde_final: Number(r.solde_final),
      })),
    });
  });

  app.get(
    "/comptabilite-mondiale/releves/:id",
    { preHandler: lecture },
    async (req, reply) => {
      const { rows: releves } = await db.query(
        `SELECT r.*, c.code AS compte_code, c.libelle AS compte
           FROM compta_releves r JOIN compta_comptes c ON c.id = r.compte_id
          WHERE r.id = $1 AND r.church_id = $2`,
        [(req.params as { id: string }).id, req.session.churchId],
      );
      if (releves.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Relevé introuvable." });
      }
      const releve = releves[0];
      const { rows: lignes } = await db.query(
        `SELECT id, date_ligne, libelle, montant, reference, statut, ligne_id
           FROM compta_releve_lignes WHERE releve_id = $1 AND church_id = $2
          ORDER BY date_ligne, created_at`,
        [releve.id, req.session.churchId],
      );
      const items = [];
      for (const l of lignes) {
        let suggestions: unknown[] = [];
        if (l.statut === "a_rapprocher") {
          const montant = Number(l.montant);
          const { rows: candidates } = await db.query(
            `SELECT l.id AS ligne_id, e.numero, e.date_ecriture, e.libelle,
                    l.debit, l.credit
               FROM compta_lignes l
               JOIN compta_ecritures e ON e.id = l.ecriture_id
              WHERE l.church_id = $1 AND l.compte_id = $2
                AND NOT EXISTS (
                  SELECT 1 FROM compta_releve_lignes rl WHERE rl.ligne_id = l.id)
                AND (($3 > 0 AND l.debit = $3 AND l.credit = 0)
                  OR ($3 < 0 AND l.credit = -$3 AND l.debit = 0))
                AND e.date_ecriture BETWEEN $4::date - 5 AND $4::date + 5
              ORDER BY abs(e.date_ecriture - $4::date), e.created_at
              LIMIT 5`,
            [req.session.churchId, releve.compte_id, montant, l.date_ligne],
          );
          suggestions = candidates.map((c) => ({
            ...c,
            debit: Number(c.debit),
            credit: Number(c.credit),
          }));
        }
        items.push({ ...l, montant: Number(l.montant), suggestions });
      }
      return reply.send({
        releve: {
          ...releve,
          solde_initial: Number(releve.solde_initial),
          solde_final: Number(releve.solde_final),
        },
        items,
      });
    },
  );

  app.post(
    "/comptabilite-mondiale/releve-lignes/:id/rapprocher",
    { preHandler: ecriture },
    async (req, reply) => {
      const parsed = z.object({ ligne_id: z.string().uuid() }).safeParse(req.body);
      if (!parsed.success) return invalidInput(reply, parsed.error);
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows: releveLignes } = await client.query(
          `SELECT rl.*, r.compte_id AS releve_compte_id
             FROM compta_releve_lignes rl
             JOIN compta_releves r ON r.id = rl.releve_id
            WHERE rl.id = $1 AND rl.church_id = $2 FOR UPDATE OF rl`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (releveLignes.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Ligne de relevé introuvable." });
        }
        const rl = releveLignes[0];
        if (rl.statut === "rapprochee") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "deja_rapprochee",
            message: "Ligne déjà rapprochée, doublon refusé.",
          });
        }
        const { rows: lignes } = await client.query(
          `SELECT * FROM compta_lignes WHERE id = $1 AND church_id = $2`,
          [parsed.data.ligne_id, req.session.churchId],
        );
        if (lignes.length === 0 || lignes[0].compte_id !== rl.releve_compte_id) {
          await client.query("ROLLBACK");
          return reply.code(400).send({
            error: "ligne_incompatible",
            message: "Ligne journal introuvable ou autre compte que le relevé.",
          });
        }
        if (
          !montantRapprochable(
            Number(rl.montant),
            Number(lignes[0].debit),
            Number(lignes[0].credit),
          )
        ) {
          await client.query("ROLLBACK");
          return reply.code(400).send({
            error: "montant_incompatible",
            message: "Montant relevé différent du débit ou crédit journal.",
          });
        }
        const { rows } = await client.query(
          `UPDATE compta_releve_lignes
              SET statut = 'rapprochee', ligne_id = $3,
                  rapproche_par = $4, rapproche_le = now()
            WHERE id = $1 AND church_id = $2
            RETURNING id, statut, ligne_id, rapproche_le`,
          [rl.id, req.session.churchId, parsed.data.ligne_id, req.session.userId],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "comptabilite.releve_ligne.rapprochee",
          details: { releve_ligne_id: rl.id, ligne_id: parsed.data.ligne_id },
        });
        await client.query("COMMIT");
        return reply.send(rows[0]);
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return erreurMetier(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/comptabilite-mondiale/releve-lignes/:id/statut",
    { preHandler: ecriture },
    async (req, reply) => {
      const parsed = z
        .object({ statut: z.enum(["a_rapprocher", "ignoree"]) })
        .safeParse(req.body);
      if (!parsed.success) return invalidInput(reply, parsed.error);
      const { rows } = await db.query(
        `UPDATE compta_releve_lignes
            SET statut = $3,
                ligne_id = CASE WHEN $3 = 'a_rapprocher' THEN NULL ELSE ligne_id END,
                rapproche_par = CASE WHEN $3 = 'a_rapprocher' THEN NULL ELSE rapproche_par END,
                rapproche_le = CASE WHEN $3 = 'a_rapprocher' THEN NULL ELSE rapproche_le END
          WHERE id = $1 AND church_id = $2
            AND (statut = 'a_rapprocher' OR $3 = 'a_rapprocher')
          RETURNING id, statut, ligne_id`,
        [(req.params as { id: string }).id, req.session.churchId, parsed.data.statut],
      );
      if (rows.length === 0) {
        return reply.code(409).send({
          error: "transition_refusee",
          message: "Ligne introuvable ou transition refusée, dérapprocher avant ignorer.",
        });
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "comptabilite.releve_ligne.statut",
        details: { releve_ligne_id: rows[0].id, statut: rows[0].statut },
      });
      return reply.send(rows[0]);
    },
  );
}
