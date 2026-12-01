import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool } from "pg";
import { auditLog, getJwtSecret } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { decryptSecret, encryptSecret } from "../paiements_crypto.js";

/**
 * Tranche T7 (maquette admin ESC) — Synchronisation Google Drive.
 *
 * Chaque église connecte son propre compte Google (OAuth, portée
 * `drive.file` seulement : uniquement les fichiers créés par
 * l'application). Le serveur envoie sur ce Drive la sauvegarde
 * chiffrée : envoi manuel par sauvegarde, et envoi automatique à
 * chaque sauvegarde programmée si Drive est connecté (meilleur
 * effort, un échec d'envoi ne fait jamais échouer la sauvegarde).
 *
 * Aucun compte Google ni projet Google Cloud n'est créé ici.
 * L'identifiant client et le secret OAuth Google sont créés dans
 * Google Cloud et saisis par la structure dans Render
 * (GOOGLE_CLIENT_ID et GOOGLE_CLIENT_SECRET), jamais en chat, jamais
 * dans le code. Sans ces deux variables, la fonction est désactivée
 * avec un message clair (503 sur les actions, statut `configure:
 * false`), jamais une erreur 500.
 *
 * Appels REST directs (fetch natif) aux API Google, sans la
 * dépendance `googleapis` : l'échange de jetons, la création du
 * dossier et l'envoi sont trois appels simples.
 *
 * Le jeton de rafraîchissement est chiffré AES-256-GCM avec la clé
 * serveur existante (PAYMENT_SECRETS_KEY), par le même mécanisme que
 * les clés marchandes (`paiements_crypto.ts`). Le jeton d'accès ne
 * vit qu'en mémoire, le temps d'un envoi.
 */

const ADMIN = ["admin_eglise"];

/** Portée demandée : uniquement les fichiers créés par l'application. */
export const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file";

/** URI de retour OAuth en production (à déclarer telle quelle dans Google Cloud). */
export const DRIVE_REDIRECT_URI_PAR_DEFAUT =
  "https://e-system-church.onrender.com/drive/oauth/callback";

const DOSSIER_NOM = "e-System Church";
const DOSSIER_MIME = "application/vnd.google-apps.folder";

export const MESSAGE_DRIVE_NON_CONFIGURE =
  "La synchronisation Google Drive n’est pas configurée. La structure saisit l’identifiant client et le secret OAuth Google dans Render (GOOGLE_CLIENT_ID et GOOGLE_CLIENT_SECRET), puis redéploie l’API.";

export interface ConfigGoogleDrive {
  clientId: string;
  clientSecret: string;
  redirectUri: string;
}

/** Configuration OAuth lue de l'environnement, null si incomplète. */
export function configGoogleDrive(): ConfigGoogleDrive | null {
  const clientId = (process.env.GOOGLE_CLIENT_ID ?? "").trim();
  const clientSecret = (process.env.GOOGLE_CLIENT_SECRET ?? "").trim();
  if (!clientId || !clientSecret) return null;
  return {
    clientId,
    clientSecret,
    redirectUri:
      (process.env.GOOGLE_DRIVE_REDIRECT_URI ?? "").trim() ||
      DRIVE_REDIRECT_URI_PAR_DEFAUT,
  };
}

/** Erreur métier Drive : code stable, statut HTTP, message lisible. */
export class DriveError extends Error {
  readonly code: string;
  readonly statut: number;
  constructor(code: string, statut: number, message: string) {
    super(message);
    this.code = code;
    this.statut = statut;
  }
}

function driveNonConfigure(): DriveError {
  return new DriveError("drive_non_configure", 503, MESSAGE_DRIVE_NON_CONFIGURE);
}

/** URL d'autorisation Google (paramètres exacts, testée sans appeler Google). */
export function construireUrlAutorisation(
  clientId: string,
  redirectUri: string,
  etat: string,
): string {
  const url = new URL("https://accounts.google.com/o/oauth2/v2/auth");
  url.searchParams.set("client_id", clientId);
  url.searchParams.set("redirect_uri", redirectUri);
  url.searchParams.set("response_type", "code");
  url.searchParams.set("scope", DRIVE_SCOPE);
  url.searchParams.set("access_type", "offline");
  url.searchParams.set("prompt", "consent");
  url.searchParams.set("include_granted_scopes", "true");
  url.searchParams.set("state", etat);
  return url.toString();
}

