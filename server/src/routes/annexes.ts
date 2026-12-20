import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { dbError, refuserSiTutelle, requireAuth, requireRole } from "../middleware.js";
import { estDescendante } from "../identite.js";
import { auditLog } from "../auth.js";
import { notifierAdminsEglise } from "../tutelle.js";
import {
  MODULES_ACTIVABLES,
  MODULES_NOYAU,
  type ModuleInfo,
} from "../modules.js";

/**
 * Mes annexes : la mère voit directement ce qui se passe dans ses
 * églises sous tutelle, sans changer d'église.
 *
 * GET /annexes     — mes descendantes (tous niveaux, récursif), avec
 *                     nom, code, ville, statut, niveau, membres actifs,
 *                     contributions confirmées et total des entrées.
 *                     Recherche `?q=` sur le nom, le code ou la ville.
 * GET /annexes/:id — détail d'une annexe : mêmes chiffres, dépenses
 *                     confirmées, cultes, présences, annonces, et état
 *                     de ses modules.
 * GET /annexes/:id/membres  — membres de l'annexe en nominatif (nom,
 *                     matricule, fonction, département, contact),
 *                     recherche `?q=` et pagination `?limit=&offset=`
 *                     avec `total` et `next_offset`.
 * GET /annexes/:id/finances — soldes (caisse, contributions
 *                     confirmées, dépenses), contributions récentes
 *                     et dépenses récentes, chacune paginée avec
 *                     son `total` et son `next_offset`
 *                     (`contributions_offset` et `depenses_offset`
 *                     avancent chaque liste séparément, `offset`
 *                     vaut pour les deux).
 *
 * Admin de la mère seulement. L'annexe doit être une descendante de
 * l'église de la session, sinon 403 : l'annexe ne voit ni ses sœurs
 * ni l'intérieur de la mère, un membre ne voit rien de tout cela.
 * Décision Axel, mère voit tutelle et peut relever une personne
 * de ses fonctions. Aucune nomination mère, autonomie quotidienne
 * tutelle préservée, révocation auditée effet immédiat.
 */

/** Pagination réelle : page bornée, suite par `next_offset`, jamais
 *  de plafond sur le total accessible. */
function pagination(query: { limit?: string; offset?: string }): {
  limit: number;
  offset: number;
} | null {
  const limit = query.limit === undefined ? 50 : Number(query.limit);
  const offset = query.offset === undefined ? 0 : Number(query.offset);
  if (
    !Number.isInteger(limit) ||
    limit < 1 ||
    limit > 200 ||
    !Number.isInteger(offset) ||
    offset < 0
  ) {
    return null;
  }
  return { limit, offset };
}

/** Échappe les jokers LIKE d'une recherche libre. */
function motifRecherche(q: string): string {
  return `%${q.replace(/[\\%_]/g, "\\$&")}%`;
}

