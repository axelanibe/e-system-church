import { createHash, randomInt, timingSafeEqual } from "node:crypto";
import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import {
  auditLog,
  checkAuthToken,
  claimAuthToken,
  createAuthToken,
  hashAuthToken,
  invalidateAuthTokens,
  recordFailedAttempt,
  setPassword,
  verifyPassword,
} from "../auth.js";
import {
  EXPEDITEUR_E_SYSTEM,
  REPONSE_E_SYSTEM,
  inviteLink,
  resetLink,
  sendMail,
} from "../mailer.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Modules 15-16, mot de passe : oubli, réinitialisation, invitation,
 * initialisation, changement, et lien de réinitialisation généré par l'admin
 * (quand le SMTP n'est pas configuré).
 *
 * Sécurité : jetons 32 octets aléatoires, stockés hashés SHA-256, usage
 * unique, expiration (réinitialisation 1 heure, invitation 7 jours) ;
 * chaque nouvelle demande invalide les anciens jetons du même type ;
 * mots de passe argon2id (8 caractères minimum) ; réponse publique
 * strictement identique et envoi en arrière-plan sur mot de passe oublié ;
 * limites persistantes par courriel et par adresse IP ; les tentatives sur
 * les jetons comptent comme des échecs (5 échecs, 15 min, comme le login) ;
 * la réinitialisation et le changement invalident toutes les sessions
 * (token_version).
 */

const MAX_DEMANDES_COURRIEL_HEURE = 5;
const MAX_DEMANDES_IP_HEURE = 20;

function empreinteDemande(valeur: string): string {
  return createHash("sha256").update(valeur).digest("hex");
}

const MAX_TENTATIVES_CODE = 5;

function empreinteCode(userId: string, code: string): string {
  return createHash("sha256").update(`reset-code:${userId}:${code}`).digest("hex");
}

function codeEgal(a: string, b: string): boolean {
  const ba = Buffer.from(a);
  const bb = Buffer.from(b);
  return ba.length === bb.length && timingSafeEqual(ba, bb);
}

/**
 * Enregistre la demande et applique les limites en base, donc après
 * redémarrage aussi. Seules des empreintes SHA-256 du courriel et de
 * l'adresse IP sont conservées, purgées après 24 heures. Les verrous
 * transactionnels empêchent deux demandes simultanées de dépasser la
 * limite. Le comptage est identique, compte existant ou non.
 */
async function limiteDemandeAtteinte(
  db: Pool,
  email: string,
  ip: string,
): Promise<boolean> {
  const courrielHash = empreinteDemande(email.toLowerCase());
  const ipHash = empreinteDemande(ip);
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    await client.query(
      `SELECT pg_advisory_xact_lock(hashtextextended($1, 0)),
              pg_advisory_xact_lock(hashtextextended($2, 0))`,
      [`reset-email:${courrielHash}`, `reset-ip:${ipHash}`],
    );
    await client.query(
      `DELETE FROM password_reset_requests
        WHERE requested_at < now() - interval '24 hours'`,
    );
    const { rows } = await client.query<{
      demandes_courriel: number;
      demandes_ip: number;
    }>(
      `SELECT
         count(*) FILTER (WHERE email_hash = $1)::int AS demandes_courriel,
         count(*) FILTER (WHERE ip_hash = $2)::int AS demandes_ip
       FROM password_reset_requests
       WHERE requested_at >= now() - interval '1 hour'
         AND (email_hash = $1 OR ip_hash = $2)`,
      [courrielHash, ipHash],
    );
    const limite =
      rows[0].demandes_courriel >= MAX_DEMANDES_COURRIEL_HEURE ||
      rows[0].demandes_ip >= MAX_DEMANDES_IP_HEURE;
    if (!limite) {
      await client.query(
        `INSERT INTO password_reset_requests (email_hash, ip_hash)
         VALUES ($1, $2)`,
        [courrielHash, ipHash],
      );
    }
    await client.query("COMMIT");
    return limite;
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}

function echapperHtml(valeur: string): string {
  return valeur
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

/**
 * Traitement en arrière-plan : la réponse HTTP ne dépend ni de
 * l'existence du compte, ni du temps d'envoi SMTP. Aucun courriel,
 * aucun jeton et aucune adresse ne sont journalisés ici.
 */
async function envoyerLienReinitialisation(
  db: Pool,
  email: string,
): Promise<boolean> {
  try {
    const { rows } = await db.query<{ id: string }>(
      `SELECT id FROM users WHERE lower(email) = $1 LIMIT 1`,
      [email],
    );
    const user = rows[0];
    if (!user) return false;

    const { token } = await createAuthToken(db, user.id, "reinitialisation");
    const code = String(randomInt(0, 1_000_000)).padStart(6, "0");
    await db.query(
      `UPDATE auth_tokens SET code_hash = $1, code_attempts = 0
        WHERE token_hash = $2 AND type = 'reinitialisation'`,
      [empreinteCode(user.id, code), hashAuthToken(token)],
    );
    const lien = resetLink(token);
    const lienHtml = echapperHtml(lien);
    const envoye = await sendMail(
      email,
      "e-System Church, réinitialisation de votre mot de passe",
      `Bonjour,\n\nVous avez demandé la réinitialisation de votre mot de passe e-System Church.\n` +
        `Votre code de réinitialisation : ${code}\n` +
        `Code valable 1 heure, usage unique. Saisissez-le dans l'application si le lien ne fonctionne pas.\n\n` +
        `Ou ouvrez ce lien, valable 1 heure : ${lien}\n\n` +
        `Si vous n'avez rien demandé, ignorez ce courriel.`,
      [],
      {
        from: EXPEDITEUR_E_SYSTEM,
        replyTo: REPONSE_E_SYSTEM,
        html:
          `<p>Bonjour,</p>` +
          `<p>Vous avez demandé la réinitialisation de votre mot de passe e-System Church.</p>` +
          `<p>Votre code de réinitialisation :</p>` +
          `<p style="font-size:32px;font-weight:700;letter-spacing:6px;margin:12px 0">${code}</p>` +
          `<p>Code valable 1 heure, usage unique. Saisissez-le dans l'application si le lien ne fonctionne pas.</p>` +
          `<p><a href="${lienHtml}">Réinitialiser mon mot de passe</a></p>` +
          `<p>Ce lien est valable 1 heure. Si vous n'avez rien demandé, ignorez ce courriel.</p>`,
      },
    );
    if (!envoye) await invalidateAuthTokens(db, user.id, "reinitialisation");
    await auditLog(db, {
      churchId: null,
      userId: user.id,
      action: "auth.mot_de_passe_oublie",
      details: { email_envoye: envoye },
    });
    return envoye;
  } catch {
    console.error("[mot-de-passe] échec du traitement en arrière-plan");
    return false;
  }
}

const emailSchema = z.object({ email: z.string().email().max(254) });
const tokenPasswordSchema = z.object({
  token: z.string().min(16).max(256),
  mot_de_passe: z.string().min(8).max(256),
});
const initialisationSchema = tokenPasswordSchema.extend({
  confirmation_13_ans_plus: z.literal(true),
});
const inviterSchema = z.object({
  email: z.string().email().max(254),
  role: z.enum(["admin_eglise", "tresorier", "responsable_culte", "membre"]),
  member_id: z.string().uuid().optional(),
  full_name: z.string().min(2).max(200).optional(),
});
const codePasswordSchema = z.object({
  email: z.string().email().max(254),
  code: z.string().regex(/^\d{6}$/),
  mot_de_passe: z.string().min(8).max(256),
});
const changerSchema = z.object({
  ancien: z.string().min(1).max(256),
  nouveau: z.string().min(8).max(256),
});

/** Échec sur un jeton attribuable à un compte : compte l'échec (verrouillage éventuel). */
async function echecJeton(
  db: Pool,
  reply: FastifyReply,
  userId: string | undefined,
): Promise<boolean> {
  if (!userId) return false;
  const { rows } = await db.query<{ failed_logins: number }>(
    `SELECT failed_logins FROM users WHERE id = $1`,
    [userId],
  );
  if (rows.length === 0) return false;
  const verrouille = await recordFailedAttempt(db, { id: userId, failed_logins: rows[0].failed_logins });
  if (verrouille) {
    reply.code(423).send({
      error: "locked",
      message: "Compte verrouillé 15 minutes après 5 échecs.",
    });
    return true;
  }
  return false;
}

export function registerMotDePasseRoutes(app: FastifyInstance, db: Pool) {
  // -- Mot de passe oublié : réponse identique, compte existant ou non.
  app.post("/auth/mot-de-passe-oublie", async (req, reply) => {
    const parsed = emailSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "E-mail invalide.",
      });
    }
    const email = parsed.data.email.toLowerCase();
    try {
      if (await limiteDemandeAtteinte(db, email, req.ip)) {
        return reply.code(429).send({
          error: "too_many_requests",
          message: "Trop de demandes. Réessayez dans une heure.",
        });
      }
    } catch (e) {
      return dbError(reply, e);
    }
    void envoyerLienReinitialisation(db, email);
    return reply.send({
      message:
        "Si cet e-mail correspond à un compte, un lien de réinitialisation a été envoyé.",
    });
  });

  // -- Réinitialisation par jeton (1 heure, usage unique).
  app.post("/auth/reinitialiser-mot-de-passe", async (req, reply) => {
    const parsed = tokenPasswordSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Jeton ou mot de passe invalide (8 caractères minimum).",
      });
    }
    const { token, mot_de_passe } = parsed.data;
    try {
      const check = await checkAuthToken(db, token, "reinitialisation");
      if (!check.ok) {
        if (await echecJeton(db, reply, check.userId)) return;
        return reply.code(400).send({
          error: "invalid_token",
          message: "Lien invalide ou expiré.",
        });
      }
      const claim = await claimAuthToken(db, token, "reinitialisation");
      if (!claim.ok) {
        return reply.code(400).send({
          error: "invalid_token",
          message: "Lien invalide ou expiré.",
        });
      }
      await setPassword(db, claim.userId, mot_de_passe);
      await invalidateAuthTokens(db, claim.userId, "reinitialisation");
      await auditLog(db, {
        churchId: null,
        userId: claim.userId,
        action: "auth.mot_de_passe_reinitialise",
        details: {},
      });
      return reply.send({
        message: "Mot de passe réinitialisé. Vous pouvez vous connecter.",
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Réinitialisation par code visible courriel, saisie manuelle.
  // Code 6 chiffres hashé, 1 heure, usage unique, 5 tentatives.
  app.post("/auth/reinitialiser-mot-de-passe-code", async (req, reply) => {
    const parsed = codePasswordSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Code ou mot de passe invalide (8 caractères minimum).",
      });
    }
    const email = parsed.data.email.toLowerCase();
    try {
      const { rows } = await db.query<{
        id: string;
        user_id: string;
        code_hash: string | null;
        code_attempts: number;
      }>(
        `SELECT t.id, t.user_id, t.code_hash, t.code_attempts
           FROM auth_tokens t JOIN users u ON u.id = t.user_id
          WHERE lower(u.email) = $1 AND t.type = 'reinitialisation'
            AND t.used_at IS NULL AND t.expires_at > now()
            AND t.code_hash IS NOT NULL
          ORDER BY t.created_at DESC LIMIT 1`,
        [email],
      );
      const ligne = rows[0];
      const invalide = () =>
        reply.code(400).send({
          error: "invalid_token",
          message: "Code invalide ou expiré.",
        });
      if (!ligne || !ligne.code_hash) return invalide();
      const { rows: maj } = await db.query<{ code_attempts: number }>(
        `UPDATE auth_tokens SET code_attempts = code_attempts + 1
          WHERE id = $1 AND used_at IS NULL AND expires_at > now()
            AND code_attempts < $2
          RETURNING code_attempts`,
        [ligne.id, MAX_TENTATIVES_CODE],
      );
      if (!maj[0]) {
        await invalidateAuthTokens(db, ligne.user_id, "reinitialisation");
        return invalide();
      }
      if (!codeEgal(ligne.code_hash, empreinteCode(ligne.user_id, parsed.data.code))) {
        if (maj[0].code_attempts >= MAX_TENTATIVES_CODE) {
          await invalidateAuthTokens(db, ligne.user_id, "reinitialisation");
        }
        if (await echecJeton(db, reply, ligne.user_id)) return;
        return invalide();
      }
      const claimCode = await db.query(
        `UPDATE auth_tokens SET used_at = now()
          WHERE id = $1 AND used_at IS NULL AND expires_at > now()
          RETURNING id`,
        [ligne.id],
      );
      if ((claimCode.rowCount ?? 0) === 0) return invalide();
      await setPassword(db, ligne.user_id, parsed.data.mot_de_passe);
      await invalidateAuthTokens(db, ligne.user_id, "reinitialisation");
      await auditLog(db, {
        churchId: null,
        userId: ligne.user_id,
        action: "auth.mot_de_passe_reinitialise",
        details: { par_code: true },
      });
      return reply.send({
        message: "Mot de passe réinitialisé. Vous pouvez vous connecter.",
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Invitation par l'admin : crée le compte (sans mot de passe) et
  // renvoie le lien à l'admin, qui le transmet (WhatsApp, SMS, etc.).
  // Le jeton n'est exposé nulle part ailleurs.
  app.post(
    "/auth/inviter",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = inviterSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Données d'invitation invalides.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      const { email, role, member_id, full_name } = parsed.data;
      const client = await db.connect();
      try {
        await client.query("BEGIN");

        const existing = await client.query(`SELECT id FROM users WHERE lower(email) = $1`, [
          email.toLowerCase(),
        ]);
        if (existing.rowCount && existing.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "email_taken",
            message: "Cet e-mail est déjà utilisé.",
          });
        }

        let member: { id: string; full_name: string; user_id: string | null } | null = null;
        if (member_id) {
          const { rows } = await client.query(
            `SELECT id, full_name, user_id FROM members
              WHERE id = $1 AND church_id = $2`,
            [member_id, req.session.churchId],
          );
          member = rows[0] ?? null;
          if (!member) {
            await client.query("ROLLBACK");
            return reply.code(404).send({
              error: "not_found",
              message: "Membre introuvable dans votre église.",
            });
          }
          if (role !== "membre") {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Un membre invité par sa fiche reçoit le rôle « membre ».",
            });
          }
          if (member.user_id) {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "already_linked",
              message: "Ce membre est déjà lié à un compte.",
            });
          }
        }

        const nom = full_name ?? member?.full_name ?? email.split("@")[0];
        const { rows: userRows } = await client.query<{ id: string }>(
          `INSERT INTO users (email, password_hash, full_name)
           VALUES ($1, NULL, $2) RETURNING id`,
          [email.toLowerCase(), nom],
        );
        const userId = userRows[0].id;

        await client.query(
          `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
          [userId, req.session.churchId, role],
        );
        if (member) {
          await client.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [userId, member.id]);
          await client.query(`UPDATE members SET user_id = $2 WHERE id = $1`, [member.id, userId]);
        }

        const { token, expiresAt } = await createAuthToken(
          client,
          userId,
          "invitation",
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "auth.invitation_creee",
          details: { invite_id: userId, role, member_id: member?.id ?? null },
        });
        await client.query("COMMIT");
        return reply.code(201).send({
          user: { id: userId, email: email.toLowerCase(), full_name: nom },
          lien_invitation: inviteLink(token),
          expires_at: expiresAt,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Initialisation du mot de passe par jeton d'invitation (7 jours, usage unique).
  app.post("/auth/initialiser-mot-de-passe", async (req, reply) => {
    const parsed = initialisationSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Compte réservé aux 13 ans et plus. Jeton et mot de passe valides requis.",
      });
    }
    const { token, mot_de_passe } = parsed.data;
    try {
      const check = await checkAuthToken(db, token, "invitation");
      if (!check.ok) {
        if (await echecJeton(db, reply, check.userId)) return;
        return reply.code(400).send({
          error: "invalid_token",
          message: "Lien invalide ou expiré.",
        });
      }
      const claim = await claimAuthToken(db, token, "invitation");
      if (!claim.ok) {
        return reply.code(400).send({
          error: "invalid_token",
          message: "Lien invalide ou expiré.",
        });
      }
      await setPassword(db, claim.userId, mot_de_passe);
      await invalidateAuthTokens(db, claim.userId, "invitation");
      await auditLog(db, {
        churchId: null,
        userId: claim.userId,
        action: "auth.mot_de_passe_initialise",
        details: {},
      });
      return reply.send({
        message: "Mot de passe initialisé. Vous pouvez vous connecter.",
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Changement de mot de passe (connecté) : vérifie l'ancien.
  app.post(
    "/auth/changer-mot-de-passe",
    { preHandler: [requireAuth(db)] },
    async (req, reply) => {
      const parsed = changerSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Mot de passe invalide (8 caractères minimum pour le nouveau).",
        });
      }
      const { ancien, nouveau } = parsed.data;
      try {
        const { rows } = await db.query<{ password_hash: string | null }>(
          `SELECT password_hash FROM users WHERE id = $1`,
          [req.session.userId],
        );
        const hash = rows[0]?.password_hash;
        if (!hash) {
          return reply.code(400).send({
            error: "password_not_set",
            message: "Initialisez votre mot de passe via le lien reçu.",
          });
        }
        if (!(await verifyPassword(hash, ancien))) {
          return reply.code(401).send({
            error: "invalid_credentials",
            message: "Mot de passe actuel incorrect.",
          });
        }
        await setPassword(db, req.session.userId, nouveau);
        await invalidateAuthTokens(db, req.session.userId, "reinitialisation");
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "auth.mot_de_passe_change",
          details: {},
        });
        return reply.send({
          message: "Mot de passe changé. Vos autres sessions ont été déconnectées.",
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Réinitialisation demandée par admin : courriel destinataire
  // seulement, aucun lien brut retourné admin, prise compte fermée.
  // Sécurité : le lien ne peut viser qu'un utilisateur de sa propre
  // église, jamais un compte Plateforme (super_admin, aide_plateforme).
  // Un e-mail inconnu ou hors église reçoit le même 404.
  app.post(
    "/auth/admin/lien-reinitialisation",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = emailSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "E-mail invalide." });
      }
      try {
        const { rows } = await db.query<{ id: string }>(
          `SELECT u.id FROM users u
             JOIN church_users cu
               ON cu.user_id = u.id AND cu.church_id = $2
              AND cu.role NOT IN ('super_admin', 'aide_plateforme')
            WHERE lower(u.email) = $1
              AND NOT EXISTS (
                SELECT 1 FROM church_users cu2
                 WHERE cu2.user_id = u.id
                   AND cu2.role IN ('super_admin', 'aide_plateforme'))
            LIMIT 1`,
          [parsed.data.email.toLowerCase(), req.session.churchId],
        );
        const user = rows[0];
        if (!user) {
          return reply.code(404).send({
            error: "not_found",
            message: "Utilisateur introuvable.",
          });
        }
        const envoye = await envoyerLienReinitialisation(
          db,
          parsed.data.email.toLowerCase(),
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "auth.lien_reinitialisation_envoye",
          details: { cible_id: user.id, email_envoye: envoye },
        });
        if (!envoye) {
          return reply.code(502).send({
            error: "email_failed",
            message: "Courriel non envoyé. Réessayez plus tard.",
          });
        }
        return reply.send({
          message: "Lien envoyé au destinataire. Expire dans 1 heure.",
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