/**
 * État OAuth : l'identifiant de l'église signé HMAC-SHA256 avec le
 * secret JWT du serveur. Le retour de Google (navigateur, sans
 * session) retrouve ainsi l'église, sans que l'église puisse être
 * usurpée en forgeant l'état.
 */
export function signerEtatDrive(churchId: string): string {
  const signature = createHmac("sha256", getJwtSecret())
    .update(churchId, "utf8")
    .digest("hex");
  return Buffer.from(`${churchId}.${signature}`, "utf8").toString("base64url");
}

/** Vérifie l'état OAuth, renvoie l'identifiant de l'église ou null. */
export function verifierEtatDrive(etat: string): string | null {
  try {
    const clair = Buffer.from(etat, "base64url").toString("utf8");
    const point = clair.lastIndexOf(".");
    if (point <= 0) return null;
    const churchId = clair.slice(0, point);
    const signature = clair.slice(point + 1);
    const attendue = createHmac("sha256", getJwtSecret())
      .update(churchId, "utf8")
      .digest("hex");
    if (signature.length !== attendue.length) return null;
    if (!timingSafeEqual(Buffer.from(signature), Buffer.from(attendue))) return null;
    return churchId;
  } catch {
    return null;
  }
}

// -- Appels Google (fetch natif) ----------------------------------------------

interface JetonGoogle {
  access_token: string;
  refresh_token?: string;
  expires_in?: number;
}

async function appelerGoogle(
  url: string,
  init: RequestInit,
): Promise<Record<string, unknown>> {
  const reponse = await fetch(url, {
    ...init,
    signal: AbortSignal.timeout(15000),
  });
  const corps = (await reponse.json().catch(() => ({}))) as Record<
    string,
    unknown
  >;
  if (!reponse.ok) {
    const erreur = typeof corps.error === "string" ? corps.error : "google_error";
    throw new DriveError(
      "google_erreur",
      502,
      `Google a refusé la demande (${erreur}). Réessayez, ou reconnectez le compte Google.`,
    );
  }
  return corps;
}

async function echangerCode(
  config: ConfigGoogleDrive,
  code: string,
): Promise<JetonGoogle> {
  const corps = await appelerGoogle("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      code,
      client_id: config.clientId,
      client_secret: config.clientSecret,
      redirect_uri: config.redirectUri,
      grant_type: "authorization_code",
    }),
  });
  if (typeof corps.access_token !== "string") {
    throw new DriveError(
      "google_erreur",
      502,
      "Google n’a pas renvoyé de jeton d’accès.",
    );
  }
  return corps as unknown as JetonGoogle;
}

async function rafraichirAcces(
  config: ConfigGoogleDrive,
  jetonRafraichissement: string,
): Promise<string> {
  const corps = await appelerGoogle("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      refresh_token: jetonRafraichissement,
      client_id: config.clientId,
      client_secret: config.clientSecret,
      grant_type: "refresh_token",
    }),
  });
  if (typeof corps.access_token !== "string") {
    throw new DriveError(
      "google_erreur",
      502,
      "Google n’a pas renvoyé de jeton d’accès.",
    );
  }
  return corps.access_token as string;
}

async function emailCompteGoogle(accessToken: string): Promise<string> {
  const corps = await appelerGoogle(
    "https://www.googleapis.com/oauth2/v3/userinfo",
    { headers: { Authorization: `Bearer ${accessToken}` } },
  );
  if (typeof corps.email !== "string" || !corps.email) {
    throw new DriveError(
      "google_erreur",
      502,
      "Google n’a pas renvoyé l’adresse e-mail du compte.",
    );
  }
  return corps.email as string;
}

async function trouverOuCreerDossier(accessToken: string): Promise<string> {
  const requete = new URL("https://www.googleapis.com/drive/v3/files");
  requete.searchParams.set(
    "q",
    `mimeType = '${DOSSIER_MIME}' and name = '${DOSSIER_NOM}' and trashed = false`,
  );
  requete.searchParams.set("fields", "files(id,name)");
  requete.searchParams.set("spaces", "drive");
  const liste = await appelerGoogle(requete.toString(), {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  const fichiers = liste.files as { id?: string }[] | undefined;
  if (fichiers !== undefined && fichiers.length > 0 && fichiers[0].id) {
    return fichiers[0].id as string;
  }
  const cree = await appelerGoogle("https://www.googleapis.com/drive/v3/files", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ name: DOSSIER_NOM, mimeType: DOSSIER_MIME }),
  });
  if (typeof cree.id !== "string") {
    throw new DriveError(
      "google_erreur",
      502,
      "Google n’a pas créé le dossier « e-System Church ».",
    );
  }
  return cree.id as string;
}

