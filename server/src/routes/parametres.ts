import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { invalidInput } from "../crud.js";
import { synchroniserParametresIdentite } from "../identite.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Module 12 — Administration : paramètres de l'église (coordonnées, logo,
 * comptes de paiement Wave / Orange / MTN), gestion des rôles par église,
 * lecture du journal d'audit.
 */

const ADMIN = ["admin_eglise"];
const READ_ROLES = ["admin_eglise", "tresorier", "responsable_culte"];

const parametresSchema = z.object({
  adresse: z.string().max(300).optional(),
  ville: z.string().max(120).optional(),
  telephone: z.string().min(8).max(30).optional(),
  email: z.string().email().max(254).optional(),
  logo_url: z
      .string()
      .max(500)
      .refine(
        (v) =>
          /^\/logos\/[A-Za-z0-9._-]+$/.test(v) || v.startsWith("https://"),
        "Logo HTTPS ou fichier interne requis.",
      )
      .optional(),
  wave_numero: z.string().max(30).optional(),
  orange_numero: z.string().max(30).optional(),
  mtn_numero: z.string().max(30).optional(),
  devise: z.string().min(2).max(10).optional(),
  fuseau_horaire: z.string().max(60).optional(),
  // T10 : signataires configurables, vides par défaut. La règle de
  // signature (pasteur seul, conseil…) n'est pas tranchée : aucun
  // signataire n'est inventé, l'admin les renseigne ou les laisse vides.
  signataire_nominations: z.string().max(200).optional(),
  signataire_proces_verbaux: z.string().max(200).optional(),
  // T12 (US8, US11, US14) : dîme suggérée (vide = désactivée, jamais
  // imposée), transparence visible par les membres (désactivée par
  // défaut), seuils d'alerte pour l'église mère.
  montant_dime_suggere: z.number().int().min(0).max(100_000_000).nullable().optional(),
  transparence_visible_membres: z.boolean().optional(),
  seuil_inactivite_semaines: z.number().int().min(1).max(52).optional(),
  seuil_baisse_contributions_pct: z.number().int().min(0).max(100).optional(),
  // T4 (maquette admin ESC) : canal de version de l’église, stable
  // par défaut. Le canal Bêta ne reçoit pas encore de build distinct.
  canal_version: z.enum(["stable", "beta"]).optional(),
});

const roleSchema = z.object({
  role: z.enum([
    "admin_eglise",
    "tresorier",
    "responsable_culte",
    "accueil_culte",
    "regie_culte",
    "membre",
  ]),
});

export function registerParametresRoutes(app: FastifyInstance, db: Pool) {
  // -- Paramètres de mon église (une ligne par église, créée à la demande). --
  app.get(
    "/parametres",
    { preHandler: [requireAuth(db), requireRole(...READ_ROLES)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT p.*, c.name AS eglise_nom, c.code AS eglise_code, c.city AS eglise_ville
             FROM eglise_parametres p
             JOIN churches c ON c.id = p.church_id
            WHERE p.church_id = $1`,
          [req.session.churchId],
        );
        if (rows.length === 0) {
          const { rows: churchRows } = await db.query(
            `SELECT name AS eglise_nom, code AS eglise_code, city AS eglise_ville
               FROM churches WHERE id = $1`,
            [req.session.churchId],
          );
          return reply.send({ ...(churchRows[0] ?? {}), devise: "FCFA", fuseau_horaire: "Africa/Abidjan" });
        }
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.patch(
    "/parametres",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = parametresSchema.safeParse(req.body);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const data = parsed.data;
      const keys = Object.keys(data) as (keyof typeof data)[];
      if (keys.length === 0) {
        return reply.code(400).send({ error: "invalid_input", message: "Rien à modifier." });
      }
      try {
        const cols = ["church_id", ...keys];
        const insertPlaceholders = cols.map((_, i) => `$${i + 1}`).join(", ");
        const updates = keys.map((k, i) => `${k} = EXCLUDED.${k}`).join(", ");
        const values: unknown[] = [req.session.churchId, ...keys.map((k) => data[k] ?? null)];
        const { rows } = await db.query(
          `INSERT INTO eglise_parametres (${cols.join(", ")})
           VALUES (${insertPlaceholders})
           ON CONFLICT (church_id) DO UPDATE SET ${updates}, updated_at = now()
           RETURNING *`,
          values,
        );
        // Pour une mère, les champs institutionnels restent synchronisés
        // vers `churches` (lecture seule transitoire, sens inverse).
        const syncCles = (["logo_url", "devise", "fuseau_horaire"] as const).filter((k) =>
          keys.includes(k),
        );
        if (syncCles.length > 0) {
          const sets = syncCles.map((c, i) => `${c} = $${i + 2}`).join(", ");
          await db.query(`UPDATE churches SET ${sets} WHERE id = $1`, [
            req.session.churchId,
            ...syncCles.map((c) => data[c]),
          ]);
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "parametres.modifies",
          details: { champs: keys },
        });
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Rôles : qui fait quoi dans mon église. --------------------------------
  app.get(
    "/parametres/roles",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT cu.user_id, cu.role, u.full_name, u.email
             FROM church_users cu
             JOIN users u ON u.id = cu.user_id
            WHERE cu.church_id = $1
            ORDER BY u.full_name ASC`,
          [req.session.churchId],
        );
        return reply.send({ roles: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.patch(
    "/parametres/roles/:userId",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = roleSchema.safeParse(req.body);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const userId = (req.params as { userId: string }).userId;
      if (userId === req.session.userId) {
        return reply.code(400).send({ error: "invalid_input", message: "On ne change pas son propre rôle." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows: acces } = await client.query(
          `SELECT user_id, role FROM church_users
            WHERE church_id = $1
            ORDER BY user_id
            FOR UPDATE`,
          [req.session.churchId],
        );
        const acteur = acces.find((a) => a.user_id === req.session.userId);
        if (
          req.session.role !== "super_admin" &&
          acteur?.role !== "admin_eglise"
        ) {
          await client.query("ROLLBACK");
          return reply.code(403).send({
            error: "forbidden",
            message: "Administrateur actuel de l’église requis.",
          });
        }
        const cible = acces.find((a) => a.user_id === userId);
        if (!cible) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Utilisateur introuvable dans votre église." });
        }
        const admins = acces.filter((a) => a.role === "admin_eglise").length;
        if (
          cible.role === "admin_eglise" &&
          parsed.data.role !== "admin_eglise" &&
          admins <= 1
        ) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "admin_unique",
            message:
              "Dernier administrateur protégé. Nommez un autre administrateur d’abord.",
          });
        }
        const { rows } = await client.query(
          `UPDATE church_users SET role = $3
            WHERE user_id = $1 AND church_id = $2
            RETURNING user_id, role`,
          [userId, req.session.churchId, parsed.data.role],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "role.modifie",
          details: { user_id: userId, role: parsed.data.role },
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

  // -- Journal d'audit de mon église : `GET /audit` (T11, routes
  // confiance.ts) remplace l'ancienne route `/parametres/audit`,
  // supprimée : même journal, avec la chaîne de hachage en plus.
}
