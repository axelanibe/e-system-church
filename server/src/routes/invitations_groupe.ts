import { randomBytes } from "node:crypto";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import {
  TABLE_GROUPE, codeInvitationDepuisOctets, codeInvitationValide,
  validerInvitation, type TypeGroupe,
} from "../invitations_groupe.js";

/**
 * Invitation de groupe. Création admin, résolution publique par
 * code, inscription seule ensuite. Isolation stricte, le groupe
 * doit appartenir à l'église de la session à la création, et à
 * l'église de l'invitation à l'affectation.
 */
const ROLES = ["admin_eglise", "responsable_culte"];

export function registerInvitationsGroupeRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);

  app.post("/invitations-groupe", { preHandler: [auth, requireRole(...ROLES)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as Record<string, unknown>;
    const refus = validerInvitation(corps);
    if (refus) return reply.code(400).send({ error: "invalid_input", message: refus });
    const type = corps.type_groupe as TypeGroupe;
    const nom = String(corps.nom_groupe).trim();
    try {
      let groupeId = typeof corps.groupe_id === "string" ? corps.groupe_id : null;
      if (groupeId) {
        const { rows } = await db.query(
          `SELECT id, nom FROM ${TABLE_GROUPE[type]} WHERE id = $1 AND church_id = $2`,
          [groupeId, req.session.churchId]);
        if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Groupe introuvable dans votre église." });
      } else {
        const { rows } = await db.query(
          `SELECT id FROM ${TABLE_GROUPE[type]} WHERE church_id = $1 AND lower(nom) = lower($2) LIMIT 1`,
          [req.session.churchId, nom]);
        groupeId = rows[0]?.id ?? null;
        if (!groupeId) {
          // Groupe nommé sans ligne, département par défaut par exemple.
          // On crée la ligne dans la bonne église, jamais ailleurs.
          const cree = await db.query(
            `INSERT INTO ${TABLE_GROUPE[type]} (church_id, nom) VALUES ($1, $2) RETURNING id`,
            [req.session.churchId, nom]);
          groupeId = cree.rows[0].id;
        }
      }
      const existante = await db.query(
        `SELECT id, code, type_groupe, groupe_id, nom_groupe, actif
           FROM invitations_groupe
          WHERE church_id = $1 AND type_groupe = $2 AND groupe_id = $3 AND actif
          ORDER BY created_at DESC LIMIT 1`,
        [req.session.churchId, type, groupeId]);
      if (existante.rows[0]) return reply.send({ ...existante.rows[0], lien: `/app/i/${existante.rows[0].code}` });
      for (let essai = 0; essai < 5; essai++) {
        const code = codeInvitationDepuisOctets(randomBytes(16));
        try {
          const { rows } = await db.query(
            `INSERT INTO invitations_groupe (church_id, type_groupe, groupe_id, nom_groupe, code)
             VALUES ($1,$2,$3,$4,$5)
             RETURNING id, code, type_groupe, groupe_id, nom_groupe, actif`,
            [req.session.churchId, type, groupeId, nom, code]);
          return reply.code(201).send({ ...rows[0], lien: `/app/i/${code}` });
        } catch (e) {
          if ((e as { code?: string })?.code !== "23505" || essai === 4) throw e;
        }
      }
    } catch (e) { return dbError(reply, e); }
  });

  app.get("/invitations-groupe", { preHandler: [auth, requireRole(...ROLES)] }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT id, code, type_groupe, groupe_id, nom_groupe, actif, created_at
           FROM invitations_groupe WHERE church_id = $1 ORDER BY created_at DESC`,
        [req.session.churchId]);
      return reply.send({ items: rows.map((r: Record<string, unknown>) => ({ ...r, lien: `/app/i/${r.code}` })) });
    } catch (e) { return dbError(reply, e); }
  });

  app.patch("/invitations-groupe/:id", { preHandler: [auth, requireRole(...ROLES)] }, async (req, reply) => {
    const actif = (req.body as { actif?: unknown })?.actif;
    if (typeof actif !== "boolean") return reply.code(400).send({ error: "invalid_input", message: "Actif doit être vrai ou faux." });
    try {
      const { rows } = await db.query(
        `UPDATE invitations_groupe SET actif = $3 WHERE id = $1 AND church_id = $2 RETURNING *`,
        [(req.params as { id: string }).id, req.session.churchId, actif]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Invitation introuvable." });
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });

  // Résolution publique, avant inscription. Nom église, logo, groupe.
  app.get("/invitations-groupe/resoudre/:code", async (req, reply) => {
    const code = String((req.params as { code: string }).code ?? "").trim().toUpperCase();
    if (!codeInvitationValide(code)) return reply.code(404).send({ error: "not_found", message: "Invitation introuvable." });
    try {
      const { rows } = await db.query(
        `SELECT i.code, i.type_groupe, i.nom_groupe, c.name AS eglise_nom,
                c.logo_url, c.city, c.nom_temple, c.temple_reduit, c.abreviation,
                c.prefere_temple_reduit, c.commune, c.country
           FROM invitations_groupe i JOIN churches c ON c.id = i.church_id
          WHERE i.code = $1 AND i.actif AND c.status = 'active'`,
        [code]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Invitation introuvable ou désactivée." });
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });
}