async function televerserFichier(
  accessToken: string,
  dossierId: string,
  nom: string,
  contenu: Buffer,
  mime: string,
): Promise<string> {
  const limite = `esystem-drive-${randomBytes(8).toString("hex")}`;
  const meta = JSON.stringify({ name: nom, parents: [dossierId] });
  const entete = Buffer.from(
    `--${limite}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${meta}\r\n--${limite}\r\nContent-Type: ${mime}\r\n\r\n`,
    "utf8",
  );
  const pied = Buffer.from(`\r\n--${limite}--`, "utf8");
  const cree = await appelerGoogle(
    "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart",
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": `multipart/related; boundary=${limite}`,
      },
      body: Buffer.concat([entete, contenu, pied]),
    },
  );
  if (typeof cree.id !== "string") {
    throw new DriveError(
      "google_erreur",
      502,
      "Google n’a pas confirmé l’envoi du fichier.",
    );
  }
  return cree.id as string;
}

async function revoquerJeton(jeton: string): Promise<void> {
  try {
    await fetch("https://oauth2.googleapis.com/revoke", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ token: jeton }),
      signal: AbortSignal.timeout(10000),
    });
  } catch {
    // La révocation est un meilleur effort : la suppression locale
    // suffit à déconnecter, le jeton révoqué côté Google l'est au
    // mieux, jamais bloquant.
  }
}

// -- Connexion stockée ----------------------------------------------------------

interface ConnexionDrive {
  jeton_chiffre: string;
  jeton_iv: string;
  jeton_tag: string;
  email_compte: string;
  dossier_id: string | null;
  derniere_synchro_at: Date | null;
}

async function chargerConnexion(
  db: Pool,
  churchId: string,
): Promise<ConnexionDrive | null> {
  const { rows } = await db.query(
    `SELECT jeton_chiffre, jeton_iv, jeton_tag, email_compte, dossier_id,
            derniere_synchro_at
       FROM drive_connexions WHERE church_id = $1`,
    [churchId],
  );
  return (rows[0] as ConnexionDrive | undefined) ?? null;
}

async function jetonAcces(
  db: Pool,
  churchId: string,
  config: ConfigGoogleDrive,
): Promise<{ connexion: ConnexionDrive; accessToken: string }> {
  const connexion = await chargerConnexion(db, churchId);
  if (!connexion) {
    throw new DriveError(
      "drive_non_connecte",
      409,
      "Aucun compte Google n’est connecté pour cette église.",
    );
  }
  let jetonRafraichissement: string;
  try {
    jetonRafraichissement = decryptSecret({
      valeur_chiffree: connexion.jeton_chiffre,
      iv: connexion.jeton_iv,
      tag: connexion.jeton_tag,
    });
  } catch {
    throw new DriveError(
      "drive_connexion_expiree",
      409,
      "La connexion Google Drive est illisible. Reconnectez le compte Google.",
    );
  }
  try {
    const accessToken = await rafraichirAcces(config, jetonRafraichissement);
    return { connexion, accessToken };
  } catch (e) {
    if (e instanceof DriveError && e.code === "google_erreur") {
      // Un jeton révoqué ou expiré côté Google se traduit par le même
      // refus : l'administrateur doit reconnecter, l'envoi ne peut pas
      // aboutir avec ce jeton.
      throw new DriveError(
        "drive_connexion_expiree",
        409,
        "La connexion Google Drive a expiré ou a été révoquée. Reconnectez le compte Google.",
      );
    }
    throw e;
  }
}

/**
 * Envoie une sauvegarde chiffrée sur le Drive de l'église.
 * Renvoie `{ envoye: false }` quand Drive n'est pas connecté (cas de
 * la sauvegarde automatique : rien à envoyer, pas une erreur) ; lève
 * une erreur sinon (configuration absente, sauvegarde introuvable,
 * Google indisponible). La sauvegarde envoyée est le contenu chiffré
 * tel que stocké : le Drive ne voit jamais les données en clair.
 */
