import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog, champsOrganisation, creerTicketUrl, login, refreshSession, registerChurch, revokeRefreshToken } from "../auth.js";
import { dbError, requireAuth } from "../middleware.js";
import { reponseBlocagePareFeu } from "../pare_feu_ministere.js";
import {
  envoyerCourrielsQuota,
  reponseQuotaDemandeur,
  verifierQuotaAvantAjout,
} from "../quota_abonnement.js";
import { normaliserCodeTutelle, resoudreMereTutelle } from "../tutelle.js";

/**
 * Authentification + « moi ».
 * POST /auth/register — crée l'église + son admin (inscription libre : église ACTIVE).
 * POST /auth/login    — JWT bearer (église + rôle dans le jeton).
 * GET  /moi/eglise    — mon église active, mon rôle, mes autres églises.
 * GET  /moi/eglises   — mes églises, paginées + recherche (nom, code, ville) :
 *                        le sélecteur d'églises ne renvoie jamais 500 églises
 *                        d'un coup ; 50 par page par défaut, 100 au maximum.
 */
const mesEglisesQuerySchema = z.object({
  recherche: z.string().max(200).optional(),
  page: z.coerce.number().int().min(1).default(1),
  limite: z.coerce.number().int().min(1).max(100).default(50),
});
export function registerAuthRoutes(app: FastifyInstance, db: Pool) {
  app.post(
    "/auth/ticket-url",
    { preHandler: [requireAuth(db)] },
    async (req, reply) => {
      const r = await creerTicketUrl(db, req.session);
      return reply.send({ ticket: r.ticket, expires_in: r.expiresIn });
    },
  );
  app.post("/auth/register", async (req, reply) => {
    try {
      const result = await registerChurch(db, req.body);
      if (!result.ok) {
        if (result.reason === "pare_feu_ministere") {
          return reply.code(409).send(reponseBlocagePareFeu(result.pare_feu));
        }
        if (result.reason === "quota_indisponible") {
          return reply.code(409).send(reponseQuotaDemandeur());
        }
        const status =
          result.reason === "invalid_input"
            ? 400
            : result.reason === "email_taken" || result.reason === "phone_taken"
              ? 409
              : 400;
        const message =
          result.reason === "invalid_input"
            ? "Données d'inscription invalides."
            : result.reason === "email_taken"
              ? "Cet e-mail est déjà utilisé."
              : result.reason === "phone_taken"
                ? "Ce numéro de téléphone est déjà utilisé."
                : result.reason === "type_organisation_different"
                  ? "Type d'organisation différent de la racine visée. Choisissez le même type, église, mouvement ou cellule."
                  : "Code d'invitation de l'église mère invalide.";
        return reply.code(status).send({ error: result.reason, message });
      }
      return reply.code(201).send({
        token: result.token,
        refresh_token: result.refreshToken,
        user: result.user,
        church: result.church,
        rattachement: result.rattachement,
        pack_capacite: result.pack_capacite,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Contrôle quota avant inscription annexe. Réponse neutre,
  // aucune donnée mère. Quota plein, mère avertie application
  // et courriel, anti-répétition sept jours.
  app.post("/auth/quota-annexe/verifier", async (req, reply) => {
    const parsed = z.object({
      code_tutelle: z.string().min(4).max(20).optional(),
      mere_id: z.string().uuid().optional(),
    }).refine((d) => d.code_tutelle || d.mere_id).safeParse(req.body ?? {});
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Code ou église mère requis.",
      });
    }
    try {
      const resolution = await resoudreMereTutelle(db, {
        code: parsed.data.code_tutelle
          ? normaliserCodeTutelle(parsed.data.code_tutelle)
          : null,
        parentChurchId: parsed.data.mere_id ?? null,
        origineInscription: true,
        verrouiller: false,
      });
      if (!resolution.ok) {
        return reply.code(resolution.status).send({
          error: resolution.error,
          message: resolution.message,
        });
      }
      const alerte = await verifierQuotaAvantAjout(db, resolution.parent.id, "annexes") ??
        await verifierQuotaAvantAjout(db, resolution.parent.id, "membres");
      if (alerte) {
        await envoyerCourrielsQuota(alerte);
        return reply.code(409).send(reponseQuotaDemandeur());
      }
      return reply.send({ disponible: true });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/auth/login", async (req, reply) => {
    try {
      const result = await login(db, req.body);
      if (!result.ok) {
        const status =
          result.reason === "invalid_input"
            ? 400
            : result.reason === "locked"
              ? 423
              : result.reason === "capacite_atteinte"
                ? 409
              : result.reason === "pas_acces_plateforme"
                ? 403
                : result.reason === "invalid_church" ||
                    result.reason === "no_church" ||
                    result.reason === "plateforme_seulement"
                  ? 400
                  : 401;
        const message =
          result.reason === "invalid_input"
            ? "Données de connexion invalides."
            : result.reason === "locked"
              ? `Compte verrouillé. Réessayez dans ${Math.max(1, Math.ceil((result.retryAfterSeconds ?? 900) / 60))} minute${Math.ceil((result.retryAfterSeconds ?? 900) / 60) > 1 ? "s" : ""}.`
              : result.reason === "invalid_church"
                ? "Cette église ne fait pas partie de vos églises."
                : result.reason === "password_not_set"
                  ? "Pour vous connecter, initialisez d'abord votre mot de passe via le lien reçu."
                  : result.reason === "pas_acces_plateforme"
                    ? "Ce compte n'a pas accès à la Plateforme. Seuls l'admin de la plateforme et ses aides s'y connectent."
                    : result.reason === "plateforme_seulement"
                      ? "Ce compte n'a accès qu'à la Plateforme : utilisez la connexion Plateforme."
                      : result.reason === "no_church"
                        ? "Votre demande de liaison n'a pas encore été validée par votre église."
                        : result.reason === "code_2fa_requis"
                          ? "Double authentification : saisissez le code à 6 chiffres de votre application d'authentification."
                          : result.reason === "code_2fa_invalide"
                            ? "Code de double authentification incorrect."
                            : "Identifiant ou mot de passe incorrect.";
        return reply.code(status).send({
          error: result.reason,
          message,
          ...(result.retryAfterSeconds
            ? { retry_after_seconds: result.retryAfterSeconds }
            : {}),
        });
      }
      return reply.send({
        token: result.token,
        refresh_token: result.refreshToken,
        user: result.user,
        church: result.church,
        eglises: result.eglises,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Session gardée : le jeton de rafraîchissement (un par appareil)
  // renouvelle le JWT court sans ressaisir le mot de passe. Le jeton
  // présenté est marqué utilisé et un nouveau est émis (rotation).
  app.post("/auth/refresh", async (req, reply) => {
    const parsed = z
      .object({ refresh_token: z.string().min(1).max(256) })
      .safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Jeton de rafraîchissement invalide.",
      });
    }
    try {
      const result = await refreshSession(db, parsed.data.refresh_token);
      if (!result.ok) {
        return reply.code(401).send({
          error: "session_expiree",
          message: "Session expirée. Connectez-vous à nouveau.",
        });
      }
      return reply.send({
        token: result.token,
        refresh_token: result.refreshToken,
        user: result.user,
        church: result.church,
        eglises: result.eglises,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Déconnexion d'un appareil : son jeton de rafraîchissement est révoqué.
  // Le JWT restant expire seul (30 min web, 2 h mobile).
  app.post("/auth/logout", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    const parsed = z
      .object({ refresh_token: z.string().min(1).max(256).optional() })
      .safeParse(req.body ?? {});
    try {
      if (parsed.success && parsed.data.refresh_token) {
        await revokeRefreshToken(db, parsed.data.refresh_token, req.session.userId);
      }
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "auth.logout",
        details: {},
      });
      return reply.send({ ok: true });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get("/moi/eglise", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const { rows: churchRows } = await db.query(
        `SELECT id, code, code_fidele, name, parent_church_id,
                type_organisation, niveau_organisation,
                EXISTS (
                  SELECT 1 FROM churches enfant
                   WHERE enfant.parent_church_id = churches.id
                ) AS a_des_annexes,
                city, country, phone, email, status,
                logo_url, banniere_url, couleur_principale, devise,
                fuseau_horaire, description, horaires_cultes,
                nom_temple, temple_reduit, abreviation, commune, pays,
                prefere_temple_reduit, modele_financier,
                pays_facturation_iso,
                pays_facturation_date_effet::text AS pays_facturation_date_effet
           FROM churches WHERE id = $1`,
        [req.session.churchId],
      );
      const church = churchRows[0]
        ? { ...churchRows[0], ...champsOrganisation(churchRows[0]) }
        : churchRows[0];
      if (!church) return reply.code(404).send({ error: "not_found", message: "Église introuvable." });

      const { rows: userRows } = await db.query(
        `SELECT id, full_name, email, phone FROM users WHERE id = $1`,
        [req.session.userId],
      );

      // Toutes les églises de l'utilisateur (pour changer d'église active).
      const { rows: memberships } = await db.query(
        `SELECT cu.role, c.id, c.code, c.code_fidele, c.name, c.city, c.parent_church_id,
                c.type_organisation, c.niveau_organisation,
                EXISTS (
                  SELECT 1 FROM churches enfant
                   WHERE enfant.parent_church_id = c.id
                ) AS a_des_annexes,
                c.status,
                c.logo_url, c.banniere_url, c.couleur_principale, c.devise,
                c.fuseau_horaire, c.description, c.horaires_cultes,
                c.nom_temple, c.temple_reduit, c.abreviation, c.commune,
                c.pays, c.country, c.prefere_temple_reduit,
                c.modele_financier, c.pays_facturation_iso,
                c.pays_facturation_date_effet::text AS pays_facturation_date_effet
           FROM church_users cu
           JOIN churches c ON c.id = cu.church_id
          WHERE cu.user_id = $1
          ORDER BY cu.created_at ASC`,
        [req.session.userId],
      );

      return reply.send({
        user: userRows[0],
        church,
        role: req.session.role,
        eglises: memberships.map((m) => ({
          role: m.role,
          church: {
            id: m.id,
            code: m.code,
            code_fidele: m.code_fidele,
            name: m.name,
            city: m.city,
            parent_church_id: m.parent_church_id,
            a_des_annexes: m.a_des_annexes === true,
            status: m.status,
            logo_url: m.logo_url,
            couleur_principale: m.couleur_principale,
            devise: m.devise,
            fuseau_horaire: m.fuseau_horaire,
            description: m.description,
            horaires_cultes: m.horaires_cultes,
            nom_temple: m.nom_temple,
            temple_reduit: m.temple_reduit,
            abreviation: m.abreviation,
            commune: m.commune,
            pays: m.pays,
            country: m.country,
            prefere_temple_reduit: m.prefere_temple_reduit,
            modele_financier: m.modele_financier,
            pays_facturation_iso: m.pays_facturation_iso,
            pays_facturation_date_effet: m.pays_facturation_date_effet,
            ...champsOrganisation(m),
          },
        })),
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Mes églises, paginées + recherche : l'écran « Mes églises » charge
  // 50 églises par page et ne demande la suite qu'au défilement. L'église
  // active est toujours en tête de la première page, pour être visible
  // sans recherche. `GET /moi/eglise` reste inchangé (compatibilité).
  app.get("/moi/eglises", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    const parsed = mesEglisesQuerySchema.safeParse(req.query);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Paramètres de recherche invalides.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const { recherche, page, limite } = parsed.data;
    const offset = (page - 1) * limite;
    try {
      const conditions = [`cu.user_id = $1`];
      const values: unknown[] = [req.session.userId];
      if (recherche != null && recherche.trim() !== '') {
        values.push(`%${recherche.trim()}%`);
        conditions.push(
          `(c.name ILIKE $${values.length} OR c.code ILIKE $${values.length} OR c.city ILIKE $${values.length})`,
        );
      }
      // Espaces indépendants (13/11/2026) : le sélecteur ne propose que
      // les églises du même espace, sans changer de tutelle (annexe,
      // membre). La bascule vers un autre espace est refusée par
      // POST /auth/eglise-active ; la liste ne montre donc jamais une
      // église vers laquelle on ne peut pas basculer.
      const { rows: egliseRows } = await db.query<{
        parent_church_id: string | null;
      }>(`SELECT parent_church_id FROM churches WHERE id = $1`, [
        req.session.churchId,
      ]);
      const parentActuel = egliseRows[0]?.parent_church_id ?? null;
      const roleActuel = req.session.role;
      if (roleActuel === "super_admin" || roleActuel === "aide_plateforme") {
        conditions.push(`cu.role IN ('super_admin', 'aide_plateforme')`);
      } else if (roleActuel === "membre") {
        const ancre = parentActuel ?? req.session.churchId;
        values.push(ancre);
        conditions.push(
          `(cu.role = 'membre' AND (c.parent_church_id = $${values.length} OR c.id = $${values.length}))`,
        );
      } else if (parentActuel === null) {
        conditions.push(
          `cu.role IN ('admin_eglise', 'tresorier', 'responsable_culte') AND c.parent_church_id IS NULL`,
        );
      } else {
        // Tutelle autonome, sélecteur limité à sa propre église.
        values.push(req.session.churchId);
        conditions.push(
          `(cu.role IN ('admin_eglise', 'tresorier', 'responsable_culte', 'regie_culte', 'accueil_culte') AND c.id = $${values.length})`,
        );
      }
      const where = `WHERE ${conditions.join(" AND ")}`;
      const total = await db.query<{ n: string }>(
        `SELECT count(*)::text AS n
           FROM church_users cu
           JOIN churches c ON c.id = cu.church_id
          ${where}`,
        values,
      );
      const { rows: memberships } = await db.query(
        `SELECT cu.role, c.id, c.code, c.code_fidele, c.name,
                c.parent_church_id,
                c.type_organisation, c.niveau_organisation,
                EXISTS (
                  SELECT 1 FROM churches enfant
                   WHERE enfant.parent_church_id = c.id
                ) AS a_des_annexes,
                c.status, c.city, c.logo_url, c.banniere_url,
                c.couleur_principale, c.devise, c.fuseau_horaire,
                c.description, c.horaires_cultes, c.nom_temple,
                c.temple_reduit, c.abreviation, c.commune, c.pays,
                c.country, c.prefere_temple_reduit, c.modele_financier,
                c.pays_facturation_iso,
                c.pays_facturation_date_effet::text AS pays_facturation_date_effet
           FROM church_users cu
           JOIN churches c ON c.id = cu.church_id
          ${where}
          ORDER BY (c.id = $${values.length + 1}) DESC, cu.created_at ASC
          LIMIT $${values.length + 2} OFFSET $${values.length + 3}`,
        [...values, req.session.churchId, limite, offset],
      );
      return reply.send({
        eglises: memberships.map((m) => ({
          role: m.role,
          church: {
            id: m.id,
            code: m.code,
            code_fidele: m.code_fidele,
            name: m.name,
            city: m.city,
            parent_church_id: m.parent_church_id,
            a_des_annexes: m.a_des_annexes === true,
            status: m.status,
            logo_url: m.logo_url,
            banniere_url: m.banniere_url,
            couleur_principale: m.couleur_principale,
            devise: m.devise,
            fuseau_horaire: m.fuseau_horaire,
            description: m.description,
            horaires_cultes: m.horaires_cultes,
            nom_temple: m.nom_temple,
            temple_reduit: m.temple_reduit,
            abreviation: m.abreviation,
            commune: m.commune,
            pays: m.pays,
            country: m.country,
            prefere_temple_reduit: m.prefere_temple_reduit,
            modele_financier: m.modele_financier,
            pays_facturation_iso: m.pays_facturation_iso,
            pays_facturation_date_effet: m.pays_facturation_date_effet,
            ...champsOrganisation(m),
          },
        })),
        total: Number(total.rows[0]?.n ?? 0),
        page,
        limite,
        pages: Math.ceil(Number(total.rows[0]?.n ?? 0) / limite),
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });
}
