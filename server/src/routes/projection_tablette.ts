import { createHash, randomBytes, randomInt, randomUUID } from "node:crypto";
import { mkdir, readFile, readdir, rm, stat, unlink, writeFile } from "node:fs/promises";
import { dirname, extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Projection depuis la tablette, maquette validée par Axel le 19 décembre 2026.
 * Même compte église exigé. Appairage QR ou code six chiffres, code cinq
 * minutes, session ce culte seulement (six heures), révocable régie.
 * File validation régie pour tous les rôles. Pasteur principal, compte
 * admin église, projection directe après confirmation, réglage révocable
 * par la régie, journal gardé, reprise régie et écran noir côté logiciel.
 * Transport local même Wi-Fi géré par le logiciel bureau, qualité
 * originale. Internet secours ici, limites fichiers par type.
 */

export const ROLES_PROJECTION_ENVOI = [
  "admin_eglise",
  "responsable_culte",
  "accueil_culte",
  "regie_culte",
] as const;
const ROLES_REGIE = ["admin_eglise", "responsable_culte", "regie_culte"];
const uuid = z.string().uuid();

export const LIMITES_PROJECTION: Record<string, number> = {
  photo: 15 * 1024 * 1024,
  image: 15 * 1024 * 1024,
  video: 60 * 1024 * 1024,
  pdf: 30 * 1024 * 1024,
  presentation: 30 * 1024 * 1024,
};
const EXTENSIONS: Record<string, string[]> = {
  photo: [".jpg", ".jpeg", ".png", ".webp", ".heic"],
  image: [".jpg", ".jpeg", ".png", ".webp"],
  video: [".mp4", ".mov", ".webm", ".m4v"],
  pdf: [".pdf"],
  presentation: [".pptx", ".ppt", ".odp", ".key"],
};

const appairerSchema = z.object({
  code: z.string().trim().regex(/^\d{6}$/).optional(),
  jeton: z.string().trim().min(16).max(200).optional(),
  appareil: z.string().trim().max(80).default(""),
});
const demandeSchema = z.object({
  session_id: uuid,
  type: z.enum(["photo", "image", "video", "pdf", "presentation"]),
  titre: z.string().trim().min(1).max(160),
  nom_fichier: z.string().trim().max(200).default(""),
  mime: z.string().trim().max(120).default(""),
  taille: z.number().int().min(0),
  place: z.enum(["plein_ecran", "bas_ecran", "cote_droit"]).default("plein_ecran"),
  transport: z.enum(["local", "internet"]).default("internet"),
  direct: z.boolean().default(false),
  client_uuid: z.string().trim().min(8).max(120).nullable().optional(),
  contenu_base64: z.string().min(1).max(90 * 1024 * 1024).optional(),
});
const majSchema = z.object({
  statut: z
    .enum(["en_attente", "validee", "projetee", "plus_tard", "refusee", "terminee"])
    .optional(),
  place: z.enum(["plein_ecran", "bas_ecran", "cote_droit"]).optional(),
});

const journalTelevisionSchema = z.object({
  session_id: uuid,
  action: z.enum([
    "connexion",
    "envoi",
    "ecran_noir",
    "lecture",
    "pause",
    "volume",
    "deconnexion",
    "revocation",
  ]),
  type_contenu: z
    .enum(["verset", "chant", "media", "nom", "aucun"])
    .default("aucun"),
  protocole: z.enum(["chromecast", "dlna", "roku", "dial", "airplay"]),
  resultat: z.enum(["succes", "echec"]),
});

const tentativesAppairage = new Map<string, number[]>();

function signatureValide(ext: string, c: Buffer): boolean {
  const hex = c.subarray(0, 16).toString("hex");
  if (ext === ".png") return hex.startsWith("89504e47");
  if (ext === ".jpg" || ext === ".jpeg") return hex.startsWith("ffd8ff");
  if (ext === ".webp") return c.subarray(0, 4).toString() === "RIFF" && c.subarray(8, 12).toString() === "WEBP";
  if (ext === ".pdf") return c.subarray(0, 4).toString() === "%PDF";
  if (ext === ".mp4" || ext === ".mov" || ext === ".m4v") return c.subarray(4, 8).toString() === "ftyp";
  if (ext === ".webm") return hex.startsWith("1a45dfa3");
  if (ext === ".heic") return c.subarray(4, 8).toString() === "ftyp";
  if (ext === ".pptx" || ext === ".odp" || ext === ".key") return hex.startsWith("504b0304");
  if (ext === ".ppt") return hex.startsWith("d0cf11e0");
  return false;
}

function hash(valeur: string): string {
  return createHash("sha256").update(valeur).digest("hex");
}

async function journal(
  db: Pool,
  churchId: string,
  userId: string | null,
  action: string,
  detail: string,
  demandeId: string | null = null,
) {
  await db.query(
    `INSERT INTO projection_tablette_journal
       (church_id, demande_id, user_id, action, detail)
     VALUES ($1,$2,$3,$4,$5)`,
    [churchId, demandeId, userId, action, detail],
  );
}

async function directAutorise(db: Pool, churchId: string, role: string) {
  if (role !== "admin_eglise") return false;
  const { rows } = await db.query(
    `SELECT direct_pasteur FROM projection_tablette_reglages WHERE church_id = $1`,
    [churchId],
  );
  return rows[0]?.direct_pasteur !== false;
}

function mimeDepuisNom(nomFichier: string, mime = "") {
  if (mime) return mime;
  return {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".webp": "image/webp",
    ".heic": "image/heic",
    ".mp4": "video/mp4",
    ".mov": "video/quicktime",
    ".webm": "video/webm",
    ".m4v": "video/x-m4v",
    ".pdf": "application/pdf",
    ".pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
    ".ppt": "application/vnd.ms-powerpoint",
    ".odp": "application/vnd.oasis.opendocument.presentation",
    ".key": "application/vnd.apple.keynote",
  }[extname(nomFichier).toLowerCase()] ?? "application/octet-stream";
}

function formaterDemande(d: Record<string, any>) {
  return {
    id: d.id,
    session_id: d.session_id,
    envoyeur_nom: d.envoyeur_nom,
    envoyeur_role: d.envoyeur_role,
    type: d.type,
    titre: d.titre,
    nom_fichier: d.nom_fichier,
    mime: mimeDepuisNom(d.nom_fichier ?? "", d.mime ?? ""),
    taille: Number(d.taille),
    place: d.place,
    statut: d.statut,
    direct: d.direct === true,
    transport: d.transport,
    client_uuid: d.client_uuid ?? "",
    a_contenu: Boolean(d.chemin_stockage || d.contenu),
    cree_le: d.cree_le,
    maj_le: d.maj_le,
  };
}

export function registerProjectionTabletteRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);
  // Média Internet binaire, aucun base64, morceaux reprenables.
  app.addContentTypeParser(
    "application/octet-stream",
    { parseAs: "buffer" },
    (_req, body, done) => done(null, body),
  );

  app.get(
    "/projection-tablette",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      try {
        const { churchId, role } = req.session;
        const demandes = await db.query(
          `SELECT * FROM projection_tablette_demandes
            WHERE church_id = $1 AND cree_le > now() - interval '2 days'
            ORDER BY cree_le DESC LIMIT 100`,
          [churchId],
        );
        const sessions = await db.query(
          `SELECT s.id, s.appareil, s.appaire_role, s.appaire_le,
                  s.session_expire_le, s.revoquee, u.full_name AS nom
             FROM projection_tablette_sessions s
             LEFT JOIN users u ON u.id = s.appaire_user
            WHERE s.church_id = $1 AND s.appaire_le IS NOT NULL
              AND s.cree_le > now() - interval '2 days'
            ORDER BY s.cree_le DESC LIMIT 30`,
          [churchId],
        );
        const journalRows = await db.query(
          `SELECT action, detail, cree_le FROM projection_tablette_journal
            WHERE church_id = $1 ORDER BY cree_le DESC LIMIT 50`,
          [churchId],
        );
        return {
          demandes: demandes.rows.map(formaterDemande),
          sessions: sessions.rows,
          journal: journalRows.rows,
          direct_pasteur: await directAutorise(db, churchId, "admin_eglise"),
          direct_autorise: await directAutorise(db, churchId, role),
          role,
          limites: LIMITES_PROJECTION,
        };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Régie affiche QR et code. Code cinq minutes, session six heures.
  app.post(
    "/projection-tablette/session",
    { preHandler: [auth, requireRole(...ROLES_REGIE)] },
    async (req, reply) => {
      try {
        const { churchId, userId } = req.session;
        await db.query(
          `UPDATE projection_tablette_sessions SET revoquee = TRUE
            WHERE church_id = $1 AND appaire_le IS NULL AND revoquee = FALSE`,
          [churchId],
        );
        const code = String(randomInt(0, 1000000)).padStart(6, "0");
        const jeton = randomBytes(32).toString("base64url");
        const { rows } = await db.query(
          `INSERT INTO projection_tablette_sessions
             (church_id, code_hash, jeton_hash, cree_par, code_expire_le)
           VALUES ($1,$2,$3,$4, now() + interval '5 minutes')
           RETURNING id, code_expire_le`,
          [churchId, hash(code), hash(jeton), userId],
        );
        await journal(db, churchId, userId, "session_creee", "QR appairage affiché. Logiciel régie.");
        await auditLog(db, {
          churchId,
          userId,
          action: "projection_tablette.session",
          details: { session_id: rows[0].id },
        });
        return { session_id: rows[0].id, code, jeton, code_expire_le: rows[0].code_expire_le };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Tablette ou téléphone, même compte église, appairage code ou QR.
  app.post(
    "/projection-tablette/appairer",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      const parsed = appairerSchema.safeParse(req.body);
      if (!parsed.success || (!parsed.data.code && !parsed.data.jeton)) {
        return reply.code(400).send({ error: "invalid", message: "Code ou QR requis." });
      }
      try {
        const { churchId, userId, role } = req.session;
        const cleTentative = `${churchId}:${userId}`;
        const maintenant = Date.now();
        const recentes = (tentativesAppairage.get(cleTentative) ?? [])
          .filter((t) => maintenant - t < 600_000);
        if (recentes.length >= 10) {
          return reply.code(429).send({ error: "rate_limited", message: "Trop de tentatives. Attendez dix minutes." });
        }
        recentes.push(maintenant);
        tentativesAppairage.set(cleTentative, recentes);
        const empreinte = hash(parsed.data.jeton ?? parsed.data.code ?? "");
        const colonne = parsed.data.jeton ? "jeton_hash" : "code_hash";
        const { rows } = await db.query(
          `UPDATE projection_tablette_sessions
              SET appaire_user = $3, appaire_role = $4, appareil = $5,
                  appaire_le = now(),
                  session_expire_le = now() + interval '6 hours'
            WHERE id = (SELECT id FROM projection_tablette_sessions
                         WHERE church_id = $1 AND ${colonne} = $2
                           AND code_expire_le > now() AND revoquee = FALSE
                           AND appaire_le IS NULL
                         ORDER BY cree_le DESC LIMIT 1)
            RETURNING id, session_expire_le`,
          [churchId, empreinte, userId, role, parsed.data.appareil],
        );
        if (!rows[0]) {
          return reply.code(404).send({
            error: "not_found",
            message: "Code expiré ou déjà utilisé. Demandez un nouveau QR à la régie.",
          });
        }
        const nom = await db.query(`SELECT full_name FROM users WHERE id = $1`, [userId]);
        tentativesAppairage.delete(cleTentative);
        await auditLog(db, { churchId, userId, action: "projection_tablette.appairage", details: { session_id: rows[0].id } });
        await journal(
          db, churchId, userId, "appairage",
          `Tablette de ${nom.rows[0]?.full_name ?? ""} connectée. Session ce culte seulement.`,
        );
        return {
          session_id: rows[0].id,
          session_expire_le: rows[0].session_expire_le,
          direct_autorise: await directAutorise(db, churchId, role),
          role,
        };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/projection-tablette/sessions/:id/revoquer",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      try {
        const { churchId, userId, role } = req.session;
        const { id } = req.params as { id: string };
        if (!uuid.safeParse(id).success) return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
        const regie = ROLES_REGIE.includes(role);
        const { rows } = await db.query(
          `UPDATE projection_tablette_sessions SET revoquee = TRUE
            WHERE id = $1 AND church_id = $2
              AND ($3::boolean OR appaire_user = $4)
            RETURNING id`,
          [id, churchId, regie, userId],
        );
        if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
        await auditLog(db, { churchId, userId, action: "projection_tablette.session_revoquee", details: { session_id: id } });
        await journal(db, churchId, userId, "session_revoquee", "Session tablette révoquée.");
        return { ok: true };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Réglage accès direct pasteur principal, régie révoque ou réactive.
  app.patch(
    "/projection-tablette/reglages",
    { preHandler: [auth, requireRole(...ROLES_REGIE)] },
    async (req, reply) => {
      const parsed = z.object({ direct_pasteur: z.boolean() }).safeParse(req.body);
      if (!parsed.success) return reply.code(400).send({ error: "invalid", message: "Réglage invalide." });
      try {
        const { churchId, userId, role } = req.session;
        if (parsed.data.direct_pasteur && role === "admin_eglise") {
          const actuel = await db.query(
            `SELECT direct_pasteur FROM projection_tablette_reglages WHERE church_id = $1`,
            [churchId],
          );
          if (actuel.rows[0]?.direct_pasteur === false) {
            return reply.code(403).send({ error: "forbidden", message: "Réactivation par la régie ou le responsable seulement." });
          }
        }
        await db.query(
          `INSERT INTO projection_tablette_reglages (church_id, direct_pasteur)
           VALUES ($1,$2)
           ON CONFLICT (church_id) DO UPDATE
             SET direct_pasteur = EXCLUDED.direct_pasteur, maj_le = now()`,
          [churchId, parsed.data.direct_pasteur],
        );
        await auditLog(db, { churchId, userId, action: "projection_tablette.direct_pasteur", details: { actif: parsed.data.direct_pasteur } });
        await journal(
          db, churchId, userId, "direct_pasteur",
          parsed.data.direct_pasteur
            ? "Accès direct pasteur principal actif. Projection immédiate, journal gardé."
            : "Accès direct pasteur principal révoqué par la régie.",
        );
        return { direct_pasteur: parsed.data.direct_pasteur };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Journal télévision intelligente. Session appairée active exigée.
  // Aucun nom télévision, contenu, nom Centre Accueil ni adresse réseau.
  app.post(
    "/projection-tablette/television/journal",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      const parsed = journalTelevisionSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid", message: "Journal télévision invalide." });
      }
      try {
        const { churchId, userId } = req.session;
        const data = parsed.data;
        const session = await db.query(
          `SELECT id FROM projection_tablette_sessions
            WHERE id = $1 AND church_id = $2 AND appaire_user = $3
              AND appaire_le IS NOT NULL AND revoquee = FALSE
              AND session_expire_le > now()`,
          [data.session_id, churchId, userId],
        );
        if (!session.rows[0]) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Autorisation télévision expirée ou révoquée.",
          });
        }
        await journal(
          db,
          churchId,
          userId,
          `television_${data.action}`,
          `Télévision intelligente ${data.protocole}, ${data.type_contenu}, ${data.resultat}.`,
        );
        await auditLog(db, {
          churchId,
          userId,
          action: `projection_tablette.television.${data.action}`,
          details: {
            session_id: data.session_id,
            type_contenu: data.type_contenu,
            protocole: data.protocole,
            resultat: data.resultat,
          },
        });
        return { ok: true };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Envoi internet secours, ou trace d'un envoi local déjà reçu bureau.
  async function creerDemande(
    req: any,
    reply: any,
    data: z.infer<typeof demandeSchema>,
    contenuBinaire: Buffer | null = null,
  ) {
      const limite = LIMITES_PROJECTION[data.type];
      if (data.taille > limite) {
        return reply.code(413).send({
          error: "too_large",
          message: `Fichier trop grand. Limite ${Math.round(limite / 1024 / 1024)} Mo pour ce type.`,
        });
      }
      const ext = extname(data.nom_fichier).toLowerCase();
      if (!ext || !EXTENSIONS[data.type].includes(ext)) {
        return reply.code(400).send({ error: "invalid", message: "Format non accepté pour ce type." });
      }
      let chemin: string | null = null;
      let contenuDurable: Buffer | null = null;
      let tailleReelle = data.taille;
      try {
        const { churchId, userId, role } = req.session;
        // Rejeu connu reconnu avant expiration session, portée envoyeur.
        if (data.client_uuid) {
          const existante = await db.query(
            `SELECT * FROM projection_tablette_demandes
              WHERE church_id = $1 AND client_uuid = $2 AND envoyeur = $3`,
            [churchId, data.client_uuid, userId],
          );
          if (existante.rows[0]) return formaterDemande(existante.rows[0]);
        }
        const session = await db.query(
          `SELECT id FROM projection_tablette_sessions
            WHERE id = $1 AND church_id = $2 AND appaire_user = $3
              AND revoquee = FALSE AND session_expire_le > now()`,
          [data.session_id, churchId, userId],
        );
        if (!session.rows[0]) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Session tablette expirée ou révoquée. Appairez à nouveau.",
          });
        }
        if (data.transport === "internet" && !data.contenu_base64 && !contenuBinaire) {
          return reply.code(400).send({ error: "invalid", message: "Contenu requis en envoi internet." });
        }
        // Contenu prouvé et stocké avant insertion de la demande.
        if (data.contenu_base64 || contenuBinaire) {
          const contenu = contenuBinaire ?? Buffer.from(
            data.contenu_base64!.replace(/^data:[^;]+;base64,/, ""),
            "base64",
          );
          if (contenu.length === 0 || contenu.length > limite) {
            return reply.code(413).send({ error: "too_large", message: "Contenu trop grand ou illisible." });
          }
          if (!signatureValide(ext, contenu)) {
            return reply.code(400).send({ error: "invalid", message: "Contenu incohérent avec le format annoncé." });
          }
          tailleReelle = contenu.length;
          contenuDurable = contenu;
          const dossier = join(
            dirname(fileURLToPath(import.meta.url)), "..", "uploads",
            "projection-tablette", churchId,
          );
          await mkdir(dossier, { recursive: true });
          chemin = join(dossier, `${randomUUID()}${ext}`);
          await writeFile(chemin, contenu);
        }
        const direct = data.direct && (await directAutorise(db, churchId, role));
        const nom = await db.query(`SELECT full_name FROM users WHERE id = $1`, [userId]);
        const { rows } = await db.query(
          `INSERT INTO projection_tablette_demandes
             (church_id, session_id, envoyeur, envoyeur_nom, envoyeur_role,
              type, titre, nom_fichier, mime, taille, place, statut, direct,
              transport, client_uuid, chemin_stockage, contenu)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17)
           ON CONFLICT (church_id, client_uuid) WHERE client_uuid IS NOT NULL
           DO NOTHING
           RETURNING *`,
          [
            churchId, data.session_id, userId, nom.rows[0]?.full_name ?? "", role,
            data.type, data.titre, data.nom_fichier,
            mimeDepuisNom(data.nom_fichier, data.mime), tailleReelle,
            data.place, direct ? "validee" : "en_attente", direct,
            data.transport, data.client_uuid || null, chemin, contenuDurable,
          ],
        );
        if (!rows[0]) {
          if (chemin) await unlink(chemin).catch(() => {});
          const existante = await db.query(
            `SELECT * FROM projection_tablette_demandes
              WHERE church_id = $1 AND client_uuid = $2`,
            [churchId, data.client_uuid],
          );
          if (existante.rows[0]) return formaterDemande(existante.rows[0]);
          return reply.code(409).send({ error: "conflict", message: "Demande déjà reçue." });
        }
        const demande = rows[0];
        await journal(
          db, churchId, userId,
          direct ? "projection_directe" : "demande_recue",
          direct
            ? `Projection directe pasteur principal. ${data.titre}.`
            : `Demande reçue. ${data.titre}. ${nom.rows[0]?.full_name ?? ""}.`,
          demande.id,
        );
        await auditLog(db, {
          churchId, userId,
          action: direct
            ? "projection_tablette.directe"
            : "projection_tablette.demande",
          details: { demande_id: demande.id, type: data.type, place: data.place },
        });
        // Notification régie et responsable, jamais fidèle.
        const destinataires = await db.query(
          `SELECT user_id FROM church_users
            WHERE church_id = $1 AND role::text = ANY($2::text[]) AND user_id <> $3`,
          [churchId, ROLES_REGIE, userId],
        );
        for (const r of destinataires.rows) {
          await db.query(
            `INSERT INTO notifications
               (church_id, user_id, canal, titre, message, statut, type,
                reference_id, cle_dedoublonnage)
             VALUES ($1,$2,'application',$3,$4,'en_attente','projection_tablette',$5,$6)
             ON CONFLICT DO NOTHING`,
            [
              churchId, r.user_id,
              direct ? "Projection directe en cours" : "Projection tablette à valider",
              `${data.titre}. Envoyé par ${nom.rows[0]?.full_name ?? ""}.`,
              demande.id, `projection_tablette:${demande.id}`,
            ],
          );
        }
        return formaterDemande(demande);
      } catch (e) {
        if (chemin) await unlink(chemin).catch(() => {});
        return dbError(reply, e);
      }
  }


  app.post(
    "/projection-tablette/demandes",
    {
      preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)],
      bodyLimit: 95 * 1024 * 1024,
    },
    async (req, reply) => {
      const parsed = demandeSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid", message: "Demande invalide." });
      }
      return creerDemande(req, reply, parsed.data);
    },
  );

  function metadonneesMorceaux(req: any) {
    const brut = String(req.headers["x-projection-metadata"] ?? "");
    if (!brut || brut.length > 4096) return null;
    try {
      const json = JSON.parse(Buffer.from(brut, "base64url").toString("utf8"));
      const parsed = demandeSchema.safeParse({ ...json, contenu_base64: undefined });
      return parsed.success ? parsed.data : null;
    } catch {
      return null;
    }
  }

  function dossierMorceaux(churchId: string, clientUuid: string) {
    if (!/^[A-Za-z0-9_-]{8,120}$/.test(clientUuid)) return null;
    return join(
      dirname(fileURLToPath(import.meta.url)), "..", "uploads",
      "projection-tablette-morceaux", churchId, clientUuid,
    );
  }

  async function sessionMorceauxValide(req: any, data: z.infer<typeof demandeSchema>) {
    const { churchId, userId } = req.session;
    const session = await db.query(
      `SELECT id FROM projection_tablette_sessions
        WHERE id = $1 AND church_id = $2 AND appaire_user = $3
          AND revoquee = FALSE AND session_expire_le > now()`,
      [data.session_id, churchId, userId],
    );
    return Boolean(session.rows[0]);
  }

  // Morceaux Internet 1 Mio, deux en parallèle client, reprise exacte.
  // Aucun base64, qualité originale, session et signature vérifiées.
  app.post(
    "/projection-tablette/demandes/morceaux",
    {
      preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)],
      bodyLimit: 2 * 1024 * 1024,
    },
    async (req, reply) => {
      const data = metadonneesMorceaux(req);
      const index = Number(req.headers["x-projection-index"]);
      const total = Number(req.headers["x-projection-total"]);
      const morceau = req.body as Buffer;
      if (!data || !data.client_uuid || data.transport !== "internet" ||
          !Number.isInteger(index) || !Number.isInteger(total) ||
          index < 0 || total < 1 || total > 128 || index >= total ||
          !Buffer.isBuffer(morceau) || morceau.length === 0 ||
          morceau.length > 1024 * 1024) {
        return reply.code(400).send({ error: "invalid", message: "Morceau invalide." });
      }
      const limite = LIMITES_PROJECTION[data.type];
      const ext = extname(data.nom_fichier).toLowerCase();
      if (data.taille <= 0 || data.taille > limite ||
          total !== Math.ceil(data.taille / (1024 * 1024)) ||
          !EXTENSIONS[data.type].includes(ext)) {
        return reply.code(413).send({ error: "too_large", message: "Média trop grand ou format refusé." });
      }
      const attendu = index === total - 1
        ? data.taille - index * 1024 * 1024
        : 1024 * 1024;
      if (morceau.length !== attendu) {
        return reply.code(400).send({ error: "invalid", message: "Taille morceau invalide." });
      }
      if (index === 0 && !signatureValide(ext, morceau)) {
        return reply.code(400).send({ error: "invalid", message: "Contenu incohérent avec le format annoncé." });
      }
      try {
        if (!(await sessionMorceauxValide(req, data))) {
          return reply.code(403).send({ error: "forbidden", message: "Session tablette expirée ou révoquée. Appairez à nouveau." });
        }
        const dossier = dossierMorceaux(req.session.churchId, data.client_uuid);
        if (!dossier) return reply.code(400).send({ error: "invalid", message: "Identifiant envoi invalide." });
        await mkdir(dossier, { recursive: true });
        await writeFile(join(dossier, "metadata.json"), JSON.stringify(data));
        await writeFile(join(dossier, `${index}.part`), morceau);
        return { ok: true, index, total };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/projection-tablette/demandes/morceaux/:clientUuid",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      const { clientUuid } = req.params as { clientUuid: string };
      const dossier = dossierMorceaux(req.session.churchId, clientUuid);
      if (!dossier) return reply.code(400).send({ error: "invalid", message: "Identifiant envoi invalide." });
      try {
        const info = await stat(dossier).catch(() => null);
        if (!info) return { recus: [] };
        if (Date.now() - info.mtimeMs > 6 * 60 * 60 * 1000) {
          await rm(dossier, { recursive: true, force: true });
          return { recus: [] };
        }
        const fichiers = await readdir(dossier);
        const recus = fichiers
          .filter((f) => /^\d+\.part$/.test(f))
          .map((f) => Number(f.replace(".part", "")))
          .sort((a, b) => a - b);
        return { recus };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/projection-tablette/demandes/morceaux/finaliser",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      const parsed = demandeSchema.safeParse(req.body);
      if (!parsed.success || !parsed.data.client_uuid) {
        return reply.code(400).send({ error: "invalid", message: "Demande invalide." });
      }
      const data = parsed.data;
      const dossier = dossierMorceaux(req.session.churchId, data.client_uuid!);
      if (!dossier) return reply.code(400).send({ error: "invalid", message: "Identifiant envoi invalide." });
      try {
        const total = Math.ceil(data.taille / (1024 * 1024));
        const morceaux: Buffer[] = [];
        for (let i = 0; i < total; i++) {
          morceaux.push(await readFile(join(dossier, `${i}.part`)));
        }
        const contenu = Buffer.concat(morceaux);
        if (contenu.length !== data.taille) {
          return reply.code(400).send({ error: "invalid", message: "Média incomplet, reprise requise." });
        }
        const resultat = await creerDemande(req, reply, data, contenu);
        await rm(dossier, { recursive: true, force: true }).catch(() => {});
        return resultat;
      } catch (e: any) {
        if (e?.code === "ENOENT") {
          return reply.code(409).send({ error: "conflict", message: "Morceaux manquants, reprise automatique." });
        }
        return dbError(reply, e);
      }
    },
  );

  // Contenu internet secours, régie ou envoyeur, périmètre église.
  app.get(
    "/projection-tablette/demandes/:id/contenu",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      try {
        const { churchId, userId, role } = req.session;
        const { id } = req.params as { id: string };
        if (!uuid.safeParse(id).success) {
          return reply.code(404).send({ error: "not_found", message: "Contenu introuvable." });
        }
        const { rows } = await db.query(
          `SELECT chemin_stockage, contenu, mime, nom_fichier, statut, envoyeur
             FROM projection_tablette_demandes
            WHERE id = $1 AND church_id = $2`,
          [id, churchId],
        );
        if (rows[0] && !ROLES_REGIE.includes(role) && rows[0].envoyeur !== userId) {
          return reply.code(404).send({ error: "not_found", message: "Contenu introuvable." });
        }
        if ((!rows[0]?.chemin_stockage && !rows[0]?.contenu) ||
            ["refusee", "terminee"].includes(rows[0].statut)) {
          return reply.code(404).send({ error: "not_found", message: "Contenu local bureau ou absent." });
        }
        let contenu: Buffer;
        try {
          contenu = rows[0].contenu ?? (await readFile(rows[0].chemin_stockage));
        } catch {
          return reply.code(404).send({ error: "not_found", message: "Contenu absent du stockage." });
        }
        await auditLog(db, { churchId, userId, action: "projection_tablette.contenu_lu", details: { demande_id: id } });
        return {
          nom_fichier: rows[0].nom_fichier,
          mime: mimeDepuisNom(rows[0].nom_fichier ?? "", rows[0].mime ?? ""),
          contenu_base64: contenu.toString("base64"),
        };
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );


  // Contenu binaire régie, aucun base64, qualité originale.
  app.get(
    "/projection-tablette/demandes/:id/contenu-binaire",
    { preHandler: [auth, requireRole(...ROLES_PROJECTION_ENVOI)] },
    async (req, reply) => {
      try {
        const { churchId, userId, role } = req.session;
        const { id } = req.params as { id: string };
        if (!uuid.safeParse(id).success) {
          return reply.code(404).send({ error: "not_found", message: "Contenu introuvable." });
        }
        const { rows } = await db.query(
          `SELECT chemin_stockage, contenu, mime, nom_fichier, statut, envoyeur
             FROM projection_tablette_demandes
            WHERE id = $1 AND church_id = $2`,
          [id, churchId],
        );
        if (rows[0] && !ROLES_REGIE.includes(role) && rows[0].envoyeur !== userId) {
          return reply.code(404).send({ error: "not_found", message: "Contenu introuvable." });
        }
        if ((!rows[0]?.chemin_stockage && !rows[0]?.contenu) ||
            ["refusee", "terminee"].includes(rows[0].statut)) {
          return reply.code(404).send({ error: "not_found", message: "Contenu local bureau ou absent." });
        }
        let contenu: Buffer;
        try {
          contenu = rows[0].contenu ?? (await readFile(rows[0].chemin_stockage));
        } catch {
          return reply.code(404).send({ error: "not_found", message: "Contenu absent du stockage." });
        }
        await auditLog(db, { churchId, userId, action: "projection_tablette.contenu_lu", details: { demande_id: id } });
        return reply
          .header("Content-Type", mimeDepuisNom(rows[0].nom_fichier ?? "", rows[0].mime ?? ""))
          .header("Content-Length", String(contenu.length))
          .header("Cache-Control", "private, no-store")
          .send(contenu);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Validation régie, reprise contrôle, terminer, refuser, plus tard.
  app.patch(
    "/projection-tablette/demandes/:id",
    { preHandler: [auth, requireRole(...ROLES_REGIE)] },
    async (req, reply) => {
      const parsed = majSchema.safeParse(req.body);
      if (!parsed.success) return reply.code(400).send({ error: "invalid", message: "Mise à jour invalide." });
      try {
        const { churchId, userId } = req.session;
        const { id } = req.params as { id: string };
        if (!uuid.safeParse(id).success) return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
        const actuel = await db.query(
          `SELECT * FROM projection_tablette_demandes WHERE id = $1 AND church_id = $2`,
          [id, churchId],
        );
        if (!actuel.rows[0]) return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
        const transitions: Record<string, string[]> = {
          en_attente: ["validee", "projetee", "plus_tard", "refusee"],
          plus_tard: ["en_attente", "validee", "projetee", "refusee"],
          validee: ["projetee", "terminee", "plus_tard", "refusee"],
          projetee: ["terminee", "plus_tard"],
          refusee: [],
          terminee: [],
        };
        const cible = parsed.data.statut;
        if (cible && cible !== actuel.rows[0].statut &&
            !transitions[actuel.rows[0].statut]?.includes(cible)) {
          return reply.code(409).send({ error: "conflict", message: "Transition refusée." });
        }
        if (parsed.data.place && ["refusee", "terminee"].includes(actuel.rows[0].statut)) {
          return reply.code(409).send({ error: "conflict", message: "Demande terminée, place figée." });
        }
        const { rows } = await db.query(
          `UPDATE projection_tablette_demandes
              SET statut = COALESCE($3, statut),
                  place = COALESCE($4, place), maj_le = now()
            WHERE id = $1 AND church_id = $2 AND statut = $5 RETURNING *`,
          [id, churchId, cible ?? null, parsed.data.place ?? null, actuel.rows[0].statut],
        );
        if (!rows[0]) {
          return reply.code(409).send({ error: "conflict", message: "Demande modifiée entre-temps. Actualisez." });
        }
        await auditLog(db, { churchId, userId, action: "projection_tablette.demande_maj", details: { demande_id: id, statut: rows[0].statut } });
        await journal(
          db, churchId, userId, "demande_maj",
          `${rows[0].titre}. Statut ${rows[0].statut}. Place ${rows[0].place}.`,
          id,
        );
        return formaterDemande(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
