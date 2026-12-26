import type { FastifyReply, FastifyRequest } from "fastify";
import jwt from "jsonwebtoken";
import type { Pool, PoolClient } from "pg";
import { getJwtSecret } from "./auth.js";
import {
  REQUETES_API_MINUTE_UTILISATEUR,
  estEcritureCulteEssentielle,
  estEcritureLourde,
  gardeFouBloque,
  lireRacinePlanGardeFous,
  verifierDebitApi,
} from "./garde_fous.js";

/** Session d'église : l'utilisateur, l'église active et son rôle DANS cette église. */
export interface Session {
  userId: string;
  churchId: string;
  role: string;
}

declare module "fastify" {
  interface FastifyRequest {
    session: Session;
    /** Corps brut tel que reçu (tranche T8) : la signature HMAC des
     *  webhooks Wave se vérifie sur le corps exact, avant analyse. */
    rawBody?: string;
  }
}

export function bearerToken(req: FastifyRequest): string | null {
  const h = req.headers.authorization ?? "";
  return h.startsWith("Bearer ") ? h.slice(7) : null;
}

/**
 * preHandler : exige un JWT valide ET une appartenance toujours existante
 * (le rôle est relu en base à chaque requête, donc frais).
 * En cas d'échec : 401 et la route ne s'exécute pas.
 */
export function requireAuth(db: Pool) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    const token = bearerToken(req);
    if (!token) {
      reply.code(401).send({ error: "unauthorized", message: "Jeton manquant." });
      return;
    }
    let payload: unknown;
    try {
      payload = jwt.verify(token, getJwtSecret());
    } catch {
      reply.code(401).send({ error: "unauthorized", message: "Jeton invalide ou expiré." });
      return;
    }
    const p = payload as {
      sub?: string;
      churchId?: string;
      role?: string;
      v?: number;
      typ?: string;
    };
    if (p.typ && p.typ !== "session") {
      reply.code(401).send({ error: "unauthorized", message: "Jeton invalide ou expiré." });
      return;
    }
    if (!p.sub || !p.churchId || !p.role) {
      reply.code(401).send({ error: "unauthorized", message: "Jeton incomplet." });
      return;
    }
    // Invalidation des sessions : un mot de passe changé (réinitialisation,
    // initialisation, changement) incrémente users.token_version ; les
    // jetons émis avant sont refusés. Les jetons sans version (v absente)
    // valent 0, comme les comptes créés avant les modules 15-16.
    const { rows: versionRows } = await db.query<{ token_version: number }>(
      `SELECT token_version FROM users WHERE id = $1`,
      [p.sub],
    );
    if (versionRows.length === 0) {
      reply.code(401).send({ error: "unauthorized", message: "Compte introuvable." });
      return;
    }
    if ((p.v ?? 0) !== versionRows[0].token_version) {
      reply.code(401).send({
        error: "unauthorized",
        message: "Session invalidée (mot de passe changé). Reconnectez-vous.",
      });
      return;
    }
    const { rows } = await db.query<{ role: string }>(
      `SELECT role FROM church_users WHERE user_id = $1 AND church_id = $2`,
      [p.sub, p.churchId],
    );
    if (rows.length === 0) {
      reply.code(401).send({ error: "unauthorized", message: "Appartenance à l'église introuvable." });
      return;
    }
    req.session = { userId: p.sub, churchId: p.churchId, role: rows[0].role };
    // Garde-fous stricts, écritures seulement, lecture jamais coupée.
    // Présences, accueil et envoi culte gardés au plafond église.
    if (req.method !== "GET" && req.method !== "HEAD") {
      const okUser = verifierDebitApi(`u:${p.sub}`, REQUETES_API_MINUTE_UTILISATEUR);
      let okEglise = true;
      if (!estEcritureCulteEssentielle(req.url)) {
        const racine = await lireRacinePlanGardeFous(db, p.churchId).catch(() => null);
        if (racine && !racine.organisation_exemptee) {
          okEglise = verifierDebitApi(
            `c:${racine.racine_id}`,
            racine.limites.requetes_api_minute_eglise,
          );
        }
      }
      if (!okUser || !okEglise) {
        reply.code(429).send({
          error: "rate_limited",
          message: "Trop de demandes. Réessayez dans une minute.",
        });
        return;
      }
      if (
        estEcritureLourde(req.method, req.url, req.headers["content-length"]) &&
        await gardeFouBloque(db, p.churchId, "bande_passante_octets").catch(() => false)
      ) {
        reply.code(409).send({
          error: "bande_passante_atteinte",
          message: "Bande passante du forfait atteinte. Lecture et culte gardés, envoi lourd différé.",
        });
        return;
      }
    }
  };
}

/**
 * preHandler : exige l'un des rôles donnés dans l'église de la session.
 * À placer APRÈS requireAuth(db) dans le tableau preHandler.
 */
