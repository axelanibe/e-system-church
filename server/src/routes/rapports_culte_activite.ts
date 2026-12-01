import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Rapports de culte / d’activité (tranche T3, maquette admin ESC) :
 * section SÉPARÉE de la programmation des cultes et des activités.
 * Un rapport lie un compte rendu rédigé par l’administrateur à un
 * culte passé ou à une activité passée. Écriture réservée à
 * l’admin de l’église, lecture admin de l’église.
 *
 * Les chiffres sont calculés À LA LECTURE, jamais stockés (règle
 * d’or read-heavy) :
 * - culte : présences pointées (`presences`, culte_id, statut
 *   'present') et confirmations « Je serai présent » (`culte_rsvp`) ;
 * - activité : participations confirmées (`activite_rsvp`) ; pas de
 *   pointage pour les activités, `presences` vaut null ;
 * - contributions : la table `contributions` n’a AUCUN lien avec un
 *   culte ou une activité, seulement `created_at`. On prend donc les
 *   contributions confirmées (dîme, offrande, don) enregistrées le
 *   JOUR de l’événement, et la réponse l’indique clairement
 *   (`contributions_note`). Rien n’est inventé.
 */

const ADMIN = ["admin_eglise"] as const;

const uuid = z.string().uuid();

const createSchema = z
  .object({
    type: z.enum(["culte", "activite"]),
    culte_id: uuid.optional(),
    activite_id: uuid.optional(),
    compte_rendu: z.string().min(1).max(10000),
    signataire: z.string().max(200).optional(),
  })
  .superRefine((data, ctx) => {
    const ok =
      (data.type === "culte" && data.culte_id && !data.activite_id) ||
      (data.type === "activite" && data.activite_id && !data.culte_id);
    if (!ok) {
      ctx.addIssue({
        code: "custom",
        message:
          "Un rapport de culte lie un culte, un rapport d’activité lie une activité, et rien d’autre.",
      });
    }
  });

const updateSchema = z.object({
  compte_rendu: z.string().min(1).max(10000).optional(),
  signataire: z.string().max(200).nullable().optional(),
});

const listQuerySchema = z.object({
  type: z.enum(["culte", "activite"]).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(50),
  offset: z.coerce.number().int().min(0).default(0),
});

interface Chiffres {
  /** Présences pointées ; null pour une activité (pas de pointage). */
  presences: number | null;
  /** Confirmations « Je serai présent » (culte_rsvp / activite_rsvp). */
  confirmations: number;
  contributions_nombre: number;
  contributions_total_fcfa: number;
  contributions_note: string;
}

const CONTRIBUTIONS_NOTE =
  "Contributions enregistrées le jour de l’événement ; " +
  "elles ne sont pas rattachées à ce culte ou à cette activité en base.";

/** Chiffres d’un événement, calculés à la lecture, jamais stockés. */
async function chiffres(
  db: Pool,
  churchId: string,
  type: string,
  culteId: string | null,
  activiteId: string | null,
  dateHeure: string,
): Promise<Chiffres> {
  let presences: number | null = null;
  let confirmations = 0;
  if (type === "culte" && culteId) {
    const { rows } = await db.query(
      `SELECT count(*)::int AS n FROM presences
        WHERE church_id = $1 AND culte_id = $2 AND statut = 'present'`,
      [churchId, culteId],
    );
    presences = rows[0].n;
    const { rows: rsvp } = await db.query(
      `SELECT count(*)::int AS n FROM culte_rsvp
        WHERE church_id = $1 AND culte_id = $2`,
      [churchId, culteId],
    );
    confirmations = rsvp[0].n;
  } else if (type === "activite" && activiteId) {
    const { rows: rsvp } = await db.query(
      `SELECT count(*)::int AS n FROM activite_rsvp
        WHERE church_id = $1 AND activite_id = $2`,
      [churchId, activiteId],
    );
    confirmations = rsvp[0].n;
  }
  const { rows: contributions } = await db.query(
    `SELECT count(*)::int AS nombre,
            coalesce(sum(amount_fcfa), 0)::int AS total
       FROM contributions
      WHERE church_id = $1 AND status = 'confirme'
        AND type IN ('dime', 'offrande', 'don')
        AND created_at >= date_trunc('day', $2::timestamptz)
        AND created_at < date_trunc('day', $2::timestamptz) + interval '1 day'`,
    [churchId, dateHeure],
  );
  return {
    presences,
    confirmations,
    contributions_nombre: contributions[0].nombre,
    contributions_total_fcfa: contributions[0].total,
    contributions_note: CONTRIBUTIONS_NOTE,
  };
}

/** Ligne enrichie : événement lié + chiffres calculés à la lecture. */
async function enrichir(db: Pool, churchId: string, row: Record<string, unknown>) {
  const type = row.type as string;
  let evenement: Record<string, unknown> | null = null;
  if (type === "culte" && row.culte_id) {
    const { rows } = await db.query(
      `SELECT id, titre, date_heure, lieu FROM cultes
        WHERE id = $1 AND church_id = $2`,
      [row.culte_id, churchId],
    );
    evenement = rows[0] ?? null;
  } else if (type === "activite" && row.activite_id) {
    const { rows } = await db.query(
      `SELECT id, titre, date_heure, lieu FROM activites
        WHERE id = $1 AND church_id = $2`,
      [row.activite_id, churchId],
    );
    evenement = rows[0] ?? null;
  }
  const dateHeure = (evenement?.date_heure as string | undefined) ?? null;
  return {
    ...row,
    evenement,
    chiffres: dateHeure
      ? await chiffres(
          db,
          churchId,
          type,
          row.culte_id as string | null,
          row.activite_id as string | null,
          dateHeure,
        )
      : null,
  };
}

