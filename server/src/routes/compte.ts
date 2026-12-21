import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog, normalizePhone, verifyPassword } from "../auth.js";
import { dbError, requireAuth } from "../middleware.js";

/**
 * Lot 7, refonte : mon compte.
 *
 * PATCH /moi/profil : le fidèle comme l'admin modifie son nom, son
 * e-mail ou son téléphone. Unicité vérifiée comme à l'inscription
 * (e-mail en minuscules, téléphone normalisé par normalizePhone).
 * La fiche membre liée suit, pour que la carte et les listes
 * montrent le même nom et le même contact. La photo n'est pas
 * modifiable ici : aucun stockage durable n'existe côté serveur
 * (les logos vivent sur le disque local, fragile au redéploiement),
 * on ne stocke donc pas de photo de profil sur disque.
 *
 * DELETE /moi/compte : suppression du compte dans l'application,
 * confirmation par mot de passe. Les données personnelles sont
 * effacées : compte et fiche membre anonymisés, messages et
 * témoignages supprimés, sessions et jetons révoqués, accès aux
 * églises retirés. Les contributions restent pour la comptabilité,
 * sans lien avec la personne (member_id à NULL, note effacée).
 * Refusé au super administrateur et à l'aide Plateforme, et à
 * l'admin unique d'une église, même sans autre compte : il
 * transmet d'abord l'administration ou supprime l'église.
 */

const profilSchema = z
  .object({
    full_name: z.string().trim().min(2).max(120).optional(),
    // Chaîne vide : retirer le contact, si l'autre reste présent.
    email: z.string().trim().max(254).optional(),
    phone: z.string().trim().max(30).optional(),
    birth_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).nullable().optional(),
    annee_naissance_visible: z.boolean().optional(),
  })
  .refine(
    (d) =>
      d.full_name !== undefined || d.email !== undefined || d.phone !== undefined || d.birth_date !== undefined || d.annee_naissance_visible !== undefined,
    { message: "Rien à modifier." },
  );

const suppressionSchema = z.object({
  mot_de_passe: z.string().min(1).max(256),
});