export function requireRole(...roles: string[]) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    const adminDirect = req.session.role === "super_admin" && roles.includes("admin_eglise");
    if (!adminDirect && !roles.includes(req.session.role)) {
      reply.code(403).send({
        error: "forbidden",
        message: `Action non autorisée pour le rôle « ${req.session.role} ».`,
      });
    }
  };
}

/**
 * Vrai si l'église est une annexe (elle a une mère, `parent_church_id`
 * non nul). Règle décidée par Axel le 11/11/2026 : une église annexe
 * ne peut pas avoir d'église annexe ; seule une église mère peut créer
 * une sous-église, générer un code de tutelle ou accepter un rattachement.
 */
export async function estAnnexe(db: Pool | PoolClient, churchId: string): Promise<boolean> {
  const { rows } = await db.query<{ parent_church_id: string | null }>(
    `SELECT parent_church_id FROM churches WHERE id = $1`,
    [churchId],
  );
  return rows.length > 0 && rows[0].parent_church_id !== null;
}

/**
 * Garde hiérarchie unique. Tutelle autonome, mêmes fonctions.
 * Seules portes fermées, avoir des tutelles et regarder la mère.
 * Vrai si réponse 403 déjà envoyée.
 */
export async function refuserSiTutelle(
  db: Pool | PoolClient,
  churchId: string,
  reply: FastifyReply,
): Promise<boolean> {
  if (!(await estAnnexe(db, churchId))) return false;
  reply.code(403).send({
    error: "tutelle_sans_annexe",
    message:
      "Une église sous tutelle garde toutes ses fonctions, sans annexe sous elle ni regard sur l’église mère.",
  });
  return true;
}

/** Erreurs PostgreSQL connues → réponses HTTP cohérentes. Relance sinon. */
export function dbError(reply: FastifyReply, e: unknown): void {
  const err = e as { code?: string; message?: string; detail?: string };
  if (
    err?.code === "P0001" &&
    (err.detail?.startsWith("plafond_abonnement") ||
      err.detail === "plafond_garde_fous_administrateurs")
  ) {
    reply.code(409).send({ error: err.detail, message: err.message });
    return;
  }
  if (
    err?.code === "P0001" &&
    err.detail &&
    [
      "fonction_organisation_invalide",
      "leader_mouvement_unique",
      "type_organisation_different",
      "organisation_racine_introuvable",
    ].includes(err.detail)
  ) {
    reply.code(409).send({ error: err.detail, message: err.message });
    return;
  }
  if (err?.code === "P0001" && err.detail === "enseignements_gratuit_fermes") {
    reply.code(403).send({ error: err.detail, message: err.message });
    return;
  }
  if (err?.code === "23505") {
    reply.code(409).send({ error: "duplicate", message: "Doublon : cet élément existe déjà." });
    return;
  }
  if (err?.code === "23503") {
    reply.code(400).send({ error: "invalid_reference", message: "Référence invalide." });
    return;
  }
  if (err?.code === "23514") {
    reply.code(400).send({ error: "invalid_value", message: "Valeur refusée par une contrainte." });
    return;
  }
  throw e;
}

/** Ticket URL court en requête, JWT session refusé dans URL. */
export function authOuTicketRequete(db: Pool) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    if (bearerToken(req)) {
      await requireAuth(db)(req, reply);
      return;
    }
    const ticket = (req.query as { ticket?: string }).ticket;
    if (!ticket) {
      reply.code(401).send({ error: "unauthorized", message: "Ticket manquant." });
      return;
    }
    let payload: unknown;
    try {
      payload = jwt.verify(ticket, getJwtSecret());
    } catch {
      reply.code(401).send({ error: "unauthorized", message: "Ticket invalide ou expiré." });
      return;
    }
    const p = payload as {
      sub?: string;
      churchId?: string;
      role?: string;
      v?: number;
      typ?: string;
    };
    if (p.typ !== "ticket_url" || !p.sub || !p.churchId || !p.role) {
      reply.code(401).send({ error: "unauthorized", message: "Ticket invalide ou expiré." });
      return;
    }
    const { rows: versionRows } = await db.query<{ token_version: number }>(
      `SELECT token_version FROM users WHERE id = $1`,
      [p.sub],
    );
    if (
      versionRows.length === 0 ||
      (p.v ?? 0) !== versionRows[0].token_version
    ) {
      reply.code(401).send({ error: "unauthorized", message: "Ticket invalide ou expiré." });
      return;
    }
    const { rows } = await db.query<{ role: string }>(
      `SELECT role FROM church_users WHERE user_id = $1 AND church_id = $2`,
      [p.sub, p.churchId],
    );
    if (rows.length === 0) {
      reply.code(401).send({ error: "unauthorized", message: "Ticket invalide ou expiré." });
      return;
    }
    req.session = { userId: p.sub, churchId: p.churchId, role: rows[0].role };
  };
}
