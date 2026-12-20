import { createHash, randomUUID } from "node:crypto";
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
const TEMPLATES = [
  "royal", "vague", "minimal", "arche", "geometrique", "sceau_central",
  "lignes", "cercles", "bande", "cadre_epais", "laurier", "horizon",
] as const;
function objetBorne(maxOctets: number) {
  return z.record(z.string(), z.unknown()).superRefine((v, ctx) => {
    const texte = JSON.stringify(v);
    if (texte.length > maxOctets) {
      ctx.addIssue({ code: "custom", message: "Configuration trop volumineuse." });
    }
    let cles = 0;
    const visiter = (x: unknown, profondeur: number): boolean => {
      if (profondeur > 8) return false;
      if (Array.isArray(x)) return x.every((y) => visiter(y, profondeur + 1));
      if (x && typeof x === "object") {
        const entrees = Object.entries(x as Record<string, unknown>);
        cles += entrees.length;
        return cles <= 300 && entrees.every(([, y]) => visiter(y, profondeur + 1));
      }
      return typeof x !== "string" || x.length <= maxOctets;
    };
    if (!visiter(v, 0)) {
      ctx.addIssue({ code: "custom", message: "Configuration trop profonde ou trop riche." });
    }
  });
}
const objet = objetBorne(4_000_000);
const variablesSchema = objetBorne(50_000);

