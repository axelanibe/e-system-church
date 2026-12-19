import { randomUUID } from "node:crypto";
import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Certificats templates du logiciel ordinateur, migration 098.
 * Porte unique Documents et actes côté bureau.
 * Modèles par église, défaut par usage, génération compte ou
 * manuel, lot promotion, registre numéroté, QR vérification.
 * Périmètre église strict, audit auteur, aucune donnée réelle
 * dans les tests. Vérification publique minimale par numéro.
 */

const USAGES = ["bapteme", "anniversaire", "mariage", "diplome", "promotion"] as const;
const STATUTS = ["emis", "imprime", "remis", "archive", "revoque"] as const;
const LECTURE = ["admin_eglise", "responsable_culte", "tresorier"] as const;
const ECRITURE = ["admin_eglise", "responsable_culte"] as const;
const uuid = z.string().uuid();
const objet = z.record(z.string(), z.unknown());

const modeleSchema = z.object({
  usage: z.enum(USAGES),
  nom: z.string().trim().min(1).max(200),
  template: z.string().trim().min(1).max(80).optional(),
  template_key: z.string().trim().min(1).max(80).optional(),
  configuration: objet.default({}),
  defaut_usage: z.enum(USAGES).nullable().optional(),
  par_defaut: z.boolean().optional(),
});
const modelePatchSchema = modeleSchema.partial().extend({
  configuration: objet.optional(),
});
const beneficiaireSchema = z.object({
  member_id: uuid.nullable().optional(),
  nom: z.string().trim().min(1).max(300).optional(),
  matricule: z.string().trim().max(100).optional(),
  source: z.enum(["compte", "manuel", "promotion"]).optional(),
  promotion: z.string().trim().max(300).optional(),
  complement: z.string().trim().max(1000).optional(),
  date_evenement: z.string().trim().max(30).optional(),
  variables: objet.optional(),
});
const genererSchema = z.object({
  usage: z.enum(USAGES),
  template: z.string().trim().min(1).max(80).optional(),
  modele_id: uuid.nullable().optional(),
  configuration: objet.default({}),
  date_emission: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  promotion: z.string().trim().max(300).optional(),
  beneficiaires: z.array(beneficiaireSchema).min(1).max(500).optional(),
  destinataires: z.array(beneficiaireSchema).min(1).max(500).optional(),
});
const listeSchema = z.object({
  usage: z.enum(USAGES).optional(),
  statut: z.enum(STATUTS).optional(),
  q: z.string().trim().max(200).optional(),
  recherche: z.string().trim().max(200).optional(),
});

function invalide(reply: any, message: string, error: z.ZodError) {
  return reply.code(400).send({
    error: "invalid_input",
    message,
    details: error.issues.map((i) => i.message),
  });
}

async function poserDefaut(
  client: PoolClient,
  churchId: string,
  modeleId: string,
  defautUsage: string | null | undefined,
) {
  if (!defautUsage) return;
  await client.query(
    `UPDATE certificats_modeles SET defaut_usage = NULL, updated_at = now()
      WHERE church_id = $1 AND defaut_usage = $2 AND id <> $3`,
    [churchId, defautUsage, modeleId],
  );
}