export function registerAnnexesRoutes(app: FastifyInstance, db: Pool) {
  /**
   * Garde commune du détail : l'église visée existe et est une
   * descendante de l'église de la session. Renvoie son id, ou null
   * après avoir envoyé 404 / 403.
   */
  async function annexeDescendante(
    req: { params: unknown; session: { churchId: string } },
    reply: {
      code: (n: number) => { send: (b: unknown) => unknown };
    },
  ): Promise<string | null> {
    const id = (req.params as { id: string }).id;
    const { rows } = await db.query(`SELECT id FROM churches WHERE id = $1`, [
      id,
    ]);
    if (rows.length === 0) {
      reply
        .code(404)
        .send({ error: "not_found", message: "Église introuvable." });
      return null;
    }
    if (!(await estDescendante(db, req.session.churchId, id))) {
      reply.code(403).send({
        error: "forbidden",
        message: "Cette église n'est pas une de vos annexes.",
      });
      return null;
    }
    return id;
  }

  app.get(
    "/annexes",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        if (await refuserSiTutelle(db, req.session.churchId, reply)) return reply;
        const q = ((req.query as { q?: string }).q ?? "").trim();
        const params: unknown[] = [req.session.churchId];
        let filtre = "";
        if (q) {
          params.push(`%${q}%`);
          filtre = ` AND (c.name ILIKE $2 OR c.code ILIKE $2 OR c.city ILIKE $2)`;
        }
        const { rows } = await db.query(
          `SELECT v.eglise_id, v.eglise_nom, v.niveau,
                  v.membres_actifs, v.nombre_contributions, v.total_fcfa,
                  c.code AS eglise_code, c.city AS eglise_ville,
                  c.status AS eglise_statut
             FROM v_rapports_consolides v
             JOIN churches c ON c.id = v.eglise_id
            WHERE v.eglise_mere_id = $1${filtre}
            ORDER BY v.niveau ASC, v.eglise_nom ASC`,
          params,
        );
        return reply.send({
          annexes: rows.map((r) => ({
            eglise_id: r.eglise_id,
            eglise_nom: r.eglise_nom,
            eglise_code: r.eglise_code,
            eglise_ville: r.eglise_ville,
            eglise_statut: r.eglise_statut,
            niveau: Number(r.niveau),
            membres_actifs: Number(r.membres_actifs),
            nombre_contributions: Number(r.nombre_contributions),
            total_fcfa: Number(r.total_fcfa),
          })),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/annexes/:id",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        const { rows: eglises } = await db.query(
          `SELECT id, code, name, city, status, parent_church_id
             FROM churches WHERE id = $1`,
          [id],
        );
        const eglise = eglises[0];
        if (!eglise) {
          return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
        }
        if (!(await estDescendante(db, req.session.churchId, id))) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Cette église n'est pas une de vos annexes.",
          });
        }
        const { rows: chiffres } = await db.query(
          `SELECT
             (SELECT count(*)::int FROM members m WHERE m.church_id = $1 AND m.status = 'actif') AS membres_actifs,
             (SELECT count(*)::int FROM contributions co
               WHERE co.church_id = $1 AND co.type IN ('dime','offrande','don') AND co.status = 'confirme') AS nombre_contributions,
             (SELECT coalesce(sum(amount_fcfa), 0)::int FROM contributions co
               WHERE co.church_id = $1 AND co.type IN ('dime','offrande','don') AND co.status = 'confirme') AS total_fcfa,
             (SELECT coalesce(sum(amount_fcfa), 0)::int FROM contributions co
               WHERE co.church_id = $1 AND co.type = 'depense' AND co.status = 'confirme') AS depenses_fcfa,
             (SELECT count(*)::int FROM cultes cu WHERE cu.church_id = $1) AS cultes,
             (SELECT count(*)::int FROM presences p WHERE p.church_id = $1) AS presences,
             (SELECT count(*)::int FROM announcements a WHERE a.church_id = $1) AS annonces`,
          [id],
        );
        // Supervision mère, lecture seule. Activité Projection,
        // Mélangeur et Direct de la tutelle, sans contenu média,
        // sans jeton, sans clé, sans chemin local.
        // L'annexe garde son accès autonome, la mère ne bloque rien.
        const { rows: projectionRows } = await db.query(
          `SELECT
             count(*)::int AS demandes,
             count(*) FILTER (WHERE statut = 'en_attente')::int AS en_attente,
             count(*) FILTER (WHERE statut = 'projetee')::int AS projetees,
             count(*) FILTER (WHERE direct = TRUE)::int AS directes,
             count(*) FILTER (WHERE transport = 'local')::int AS locales
           FROM projection_tablette_demandes
           WHERE church_id = $1
             AND cree_le > now() - interval '30 days'`,
          [id],
        );
        const { rows: sessionsRows } = await db.query(
          `SELECT count(*)::int AS sessions_actives
             FROM projection_tablette_sessions
            WHERE church_id = $1
              AND appaire_le IS NOT NULL
              AND revoquee = FALSE
              AND session_expire_le > now()`,
          [id],
        );
        const { rows: recentesRows } = await db.query(
          `SELECT titre, type, statut, transport, direct,
                  envoyeur_nom, envoyeur_role, cree_le
             FROM projection_tablette_demandes
            WHERE church_id = $1
              AND cree_le > now() - interval '30 days'
            ORDER BY cree_le DESC
            LIMIT 10`,
          [id],
        );
        const projection = {
          demandes: Number(projectionRows[0]?.demandes ?? 0),
          en_attente: Number(projectionRows[0]?.en_attente ?? 0),
          projetees: Number(projectionRows[0]?.projetees ?? 0),
          directes: Number(projectionRows[0]?.directes ?? 0),
          locales: Number(projectionRows[0]?.locales ?? 0),
          sessions_actives: Number(sessionsRows[0]?.sessions_actives ?? 0),
          recentes: recentesRows.map((r) => ({
            titre: r.titre,
            type: r.type,
            statut: r.statut,
            transport: r.transport,
            direct: r.direct === true,
            envoyeur_nom: r.envoyeur_nom,
            envoyeur_role: r.envoyeur_role,
            cree_le: r.cree_le,
          })),
        };
        // Tous les modules sont actifs pour toutes les églises (règle
        // du 11/11/2026) : plus d'état à lire en base.
        const modules: (ModuleInfo & { actif: boolean })[] = [
          ...MODULES_NOYAU.map((m) => ({ ...m, actif: true })),
          ...MODULES_ACTIVABLES.map((m) => ({ ...m, actif: true })),
        ];
        const c = chiffres[0];
        return reply.send({
          eglise: {
            id: eglise.id,
            code: eglise.code,
            name: eglise.name,
            city: eglise.city,
            status: eglise.status,
            parent_church_id: eglise.parent_church_id,
          },
          membres_actifs: Number(c.membres_actifs),
          nombre_contributions: Number(c.nombre_contributions),
          total_fcfa: Number(c.total_fcfa),
          depenses_fcfa: Number(c.depenses_fcfa),
          cultes: Number(c.cultes),
          presences: Number(c.presences),
          annonces: Number(c.annonces),
          modules,
          projection,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Membres de l'annexe en nominatif, lecture seule. --------------------
  app.get(
    "/annexes/:id/membres",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const page = pagination(req.query as { limit?: string; offset?: string });
        if (!page) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Pagination invalide (limit 1 à 200, offset 0 ou plus).",
          });
        }
        const id = await annexeDescendante(req, reply);
        if (!id) return reply;
        const q = ((req.query as { q?: string }).q ?? "").trim();
        const conditions = ["m.church_id = $1"];
        const values: unknown[] = [id];
        if (q) {
          values.push(motifRecherche(q));
          const n = values.length;
          conditions.push(
            `(m.full_name ILIKE $${n} ESCAPE '\\' OR m.matricule ILIKE $${n} ESCAPE '\\'
              OR m.fonction ILIKE $${n} ESCAPE '\\' OR m.department ILIKE $${n} ESCAPE '\\'
              OR m.phone ILIKE $${n} ESCAPE '\\' OR m.email ILIKE $${n} ESCAPE '\\'
              OR EXISTS (SELECT 1 FROM membre_departements md
                          JOIN departements dep ON dep.id = md.departement_id
                         WHERE md.member_id = m.id AND md.church_id = m.church_id
                           AND md.statut = 'active' AND dep.nom ILIKE $${n} ESCAPE '\\'))`,
          );
        }
        const where = `WHERE ${conditions.join(" AND ")}`;
        const total = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM members m ${where}`,
          values,
        );
        const { rows } = await db.query(
          `SELECT m.id, m.user_id, cu.role AS role_acces,
                  m.full_name, m.matricule, m.fonction,
                  COALESCE(NULLIF(m.department, ''), dept.noms) AS department,
                  dept.noms AS departements,
                  m.phone, m.email, m.status
             FROM members m
             LEFT JOIN church_users cu
               ON cu.user_id = m.user_id AND cu.church_id = m.church_id
             LEFT JOIN LATERAL (
               SELECT string_agg(dep.nom, ', ' ORDER BY dep.nom) AS noms
                 FROM membre_departements md
                 JOIN departements dep ON dep.id = md.departement_id
                WHERE md.member_id = m.id AND md.church_id = m.church_id
                  AND md.statut = 'active'
             ) dept ON true
             ${where}
            ORDER BY m.full_name ASC, m.matricule ASC
            LIMIT $${values.length + 1} OFFSET $${values.length + 2}`,
          [...values, page.limit, page.offset],
        );
        const totalMembres = Number(total.rows[0]?.n ?? 0);
        const nextOffset =
          page.offset + rows.length < totalMembres
            ? page.offset + rows.length
            : null;
        return reply.send({
          membres: rows,
          total: totalMembres,
          limit: page.limit,
          offset: page.offset,
          next_offset: nextOffset,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );


  // -- Mère relève une personne de ses fonctions tutelle. ----------
  // Portée exacte, révocation seulement. Aucune nomination, aucune
  // gestion quotidienne. Rôle membre, fonction retirée, responsables
  // retirés, accès Personnel et sessions Projection révoqués.
  // Dernier admin protégé, autonomie tutelle jamais bloquée.
  app.post(
    "/annexes/:id/membres/:memberId/relever-fonctions",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const { id, memberId } = req.params as { id: string; memberId: string };
      const corps = (req.body ?? {}) as {
        motif?: unknown;
        mode?: unknown;
        confirmation?: unknown;
      };
      const motif = typeof corps.motif === "string" ? corps.motif.trim() : "";
      const mode = corps.mode === "urgence" ? "urgence" : "definitive";
      const confirmationAttendue = mode === "urgence" ? "URGENCE" : "RELEVER";
      if (motif.length < 10 || motif.length > 500) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Motif de révocation requis, 10 à 500 caractères.",
        });
      }
      if (corps.confirmation !== confirmationAttendue) {
        return reply.code(400).send({
          error: "confirmation_forte_requise",
          message: `Confirmation forte requise, saisir ${confirmationAttendue}.`,
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const tutelle = await client.query(
          `SELECT id, parent_church_id FROM churches WHERE id = $1 FOR UPDATE`,
          [id],
        );
        if (tutelle.rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "not_found",
            message: "Église introuvable.",
          });
        }
        if (tutelle.rows[0].parent_church_id !== req.session.churchId) {
          await client.query("ROLLBACK");
          return reply.code(403).send({
            error: "forbidden",
            message: "Révocation réservée à l’église mère directe.",
          });
        }
        const membre = await client.query(
          `SELECT m.id, m.user_id, m.full_name, m.fonction, cu.role
             FROM members m
             LEFT JOIN church_users cu
               ON cu.user_id = m.user_id AND cu.church_id = m.church_id
            WHERE m.id = $1 AND m.church_id = $2
            FOR UPDATE OF m`,
          [memberId, id],
        );
        if (membre.rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "not_found",
            message: "Personne introuvable dans cette tutelle.",
          });
        }
        const cible = membre.rows[0];
        if (cible.role === "admin_eglise") {
          const admins = await client.query<{ n: number }>(
            `SELECT count(*)::int AS n FROM church_users
              WHERE church_id = $1 AND role = 'admin_eglise'`,
            [id],
          );
          if (Number(admins.rows[0]?.n ?? 0) <= 1) {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "dernier_admin_tutelle",
              message:
                "Dernier administrateur tutelle protégé. Nommer un autre administrateur local d’abord.",
            });
          }
        }
        const instantaneRows = await client.query(
          `SELECT
             COALESCE((SELECT jsonb_agg(id) FROM departements
                        WHERE church_id = $1 AND responsable_member_id = $2), '[]'::jsonb) AS departements,
             COALESCE((SELECT jsonb_agg(id) FROM cellules
                        WHERE church_id = $1 AND responsable_member_id = $2), '[]'::jsonb) AS cellules,
             COALESCE((SELECT jsonb_agg(id) FROM tribus
                        WHERE church_id = $1 AND responsable_member_id = $2), '[]'::jsonb) AS tribus,
             COALESCE((SELECT jsonb_agg(jsonb_build_object(
                          'departement_id', departement_id, 'role', role))
                         FROM membre_departements
                        WHERE church_id = $1 AND member_id = $2
                          AND statut = 'active' AND role <> 'membre'), '[]'::jsonb) AS membre_departements`,
          [id, memberId],
        );
        const instantane = instantaneRows.rows[0];
        const responsablesRetires =
          instantane.departements.length +
          instantane.cellules.length +
          instantane.tribus.length;
        await client.query(
          `UPDATE members SET fonction = NULL WHERE id = $1 AND church_id = $2`,
          [memberId, id],
        );
        for (const table of ["departements", "cellules", "tribus"]) {
          await client.query(
            `UPDATE ${table} SET responsable_member_id = NULL
              WHERE church_id = $1 AND responsable_member_id = $2`,
            [id, memberId],
          );
        }
        await client.query(
          `UPDATE membre_departements SET role = 'membre'
            WHERE church_id = $1 AND member_id = $2 AND statut = 'active'`,
          [id, memberId],
        );
        let accesPersonnelRevoques = 0;
        let sessionsProjectionRevoquees = 0;
        if (cible.user_id) {
          await client.query(
            `UPDATE church_users SET role = 'membre'
              WHERE user_id = $1 AND church_id = $2`,
            [cible.user_id, id],
          );
          const acces = await client.query(
            `UPDATE acces_personnel
                SET statut = 'revoque', revoque_par = $1,
                    revoque_le = now(), updated_at = now()
              WHERE church_id = $2 AND user_id = $3 AND statut = 'actif'`,
            [req.session.userId, id, cible.user_id],
          );
          accesPersonnelRevoques = acces.rowCount ?? 0;
          const sessions = await client.query(
            `UPDATE projection_tablette_sessions SET revoquee = TRUE
              WHERE church_id = $1 AND appaire_user = $2 AND revoquee = FALSE`,
            [id, cible.user_id],
          );
          sessionsProjectionRevoquees = sessions.rowCount ?? 0;
        }
        const historique = await client.query<{ id: string }>(
          `INSERT INTO revocations_fonctions_tutelle
             (mere_id, tutelle_id, member_id, user_id, decide_par, mode,
              motif, role_avant, fonction_avant, responsables_retires,
              acces_personnel_revoques, sessions_projection_revoquees,
              instantane)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
           RETURNING id`,
          [
            req.session.churchId,
            id,
            memberId,
            cible.user_id,
            req.session.userId,
            mode,
            motif,
            cible.role,
            cible.fonction,
            responsablesRetires,
            accesPersonnelRevoques,
            sessionsProjectionRevoquees,
            JSON.stringify(instantane),
          ],
        );
        const revocationId = historique.rows[0].id;
        const titreNotification =
          mode === "urgence"
            ? "Suspension urgence fonctions"
            : "Personne relevée de ses fonctions";
        const messageNotification =
          `${cible.full_name}, effet immédiat. Motif, ${motif}`;
        await notifierAdminsEglise(client, {
          churchId: id,
          type: "revocation_fonctions_tutelle",
          referenceId: revocationId,
          titre: titreNotification,
          message: messageNotification,
        });
        await notifierAdminsEglise(client, {
          churchId: req.session.churchId,
          type: "revocation_fonctions_tutelle",
          referenceId: revocationId,
          titre: titreNotification,
          message: messageNotification,
        });
        if (cible.user_id) {
          await client.query(
            `INSERT INTO notifications
               (church_id, user_id, canal, titre, message, statut, type,
                reference_id, cle_dedoublonnage)
             VALUES ($1,$2,'application',$3,$4,'en_attente',
                     'revocation_fonctions_tutelle',$5,$6)
             ON CONFLICT DO NOTHING`,
            [
              id,
              cible.user_id,
              titreNotification,
              messageNotification,
              revocationId,
              `revocation_fonctions_tutelle:${revocationId}:personne`,
            ],
          );
        }
        const details = {
          revocation_id: revocationId,
          mode,
          mere_id: req.session.churchId,
          tutelle_id: id,
          member_id: memberId,
          user_id: cible.user_id,
          motif,
          role_avant: cible.role,
          fonction_avant: cible.fonction,
          responsables_retires: responsablesRetires,
          acces_personnel_revoques: accesPersonnelRevoques,
          sessions_projection_revoquees: sessionsProjectionRevoquees,
        };
        await auditLog(client, {
          churchId: id,
          userId: req.session.userId,
          action: "annexe.personne_relevee_fonctions",
          details,
        });
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "annexe.personne_relevee_fonctions",
          details,
        });
        await client.query("COMMIT");
        return reply.send({
          releve: true,
          revocation_id: revocationId,
          mode,
          statut: "active",
          member_id: memberId,
          role_acces: cible.user_id ? "membre" : null,
          fonction: null,
          responsables_retires: details.responsables_retires,
          acces_personnel_revoques: accesPersonnelRevoques,
          sessions_projection_revoquees: sessionsProjectionRevoquees,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );


  // -- Historique révocations, mère directe et tutelle concernée. --
  app.get(
    "/annexes/:id/revocations-fonctions",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        const tutelle = await db.query(
          `SELECT parent_church_id FROM churches WHERE id = $1`,
          [id],
        );
        if (tutelle.rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
        }
        if (tutelle.rows[0].parent_church_id !== req.session.churchId) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Historique réservé à l’église mère directe.",
          });
        }
        const { rows } = await db.query(
          `SELECT r.*, m.full_name AS membre_nom
             FROM revocations_fonctions_tutelle r
             JOIN members m ON m.id = r.member_id
            WHERE r.tutelle_id = $1 AND r.mere_id = $2
            ORDER BY r.created_at DESC`,
          [id, req.session.churchId],
        );
        return reply.send({ revocations: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/moi/revocations-fonctions",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT r.*, m.full_name AS membre_nom
             FROM revocations_fonctions_tutelle r
             JOIN members m ON m.id = r.member_id
            WHERE r.tutelle_id = $1
            ORDER BY r.created_at DESC`,
          [req.session.churchId],
        );
        return reply.send({ revocations: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Contestation tutelle. Suspension maintenue pendant examen,
  // quotidien autres personnes inchangé, mère notifiée auditée.
  app.post(
    "/moi/revocations-fonctions/:id/contester",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      const motif =
        typeof (req.body as { motif?: unknown } | null)?.motif === "string"
          ? (req.body as { motif: string }).motif.trim()
          : "";
      if (motif.length < 10 || motif.length > 500) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Motif contestation requis, 10 à 500 caractères.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `UPDATE revocations_fonctions_tutelle
              SET statut = 'contestee', contestation_motif = $1,
                  contestee_par = $2, contestee_le = now(),
                  updated_at = now()
            WHERE id = $3 AND tutelle_id = $4 AND statut = 'active'
            RETURNING *`,
          [motif, req.session.userId, id, req.session.churchId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "contestation_impossible",
            message: "Révocation introuvable ou déjà traitée.",
          });
        }
        const revocation = rows[0];
        await notifierAdminsEglise(client, {
          churchId: revocation.mere_id,
          type: "contestation_revocation_tutelle",
          referenceId: id,
          titre: "Contestation révocation tutelle",
          message: motif,
        });
        const details = {
          revocation_id: id,
          tutelle_id: req.session.churchId,
          mere_id: revocation.mere_id,
          motif,
        };
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "annexe.revocation_contestee",
          details,
        });
        await auditLog(client, {
          churchId: revocation.mere_id,
          userId: req.session.userId,
          action: "annexe.revocation_contestee",
          details,
        });
        await client.query("COMMIT");
        return reply.send({ revocation });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Décision mère après contestation. Maintenir ou annuler,
  // motif confirmation forte, restauration instantané si annulation.
  app.post(
    "/annexes/:id/revocations-fonctions/:revocationId/decision",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const { id, revocationId } = req.params as {
        id: string;
        revocationId: string;
      };
      const corps = (req.body ?? {}) as {
        decision?: unknown;
        motif?: unknown;
        confirmation?: unknown;
      };
      const decision =
        corps.decision === "annuler" ? "annuler" : corps.decision === "maintenir" ? "maintenir" : null;
      const motif = typeof corps.motif === "string" ? corps.motif.trim() : "";
      if (!decision || motif.length < 10 || motif.length > 500) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Décision et motif requis, 10 à 500 caractères.",
        });
      }
      if (corps.confirmation !== "DECIDER") {
        return reply.code(400).send({
          error: "confirmation_forte_requise",
          message: "Confirmation forte requise, saisir DECIDER.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `SELECT * FROM revocations_fonctions_tutelle
            WHERE id = $1 AND tutelle_id = $2 AND mere_id = $3
              AND statut = 'contestee'
            FOR UPDATE`,
          [revocationId, id, req.session.churchId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "decision_impossible",
            message: "Contestation introuvable ou déjà décidée.",
          });
        }
        const revocation = rows[0];
        if (decision === "annuler") {
          await client.query(
            `UPDATE members SET fonction = $1
              WHERE id = $2 AND church_id = $3`,
            [revocation.fonction_avant, revocation.member_id, id],
          );
          if (revocation.user_id && revocation.role_avant) {
            await client.query(
              `UPDATE church_users SET role = $1
                WHERE user_id = $2 AND church_id = $3`,
              [revocation.role_avant, revocation.user_id, id],
            );
          }
          const instantane = revocation.instantane ?? {};
          for (const table of ["departements", "cellules", "tribus"]) {
            const ids = Array.isArray(instantane[table]) ? instantane[table] : [];
            if (ids.length > 0) {
              await client.query(
                `UPDATE ${table} SET responsable_member_id = $1
                  WHERE church_id = $2 AND id = ANY($3::uuid[])
                    AND responsable_member_id IS NULL`,
                [revocation.member_id, id, ids],
              );
            }
          }
          const affectations = Array.isArray(instantane.membre_departements)
            ? instantane.membre_departements
            : [];
          for (const affectation of affectations) {
            await client.query(
              `UPDATE membre_departements SET role = $1
                WHERE church_id = $2 AND member_id = $3
                  AND departement_id = $4 AND statut = 'active'`,
              [
                affectation.role,
                id,
                revocation.member_id,
                affectation.departement_id,
              ],
            );
          }
          if (
            revocation.user_id &&
            Number(revocation.acces_personnel_revoques) > 0 &&
            !["admin_eglise", "tresorier"].includes(revocation.role_avant)
          ) {
            await client.query(
              `INSERT INTO acces_personnel
                 (church_id, user_id, niveau, motif, attribue_par)
               VALUES ($1,$2,'gestion',$3,$4)
               ON CONFLICT DO NOTHING`,
              [id, revocation.user_id, motif, req.session.userId],
            );
          }
        }
        const statut = decision === "annuler" ? "annulee" : "maintenue";
        const maj = await client.query(
          `UPDATE revocations_fonctions_tutelle
              SET statut = $1, decision_motif = $2,
                  decidee_le = now(), updated_at = now()
            WHERE id = $3 RETURNING *`,
          [statut, motif, revocationId],
        );
        await notifierAdminsEglise(client, {
          churchId: id,
          type: "decision_contestation_revocation",
          referenceId: revocationId,
          titre: "Décision contestation révocation",
          message: motif,
        });
        const details = {
          revocation_id: revocationId,
          tutelle_id: id,
          mere_id: req.session.churchId,
          decision,
          motif,
        };
        await auditLog(client, {
          churchId: id,
          userId: req.session.userId,
          action: "annexe.revocation_decision",
          details,
        });
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "annexe.revocation_decision",
          details,
        });
        await client.query("COMMIT");
        return reply.send({ revocation: maj.rows[0] });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Finances de l'annexe en détail, lecture seule. ----------------------
  //    Soldes : caisse (caisse_mouvements, source de vérité T7),
  //    contributions confirmées par type, dépenses (payées de la table
  //    depenses + contributions de type depense confirmées, les deux
  //    formes réelles de dépense de l'application). Contributions
  //    récentes hors type depense, dépenses récentes des deux formes
  //    réunies, chacune paginée avec total et next_offset.
  app.get(
    "/annexes/:id/finances",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const query = req.query as {
          limit?: string;
          offset?: string;
          contributions_offset?: string;
          depenses_offset?: string;
        };
        const page = pagination(query);
        const pageContrib = pagination({
          limit: query.limit,
          offset: query.contributions_offset ?? query.offset,
        });
        const pageDep = pagination({
          limit: query.limit,
          offset: query.depenses_offset ?? query.offset,
        });
        if (!page || !pageContrib || !pageDep) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Pagination invalide (limit 1 à 200, offset 0 ou plus).",
          });
        }
        const id = await annexeDescendante(req, reply);
        if (!id) return reply;

        const { rows: caisse } = await db.query(
          `SELECT coalesce(sum(montant_fcfa) FILTER (WHERE type = 'entree'), 0)::int AS entrees,
                  coalesce(sum(montant_fcfa) FILTER (WHERE type = 'sortie'), 0)::int AS sorties,
                  coalesce(sum(CASE WHEN type = 'entree' THEN montant_fcfa ELSE -montant_fcfa END), 0)::int AS solde,
                  count(*)::int AS mouvements
             FROM caisse_mouvements WHERE church_id = $1`,
          [id],
        );
        const { rows: parType } = await db.query(
          `SELECT type, coalesce(sum(amount_fcfa), 0)::int AS total_fcfa,
                  count(*)::int AS nombre
             FROM contributions
            WHERE church_id = $1 AND status = 'confirme'
            GROUP BY type`,
          [id],
        );
        const totauxParType: Record<
          string,
          { total_fcfa: number; nombre: number }
        > = {};
        for (const r of parType) {
          totauxParType[r.type as string] = {
            total_fcfa: Number(r.total_fcfa),
            nombre: Number(r.nombre),
          };
        }
        const totalContributions = Object.entries(totauxParType)
          .filter(([type]) => type !== "depense")
          .reduce((s, [, v]) => s + v.total_fcfa, 0);
        const nombreContributions = Object.entries(totauxParType)
          .filter(([type]) => type !== "depense")
          .reduce((s, [, v]) => s + v.nombre, 0);
        const depensesContributions =
          totauxParType["depense"]?.total_fcfa ?? 0;
        const { rows: depPayees } = await db.query(
          `SELECT coalesce(sum(montant_fcfa), 0)::int AS total_fcfa,
                  count(*)::int AS nombre
             FROM depenses WHERE church_id = $1 AND statut = 'payee'`,
          [id],
        );

        const totalContrib = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM contributions
            WHERE church_id = $1 AND type <> 'depense'`,
          [id],
        );
        const { rows: contributions } = await db.query(
          `SELECT c.id, c.type, c.amount_fcfa, c.payment_method, c.status,
                  c.note, c.recu_numero, c.created_at,
                  m.full_name AS membre_nom, m.matricule AS membre_matricule
             FROM contributions c
             LEFT JOIN members m
               ON m.id = c.member_id AND m.church_id = c.church_id
            WHERE c.church_id = $1 AND c.type <> 'depense'
            ORDER BY c.created_at DESC, c.id DESC
            LIMIT $2 OFFSET $3`,
          [id, page.limit, pageContrib.offset],
        );
        const totalDep = await db.query<{ n: string }>(
          `SELECT (
             (SELECT count(*) FROM depenses WHERE church_id = $1)
             + (SELECT count(*) FROM contributions
                 WHERE church_id = $1 AND type = 'depense')
           )::text AS n`,
          [id],
        );
        const { rows: depenses } = await db.query(
          `SELECT id, source, libelle, montant_fcfa, statut,
                  mode_paiement, reference, date_depense, created_at
             FROM (
               SELECT d.id, 'depense' AS source, d.motif AS libelle,
                      d.montant_fcfa, d.statut, d.mode_paiement,
                      d.reference, d.date_depense, d.created_at
                 FROM depenses d WHERE d.church_id = $1
               UNION ALL
               SELECT c.id, 'contribution' AS source,
                      COALESCE(NULLIF(c.note, ''), 'Dépense') AS libelle,
                      c.amount_fcfa AS montant_fcfa, c.status::text AS statut,
                      c.payment_method::text AS mode_paiement,
                      c.recu_numero AS reference,
                      c.created_at::date AS date_depense, c.created_at
                 FROM contributions c
                WHERE c.church_id = $1 AND c.type = 'depense'
             ) recentes
            ORDER BY date_depense DESC, created_at DESC, id DESC
            LIMIT $2 OFFSET $3`,
          [id, page.limit, pageDep.offset],
        );
        const nContrib = Number(totalContrib.rows[0]?.n ?? 0);
        const nDep = Number(totalDep.rows[0]?.n ?? 0);
        return reply.send({
          eglise_id: id,
          soldes: {
            solde_caisse_fcfa: Number(caisse[0].solde),
            entrees_caisse_fcfa: Number(caisse[0].entrees),
            sorties_caisse_fcfa: Number(caisse[0].sorties),
            nombre_mouvements_caisse: Number(caisse[0].mouvements),
            total_contributions_confirmees_fcfa: totalContributions,
            nombre_contributions_confirmees: nombreContributions,
            depenses_payees_fcfa: Number(depPayees[0].total_fcfa),
            nombre_depenses_payees: Number(depPayees[0].nombre),
            depenses_contributions_confirmees_fcfa: depensesContributions,
            total_depenses_fcfa:
              Number(depPayees[0].total_fcfa) + depensesContributions,
          },
          totaux_par_type: totauxParType,
          contributions_recentes: contributions.map((r) => ({
            ...r,
            amount_fcfa: Number(r.amount_fcfa),
          })),
          contributions_total: nContrib,
          contributions_next_offset:
            pageContrib.offset + contributions.length < nContrib
              ? pageContrib.offset + contributions.length
              : null,
          depenses_recentes: depenses.map((r) => ({
            ...r,
            montant_fcfa: Number(r.montant_fcfa),
          })),
          depenses_total: nDep,
          depenses_next_offset:
            pageDep.offset + depenses.length < nDep
              ? pageDep.offset + depenses.length
              : null,
          limit: page.limit,
          offset: page.offset,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