export function registerRapportsCulteActiviteRoutes(app: FastifyInstance, db: Pool) {
  const lecture = [requireAuth(db), requireRole(...ADMIN)];
  const ecriture = [requireAuth(db), requireRole(...ADMIN)];

  // -- Liste ---------------------------------------------------------------
  app.get("/rapports-culte-activite", { preHandler: lecture }, async (req, reply) => {
    const parsed = listQuerySchema.safeParse(req.query);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Paramètres invalides.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const { type, limit, offset } = parsed.data;
    try {
      const conditions = ["church_id = $1"];
      const values: unknown[] = [req.session.churchId];
      if (type) {
        values.push(type);
        conditions.push(`type = $${values.length}`);
      }
      const where = `WHERE ${conditions.join(" AND ")}`;
      const total = await db.query(
        `SELECT count(*)::int AS n FROM rapports_culte_activite ${where}`,
        values,
      );
      const { rows } = await db.query(
        `SELECT * FROM rapports_culte_activite ${where}
          ORDER BY created_at DESC
          LIMIT $${values.length + 1} OFFSET $${values.length + 2}`,
        [...values, limit, offset],
      );
      const items = [];
      for (const row of rows) items.push(await enrichir(db, req.session.churchId, row));
      return reply.send({ total: total.rows[0].n, items });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Lecture d’un rapport --------------------------------------------------
  app.get("/rapports-culte-activite/:id", { preHandler: lecture }, async (req, reply) => {
    try {
      const id = (req.params as { id: string }).id;
      const { rows } = await db.query(
        `SELECT * FROM rapports_culte_activite
          WHERE id = $1 AND church_id = $2`,
        [id, req.session.churchId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Rapport introuvable." });
      }
      return reply.send(await enrichir(db, req.session.churchId, rows[0]));
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Création --------------------------------------------------------------
  app.post("/rapports-culte-activite", { preHandler: ecriture }, async (req, reply) => {
    const parsed = createSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Données invalides.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const data = parsed.data;
    try {
      // L’événement lié doit exister dans mon église et être déjà passé.
      const table = data.type === "culte" ? "cultes" : "activites";
      const eventId = data.type === "culte" ? data.culte_id : data.activite_id;
      const { rows: events } = await db.query(
        `SELECT id, date_heure FROM ${table} WHERE id = $1 AND church_id = $2`,
        [eventId, req.session.churchId],
      );
      if (events.length === 0) {
        return reply.code(400).send({
          error: "invalid_reference",
          message:
            data.type === "culte"
              ? "Culte introuvable dans votre église."
              : "Activité introuvable dans votre église.",
        });
      }
      if (new Date(events[0].date_heure as string).getTime() > Date.now()) {
        return reply.code(400).send({
          error: "invalid_reference",
          message: "Le rapport ne porte que sur un culte ou une activité déjà passé.",
        });
      }
      const { rows } = await db.query(
        `INSERT INTO rapports_culte_activite
           (church_id, type, culte_id, activite_id, compte_rendu, signataire, created_by)
         VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
        [
          req.session.churchId,
          data.type,
          data.culte_id ?? null,
          data.activite_id ?? null,
          data.compte_rendu,
          data.signataire ?? null,
          req.session.userId,
        ],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "rapport_culte_activite.cree",
        details: { id: rows[0].id, type: data.type },
      });
      return reply.code(201).send(await enrichir(db, req.session.churchId, rows[0]));
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Mise à jour (compte rendu et signataire seulement : le type et
  //    l’événement lié sont figés) -------------------------------------------
  app.patch("/rapports-culte-activite/:id", { preHandler: ecriture }, async (req, reply) => {
    const parsed = updateSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Données invalides.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const data = parsed.data as Record<string, unknown>;
    const keys = ["compte_rendu", "signataire"].filter((c) => data[c] !== undefined);
    if (keys.length === 0) {
      return reply.code(400).send({ error: "invalid_input", message: "Rien à modifier." });
    }
    try {
      const sets = keys.map((c, i) => `${c} = $${i + 3}`).join(", ");
      const values: unknown[] = [
        (req.params as { id: string }).id,
        req.session.churchId,
        ...keys.map((c) => data[c]),
      ];
      const { rows } = await db.query(
        `UPDATE rapports_culte_activite SET ${sets}
          WHERE id = $1 AND church_id = $2 RETURNING *`,
        values,
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Rapport introuvable." });
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "rapport_culte_activite.modifie",
        details: { id: rows[0].id },
      });
      return reply.send(await enrichir(db, req.session.churchId, rows[0]));
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Suppression -------------------------------------------------------------
  app.delete("/rapports-culte-activite/:id", { preHandler: ecriture }, async (req, reply) => {
    try {
      const id = (req.params as { id: string }).id;
      const { rows } = await db.query(
        `DELETE FROM rapports_culte_activite
          WHERE id = $1 AND church_id = $2 RETURNING id`,
        [id, req.session.churchId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Rapport introuvable." });
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "rapport_culte_activite.supprime",
        details: { id: rows[0].id },
      });
      return reply.send({ ok: true, id: rows[0].id });
    } catch (e) {
      return dbError(reply, e);
    }
  });
}