export function registerCompteRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);

  app.patch("/moi/profil", { preHandler: [auth] }, async (req, reply) => {
    const parsed = profilSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Nom, e-mail ou téléphone invalide.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const userId = req.session.userId;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `SELECT id, full_name, email, phone, member_id FROM users
          WHERE id = $1 FOR UPDATE`,
        [userId],
      );
      const actuel = rows[0];
      if (!actuel) {
        await client.query("ROLLBACK");
        return reply
          .code(404)
          .send({ error: "not_found", message: "Compte introuvable." });
      }

      let email: string | null = actuel.email;
      if (parsed.data.email !== undefined) {
        if (parsed.data.email === "") {
          email = null;
        } else {
          const candidat = parsed.data.email.toLowerCase();
          if (!z.string().email().safeParse(candidat).success) {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Adresse e-mail invalide.",
            });
          }
          email = candidat;
        }
      }
      let phone: string | null = actuel.phone;
      if (parsed.data.phone !== undefined) {
        if (parsed.data.phone === "") {
          phone = null;
        } else {
          const normalise = normalizePhone(parsed.data.phone);
          if (!normalise) {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Numéro de téléphone invalide.",
            });
          }
          phone = normalise;
        }
      }
      if (!email && !phone) {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "invalid_input",
          message: "Gardez au moins un e-mail ou un téléphone pour vous connecter.",
        });
      }
      const fullName = parsed.data.full_name ?? actuel.full_name;

      if (email && email !== actuel.email) {
        const pris = await client.query(
          `SELECT id FROM users WHERE lower(email) = $1 AND id <> $2`,
          [email, userId],
        );
        if (pris.rowCount && pris.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "email_taken",
            message: "Cet e-mail est déjà utilisé par un autre compte.",
          });
        }
      }
      if (phone && phone !== actuel.phone) {
        const pris = await client.query(
          `SELECT id FROM users WHERE phone = $1 AND id <> $2`,
          [phone, userId],
        );
        if (pris.rowCount && pris.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "phone_taken",
            message: "Ce numéro de téléphone est déjà utilisé par un autre compte.",
          });
        }
      }

      await client.query(
        `UPDATE users SET full_name = $2, email = $3, phone = $4,
                updated_at = now()
          WHERE id = $1`,
        [userId, fullName, email, phone],
      );
      if (actuel.member_id) {
        await client.query(
          `UPDATE members SET full_name = $2, email = $3, phone = $4,
                  birth_date = COALESCE($5, birth_date),
                  annee_naissance_visible = COALESCE($6, annee_naissance_visible),
                  updated_at = now()
            WHERE id = $1 AND church_id = $7`,
          [actuel.member_id, fullName, email, phone,
           parsed.data.birth_date ?? null,
           parsed.data.annee_naissance_visible ?? null,
           req.session.churchId],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId,
        action: "compte.profil_modifie",
        details: {
          champs: [
            ...(parsed.data.full_name !== undefined ? ["nom"] : []),
            ...(parsed.data.email !== undefined ? ["email"] : []),
            ...(parsed.data.phone !== undefined ? ["telephone"] : []),
          ],
        },
      });
      await client.query("COMMIT");
      return reply.send({
        user: {
          id: userId,
          full_name: fullName,
          email,
          phone,
          member_id: actuel.member_id,
        },
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      const code = (e as { code?: string }).code;
      if (code === "23505") {
        return reply.code(409).send({
          error: "contact_taken",
          message: "Cet e-mail ou ce téléphone est déjà utilisé.",
        });
      }
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.delete("/moi/compte", { preHandler: [auth] }, async (req, reply) => {
    const parsed = suppressionSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Confirmez avec votre mot de passe.",
      });
    }
    if (
      req.session.role === "super_admin" ||
      req.session.role === "aide_plateforme"
    ) {
      return reply.code(403).send({
        error: "forbidden",
        message:
          "Un compte Plateforme ne se supprime pas ici. Contactez la plateforme.",
      });
    }
    const userId = req.session.userId;
    const client = await db.connect();
    try {
      const { rows } = await client.query(
        `SELECT id, password_hash, member_id FROM users WHERE id = $1`,
        [userId],
      );
      const compte = rows[0];
      if (!compte) {
        return reply
          .code(404)
          .send({ error: "not_found", message: "Compte introuvable." });
      }
      if (
        !compte.password_hash ||
        !(await verifyPassword(compte.password_hash, parsed.data.mot_de_passe))
      ) {
        return reply.code(401).send({
          error: "invalid_password",
          message: "Mot de passe incorrect. Le compte n'a pas été supprimé.",
        });
      }

      const memberId: string | null = compte.member_id;
      await client.query("BEGIN");
      // Verrouiller tous les accès des églises administrées avant le
      // contrôle. Deux suppressions simultanées sont ainsi sérialisées,
      // le second administrateur voit le premier parti et reste bloqué.
      await client.query(
        `SELECT cu.church_id, cu.user_id FROM church_users cu
          WHERE cu.church_id IN (
                  SELECT church_id FROM church_users
                   WHERE user_id = $1 AND role = 'admin_eglise'
                )
          ORDER BY cu.church_id, cu.user_id
          FOR UPDATE`,
        [userId],
      );
      // Admin unique, même sans autre compte : l'église resterait
      // sans administration. Refus explicite.
      const { rows: blocages } = await client.query(
        `SELECT c.name FROM church_users cu
           JOIN churches c ON c.id = cu.church_id
          WHERE cu.user_id = $1 AND cu.role = 'admin_eglise'
            AND NOT EXISTS (SELECT 1 FROM church_users autre_admin
                             WHERE autre_admin.church_id = cu.church_id
                               AND autre_admin.role = 'admin_eglise'
                               AND autre_admin.user_id <> $1)`,
        [userId],
      );
      if (blocages.length > 0) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "admin_unique",
          message:
            `Vous êtes le seul administrateur de ${blocages[0].name}. ` +
            "Nommez un autre administrateur, ou supprimez l'église, " +
            "avant de supprimer votre compte.",
        });
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId,
        action: "compte.supprime",
        details: {},
      });

      if (memberId) {
        // Comptabilité conservée, identité retirée.
        await client.query(
          `UPDATE contributions SET member_id = NULL, note = NULL
            WHERE member_id = $1`,
          [memberId],
        );
        // Messages : contenu effacé, fil gardé comme supprimé.
        await client.query(
          `UPDATE messages SET content = '', deleted_at = now()
            WHERE sender_id = $1 AND deleted_at IS NULL`,
          [memberId],
        );
        await client.query(
          `UPDATE conversation_participants SET is_active = false
            WHERE member_id = $1`,
          [memberId],
        );
        await client.query(
          `DELETE FROM blocks WHERE blocker_id = $1 OR blocked_id = $1`,
          [memberId],
        );
        await client.query(
          `UPDATE members SET
             full_name = 'Membre supprimé',
             matricule = 'SUP-' || substr(id::text, 1, 8),
             phone = NULL, email = NULL, birth_date = NULL, sexe = NULL,
             department = NULL, fonction = NULL, poste = NULL,
             cell_group = NULL, photo_url = NULL,
             date_mariage = NULL, date_conversion = NULL,
             status = 'inactif', user_id = NULL, updated_at = now()
           WHERE id = $1`,
          [memberId],
        );
      }
      await client.query(
        `UPDATE contributions SET received_by = NULL WHERE received_by = $1`,
        [userId],
      );
      await client.query(
        `UPDATE contributions SET valide_par = NULL WHERE valide_par = $1`,
        [userId],
      );
      await client.query(
        `DELETE FROM temoignages WHERE auteur_user_id = $1`,
        [userId],
      );
      await client.query(`DELETE FROM refresh_tokens WHERE user_id = $1`, [
        userId,
      ]);
      await client.query(`DELETE FROM auth_tokens WHERE user_id = $1`, [
        userId,
      ]);
      if (memberId) {
        await client.query(`DELETE FROM device_tokens WHERE member_id = $1`, [
          memberId,
        ]);
      }
      await client.query(
        `DELETE FROM member_link_requests WHERE user_id = $1`,
        [userId],
      );
      await client.query(`DELETE FROM acces_plateforme WHERE user_id = $1`, [
        userId,
      ]);
      await client.query(`DELETE FROM church_users WHERE user_id = $1`, [
        userId,
      ]);
      await client.query(
        `UPDATE users SET
           full_name = 'Compte supprimé', email = NULL, phone = NULL,
           password_hash = NULL, totp_secret = NULL, member_id = NULL,
           failed_logins = 0, locked_until = NULL,
           token_version = token_version + 1, updated_at = now()
         WHERE id = $1`,
        [userId],
      );
      await client.query("COMMIT");
      return reply.send({
        supprime: true,
        message:
          "Votre compte est supprimé. Vos données personnelles sont " +
          "effacées, vos contributions restent en comptabilité sans votre nom.",
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });
}