export function registerCertificatsRoutes(app: FastifyInstance, db: Pool) {
  app.get(
    "/certificats/modeles",
    { preHandler: [requireAuth(db), requireRole(...LECTURE)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, usage, nom, template, configuration, defaut_usage,
                  created_at, updated_at
             FROM certificats_modeles
            WHERE church_id = $1
            ORDER BY usage, updated_at DESC`,
          [req.session.churchId],
        );
        return reply.send({ items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/certificats/modeles",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)] },
    async (req, reply) => {
      const parsed = modeleSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Modèle invalide.", parsed.error);
      const d = parsed.data;
      const template = d.template ?? d.template_key;
      if (!template) {
        return reply.code(400).send({ error: "invalid_input", message: "Template requis." });
      }
      const defautUsage = d.defaut_usage ?? (d.par_defaut ? d.usage : null);
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `INSERT INTO certificats_modeles
             (church_id, usage, nom, template, configuration, defaut_usage, created_by)
           VALUES ($1,$2,$3,$4,$5,$6,$7)
           RETURNING id, usage, nom, template, configuration, defaut_usage, created_at, updated_at`,
          [
            req.session.churchId,
            d.usage,
            d.nom,
            template,
            JSON.stringify(d.configuration),
            defautUsage,
            req.session.userId,
          ],
        );
        await poserDefaut(client, req.session.churchId, rows[0].id, defautUsage);
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.modele.cree",
          details: { modele_id: rows[0].id, usage: d.usage, template },
        });
        await client.query("COMMIT");
        return reply.code(201).send(rows[0]);
      } catch (e) {
        await client.query("ROLLBACK");
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.patch(
    "/certificats/modeles/:id",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
      }
      const parsed = modelePatchSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Modèle invalide.", parsed.error);
      const d = parsed.data;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const actuel = await client.query(
          `SELECT * FROM certificats_modeles WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [id, req.session.churchId],
        );
        if (actuel.rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
        }
        const a = actuel.rows[0];
        const usage = d.usage ?? a.usage;
        const defautUsage =
          d.defaut_usage !== undefined
            ? d.defaut_usage
            : d.par_defaut !== undefined
              ? d.par_defaut
                ? usage
                : null
              : a.defaut_usage;
        const { rows } = await client.query(
          `UPDATE certificats_modeles
              SET usage = $3, nom = $4, template = $5, configuration = $6,
                  defaut_usage = $7, updated_at = now()
            WHERE id = $1 AND church_id = $2
            RETURNING id, usage, nom, template, configuration, defaut_usage, created_at, updated_at`,
          [
            id,
            req.session.churchId,
            usage,
            d.nom ?? a.nom,
            d.template ?? d.template_key ?? a.template,
            JSON.stringify(d.configuration ?? a.configuration ?? {}),
            defautUsage,
          ],
        );
        await poserDefaut(client, req.session.churchId, id, defautUsage);
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.modele.modifie",
          details: { modele_id: id, usage },
        });
        await client.query("COMMIT");
        return reply.send(rows[0]);
      } catch (e) {
        await client.query("ROLLBACK");
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.delete(
    "/certificats/modeles/:id",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
      }
      try {
        const { rowCount } = await db.query(
          `DELETE FROM certificats_modeles WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (!rowCount) {
          return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.modele.supprime",
          details: { modele_id: id },
        });
        return reply.send({ ok: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/certificats",
    { preHandler: [requireAuth(db), requireRole(...LECTURE)] },
    async (req, reply) => {
      const parsed = listeSchema.safeParse(req.query);
      if (!parsed.success) return invalide(reply, "Filtres invalides.", parsed.error);
      const d = parsed.data;
      const recherche = d.q ?? d.recherche ?? null;
      try {
        const { rows } = await db.query(
          `SELECT id, modele_id, member_id, lot_id, usage, template, numero,
                  nom, source, promotion, statut, date_emission, contenu,
                  created_at, updated_at
             FROM certificats_registre
            WHERE church_id = $1
              AND ($2::text IS NULL OR usage = $2)
              AND ($3::text IS NULL OR statut = $3)
              AND ($4::text IS NULL OR nom ILIKE '%' || $4 || '%'
                   OR numero ILIKE '%' || $4 || '%')
            ORDER BY created_at DESC
            LIMIT 1000`,
          [req.session.churchId, d.usage ?? null, d.statut ?? null, recherche],
        );
        return reply.send({ items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/certificats/generer",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)] },
    async (req, reply) => {
      const parsed = genererSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Génération invalide.", parsed.error);
      const d = parsed.data;
      const beneficiaires = d.beneficiaires ?? d.destinataires ?? [];
      if (beneficiaires.length === 0) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Au moins un bénéficiaire requis.",
        });
      }
      const dateEmission = d.date_emission ?? new Date().toISOString().slice(0, 10);
      const annee = Number(dateEmission.slice(0, 4));
      const lotId = randomUUID();
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
          `certificats:${req.session.churchId}:${annee}`,
        ]);
        const eglise = await client.query(
          `SELECT name, code, logo_url, city FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        if (eglise.rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
        }
        let modele: any = null;
        if (d.modele_id) {
          const r = await client.query(
            `SELECT * FROM certificats_modeles WHERE id = $1 AND church_id = $2`,
            [d.modele_id, req.session.churchId],
          );
          if (r.rows.length === 0) {
            await client.query("ROLLBACK");
            return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
          }
          modele = r.rows[0];
        }
        const template = d.template ?? modele?.template;
        if (!template) {
          await client.query("ROLLBACK");
          return reply.code(400).send({ error: "invalid_input", message: "Template requis." });
        }
        const configuration = {
          ...(modele?.configuration ?? {}),
          ...d.configuration,
        };
        const seq = await client.query(
          `SELECT coalesce(max(CAST(substr(numero, 11) AS int)), 0)::int AS n
             FROM certificats_registre
            WHERE church_id = $1 AND numero LIKE $2`,
          [req.session.churchId, `CERT-${annee}-%`],
        );
        let prochain = Number(seq.rows[0].n) + 1;
        const crees: any[] = [];
        for (const b of beneficiaires) {
          let nom = b.nom?.trim() ?? "";
          let matricule = b.matricule ?? null;
          if (b.member_id) {
            const membre = await client.query(
              `SELECT full_name, matricule FROM members
                WHERE id = $1 AND church_id = $2`,
              [b.member_id, req.session.churchId],
            );
            if (membre.rows.length === 0) {
              await client.query("ROLLBACK");
              return reply.code(404).send({
                error: "not_found",
                message: "Membre introuvable dans cette église.",
              });
            }
            nom = membre.rows[0].full_name;
            matricule = membre.rows[0].matricule;
          }
          if (!nom) {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Nom bénéficiaire requis.",
            });
          }
          const numero = `CERT-${annee}-${String(prochain++).padStart(4, "0")}`;
          const source = b.source ?? (b.member_id ? "compte" : "manuel");
          const promotion = b.promotion ?? d.promotion ?? null;
          const contenu = {
            usage: d.usage,
            template,
            configuration,
            beneficiaire: {
              nom,
              member_id: b.member_id ?? null,
              matricule,
              source,
              promotion,
              complement: b.complement ?? null,
              date_evenement: b.date_evenement ?? null,
              variables: b.variables ?? {},
            },
            eglise: {
              nom: eglise.rows[0].name,
              code: eglise.rows[0].code,
              logo_url: eglise.rows[0].logo_url,
              ville: eglise.rows[0].city,
            },
            date_emission: dateEmission,
            numero,
          };
          const ins = await client.query(
            `INSERT INTO certificats_registre
               (church_id, modele_id, member_id, lot_id, usage, template,
                numero, nom, source, promotion, statut, date_emission,
                contenu, created_by)
             VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,'emis',$11,$12,$13)
             RETURNING id, modele_id, member_id, lot_id, usage, template,
                       numero, nom, source, promotion, statut,
                       date_emission, contenu, created_at, updated_at`,
            [
              req.session.churchId,
              d.modele_id ?? null,
              b.member_id ?? null,
              lotId,
              d.usage,
              template,
              numero,
              nom,
              source,
              promotion,
              dateEmission,
              JSON.stringify(contenu),
              req.session.userId,
            ],
          );
          crees.push(ins.rows[0]);
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.lot.genere",
          details: {
            lot_id: lotId,
            usage: d.usage,
            template,
            nombre: crees.length,
            numeros: crees.map((c) => c.numero),
          },
        });
        await client.query("COMMIT");
        return reply.code(201).send({ lot_id: lotId, items: crees, certificats: crees });
      } catch (e) {
        await client.query("ROLLBACK");
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.patch(
    "/certificats/:id",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      const parsed = z.object({ statut: z.enum(STATUTS) }).safeParse(req.body);
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
      }
      if (!parsed.success) return invalide(reply, "Statut invalide.", parsed.error);
      try {
        const { rows } = await db.query(
          `UPDATE certificats_registre
              SET statut = $3, updated_at = now()
            WHERE id = $1 AND church_id = $2
            RETURNING id, modele_id, member_id, lot_id, usage, template,
                      numero, nom, source, promotion, statut,
                      date_emission, contenu, created_at, updated_at`,
          [id, req.session.churchId, parsed.data.statut],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.statut",
          details: { certificat_id: id, numero: rows[0].numero, statut: parsed.data.statut },
        });
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get("/certificats/verification/:numero", async (req, reply) => {
    const numero = (req.params as { numero: string }).numero.trim().toUpperCase();
    if (!/^CERT-\d{4}-\d{4,}$/.test(numero)) {
      return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
    }
    try {
      const { rows } = await db.query(
        `SELECT r.numero, r.nom, r.usage, r.statut, r.date_emission,
                c.name AS eglise
           FROM certificats_registre r
           JOIN churches c ON c.id = r.church_id
          WHERE r.numero = $1
          ORDER BY r.created_at DESC
          LIMIT 1`,
        [numero],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
      }
      return reply.send({ valide: rows[0].statut !== "revoque", ...rows[0] });
    } catch (e) {
      return dbError(reply, e);
    }
  });
}