const modeleSchema = z.object({
  usage: z.enum(USAGES),
  nom: z.string().trim().min(1).max(200),
  template: z.enum(TEMPLATES).optional(),
  template_key: z.enum(TEMPLATES).optional(),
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
  variables: variablesSchema.optional(),
});
const genererSchema = z.object({
  usage: z.enum(USAGES),
  template: z.enum(TEMPLATES).optional(),
  modele_id: uuid.nullable().optional(),
  configuration: objet.default({}),
  date_emission: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine((v) => {
    const d = new Date(`${v}T00:00:00Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === v &&
      d.getUTCFullYear() >= 1900 && d.getUTCFullYear() <= 2200;
  }, "Date impossible.").optional(),
  promotion: z.string().trim().max(300).optional(),
  beneficiaires: z.array(beneficiaireSchema).min(1).max(500).optional(),
  destinataires: z.array(beneficiaireSchema).min(1).max(500).optional(),
  cle_idempotence: z.string().trim().min(8).max(128).optional(),
});
const listeSchema = z.object({
  usage: z.enum(USAGES).optional(),
  statut: z.enum(STATUTS).optional(),
  q: z.string().trim().max(200).optional(),
  recherche: z.string().trim().max(200).optional(),
  limite: z.coerce.number().int().min(1).max(200).default(200),
});

function invalide(reply: any, message: string, error: z.ZodError) {
  return reply.code(400).send({
    error: "invalid_input",
    message,
    details: error.issues.map((i) => i.message),
  });
}

async function retirerAncienDefaut(
  client: PoolClient,
  churchId: string,
  defautUsage: string | null | undefined,
  saufId?: string,
) {
  if (!defautUsage) return;
  await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
    `certificat-defaut:${churchId}:${defautUsage}`,
  ]);
  await client.query(
    `UPDATE certificats_modeles SET defaut_usage = NULL, updated_at = now()
      WHERE church_id = $1 AND defaut_usage = $2
        AND ($3::uuid IS NULL OR id <> $3)`,
    [churchId, defautUsage, saufId ?? null],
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
            ORDER BY usage, updated_at DESC LIMIT 200`,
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
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)], bodyLimit: 5_000_000 },
    async (req, reply) => {
      const parsed = modeleSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Modèle invalide.", parsed.error);
      const d = parsed.data;
      const template = d.template ?? d.template_key;
      if (!template) {
        return reply.code(400).send({ error: "invalid_input", message: "Template requis." });
      }
      const defautUsage = d.defaut_usage ?? (d.par_defaut ? d.usage : null);
      if (defautUsage && defautUsage !== d.usage) {
        return reply.code(400).send({ error: "invalid_input", message: "Défaut différent de l’usage." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        await retirerAncienDefaut(client, req.session.churchId, defautUsage);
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
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)], bodyLimit: 5_000_000 },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
      }
      const parsed = modelePatchSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Modèle invalide.", parsed.error);
      const d = parsed.data;
      if (Object.keys(d).length === 0) {
        return reply.code(400).send({ error: "invalid_input", message: "Aucune modification." });
      }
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
        if (defautUsage && defautUsage !== usage) {
          await client.query("ROLLBACK");
          return reply.code(400).send({ error: "invalid_input", message: "Défaut différent de l’usage." });
        }
        await retirerAncienDefaut(client, req.session.churchId, defautUsage, id);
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
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rowCount } = await client.query(
          `DELETE FROM certificats_modeles WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (!rowCount) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Modèle introuvable." });
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.modele.supprime",
          details: { modele_id: id },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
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
      const brut = d.q ?? d.recherche ?? null;
      const recherche = brut?.replace(/[\\%_]/g, (c) => `\\${c}`) ?? null;
      try {
        const { rows } = await db.query(
          `SELECT id, modele_id, member_id, lot_id, usage, template, numero,
                  nom, source, promotion, statut, date_emission, contenu, jeton_verification,
                  created_at, updated_at
             FROM certificats_registre
            WHERE church_id = $1
              AND ($2::text IS NULL OR usage = $2)
              AND ($3::text IS NULL OR statut = $3)
              AND ($4::text IS NULL OR nom ILIKE '%' || $4 || '%' ESCAPE '\\'
                   OR numero ILIKE '%' || $4 || '%' ESCAPE '\\')
            ORDER BY created_at DESC
            LIMIT $5`,
          [req.session.churchId, d.usage ?? null, d.statut ?? null, recherche, d.limite],
        );
        return reply.send({ items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/certificats/generer",
    { preHandler: [requireAuth(db), requireRole(...ECRITURE)], bodyLimit: 5_000_000 },
    async (req, reply) => {
      const parsed = genererSchema.safeParse(req.body);
      if (!parsed.success) return invalide(reply, "Génération invalide.", parsed.error);
      const d = parsed.data;
      if (d.beneficiaires && d.destinataires) {
        return reply.code(400).send({ error: "invalid_input", message: "Une seule liste de bénéficiaires." });
      }
      const beneficiaires = d.beneficiaires ?? d.destinataires ?? [];
      const vus = new Set<string>();
      for (const b of beneficiaires) {
        const cle = b.member_id ?? `nom:${(b.nom ?? "").trim().toLocaleLowerCase("fr")}`;
        if (!b.member_id && !b.nom?.trim()) continue;
        if (vus.has(cle)) {
          return reply.code(400).send({ error: "invalid_input", message: "Bénéficiaire en double dans le lot." });
        }
        vus.add(cle);
        const source = b.source ?? (b.member_id ? "compte" : "manuel");
        if ((source === "compte" && !b.member_id) || (source === "manuel" && b.member_id) ||
            (source === "promotion" && !(b.promotion ?? d.promotion))) {
          return reply.code(400).send({ error: "invalid_input", message: "Source bénéficiaire incohérente." });
        }
      }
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
        const empreinte = createHash("sha256")
          .update(JSON.stringify({ ...d, cle_idempotence: undefined }))
          .digest("hex");
        if (d.cle_idempotence) {
          await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
            `certificat-idempotence:${req.session.churchId}:${d.cle_idempotence}`,
          ]);
          const deja = await client.query(
            `SELECT empreinte, reponse FROM certificats_idempotence
              WHERE church_id = $1 AND cle = $2`,
            [req.session.churchId, d.cle_idempotence],
          );
          if (deja.rows.length > 0) {
            await client.query("ROLLBACK");
            if (deja.rows[0].empreinte !== empreinte) {
              return reply.code(409).send({ error: "idempotence_conflict", message: "Clé déjà utilisée pour un autre lot." });
            }
            return reply.code(201).send(deja.rows[0].reponse);
          }
        }
        await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
          `certificats-global:${annee}`,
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
          if (modele.usage !== d.usage) {
            await client.query("ROLLBACK");
            return reply.code(400).send({ error: "invalid_input", message: "Modèle d’un autre usage." });
          }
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
        if (JSON.stringify(configuration).length > 4_000_000) {
          await client.query("ROLLBACK");
          return reply.code(400).send({ error: "invalid_input", message: "Configuration trop volumineuse." });
        }
        const seq = await client.query(
          `SELECT coalesce(max(CAST(substr(numero, 11) AS int)), 0)::int AS n
             FROM certificats_registre
            WHERE numero LIKE $1`,
          [`CERT-${annee}-%`],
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
                       date_emission, contenu, jeton_verification, created_at, updated_at`,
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
        const reponse = { lot_id: lotId, items: crees, certificats: crees };
        if (d.cle_idempotence) {
          await client.query(
            `INSERT INTO certificats_idempotence (church_id, cle, empreinte, reponse)
             VALUES ($1,$2,$3,$4)`,
            [req.session.churchId, d.cle_idempotence, empreinte, JSON.stringify(reponse)],
          );
        }
        await client.query("COMMIT");
        return reply.code(201).send(reponse);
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
      const transitions: Record<string, string[]> = {
        emis: ["imprime", "remis", "archive", "revoque"],
        imprime: ["remis", "archive", "revoque"],
        remis: ["archive", "revoque"],
        archive: ["revoque"],
        revoque: [],
      };
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const actuel = await client.query(
          `SELECT statut FROM certificats_registre WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [id, req.session.churchId],
        );
        if (actuel.rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
        }
        if (actuel.rows[0].statut !== parsed.data.statut &&
            !transitions[actuel.rows[0].statut]?.includes(parsed.data.statut)) {
          await client.query("ROLLBACK");
          return reply.code(409).send({ error: "transition_refusee", message: "Changement de statut refusé." });
        }
        const { rows } = await client.query(
          `UPDATE certificats_registre
              SET statut = $3, updated_at = now()
            WHERE id = $1 AND church_id = $2
            RETURNING id, modele_id, member_id, lot_id, usage, template,
                      numero, nom, source, promotion, statut,
                      date_emission, contenu, jeton_verification, created_at, updated_at`,
          [id, req.session.churchId, parsed.data.statut],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "certificat.statut",
          details: { certificat_id: id, numero: rows[0].numero, statut: parsed.data.statut },
        });
        await client.query("COMMIT");
        return reply.send(rows[0]);
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  const verificationHits = new Map<string, { n: number; debut: number }>();
  app.get("/certificats/verification/:numero", async (req, reply) => {
    const ip = req.ip || "inconnu";
    const maintenant = Date.now();
    const hit = verificationHits.get(ip);
    if (!hit || maintenant - hit.debut > 60_000) {
      verificationHits.set(ip, { n: 1, debut: maintenant });
    } else if (++hit.n > 30) {
      return reply.code(429).send({ error: "rate_limited", message: "Trop de vérifications." });
    }
    const jeton = (req.params as { numero: string }).numero.trim();
    if (!uuid.safeParse(jeton).success) {
      return reply.code(404).send({ error: "not_found", message: "Certificat introuvable." });
    }
    try {
      const { rows } = await db.query(
        `SELECT r.numero, r.nom, r.usage, r.statut, r.date_emission,
                c.name AS eglise
           FROM certificats_registre r
           JOIN churches c ON c.id = r.church_id
          WHERE r.jeton_verification = $1
          LIMIT 1`,
        [jeton],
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
