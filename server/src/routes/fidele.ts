import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { ageAuMoins13Ans, auditLog, hashPassword, inscriptionMembreParCode, login } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { calculerCotisationFidele } from "../cotisation_fidele.js";
import { reponseQuotaDemandeur } from "../quota_abonnement.js";

/**
 * Modules 15-16 — accès fidèle : inscription par matricule (liaison
 * immédiate si l'e-mail concorde, demande en attente sinon ; champ
 * optionnel `code_fidele` pour restreindre la recherche à une église)
 * et inscription par code fidèle, sans validation (le code fait foi :
 * matricule attribué automatiquement, fiche membre et carte créées tout
 * de suite), validation des liaisons par l'admin, profil `/moi` et
 * lectures limitées à son église et à ses propres données (annonces,
 * cultes, présences, contributions, carte de membre).
 *
 * Un fidèle ne voit jamais les données d'un autre membre, ni les finances
 * globales, ni les écrans d'administration (rôle `membre` seulement).
 */

const inscriptionSchema = z.object({
  email: z.string().email().max(254),
  mot_de_passe: z.string().min(8).max(256),
  matricule: z.string().min(1).max(30),
  /**
   * Code fidèle de l'église (ESC-F-…), optionnel : quand il est fourni,
   * la recherche du membre par matricule est restreinte à cette église
   * (les nouveaux matricules, M-LA-171268-01, sont uniques dans tout le
   * système ; les anciens numéros M-XXXX et M-KA-0001 peuvent encore se
   * répéter d'une église à l'autre). Sans lui, on garde le comportement
   * existant (e-mail concordant, sinon ambiguïté).
   */
  code_fidele: z.string().min(4).max(20).optional(),
  channel: z.enum(["web", "mobile"]).default("mobile"),
  confirmation_13_ans_plus: z.literal(true),
});