export async function envoyerSauvegardeSurDrive(
  db: Pool,
  churchId: string,
  sauvegardeId: string,
): Promise<{ envoye: boolean; fichier_id?: string }> {
  const config = configGoogleDrive();
  if (!config) throw driveNonConfigure();
  const connexion = await chargerConnexion(db, churchId);
  if (!connexion) return { envoye: false };
  const { rows } = await db.query(
    `SELECT id, contenu_chiffre, created_at FROM sauvegardes
      WHERE id = $1 AND church_id = $2`,
    [sauvegardeId, churchId],
  );
  if (rows.length === 0) {
    throw new DriveError("not_found", 404, "Sauvegarde introuvable.");
  }
  const { accessToken } = await jetonAcces(db, churchId, config);
  let dossierId = connexion.dossier_id;
  if (!dossierId) {
    dossierId = await trouverOuCreerDossier(accessToken);
    await db.query(
      `UPDATE drive_connexions SET dossier_id = $2, updated_at = now() WHERE church_id = $1`,
      [churchId, dossierId],
    );
  }
  const creee = rows[0].created_at as Date;
  const horodatage = new Date(creee).toISOString().replace(/[:.]/g, "-");
  const fichierId = await televerserFichier(
    accessToken,
    dossierId,
    `sauvegarde-${horodatage}.chiffre`,
    Buffer.from(rows[0].contenu_chiffre as string, "base64"),
    "application/octet-stream",
  );
  await db.query(
    `UPDATE drive_connexions SET derniere_synchro_at = now(), updated_at = now() WHERE church_id = $1`,
    [churchId],
  );
  return { envoye: true, fichier_id: fichierId };
}

// -- Page de retour OAuth (navigateur, sans session) -----------------------------

function pageRetour(titre: string, message: string): string {
  const echapper = (s: string): string =>
    s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return `<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>${echapper(titre)}</title></head><body style="font-family: sans-serif; max-width: 560px; margin: 48px auto; padding: 0 16px;"><h1>${echapper(titre)}</h1><p>${echapper(message)}</p><p>Vous pouvez fermer cet onglet et revenir dans l’application.</p></body></html>`;
}

// -- Routes ----------------------------------------------------------------------