export function registerFideleRoutes(app: FastifyInstance, db: Pool) {
  // -- Inscription fidèle : par matricule. E-mail concordant avec la fiche
  // membre → liaison immédiate + connexion. Sinon → demande en attente.
  app.post("/auth/inscription-fidele", async (req, reply) => {
    const parsed = inscriptionSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "E-mail, mot de passe (8 caractères minimum) ou matricule invalide.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const { email, mot_de_passe, matricule, code_fidele, channel } = parsed.data;
    const emailNorm = email.toLowerCase();
    // Saisie normalisée : sans tirets ni espaces, en majuscules — ainsi
    // « M-LA-171268-01 » et « MLA17126801 » trouvent le même membre.
    // La comparaison se fait sur les formes dépouillées, ce qui couvre
    // aussi les anciens matricules stockés sans tirets.
    const matriculeNu = matricule.trim().toUpperCase().replace(/[\s-]/g, "");
    const client = await db.connect();
    try {
      await client.query("BEGIN");

      // Code fidèle fourni : on restreint la recherche à son église
      // (le matricule seul est ambigu entre églises).
      let churchId: string | null = null;
      if (code_fidele) {
        const { rows: churchRows } = await client.query<{ id: string }>(
          `SELECT id FROM churches WHERE upper(code_fidele) = $1 AND status = 'active'`,
          [code_fidele.trim().toUpperCase()],
        );
        if (churchRows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "invalid_code_fidele",
            message: "Code fidèle inconnu. Vérifiez le code donné par votre église.",
          });
        }
        churchId = churchRows[0].id;
      }

      // Le matricule était unique PAR église (anciens numéros) : plusieurs
      // membres peuvent encore le porter. On préfère celui dont l'e-mail
      // concorde ; sinon, un seul
      // candidat actif ; sinon, l'inscription est refusée (ambiguïté).
      const { rows: candidats } = await client.query(
        churchId
          ? `SELECT id, church_id, matricule, full_name, email, user_id, birth_date
               FROM members WHERE upper(replace(replace(matricule, '-', ''), ' ', '')) = $1 AND status = 'actif' AND church_id = $2`
          : `SELECT id, church_id, matricule, full_name, email, user_id, birth_date
               FROM members WHERE upper(replace(replace(matricule, '-', ''), ' ', '')) = $1 AND status = 'actif'`,
        churchId ? [matriculeNu, churchId] : [matriculeNu],
      );
      let member: (typeof candidats)[number] | undefined;
      if (candidats.length === 0) {
        await client.query("ROLLBACK");
        return reply.code(404).send({
          error: "not_found",
          message: "Aucun membre actif avec ce matricule. Vérifiez le matricule ou contactez votre église.",
        });
      }
      const concordants = candidats.filter(
        (m) => (m.email as string | null)?.toLowerCase() === emailNorm,
      );
      if (concordants.length === 1) {
        member = concordants[0];
      } else if (candidats.length === 1) {
        member = candidats[0];
      } else {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "ambiguous_matricule",
          message: "Plusieurs membres portent ce matricule. Vérifiez l'e-mail du membre ou contactez votre église.",
        });
      }

      if (
        member.birth_date &&
        !ageAuMoins13Ans(
          new Date(member.birth_date).toISOString().slice(0, 10),
        )
      ) {
        await client.query("ROLLBACK");
        return reply.code(403).send({
          error: "age_minimum",
          message: "Compte réservé aux 13 ans et plus.",
        });
      }
      if (member.user_id) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "already_linked",
          message: "Ce membre est déjà lié à un compte.",
        });
      }
      const dejaLie = await client.query(
        `SELECT id FROM users WHERE member_id = $1`,
        [member.id],
      );
      if (dejaLie.rowCount && dejaLie.rowCount > 0) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "already_linked",
          message: "Ce membre est déjà lié à un compte.",
        });
      }
      const emailPris = await client.query(
        `SELECT id FROM users WHERE lower(email) = $1`,
        [emailNorm],
      );
      if (emailPris.rowCount && emailPris.rowCount > 0) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "email_taken",
          message: "Cet e-mail est déjà utilisé.",
        });
      }

      const passwordHash = await hashPassword(mot_de_passe);
      const { rows: userRows } = await client.query<{ id: string }>(
        `INSERT INTO users (email, password_hash, full_name)
         VALUES ($1, $2, $3) RETURNING id`,
        [emailNorm, passwordHash, member.full_name as string],
      );
      const userId = userRows[0].id;

      const emailConcorde =
        (member.email as string | null)?.toLowerCase() === emailNorm;

      if (emailConcorde) {
        // Liaison immédiate : compte + appartenance + lien membre.
        await client.query(
          `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
          [userId, member.church_id],
        );
        await client.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [
          userId,
          member.id,
        ]);
        await client.query(`UPDATE members SET user_id = $2 WHERE id = $1`, [
          member.id,
          userId,
        ]);
        await auditLog(client, {
          churchId: member.church_id as string,
          userId,
          action: "fidele.inscrit_lie",
          details: { member_id: member.id },
        });
        await client.query("COMMIT");

        // Connexion immédiate (même réponse que /auth/login).
        const result = await login(db, { email: emailNorm, password: mot_de_passe, channel });
        if (!result.ok) {
          if (result.reason === "capacite_atteinte") {
            return reply.code(409).send({
              error: "capacite_atteinte",
              message: "Compte créé. Capacité du forfait atteinte, contactez l'administrateur de l'église.",
            });
          }
          return reply.code(500).send({
            error: "internal",
            message: "Compte créé, mais la connexion a échoué. Essayez de vous connecter.",
          });
        }
        return reply.code(201).send({
          lie: true,
          message: "Compte créé et lié à votre fiche membre. Bienvenue !",
          token: result.token,
          user: result.user,
          church: result.church,
          eglises: result.eglises,
        });
      }

      // E-mail différent de la fiche : demande en attente de validation.
      const { rows: demandeRows } = await client.query<{ id: string }>(
        `INSERT INTO member_link_requests (member_id, user_id)
         VALUES ($1, $2) RETURNING id`,
        [member.id, userId],
      );
      await auditLog(client, {
        churchId: member.church_id as string,
        userId,
        action: "fidele.demande_liaison",
        details: { member_id: member.id, demande_id: demandeRows[0].id },
      });
      await client.query("COMMIT");
      return reply.code(201).send({
        lie: false,
        demande_id: demandeRows[0].id,
        message:
          "Demande envoyée, l'administrateur de ton église doit la valider. Tu pourras te connecter ensuite.",
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // -- Inscription membre par code fidèle ou eglise_id choisi dans la
  // recherche publique, sans validation : le code fait foi (décision
  // de Bouf, 11 nov. 2026). Église notifiée « Nouveau membre ».
  // Matricule attribué
  // automatiquement, fiche membre et carte créées tout de suite, compte
  // lié immédiatement et session démarrée. L'ancien parcours par
  // matricule (/auth/inscription-fidele, ci-dessous) est conservé pour
  // les membres déjà fichés, mais l'écran n'y renvoie plus.
  app.post("/auth/inscription-par-code", async (req, reply) => {
    try {
      const result = await inscriptionMembreParCode(db, req.body);
      if (!result.ok) {
        if (result.reason === "quota_indisponible") {
          return reply.code(409).send(reponseQuotaDemandeur());
        }
        if (result.reason === "capacite_atteinte") {
          return reply.code(409).send({
            error: "capacite_atteinte",
            message: "Compte créé. Capacité du forfait atteinte, contactez l'administrateur de l'église.",
          });
        }
        const status =
          result.reason === "invalid_input"
            ? 400
            : result.reason === "invalid_code"
              ? 404
              : 409;
        const message =
          result.reason === "invalid_input"
            ? "Nom, e-mail ou téléphone, mot de passe (8 caractères minimum), code fidèle ou église choisie invalide."
            : result.reason === "invalid_code"
              ? "Église introuvable. Vérifiez le code fidèle ou choisissez votre église dans la recherche."
              : result.reason === "phone_taken"
                ? "Ce numéro de téléphone est déjà utilisé."
                : "Cet e-mail est déjà utilisé.";
        return reply.code(status).send({ error: result.reason, message });
      }
      return reply.code(201).send({
        lie: true,
        matricule: result.matricule,
        message: `Compte créé, votre matricule est ${result.matricule}. Bienvenue !`,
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

  // -- Mon profil : utilisateur + église active + rôle + fiche membre liée.
  app.get("/moi", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT u.id, u.full_name, u.email, u.phone, u.member_id,
                m.matricule, m.photo_url,
                c.id AS church_id, c.code, c.code_fidele, c.name, c.parent_church_id, c.city,
                c.country, c.phone AS church_phone, c.email AS church_email,
                c.status, c.logo_url, c.banniere_url, c.couleur_principale, c.devise,
                c.fuseau_horaire, c.description, c.horaires_cultes
           FROM users u
           LEFT JOIN members m ON m.id = u.member_id
           JOIN churches c ON c.id = $2
          WHERE u.id = $1`,
        [req.session.userId, req.session.churchId],
      );
      const r = rows[0];
      if (!r) return reply.code(404).send({ error: "not_found", message: "Profil introuvable." });
      return reply.send({
        user: {
          id: r.id,
          full_name: r.full_name,
          email: r.email,
          phone: r.phone,
          member_id: r.member_id,
          matricule: r.matricule,
          photo_url: r.photo_url,
        },
        church: {
          id: r.church_id,
          code: r.code,
          code_fidele: r.code_fidele,
          name: r.name,
          parent_church_id: r.parent_church_id,
          city: r.city,
          country: r.country,
          phone: r.church_phone,
          email: r.church_email,
          status: r.status,
          logo_url: r.logo_url,
          banniere_url: r.banniere_url,
          couleur_principale: r.couleur_principale,
          devise: r.devise,
          fuseau_horaire: r.fuseau_horaire,
          description: r.description,
          horaires_cultes: r.horaires_cultes,
        },
        role: req.session.role,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Demandes de liaison en attente de mon église (admin seulement).
  app.get(
    "/membres/demandes-liaison",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT r.id, r.status, r.created_at,
                  m.id AS member_id, m.matricule, m.full_name AS membre_nom,
                  m.email AS membre_email,
                  u.id AS user_id, u.email AS user_email, u.full_name AS user_nom
             FROM member_link_requests r
             JOIN members m ON m.id = r.member_id
             JOIN users u ON u.id = r.user_id
            WHERE m.church_id = $1 AND r.status = 'en_attente'
            ORDER BY r.created_at ASC`,
          [req.session.churchId],
        );
        return reply.send({ demandes: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Valider / refuser une demande de liaison (admin seulement).
  async function deciderDemande(
    req: FastifyRequest,
    reply: FastifyReply,
    accepter: boolean,
  ) {
    const id = (req.params as { id: string }).id;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `SELECT r.id, r.status, r.member_id, r.user_id, m.church_id
           FROM member_link_requests r
           JOIN members m ON m.id = r.member_id
          WHERE r.id = $1 AND m.church_id = $2`,
        [id, req.session.churchId],
      );
      const demande = rows[0];
      if (!demande) {
        await client.query("ROLLBACK");
        return reply.code(404).send({
          error: "not_found",
          message: "Demande introuvable dans votre église.",
        });
      }
      if (demande.status !== "en_attente") {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "already_decided",
          message: "Cette demande a déjà été décidée.",
        });
      }
      if (accepter) {
        const dejaLie = await client.query(
          `SELECT id FROM users WHERE member_id = $1`,
          [demande.member_id],
        );
        if (dejaLie.rowCount && dejaLie.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "already_linked",
            message: "Ce membre est déjà lié à un autre compte.",
          });
        }
        await client.query(
          `UPDATE member_link_requests
              SET status = 'valide', decided_by = $2, decided_at = now()
            WHERE id = $1`,
          [id, req.session.userId],
        );
        await client.query(
          `INSERT INTO church_users (user_id, church_id, role)
           VALUES ($1, $2, 'membre')
           ON CONFLICT (user_id, church_id) DO NOTHING`,
          [demande.user_id, demande.church_id],
        );
        await client.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [
          demande.user_id,
          demande.member_id,
        ]);
        await client.query(`UPDATE members SET user_id = $2 WHERE id = $1`, [
          demande.member_id,
          demande.user_id,
        ]);
      } else {
        await client.query(
          `UPDATE member_link_requests
              SET status = 'refuse', decided_by = $2, decided_at = now()
            WHERE id = $1`,
          [id, req.session.userId],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: accepter ? "fidele.liaison_validee" : "fidele.liaison_refusee",
        details: { demande_id: id, member_id: demande.member_id },
      });
      await client.query("COMMIT");
      return reply.send({
        id,
        status: accepter ? "valide" : "refuse",
        message: accepter
          ? "Liaison validée : le fidèle peut se connecter."
          : "Demande refusée.",
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  }

  app.post(
    "/membres/demandes-liaison/:id/valider",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    (req, reply) => deciderDemande(req, reply, true),
  );
  app.post(
    "/membres/demandes-liaison/:id/refuser",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    (req, reply) => deciderDemande(req, reply, false),
  );

  // -- Lectures fidèle (rôle membre, SON église, SES données).
  // -- Mes annonces, avec le nombre de non lues (table annonces_lectures,
  //    migration 018 : une ligne par annonce lue, le compteur est calculé).
  app.get(
    "/moi/annonces",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        const { rows } = await db.query(
          `WITH RECURSIVE ancetres AS (
             SELECT id, parent_church_id FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id, c.parent_church_id
               FROM churches c
               JOIN ancetres a ON c.id = a.parent_church_id
           )
           SELECT an.id, an.title, an.body, an.broadcast, an.created_at,
                  an.church_id, ch.name AS eglise_nom
             FROM announcements an
             JOIN churches ch ON ch.id = an.church_id
            WHERE an.church_id = $1
               OR (an.church_id IN (SELECT id FROM ancetres) AND an.broadcast = TRUE)
            ORDER BY an.created_at DESC
            LIMIT 100`,
          [req.session.churchId],
        );
        // Non lues : annonces visibles sans ligne de lecture pour ce membre.
        // Sans membre lié, toutes les annonces visibles comptent comme non lues.
        let nonLues = rows.length;
        if (memberId) {
          const { rows: compte } = await db.query<{ n: string }>(
            `WITH RECURSIVE ancetres AS (
               SELECT id, parent_church_id FROM churches WHERE id = $1
               UNION ALL
               SELECT c.id, c.parent_church_id
                 FROM churches c
                 JOIN ancetres a ON c.id = a.parent_church_id
             )
             SELECT count(*)::text AS n FROM announcements an
              WHERE (an.church_id = $1
                 OR (an.church_id IN (SELECT id FROM ancetres) AND an.broadcast = TRUE))
                AND NOT EXISTS (
                  SELECT 1 FROM annonces_lectures l
                   WHERE l.annonce_id = an.id AND l.member_id = $2
                )`,
            [req.session.churchId, memberId],
          );
          nonLues = Number(compte[0]?.n ?? 0);
        }
        return reply.send({ annonces: rows, non_lues: nonLues });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Marquer une de mes annonces comme lue (idempotente).
  app.post(
    "/moi/annonces/:id/lue",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const annonceId = (req.params as { id: string }).id;
        const { rows: visibles } = await db.query(
          `WITH RECURSIVE ancetres AS (
             SELECT id, parent_church_id FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id, c.parent_church_id
               FROM churches c
               JOIN ancetres a ON c.id = a.parent_church_id
           )
           SELECT id FROM announcements
            WHERE id = $2
              AND (church_id = $1
                OR (church_id IN (SELECT id FROM ancetres) AND broadcast = TRUE))`,
          [req.session.churchId, annonceId],
        );
        if (visibles.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Annonce introuvable dans votre église.",
          });
        }
        await db.query(
          `INSERT INTO annonces_lectures (annonce_id, member_id)
           VALUES ($1, $2) ON CONFLICT (annonce_id, member_id) DO NOTHING`,
          [annonceId, memberId],
        );
        return reply.send({ lue: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/moi/cultes",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        // `serai_present` : le fidèle a confirmé sa présence à ce culte
        // (table culte_rsvp, migration 020). Sans membre lié, faux partout.
        const memberId = await memberIdDe(req.session.userId);
        const { rows } = await db.query(
          `SELECT cultes.id, cultes.church_id, cultes.culte_type_id,
                  cultes.titre, cultes.date_heure, cultes.lieu,
                  cultes.orateur, cultes.theme, cultes.created_at,
                  (r.id IS NOT NULL) AS serai_present
             FROM cultes
             LEFT JOIN culte_rsvp r
               ON r.culte_id = cultes.id AND r.member_id = $2
            WHERE cultes.church_id = $1 AND cultes.date_heure >= now()
            ORDER BY cultes.date_heure ASC
            LIMIT 50`,
          [req.session.churchId, memberId],
        );
        return reply.send({ cultes: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- « Je serai présent » au prochain culte (migration 020) : simple
  //    annonce de présence, idempotente. Ne crée pas une présence
  //    pointée (le pointage reste T5) et ne compte pas dans les
  //    statistiques de présence.
  app.post(
    "/moi/cultes/:id/present",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const culteId = (req.params as { id: string }).id;
        const { rows: cultes } = await db.query(
          `SELECT id FROM cultes
            WHERE id = $1 AND church_id = $2 AND date_heure >= now()`,
          [culteId, req.session.churchId],
        );
        if (cultes.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Culte introuvable ou déjà passé dans votre église.",
          });
        }
        await db.query(
          `INSERT INTO culte_rsvp (church_id, culte_id, member_id)
           VALUES ($1, $2, $3)
           ON CONFLICT (member_id, culte_id) DO NOTHING`,
          [req.session.churchId, culteId, memberId],
        );
        return reply.send({ present: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/moi/cultes/:id/present",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const culteId = (req.params as { id: string }).id;
        await db.query(
          `DELETE FROM culte_rsvp
            WHERE culte_id = $1 AND member_id = $2 AND church_id = $3`,
          [culteId, memberId, req.session.churchId],
        );
        return reply.send({ present: false });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Activités à venir (V1, migration 039) : publiées seulement,
  //    à venir seulement, de SON église. Les brouillons ne sortent
  //    jamais ici, pas plus que les activités passées. `serai_present`
  //    : le fidèle a confirmé sa présence à cette activité
  //    (table activite_rsvp, migration 040). Sans membre lié, faux
  //    partout.
  app.get(
    "/moi/activites",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        const { rows } = await db.query(
          `SELECT a.id, a.church_id, a.titre, a.description, a.date_heure,
                  a.lieu, a.responsable, a.statut, a.photos, a.created_at,
                  (r.id IS NOT NULL) AS serai_present
             FROM activites a
             LEFT JOIN activite_rsvp r
               ON r.activite_id = a.id AND r.member_id = $2
            WHERE a.church_id = $1 AND a.statut = 'publié'
              AND a.date_heure >= now()
            ORDER BY a.date_heure ASC
            LIMIT 50`,
          [req.session.churchId, memberId],
        );
        return reply.send({ activites: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Une activité publiée de mon église, ouverte depuis la cloche
  //    ou le push. Brouillon et autre église, 404. Date passée
  //    lisible, la notification reste ouvrable après l'activité.
  app.get(
    "/moi/activites/:id",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        const { rows } = await db.query(
          `SELECT a.id, a.church_id, a.titre, a.description, a.date_heure,
                  a.lieu, a.responsable, a.statut, a.visibilite, a.photos,
                  a.created_at, (r.id IS NOT NULL) AS serai_present
             FROM activites a
             LEFT JOIN activite_rsvp r
               ON r.activite_id = a.id AND r.member_id = $3
            WHERE a.id = $1 AND a.church_id = $2 AND a.statut = 'publié'`,
          [(req.params as { id: string }).id, req.session.churchId, memberId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Activité introuvable ou non publiée dans votre église.",
          });
        }
        return reply.send({ activite: rows[0] });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- « Je serai présent » à une activité (migration 040) : même
  //    motif que le culte (migration 020), avec une différence
  //    voulue : le doublon est refusé en 409 (modèle Connexion
  //    Prophétique), la route culte restant idempotente pour ne pas
  //    casser son contrat existant. L'annulation supprime la ligne,
  //    la reprise est donc toujours possible. Ne crée pas une
  //    présence pointée et ne compte pas dans les statistiques.
  app.post(
    "/moi/activites/:id/present",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const activiteId = (req.params as { id: string }).id;
        const { rows: activites } = await db.query(
          `SELECT id FROM activites
            WHERE id = $1 AND church_id = $2 AND statut = 'publié'
              AND date_heure >= now()`,
          [activiteId, req.session.churchId],
        );
        if (activites.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Activité introuvable, non publiée ou déjà passée dans votre église.",
          });
        }
        const inseree = await db.query(
          `INSERT INTO activite_rsvp (church_id, activite_id, member_id)
           VALUES ($1, $2, $3)
           ON CONFLICT (member_id, activite_id) DO NOTHING
           RETURNING id`,
          [req.session.churchId, activiteId, memberId],
        );
        if ((inseree.rowCount ?? 0) === 0) {
          return reply.code(409).send({
            error: "deja_confirme",
            message: "Présence déjà confirmée pour cette activité.",
          });
        }
        return reply.send({ present: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/moi/activites/:id/present",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const activiteId = (req.params as { id: string }).id;
        await db.query(
          `DELETE FROM activite_rsvp
            WHERE activite_id = $1 AND member_id = $2 AND church_id = $3`,
          [activiteId, memberId, req.session.churchId],
        );
        return reply.send({ present: false });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/moi/presences",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows } = await db.query(
          `SELECT p.id, p.event_id, p.culte_id, p.member_id, p.statut, p.mode,
                  p.pointe_at, m.full_name AS membre_nom,
                  c.titre AS culte_titre, e.title AS evenement_titre
             FROM presences p
             JOIN members m ON m.id = p.member_id
             LEFT JOIN cultes c ON c.id = p.culte_id
             LEFT JOIN events e ON e.id = p.event_id
            WHERE p.member_id = $1 AND p.church_id = $2
            ORDER BY p.pointe_at DESC
            LIMIT 100`,
          [memberId, req.session.churchId],
        );
        return reply.send({ presences: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/moi/contributions",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows } = await db.query(
          `SELECT co.id, co.type, co.amount_fcfa, co.payment_method,
                  co.status, co.note, co.member_id,
                  co.created_at, m.full_name AS membre_nom,
                  m.matricule AS membre_matricule
             FROM contributions co
             LEFT JOIN members m ON m.id = co.member_id
            WHERE co.member_id = $1 AND co.church_id = $2
            ORDER BY co.created_at DESC
            LIMIT 100`,
          [memberId, req.session.churchId],
        );
        return reply.send({ contributions: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Ma carte de membre : fiche membre + église (réutilise la carte
  // existante côté Flutter — MemberDetailScreen — sans la reconstruire).
  app.get(
    "/moi/carte",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows: memberRows } = await db.query(
          `SELECT id, church_id, matricule, full_name, phone, email,
                  birth_date, department, fonction, poste, cell_group, status, created_at,
                  photo_url,
                  (SELECT b.date_bapteme FROM baptemes b
                    WHERE b.member_id = members.id
                    ORDER BY b.date_bapteme DESC LIMIT 1) AS bapteme_date
             FROM members WHERE id = $1 AND church_id = $2`,
          [memberId, req.session.churchId],
        );
        const member = memberRows[0];
        if (!member) {
          return reply.code(404).send({ error: "not_found", message: "Membre introuvable." });
        }
        const { rows: churchRows } = await db.query(
          // Route membre seulement : le code de tutelle (`code`)
          // n'est pas renvoyé au fidèle (écart E-01) ; le verso de
          // la carte affiche le code fidèle, jamais la tutelle.
          `SELECT id, code_fidele, name, parent_church_id, city, commune, country, phone,
                  email, status, logo_url, banniere_url, couleur_principale, devise,
                  fuseau_horaire, description, horaires_cultes
             FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        // Fonction déjà dans member (colonne members.fonction) ;
        // statut cotisation calculé réel (maquette refonte, point 86).
        const cotisation = await calculerCotisationFidele(
          db,
          req.session.churchId,
          memberId,
        );
        return reply.send({ member, church: churchRows[0], cotisation });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Ma cotisation : montant, périodicité, payé, reste et échéance
  //    du fidèle connecté seulement (isolation église + lui-même).
  app.get(
    "/moi/cotisation",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const cotisation = await calculerCotisationFidele(
          db,
          req.session.churchId,
          memberId,
        );
        return reply.send(cotisation);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Mon fil de messages avec mon église mère ou ma tutelle
  //    (migration 020) : conversation privée, dans l'application, pas
  //    par e-mail. Le fidèle écrit, l'église répond depuis son espace.
  app.get(
    "/moi/messages",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        // Destinataire affiché : l'église mère (premier ancêtre) ou
        // mon église si elle n'a pas de mère.
        const { rows: dest } = await db.query(
          `WITH RECURSIVE ancetres AS (
             SELECT id, parent_church_id, name FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id, c.parent_church_id, c.name
               FROM churches c
               JOIN ancetres a ON c.id = a.parent_church_id
           )
           SELECT name FROM ancetres
            WHERE parent_church_id IS NULL LIMIT 1`,
          [req.session.churchId],
        );
        const { rows } = await db.query(
          `SELECT id, auteur, corps, created_at
             FROM messages_fidele
            WHERE member_id = $1 AND church_id = $2
            ORDER BY created_at ASC
            LIMIT 200`,
          [memberId, req.session.churchId],
        );
        return reply.send({
          destinataire_nom: dest[0]?.name ?? null,
          messages: rows,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/moi/messages",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      const parsed = z
        .object({ corps: z.string().min(1).max(5000) })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Écrivez votre message.",
        });
      }
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows } = await db.query(
          `INSERT INTO messages_fidele (church_id, member_id, auteur, corps)
           VALUES ($1, $2, 'membre', $3)
           RETURNING id, auteur, corps, created_at`,
          [req.session.churchId, memberId, parsed.data.corps.trim()],
        );
        return reply.code(201).send({ message: rows[0] });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Mes notifications ciblées (maquette §5.1) : lignes réelles de
  //    la table notifications adressées à MON compte, dans MON
  //    église (rappel chaîne de prière inséré à la réservation,
  //    message ciblé de l'église). Annulées et échecs d'envoi exclus.
  //    Un rappel programmé dans le futur n'est pas encore une
  //    notification : il paraît à son heure, pas avant. lue_at dit
  //    l'état lu, la cloche ne compte que les non lues.
  //    Aucune notification inventée, aucune écriture à la lecture.
  //    Admin aussi, reçu Offrir adressé à son compte seulement.
  app.get(
    "/moi/notifications",
    {
      preHandler: [
        requireAuth(db),
        requireRole("membre", "admin_eglise", "tresorier", "responsable_culte"),
      ],
    },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, canal, titre, message, statut, type, reference_id,
                  envoyer_le, created_at, lue_at
             FROM notifications
            WHERE church_id = $1 AND user_id = $2
              AND statut IN ('en_attente', 'envoyee')
              AND (envoyer_le IS NULL OR envoyer_le <= now())
            ORDER BY coalesce(envoyer_le, created_at) DESC
            LIMIT 50`,
          [req.session.churchId, req.session.userId],
        );
        return reply.send({ notifications: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Marquer une de mes notifications lue, à son ouverture.
  //    Idempotent, limité à mon compte et mon église.
  app.post(
    "/moi/notifications/:id/lue",
    {
      preHandler: [
        requireAuth(db),
        requireRole("membre", "admin_eglise", "tresorier", "responsable_culte"),
      ],
    },
    async (req, reply) => {
      try {
        const { rowCount } = await db.query(
          `UPDATE notifications
              SET lue_at = coalesce(lue_at, now())
            WHERE id = $1 AND church_id = $2 AND user_id = $3`,
          [
            (req.params as { id: string }).id,
            req.session.churchId,
            req.session.userId,
          ],
        );
        if (!rowCount) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Notification introuvable." });
        }
        return reply.send({ ok: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Mes demandes de rendez-vous auprès de mon pasteur
  //    (migration 022) : le fidèle demande, avec la date souhaitée et
  //    le motif seulement. Les créneaux du pasteur s'afficheront ici
  //    quand ils seront définis ; la gestion côté admin et le radar
  //    restent la tranche T6.
  app.get(
    "/moi/rendez-vous",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows } = await db.query(
          `SELECT id, date_souhaitee, creneau, motif, statut, created_at
             FROM rendez_vous
            WHERE member_id = $1 AND church_id = $2
            ORDER BY created_at DESC
            LIMIT 50`,
          [memberId, req.session.churchId],
        );
        return reply.send({ rendez_vous: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/moi/rendez-vous",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      const parsed = z
        .object({
          date_souhaitee: z
            .string()
            .regex(/^\d{4}-\d{2}-\d{2}$/, "Date invalide."),
          creneau: z.string().min(1).max(50).optional(),
          motif: z.string().min(1).max(1000),
        })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Choisissez une date et écrivez votre motif.",
        });
      }
      const dateSouhaitee = parsed.data.date_souhaitee;
      const date = new Date(`${dateSouhaitee}T00:00:00Z`);
      if (Number.isNaN(date.getTime())) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Date invalide.",
        });
      }
      const maintenant = new Date();
      const aujourdHui = new Date(
        Date.UTC(
          maintenant.getUTCFullYear(),
          maintenant.getUTCMonth(),
          maintenant.getUTCDate(),
        ),
      );
      if (date < aujourdHui) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "La date souhaitée doit être aujourd'hui ou plus tard.",
        });
      }
      try {
        const memberId = await memberIdDe(req.session.userId);
        if (!memberId) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun membre lié à ce compte.",
          });
        }
        const { rows } = await db.query(
          `INSERT INTO rendez_vous (church_id, member_id, date_souhaitee, creneau, motif)
           VALUES ($1, $2, $3, $4, $5)
           RETURNING id, date_souhaitee, creneau, motif, statut, created_at`,
          [
            req.session.churchId,
            memberId,
            dateSouhaitee,
            parsed.data.creneau?.trim() || null,
            parsed.data.motif.trim(),
          ],
        );
        return reply.code(201).send({ rendez_vous: rows[0] });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Créneaux actifs de mon pasteur (corrections audit 63, tranche 3,
  //    E-RV1, migration 033) : seuls les créneaux actifs de mon église,
  //    triés par période puis par création. Vide tant que le pasteur
  //    n'a rien défini : aucun créneau inventé.
  app.get(
    "/moi/rendez-vous/creneaux",
    { preHandler: [requireAuth(db), requireRole("membre")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, periode, libelle, actif, created_at
             FROM creneaux_pasteur
            WHERE church_id = $1 AND actif = true
            ORDER BY CASE periode
                       WHEN 'matin' THEN 0
                       WHEN 'apres-midi' THEN 1
                       ELSE 2
                     END,
                     created_at ASC`,
          [req.session.churchId],
        );
        return reply.send({ creneaux: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Fils des fidèles, côté église (admin seulement) : les fils des
  //    membres de mon église et de ses annexes (récursif), avec le
  //    dernier message. La lecture et la réponse côté admin arrivent
  //    avec l'écran dédié ; les routes sont prêtes.
  app.get(
    "/messages-fidele",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `WITH RECURSIVE descendants AS (
             SELECT id FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id FROM churches c
               JOIN descendants d ON c.parent_church_id = d.id
           )
           SELECT mf.member_id, m.full_name AS membre_nom,
                  m.matricule AS membre_matricule,
                  count(*)::int AS nombre,
                  max(mf.created_at) AS dernier_at
             FROM messages_fidele mf
             JOIN members m ON m.id = mf.member_id
            WHERE mf.church_id IN (SELECT id FROM descendants)
            GROUP BY mf.member_id, m.full_name, m.matricule
            ORDER BY dernier_at DESC`,
          [req.session.churchId],
        );
        return reply.send({ fils: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/messages-fidele/:memberId",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = z
        .object({ corps: z.string().min(1).max(5000) })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Écrivez votre message.",
        });
      }
      try {
        const memberId = (req.params as { memberId: string }).memberId;
        const { rows: membres } = await db.query(
          `WITH RECURSIVE descendants AS (
             SELECT id FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id FROM churches c
               JOIN descendants d ON c.parent_church_id = d.id
           )
           SELECT id, church_id FROM members
            WHERE id = $2 AND church_id IN (SELECT id FROM descendants)`,
          [req.session.churchId, memberId],
        );
        const membre = membres[0];
        if (!membre) {
          return reply.code(404).send({
            error: "not_found",
            message: "Membre introuvable dans votre église ou ses annexes.",
          });
        }
        const { rows } = await db.query(
          `INSERT INTO messages_fidele (church_id, member_id, auteur, corps)
           VALUES ($1, $2, 'eglise', $3)
           RETURNING id, auteur, corps, created_at`,
          [membre.church_id, memberId, parsed.data.corps.trim()],
        );
        return reply.code(201).send({ message: rows[0] });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  async function memberIdDe(userId: string): Promise<string | null> {
    const { rows } = await db.query<{ member_id: string | null }>(
      `SELECT member_id FROM users WHERE id = $1`,
      [userId],
    );
    return rows[0]?.member_id ?? null;
  }
}