export function registerDriveRoutes(app: FastifyInstance, db: Pool) {
  // Statut de la connexion (lecture seule : aucune écriture en base).
  app.get(
    "/drive/statut",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const config = configGoogleDrive();
        if (!config) {
          return reply.send({
            configure: false,
            connecte: false,
            email: null,
            dossier_id: null,
            derniere_synchro_at: null,
            message: MESSAGE_DRIVE_NON_CONFIGURE,
          });
        }
        const connexion = await chargerConnexion(db, req.session.churchId);
        if (!connexion) {
          return reply.send({
            configure: true,
            connecte: false,
            email: null,
            dossier_id: null,
            derniere_synchro_at: null,
          });
        }
        return reply.send({
          configure: true,
          connecte: true,
          email: connexion.email_compte,
          dossier_id: connexion.dossier_id,
          derniere_synchro_at: connexion.derniere_synchro_at
            ? (connexion.derniere_synchro_at as Date).toISOString()
            : null,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Début de l'autorisation : l'application appelle cette route avec
  // son jeton (JSON) et ouvre l'URL renvoyée dans le navigateur ; un
  // navigateur qui ouvre l'URL directement est redirigé vers Google.
  app.get(
    "/drive/oauth/authorize",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const config = configGoogleDrive();
        if (!config) {
          return reply.code(503).send({
            error: "drive_non_configure",
            message: MESSAGE_DRIVE_NON_CONFIGURE,
          });
        }
        const url = construireUrlAutorisation(
          config.clientId,
          config.redirectUri,
          signerEtatDrive(req.session.churchId),
        );
        const accept = req.headers.accept ?? "";
        if (accept.includes("text/html")) {
          return reply.redirect(url);
        }
        return reply.send({ authorize_url: url });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Retour de Google (navigateur, sans session : l'église vient de
  // l'état signé). Échange le code, stocke le jeton chiffré, crée le
  // dossier « e-System Church » si besoin.
  app.get("/drive/oauth/callback", async (req, reply) => {
    const query = req.query as { code?: string; state?: string; error?: string };
    if (query.error) {
      reply.type("text/html").code(400);
      return reply.send(
        pageRetour(
          "Connexion Google annulée",
          "L’autorisation Google a été refusée ou annulée. Recommencez depuis l’écran Sauvegardes.",
        ),
      );
    }
    const churchId =
      typeof query.state === "string" ? verifierEtatDrive(query.state) : null;
    if (!churchId || typeof query.code !== "string" || !query.code) {
      reply.type("text/html").code(400);
      return reply.send(
        pageRetour(
          "Connexion Google impossible",
          "Le retour de Google est incomplet ou invalide. Recommencez depuis l’écran Sauvegardes.",
        ),
      );
    }
    const config = configGoogleDrive();
    if (!config) {
      reply.type("text/html").code(503);
      return reply.send(pageRetour("Drive non configuré", MESSAGE_DRIVE_NON_CONFIGURE));
    }
    try {
      const jetons = await echangerCode(config, query.code);
      if (!jetons.refresh_token) {
        reply.type("text/html").code(502);
        return reply.send(
          pageRetour(
            "Connexion Google incomplète",
            "Google n’a pas renvoyé de jeton de rafraîchissement. Recommencez la connexion.",
          ),
        );
      }
      const email = await emailCompteGoogle(jetons.access_token);
      const dossierId = await trouverOuCreerDossier(jetons.access_token);
      const chiffre = encryptSecret(jetons.refresh_token);
      await db.query(
        `INSERT INTO drive_connexions
           (church_id, jeton_chiffre, jeton_iv, jeton_tag, email_compte, dossier_id, connecte_at, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, now(), now())
         ON CONFLICT (church_id) DO UPDATE SET
           jeton_chiffre = EXCLUDED.jeton_chiffre,
           jeton_iv = EXCLUDED.jeton_iv,
           jeton_tag = EXCLUDED.jeton_tag,
           email_compte = EXCLUDED.email_compte,
           dossier_id = EXCLUDED.dossier_id,
           connecte_at = now(), updated_at = now()`,
        [
          churchId,
          chiffre.valeur_chiffree,
          chiffre.iv,
          chiffre.tag,
          email,
          dossierId,
        ],
      );
      await auditLog(db, {
        churchId,
        userId: null,
        action: "drive.connecte",
        details: { email },
      });
      reply.type("text/html");
      return reply.send(
        pageRetour(
          "Compte Google connecté",
          `Le compte ${email} est connecté. Les sauvegardes de l’église peuvent maintenant être envoyées sur son Drive, dans le dossier « e-System Church ».`,
        ),
      );
    } catch (e) {
      if (e instanceof DriveError) {
        reply.type("text/html").code(e.statut);
        return reply.send(pageRetour("Connexion Google impossible", e.message));
      }
      return dbError(reply, e);
    }
  });

  // Envoi manuel d'une sauvegarde chiffrée sur le Drive.
  app.post(
    "/drive/sauvegardes/:id/envoyer",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const resultat = await envoyerSauvegardeSurDrive(
          db,
          req.session.churchId,
          (req.params as { id: string }).id,
        );
        if (!resultat.envoye) {
          return reply.code(409).send({
            error: "drive_non_connecte",
            message: "Aucun compte Google n’est connecté pour cette église.",
          });
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "drive.sauvegarde_envoyee",
          details: {
            sauvegarde_id: (req.params as { id: string }).id,
            fichier_id: resultat.fichier_id,
          },
        });
        return reply.send({ ok: true, fichier_id: resultat.fichier_id });
      } catch (e) {
        if (e instanceof DriveError) {
          return reply
            .code(e.statut)
            .send({ error: e.code, message: e.message });
        }
        return dbError(reply, e);
      }
    },
  );

  // Déconnexion : révocation côté Google (meilleur effort) puis
  // suppression du jeton stocké.
  app.delete(
    "/drive/connexion",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const connexion = await chargerConnexion(db, req.session.churchId);
        if (!connexion) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun compte Google n’est connecté pour cette église.",
          });
        }
        let jeton: string | null = null;
        try {
          jeton = decryptSecret({
            valeur_chiffree: connexion.jeton_chiffre,
            iv: connexion.jeton_iv,
            tag: connexion.jeton_tag,
          });
        } catch {
          jeton = null;
        }
        if (jeton) await revoquerJeton(jeton);
        await db.query(`DELETE FROM drive_connexions WHERE church_id = $1`, [
          req.session.churchId,
        ]);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "drive.deconnecte",
          details: { email: connexion.email_compte },
        });
        return reply.send({ ok: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
