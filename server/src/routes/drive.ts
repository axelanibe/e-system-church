import { createHash, createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog, getJwtSecret } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { decryptSecret, encryptSecret } from "../paiements_crypto.js";

/**
 * Google Drive, église mère, tutelle et membre personnel.
 * Portée drive.file seulement. Identifiants Google Render par Axel.
 * Contenu toujours chiffré avant envoi. Enveloppe restaurable, IV tag
 * empreinte propriétaire inclus, jamais données en clair sur Drive.
 */

const ADMIN = ["admin_eglise"];
export const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file";
export const DRIVE_REDIRECT_URI_PAR_DEFAUT =
  "https://e-system-church.onrender.com/drive/oauth/callback";
const DOSSIER_NOM = "e-System Church";
const DOSSIER_MIME = "application/vnd.google-apps.folder";
export const MESSAGE_DRIVE_NON_CONFIGURE =
  "Drive plateforme non branché. Sauvegarde locale disponible.";
const CONFIRMATION_RESTAURATION = "RESTAURER";
const TAILLE_MAX_PERSONNEL = 5 * 1024 * 1024;
const TAILLE_MAX_FICHIER = 64 * 1024 * 1024;

export interface ConfigGoogleDrive {
  clientId: string;
  clientSecret: string;
  redirectUri: string;
  oauthBaseUrl: string;
  apiBaseUrl: string;
}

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
    oauthBaseUrl:
      (process.env.GOOGLE_OAUTH_BASE_URL ?? "").trim().replace(/\/$/, "") ||
      "https://oauth2.googleapis.com",
    apiBaseUrl:
      (process.env.GOOGLE_DRIVE_API_BASE_URL ?? "").trim().replace(/\/$/, "") ||
      "https://www.googleapis.com",
  };
}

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

export type CibleDrive = { type: "eglise" | "personnel"; id: string };

function signerTexte(texte: string): string {
  return createHmac("sha256", getJwtSecret()).update(texte, "utf8").digest("hex");
}

export function signerEtatDrive(churchId: string): string {
  return signerEtatDriveCible({ type: "eglise", id: churchId });
}

export function signerEtatDriveCible(cible: CibleDrive): string {
  const expiration = Date.now() + 15 * 60 * 1000;
  const corps = `${cible.type}:${cible.id}:${expiration}`;
  return Buffer.from(`${corps}.${signerTexte(corps)}`, "utf8").toString("base64url");
}

export function verifierEtatDriveCible(etat: string): CibleDrive | null {
  try {
    const clair = Buffer.from(etat, "base64url").toString("utf8");
    const point = clair.lastIndexOf(".");
    if (point <= 0) return null;
    const corps = clair.slice(0, point);
    const signature = clair.slice(point + 1);
    const attendue = signerTexte(corps);
    if (signature.length !== attendue.length) return null;
    if (!timingSafeEqual(Buffer.from(signature), Buffer.from(attendue))) return null;
    const parties = corps.split(":");
    if (parties.length === 3) {
      const [type, id, expiration] = parties;
      if ((type !== "eglise" && type !== "personnel") || !id) return null;
      if (!Number.isFinite(Number(expiration)) || Number(expiration) < Date.now()) return null;
      return { type, id };
    }
    // Ancien état église sans expiration, compatibilité retour en cours.
    if (parties.length === 1 && parties[0]) return { type: "eglise", id: parties[0] };
    return null;
  } catch {
    return null;
  }
}

export function verifierEtatDrive(etat: string): string | null {
  const cible = verifierEtatDriveCible(etat);
  return cible?.type === "eglise" ? cible.id : null;
}

// Enveloppe chiffrée restaurable.
export interface EnveloppeDrive {
  format: "esystem-drive-v2";
  type: "eglise" | "personnel";
  proprietaire_id: string;
  sauvegarde_id: string | null;
  created_at: string;
  taille_octets: number;
  empreinte: string;
  nb_tables: number | null;
  tables: string[];
  contenu_chiffre: string;
  iv: string;
  tag: string;
}

export function creerEnveloppeDrive(entree: Omit<EnveloppeDrive, "format">): Buffer {
  return Buffer.from(JSON.stringify({ format: "esystem-drive-v2", ...entree }), "utf8");
}

export function lireEnveloppeDrive(contenu: Buffer): EnveloppeDrive {
  let brut: unknown;
  try {
    brut = JSON.parse(contenu.toString("utf8"));
  } catch {
    throw new DriveError(
      "drive_fichier_illisible",
      422,
      "Cette sauvegarde Drive est illisible. Les anciennes sauvegardes sans enveloppe ne peuvent pas être restaurées.",
    );
  }
  const e = brut as Partial<EnveloppeDrive>;
  if (
    e.format !== "esystem-drive-v2" ||
    (e.type !== "eglise" && e.type !== "personnel") ||
    typeof e.proprietaire_id !== "string" ||
    typeof e.created_at !== "string" ||
    typeof e.taille_octets !== "number" ||
    typeof e.empreinte !== "string" ||
    !Array.isArray(e.tables) ||
    typeof e.contenu_chiffre !== "string" ||
    typeof e.iv !== "string" ||
    typeof e.tag !== "string"
  ) {
    throw new DriveError("drive_fichier_illisible", 422, "Cette sauvegarde Drive est incomplète.");
  }
  return e as EnveloppeDrive;
}

export function verifierEnveloppeDrive(enveloppe: EnveloppeDrive): string {
  return dechiffrerEnveloppe(enveloppe);
}

function dechiffrerEnveloppe(enveloppe: EnveloppeDrive): string {
  let clair: string;
  try {
    clair = decryptSecret({
      valeur_chiffree: enveloppe.contenu_chiffre,
      iv: enveloppe.iv,
      tag: enveloppe.tag,
    });
  } catch {
    throw new DriveError("drive_fichier_illisible", 422, "Cette sauvegarde Drive est illisible.");
  }
  const empreinte = createHash("sha256").update(clair, "utf8").digest("hex");
  if (empreinte !== enveloppe.empreinte) {
    throw new DriveError("drive_fichier_corrompu", 422, "Cette sauvegarde Drive est corrompue.");
  }
  return clair;
}

// Appels Google.
interface JetonGoogle {
  access_token: string;
  refresh_token?: string;
  expires_in?: number;
}

async function appelerGoogle(url: string, init: RequestInit): Promise<Record<string, unknown>> {
  let reponse: Response;
  try {
    reponse = await fetch(url, { ...init, signal: AbortSignal.timeout(20000) });
  } catch {
    throw new DriveError("drive_reseau", 502, "Réseau indisponible. Réessayez.");
  }
  const corps = (await reponse.json().catch(() => ({}))) as Record<string, unknown>;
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

async function echangerCode(config: ConfigGoogleDrive, code: string): Promise<JetonGoogle> {
  const corps = await appelerGoogle(`${config.oauthBaseUrl}/token`, {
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
    throw new DriveError("google_erreur", 502, "Google n’a pas renvoyé de jeton d’accès.");
  }
  return corps as unknown as JetonGoogle;
}

async function rafraichirAcces(config: ConfigGoogleDrive, jeton: string): Promise<string> {
  const corps = await appelerGoogle(`${config.oauthBaseUrl}/token`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      refresh_token: jeton,
      client_id: config.clientId,
      client_secret: config.clientSecret,
      grant_type: "refresh_token",
    }),
  });
  if (typeof corps.access_token !== "string") {
    throw new DriveError("google_erreur", 502, "Google n’a pas renvoyé de jeton d’accès.");
  }
  return corps.access_token;
}

async function emailCompteGoogle(
  config: ConfigGoogleDrive,
  accessToken: string,
): Promise<string> {
  const corps = await appelerGoogle(
    `${config.apiBaseUrl}/drive/v3/about?fields=user(emailAddress)`,
    { headers: { Authorization: `Bearer ${accessToken}` } },
  );
  const utilisateur = corps.user as Record<string, unknown> | undefined;
  const email = utilisateur?.emailAddress;
  if (typeof email !== "string" || !email) {
    throw new DriveError("google_erreur", 502, "Google n’a pas renvoyé l’adresse e-mail du compte.");
  }
  return email;
}

async function trouverOuCreerDossier(
  config: ConfigGoogleDrive,
  accessToken: string,
): Promise<string> {
  const requete = new URL(`${config.apiBaseUrl}/drive/v3/files`);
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
  if (fichiers?.[0]?.id) return fichiers[0].id;
  const cree = await appelerGoogle(`${config.apiBaseUrl}/drive/v3/files`, {
    method: "POST",
    headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
    body: JSON.stringify({ name: DOSSIER_NOM, mimeType: DOSSIER_MIME }),
  });
  if (typeof cree.id !== "string") {
    throw new DriveError("google_erreur", 502, "Google n’a pas créé le dossier « e-System Church ».");
  }
  return cree.id;
}

async function televerserFichier(
  config: ConfigGoogleDrive,
  accessToken: string,
  dossierId: string,
  nom: string,
  contenu: Buffer,
  type: "eglise" | "personnel",
): Promise<string> {
  const limite = `esystem-drive-${randomBytes(8).toString("hex")}`;
  const meta = JSON.stringify({
    name: nom,
    parents: [dossierId],
    appProperties: { esystem_type: type, esystem_format: "v2" },
  });
  const entete = Buffer.from(
    `--${limite}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${meta}\r\n--${limite}\r\nContent-Type: application/json\r\n\r\n`,
    "utf8",
  );
  const pied = Buffer.from(`\r\n--${limite}--`, "utf8");
  const cree = await appelerGoogle(
    `${config.apiBaseUrl}/upload/drive/v3/files?uploadType=multipart`,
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
    throw new DriveError("google_erreur", 502, "Google n’a pas confirmé l’envoi du fichier.");
  }
  return cree.id;
}

interface FichierDrive {
  id: string;
  nom: string;
  taille_octets: number | null;
  created_at: string | null;
  modified_at: string | null;
  type: "eglise" | "personnel" | "ancien";
}

async function listerFichiers(
  config: ConfigGoogleDrive,
  accessToken: string,
  dossierId: string,
  type: "eglise" | "personnel",
): Promise<FichierDrive[]> {
  const requete = new URL(`${config.apiBaseUrl}/drive/v3/files`);
  requete.searchParams.set("q", `'${dossierId}' in parents and trashed = false`);
  requete.searchParams.set("fields", "files(id,name,size,createdTime,modifiedTime,appProperties)");
  requete.searchParams.set("orderBy", "createdTime desc");
  requete.searchParams.set("pageSize", "100");
  requete.searchParams.set("spaces", "drive");
  const liste = await appelerGoogle(requete.toString(), {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  const fichiers = (liste.files ?? []) as Record<string, unknown>[];
  return fichiers
    .map((f) => {
      const proprietes = (f.appProperties ?? {}) as Record<string, unknown>;
      const typeFichier =
        proprietes.esystem_type === "eglise" || proprietes.esystem_type === "personnel"
          ? proprietes.esystem_type
          : "ancien";
      return {
        id: String(f.id ?? ""),
        nom: String(f.name ?? ""),
        taille_octets: f.size ? Number(f.size) : null,
        created_at: typeof f.createdTime === "string" ? f.createdTime : null,
        modified_at: typeof f.modifiedTime === "string" ? f.modifiedTime : null,
        type: typeFichier as FichierDrive["type"],
      };
    })
    .filter((f) => f.id && (f.type === type || (type === "eglise" && f.type === "ancien")));
}

async function telechargerFichier(
  config: ConfigGoogleDrive,
  accessToken: string,
  fichierId: string,
): Promise<Buffer> {
  let reponse: Response;
  try {
    reponse = await fetch(
      `${config.apiBaseUrl}/drive/v3/files/${encodeURIComponent(fichierId)}?alt=media`,
      { headers: { Authorization: `Bearer ${accessToken}` }, signal: AbortSignal.timeout(30000) },
    );
  } catch {
    throw new DriveError("drive_reseau", 502, "Réseau indisponible. Réessayez.");
  }
  if (!reponse.ok) {
    throw new DriveError("google_erreur", 502, "Google n’a pas renvoyé cette sauvegarde. Réessayez.");
  }
  const taille = Number(reponse.headers.get("content-length") ?? 0);
  if (taille > TAILLE_MAX_FICHIER) {
    throw new DriveError("drive_fichier_trop_gros", 422, "Cette sauvegarde Drive est trop volumineuse.");
  }
  const contenu = Buffer.from(await reponse.arrayBuffer());
  if (contenu.length > TAILLE_MAX_FICHIER) {
    throw new DriveError("drive_fichier_trop_gros", 422, "Cette sauvegarde Drive est trop volumineuse.");
  }
  return contenu;
}

async function revoquerJeton(jeton: string): Promise<void> {
  try {
    const base =
      (process.env.GOOGLE_OAUTH_BASE_URL ?? "").trim().replace(/\/$/, "") ||
      "https://oauth2.googleapis.com";
    await fetch(`${base}/revoke`, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ token: jeton }),
      signal: AbortSignal.timeout(10000),
    });
  } catch {
    // Meilleur effort, suppression locale ensuite.
  }
}

// Connexions.
interface ConnexionDrive {
  jeton_chiffre: string;
  jeton_iv: string;
  jeton_tag: string;
  email_compte: string;
  dossier_id: string | null;
  derniere_synchro_at: Date | null;
  derniere_tentative_at?: Date | null;
  dernier_statut?: string | null;
  derniere_erreur?: string | null;
}

function tableCible(cible: CibleDrive): { table: string; colonne: string } {
  return cible.type === "eglise"
    ? { table: "drive_connexions", colonne: "church_id" }
    : { table: "drive_connexions_personnelles", colonne: "user_id" };
}

async function chargerConnexion(db: Pool, cible: CibleDrive): Promise<ConnexionDrive | null> {
  const { table, colonne } = tableCible(cible);
  const { rows } = await db.query(
    `SELECT jeton_chiffre, jeton_iv, jeton_tag, email_compte, dossier_id,
            derniere_synchro_at, derniere_tentative_at, dernier_statut, derniere_erreur
       FROM ${table} WHERE ${colonne} = $1`,
    [cible.id],
  );
  return (rows[0] as ConnexionDrive | undefined) ?? null;
}

async function marquerTentative(db: Pool, cible: CibleDrive): Promise<void> {
  const { table, colonne } = tableCible(cible);
  await db.query(
    `UPDATE ${table}
        SET derniere_tentative_at = now(), dernier_statut = 'en_cours',
            derniere_erreur = NULL, updated_at = now()
      WHERE ${colonne} = $1`,
    [cible.id],
  );
}

async function marquerSucces(db: Pool, cible: CibleDrive): Promise<void> {
  const { table, colonne } = tableCible(cible);
  await db.query(
    `UPDATE ${table}
        SET derniere_synchro_at = now(), derniere_tentative_at = now(),
            dernier_statut = 'reussie', derniere_erreur = NULL, updated_at = now()
      WHERE ${colonne} = $1`,
    [cible.id],
  );
}

async function marquerEchec(db: Pool, cible: CibleDrive, erreur: unknown): Promise<void> {
  const { table, colonne } = tableCible(cible);
  const message =
    erreur instanceof DriveError
      ? erreur.message
      : "Envoi échoué. Sauvegarde locale gardée. Réessayez.";
  try {
    await db.query(
      `UPDATE ${table}
          SET derniere_tentative_at = now(), dernier_statut = 'echouee',
              derniere_erreur = $2, updated_at = now()
        WHERE ${colonne} = $1`,
      [cible.id, message.slice(0, 500)],
    );
  } catch {
    // État secondaire, erreur principale gardée.
  }
}

async function jetonAcces(
  db: Pool,
  cible: CibleDrive,
  config: ConfigGoogleDrive,
): Promise<{ connexion: ConnexionDrive; accessToken: string }> {
  const connexion = await chargerConnexion(db, cible);
  if (!connexion) {
    throw new DriveError(
      "drive_non_connecte",
      409,
      cible.type === "eglise"
        ? "Aucun compte Google n’est connecté pour cette église."
        : "Aucun compte Google personnel n’est connecté.",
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
      "Connexion expirée. Reconnecte ton compte Google.",
    );
  }
  try {
    const accessToken = await rafraichirAcces(config, jetonRafraichissement);
    return { connexion, accessToken };
  } catch (e) {
    if (e instanceof DriveError && e.code === "google_erreur") {
      throw new DriveError(
        "drive_connexion_expiree",
        409,
        "Connexion expirée. Reconnecte ton compte Google.",
      );
    }
    throw e;
  }
}

async function dossierConnexion(
  db: Pool,
  cible: CibleDrive,
  connexion: ConnexionDrive,
  config: ConfigGoogleDrive,
  accessToken: string,
): Promise<string> {
  if (connexion.dossier_id) return connexion.dossier_id;
  const dossierId = await trouverOuCreerDossier(config, accessToken);
  const { table, colonne } = tableCible(cible);
  await db.query(
    `UPDATE ${table} SET dossier_id = $2, updated_at = now() WHERE ${colonne} = $1`,
    [cible.id, dossierId],
  );
  return dossierId;
}

export async function envoyerSauvegardeSurDrive(
  db: Pool,
  churchId: string,
  sauvegardeId: string,
  options: { automatique?: boolean } = {},
): Promise<{ envoye: boolean; fichier_id?: string }> {
  const cible: CibleDrive = { type: "eglise", id: churchId };
  const config = configGoogleDrive();
  // Envoi manuel : plateforme non branchée = 503 explicite, même sans
  // connexion. Envoi automatique : sans connexion, rien à marquer.
  if (!config && !options.automatique) throw driveNonConfigure();
  const connexion = await chargerConnexion(db, cible);
  if (!connexion) return { envoye: false };
  if (!config) {
    const erreur = driveNonConfigure();
    await marquerEchec(db, cible, erreur);
    throw erreur;
  }
  const { rows } = await db.query(
    `SELECT id, contenu_chiffre, iv, tag, empreinte, taille_octets, nb_tables, tables, created_at
       FROM sauvegardes WHERE id = $1 AND church_id = $2`,
    [sauvegardeId, churchId],
  );
  if (rows.length === 0) throw new DriveError("not_found", 404, "Sauvegarde introuvable.");
  await marquerTentative(db, cible);
  try {
    const { accessToken } = await jetonAcces(db, cible, config);
    const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
    const creee = new Date(rows[0].created_at as Date);
    const horodatage = creee.toISOString().replace(/[:.]/g, "-");
    const enveloppe = creerEnveloppeDrive({
      type: "eglise",
      proprietaire_id: churchId,
      sauvegarde_id: sauvegardeId,
      created_at: creee.toISOString(),
      taille_octets: Number(rows[0].taille_octets ?? 0),
      empreinte: String(rows[0].empreinte),
      nb_tables: Number(rows[0].nb_tables ?? 0),
      tables: Array.isArray(rows[0].tables) ? rows[0].tables.map(String) : [],
      contenu_chiffre: String(rows[0].contenu_chiffre),
      iv: String(rows[0].iv),
      tag: String(rows[0].tag),
    });
    const fichierId = await televerserFichier(
      config,
      accessToken,
      dossierId,
      `sauvegarde-eglise-${horodatage}.chiffre.json`,
      enveloppe,
      "eglise",
    );
    await marquerSucces(db, cible);
    return { envoye: true, fichier_id: fichierId };
  } catch (e) {
    await marquerEchec(db, cible, e);
    throw e;
  }
}

function pageRetour(titre: string, message: string): string {
  const echapper = (s: string): string =>
    s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
  return `<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${echapper(titre)}</title></head><body style="font-family:sans-serif;background:#F0F2F5;color:#050505;max-width:560px;margin:48px auto;padding:0 16px"><main style="background:#fff;border-radius:16px;padding:24px"><h1 style="font-size:22px">${echapper(titre)}</h1><p>${echapper(message)}</p><p>Vous pouvez fermer cet onglet et revenir dans l’application.</p></main></body></html>`;
}

function reponseErreur(reply: FastifyReply, e: unknown) {
  if (e instanceof DriveError) {
    return reply.code(e.statut).send({ error: e.code, message: e.message });
  }
  return dbError(reply, e);
}

async function statutDrive(db: Pool, cible: CibleDrive) {
  const config = configGoogleDrive();
  const connexion = await chargerConnexion(db, cible);
  let frequence = "jamais";
  let heure = "06:00";
  if (cible.type === "eglise") {
    const { rows } = await db.query(
      `SELECT sauvegarde_frequence, sauvegarde_heure
         FROM eglise_parametres WHERE church_id = $1`,
      [cible.id],
    );
    frequence = String(rows[0]?.sauvegarde_frequence ?? "jamais");
    heure = String(rows[0]?.sauvegarde_heure ?? "06:00");
  } else {
    const { rows } = await db.query(
      `SELECT sauvegarde_frequence, sauvegarde_heure
         FROM drive_preferences_personnelles WHERE user_id = $1`,
      [cible.id],
    );
    frequence = String(rows[0]?.sauvegarde_frequence ?? "jamais");
    heure = String(rows[0]?.sauvegarde_heure ?? "06:00");
  }
  return {
    configure: config !== null,
    connecte: connexion !== null,
    email: connexion?.email_compte ?? null,
    dossier_id: connexion?.dossier_id ?? null,
    dossier_nom: DOSSIER_NOM,
    derniere_synchro_at: connexion?.derniere_synchro_at
      ? new Date(connexion.derniere_synchro_at).toISOString()
      : null,
    derniere_tentative_at: connexion?.derniere_tentative_at
      ? new Date(connexion.derniere_tentative_at).toISOString()
      : null,
    dernier_statut: connexion?.dernier_statut ?? "jamais",
    derniere_erreur: connexion?.derniere_erreur ?? null,
    sauvegarde_frequence: frequence,
    sauvegarde_heure: heure,
    sauvegarde_chiffree: true,
    message: config
      ? null
      : cible.type === "eglise"
        ? MESSAGE_DRIVE_NON_CONFIGURE
        : "Drive plateforme non branché.",
  };
}

const preferencesSchema = z.object({
  sauvegarde_frequence: z.enum(["jamais", "quotidienne", "hebdomadaire"]).optional(),
  sauvegarde_heure: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).optional(),
});

const restaurationSchema = z.object({
  fichier_id: z.string().min(1).max(300),
  confirmation: z.literal(CONFIRMATION_RESTAURATION),
});

const personnelSchema = z.object({
  notes: z.array(z.object({
    id: z.string().min(1).max(200),
    titre: z.string().max(500),
    texte: z.string().max(100000),
    categorie: z.string().max(80).optional(),
    created_at: z.string().max(80),
    updated_at: z.string().max(80),
  })).max(5000),
  preferences: z.object({
    langue: z.string().max(10).optional(),
    mode_economique: z.boolean().optional(),
    taille_texte: z.string().max(30).optional(),
    lecture_bible: z.record(z.string(), z.unknown()).nullable().optional(),
    favoris_bible: z.array(z.record(z.string(), z.unknown())).max(10000).optional(),
  }).default({}),
});

export function registerDriveRoutes(app: FastifyInstance, db: Pool) {
  app.get(
    "/drive/statut",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        return reply.send(await statutDrive(db, { type: "eglise", id: req.session.churchId }));
      } catch (e) {
        return reponseErreur(reply, e);
      }
    },
  );

  app.get(
    "/drive/oauth/authorize",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const config = configGoogleDrive();
        if (!config) return reponseErreur(reply, driveNonConfigure());
        const url = construireUrlAutorisation(
          config.clientId,
          config.redirectUri,
          signerEtatDrive(req.session.churchId),
        );
        if ((req.headers.accept ?? "").includes("text/html")) return reply.redirect(url);
        return reply.send({ authorize_url: url });
      } catch (e) {
        return reponseErreur(reply, e);
      }
    },
  );

  app.get("/drive/oauth/callback", async (req, reply) => {
    const query = req.query as { code?: string; state?: string; error?: string };
    if (query.error) {
      reply.type("text/html").code(400);
      return reply.send(pageRetour(
        "Connexion Google annulée",
        "L’autorisation Google a été refusée ou annulée. Recommencez depuis Sauvegarde.",
      ));
    }
    const cible = typeof query.state === "string" ? verifierEtatDriveCible(query.state) : null;
    if (!cible || typeof query.code !== "string" || !query.code) {
      reply.type("text/html").code(400);
      return reply.send(pageRetour(
        "Connexion Google impossible",
        "Le retour de Google est incomplet ou expiré. Recommencez depuis Sauvegarde.",
      ));
    }
    const config = configGoogleDrive();
    if (!config) {
      reply.type("text/html").code(503);
      return reply.send(pageRetour("Google Drive", MESSAGE_DRIVE_NON_CONFIGURE));
    }
    try {
      const jetons = await echangerCode(config, query.code);
      if (!jetons.refresh_token) {
        reply.type("text/html").code(502);
        return reply.send(pageRetour(
          "Connexion Google incomplète",
          "Google n’a pas renvoyé de jeton de rafraîchissement. Recommencez la connexion.",
        ));
      }
      const email = await emailCompteGoogle(config, jetons.access_token);
      const dossierId = await trouverOuCreerDossier(config, jetons.access_token);
      const chiffre = encryptSecret(jetons.refresh_token);
      const { table, colonne } = tableCible(cible);
      await db.query(
        `INSERT INTO ${table}
           (${colonne}, jeton_chiffre, jeton_iv, jeton_tag, email_compte, dossier_id,
            connecte_at, derniere_tentative_at, dernier_statut, derniere_erreur, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, now(), now(), 'connectee', NULL, now())
         ON CONFLICT (${colonne}) DO UPDATE SET
           jeton_chiffre = EXCLUDED.jeton_chiffre,
           jeton_iv = EXCLUDED.jeton_iv,
           jeton_tag = EXCLUDED.jeton_tag,
           email_compte = EXCLUDED.email_compte,
           dossier_id = EXCLUDED.dossier_id,
           connecte_at = now(), derniere_tentative_at = now(),
           dernier_statut = 'connectee', derniere_erreur = NULL, updated_at = now()`,
        [cible.id, chiffre.valeur_chiffree, chiffre.iv, chiffre.tag, email, dossierId],
      );
      await auditLog(db, {
        churchId: cible.type === "eglise" ? cible.id : null,
        userId: cible.type === "personnel" ? cible.id : null,
        action: cible.type === "eglise" ? "drive.connecte" : "drive.personnel.connecte",
        details: { email },
      });
      reply.type("text/html");
      return reply.send(pageRetour(
        "Compte Google connecté",
        `Le compte ${email} est connecté. Dossier « e-System Church ».`,
      ));
    } catch (e) {
      if (e instanceof DriveError) {
        reply.type("text/html").code(e.statut);
        return reply.send(pageRetour("Connexion Google impossible", e.message));
      }
      return dbError(reply, e);
    }
  });

  app.patch(
    "/drive/preferences",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const parsed = preferencesSchema.safeParse(req.body);
        if (!parsed.success) {
          return reply.code(400).send({ error: "invalid_input", message: "Préférences invalides." });
        }
        await db.query(
          `INSERT INTO eglise_parametres (church_id) VALUES ($1)
           ON CONFLICT (church_id) DO NOTHING`,
          [req.session.churchId],
        );
        if (parsed.data.sauvegarde_frequence) {
          await db.query(
            `UPDATE eglise_parametres SET sauvegarde_frequence = $2 WHERE church_id = $1`,
            [req.session.churchId, parsed.data.sauvegarde_frequence],
          );
        }
        if (parsed.data.sauvegarde_heure) {
          await db.query(
            `UPDATE eglise_parametres SET sauvegarde_heure = $2 WHERE church_id = $1`,
            [req.session.churchId, parsed.data.sauvegarde_heure],
          );
        }
        return reply.send(await statutDrive(db, { type: "eglise", id: req.session.churchId }));
      } catch (e) {
        return reponseErreur(reply, e);
      }
    },
  );

  app.post(
    "/drive/sauvegarder-maintenant",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const cible: CibleDrive = { type: "eglise", id: req.session.churchId };
      try {
        if (!configGoogleDrive()) throw driveNonConfigure();
        if (!(await chargerConnexion(db, cible))) {
          throw new DriveError("drive_non_connecte", 409, "Aucun compte Google n’est connecté pour cette église.");
        }
        const { creerSauvegarde } = await import("./confiance.js");
        const sauvegarde = await creerSauvegarde(db, req.session.churchId, req.session.userId);
        const resultat = await envoyerSauvegardeSurDrive(
          db,
          req.session.churchId,
          String(sauvegarde.id),
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "drive.sauvegarde_envoyee",
          details: { sauvegarde_id: sauvegarde.id, fichier_id: resultat.fichier_id },
        });
        return reply.code(201).send({ ok: true, sauvegarde, fichier_id: resultat.fichier_id });
      } catch (e) {
        await marquerEchec(db, cible, e);
        return reponseErreur(reply, e);
      }
    },
  );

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
        return reponseErreur(reply, e);
      }
    },
  );

  app.get(
    "/drive/fichiers",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const cible: CibleDrive = { type: "eglise", id: req.session.churchId };
      try {
        const config = configGoogleDrive();
        if (!config) throw driveNonConfigure();
        const { connexion, accessToken } = await jetonAcces(db, cible, config);
        const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
        return reply.send({ items: await listerFichiers(config, accessToken, dossierId, "eglise") });
      } catch (e) {
        await marquerEchec(db, cible, e);
        return reponseErreur(reply, e);
      }
    },
  );

  app.post(
    "/drive/restaurer",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const cible: CibleDrive = { type: "eglise", id: req.session.churchId };
      try {
        const parsed = restaurationSchema.safeParse(req.body);
        if (!parsed.success) {
          return reply.code(400).send({
            error: "confirmation_requise",
            message: "Confirmation forte requise. Écris RESTAURER.",
          });
        }
        const config = configGoogleDrive();
        if (!config) throw driveNonConfigure();
        await marquerTentative(db, cible);
        const { connexion, accessToken } = await jetonAcces(db, cible, config);
        const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
        const fichiers = await listerFichiers(config, accessToken, dossierId, "eglise");
        if (!fichiers.some((f) => f.id === parsed.data.fichier_id)) {
          throw new DriveError("not_found", 404, "Sauvegarde Drive introuvable dans ton dossier.");
        }
        const enveloppe = lireEnveloppeDrive(
          await telechargerFichier(config, accessToken, parsed.data.fichier_id),
        );
        if (enveloppe.type !== "eglise" || enveloppe.proprietaire_id !== req.session.churchId) {
          throw new DriveError("forbidden", 403, "Cette sauvegarde appartient à une autre église.");
        }
        dechiffrerEnveloppe(enveloppe);
        const sauvegardeId = enveloppe.sauvegarde_id;
        if (!sauvegardeId) {
          throw new DriveError("drive_fichier_illisible", 422, "Cette sauvegarde Drive est incomplète.");
        }
        const existante = await db.query(
          `SELECT church_id FROM sauvegardes WHERE id = $1`,
          [sauvegardeId],
        );
        if (existante.rows.length > 0 && existante.rows[0].church_id !== req.session.churchId) {
          throw new DriveError("forbidden", 403, "Cette sauvegarde appartient à une autre église.");
        }
        if (existante.rows.length === 0) {
          await db.query(
            `INSERT INTO sauvegardes
               (id, church_id, cree_par, taille_octets, empreinte, nb_tables, tables,
                contenu_chiffre, iv, tag, created_at)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
            [
              sauvegardeId,
              req.session.churchId,
              req.session.userId,
              enveloppe.taille_octets,
              enveloppe.empreinte,
              enveloppe.nb_tables ?? enveloppe.tables.length,
              enveloppe.tables,
              enveloppe.contenu_chiffre,
              enveloppe.iv,
              enveloppe.tag,
              enveloppe.created_at,
            ],
          );
        }
        const { restaurerSauvegarde } = await import("./confiance.js");
        const resultat = await restaurerSauvegarde(db, req.session.churchId, sauvegardeId);
        await marquerSucces(db, cible);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "drive.sauvegarde_restauree",
          details: { sauvegarde_id: sauvegardeId, fichier_id: parsed.data.fichier_id, ...resultat },
        });
        return reply.send({ ok: true, sauvegarde_id: sauvegardeId, ...resultat });
      } catch (e) {
        await marquerEchec(db, cible, e);
        return reponseErreur(reply, e);
      }
    },
  );

  app.delete(
    "/drive/connexion",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const cible: CibleDrive = { type: "eglise", id: req.session.churchId };
        const connexion = await chargerConnexion(db, cible);
        if (!connexion) {
          return reply.code(404).send({
            error: "not_found",
            message: "Aucun compte Google n’est connecté pour cette église.",
          });
        }
        try {
          await revoquerJeton(decryptSecret({
            valeur_chiffree: connexion.jeton_chiffre,
            iv: connexion.jeton_iv,
            tag: connexion.jeton_tag,
          }));
        } catch {
          // Jeton illisible, suppression locale quand même.
        }
        await db.query(`DELETE FROM drive_connexions WHERE church_id = $1`, [req.session.churchId]);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "drive.deconnecte",
          details: { email: connexion.email_compte, fichiers_conserves: true },
        });
        return reply.send({ ok: true, fichiers_conserves: true });
      } catch (e) {
        return reponseErreur(reply, e);
      }
    },
  );

  // Personnel membre, utilisateur seulement, aucune donnée église.
  app.get("/drive/personnel/statut", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      return reply.send(await statutDrive(db, { type: "personnel", id: req.session.userId }));
    } catch (e) {
      return reponseErreur(reply, e);
    }
  });

  app.get("/drive/personnel/oauth/authorize", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const config = configGoogleDrive();
      if (!config) return reponseErreur(reply, driveNonConfigure());
      const url = construireUrlAutorisation(
        config.clientId,
        config.redirectUri,
        signerEtatDriveCible({ type: "personnel", id: req.session.userId }),
      );
      if ((req.headers.accept ?? "").includes("text/html")) return reply.redirect(url);
      return reply.send({ authorize_url: url });
    } catch (e) {
      return reponseErreur(reply, e);
    }
  });

  app.patch("/drive/personnel/preferences", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const parsed = preferencesSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Préférences invalides." });
      }
      await db.query(
        `INSERT INTO drive_preferences_personnelles (user_id) VALUES ($1)
         ON CONFLICT (user_id) DO NOTHING`,
        [req.session.userId],
      );
      if (parsed.data.sauvegarde_frequence) {
        await db.query(
          `UPDATE drive_preferences_personnelles
              SET sauvegarde_frequence = $2, updated_at = now() WHERE user_id = $1`,
          [req.session.userId, parsed.data.sauvegarde_frequence],
        );
      }
      if (parsed.data.sauvegarde_heure) {
        await db.query(
          `UPDATE drive_preferences_personnelles
              SET sauvegarde_heure = $2, updated_at = now() WHERE user_id = $1`,
          [req.session.userId, parsed.data.sauvegarde_heure],
        );
      }
      return reply.send(await statutDrive(db, { type: "personnel", id: req.session.userId }));
    } catch (e) {
      return reponseErreur(reply, e);
    }
  });

  app.post("/drive/personnel/sauvegarder", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    const cible: CibleDrive = { type: "personnel", id: req.session.userId };
    try {
      const parsed = personnelSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Données personnelles invalides." });
      }
      const clair = JSON.stringify({
        version: 1,
        notes: parsed.data.notes,
        preferences: parsed.data.preferences,
      });
      if (Buffer.byteLength(clair, "utf8") > TAILLE_MAX_PERSONNEL) {
        throw new DriveError("drive_fichier_trop_gros", 422, "Sauvegarde personnelle trop volumineuse.");
      }
      const config = configGoogleDrive();
      if (!config) throw driveNonConfigure();
      const connexion = await chargerConnexion(db, cible);
      if (!connexion) {
        throw new DriveError("drive_non_connecte", 409, "Aucun compte Google personnel n’est connecté.");
      }
      await marquerTentative(db, cible);
      const { accessToken } = await jetonAcces(db, cible, config);
      const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
      const chiffre = encryptSecret(clair);
      const maintenant = new Date();
      const enveloppe = creerEnveloppeDrive({
        type: "personnel",
        proprietaire_id: req.session.userId,
        sauvegarde_id: null,
        created_at: maintenant.toISOString(),
        taille_octets: Buffer.byteLength(clair, "utf8"),
        empreinte: createHash("sha256").update(clair, "utf8").digest("hex"),
        nb_tables: null,
        tables: [],
        contenu_chiffre: chiffre.valeur_chiffree,
        iv: chiffre.iv,
        tag: chiffre.tag,
      });
      const fichierId = await televerserFichier(
        config,
        accessToken,
        dossierId,
        `sauvegarde-personnelle-${maintenant.toISOString().replace(/[:.]/g, "-")}.chiffre.json`,
        enveloppe,
        "personnel",
      );
      await marquerSucces(db, cible);
      await auditLog(db, {
        churchId: null,
        userId: req.session.userId,
        action: "drive.personnel.sauvegarde_envoyee",
        details: { fichier_id: fichierId, notes: parsed.data.notes.length },
      });
      return reply.code(201).send({ ok: true, fichier_id: fichierId });
    } catch (e) {
      await marquerEchec(db, cible, e);
      return reponseErreur(reply, e);
    }
  });

  app.get("/drive/personnel/fichiers", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    const cible: CibleDrive = { type: "personnel", id: req.session.userId };
    try {
      const config = configGoogleDrive();
      if (!config) throw driveNonConfigure();
      const { connexion, accessToken } = await jetonAcces(db, cible, config);
      const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
      return reply.send({ items: await listerFichiers(config, accessToken, dossierId, "personnel") });
    } catch (e) {
      await marquerEchec(db, cible, e);
      return reponseErreur(reply, e);
    }
  });

  app.post("/drive/personnel/restaurer", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    const cible: CibleDrive = { type: "personnel", id: req.session.userId };
    try {
      const parsed = restaurationSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "confirmation_requise",
          message: "Confirmation forte requise. Écris RESTAURER.",
        });
      }
      const config = configGoogleDrive();
      if (!config) throw driveNonConfigure();
      await marquerTentative(db, cible);
      const { connexion, accessToken } = await jetonAcces(db, cible, config);
      const dossierId = await dossierConnexion(db, cible, connexion, config, accessToken);
      const fichiers = await listerFichiers(config, accessToken, dossierId, "personnel");
      if (!fichiers.some((f) => f.id === parsed.data.fichier_id)) {
        throw new DriveError("not_found", 404, "Sauvegarde Drive introuvable dans ton dossier.");
      }
      const enveloppe = lireEnveloppeDrive(
        await telechargerFichier(config, accessToken, parsed.data.fichier_id),
      );
      if (enveloppe.type !== "personnel" || enveloppe.proprietaire_id !== req.session.userId) {
        throw new DriveError("forbidden", 403, "Cette sauvegarde appartient à un autre membre.");
      }
      const contenu = JSON.parse(dechiffrerEnveloppe(enveloppe)) as Record<string, unknown>;
      const valide = personnelSchema.safeParse(contenu);
      if (!valide.success) {
        throw new DriveError("drive_fichier_illisible", 422, "Cette sauvegarde personnelle est illisible.");
      }
      await marquerSucces(db, cible);
      await auditLog(db, {
        churchId: null,
        userId: req.session.userId,
        action: "drive.personnel.sauvegarde_restauree",
        details: { fichier_id: parsed.data.fichier_id, notes: valide.data.notes.length },
      });
      return reply.send({ ok: true, ...valide.data });
    } catch (e) {
      await marquerEchec(db, cible, e);
      return reponseErreur(reply, e);
    }
  });

  app.delete("/drive/personnel/connexion", { preHandler: [requireAuth(db)] }, async (req, reply) => {
    try {
      const cible: CibleDrive = { type: "personnel", id: req.session.userId };
      const connexion = await chargerConnexion(db, cible);
      if (!connexion) {
        return reply.code(404).send({
          error: "not_found",
          message: "Aucun compte Google personnel n’est connecté.",
        });
      }
      try {
        await revoquerJeton(decryptSecret({
          valeur_chiffree: connexion.jeton_chiffre,
          iv: connexion.jeton_iv,
          tag: connexion.jeton_tag,
        }));
      } catch {
        // Suppression locale quand même.
      }
      await db.query(`DELETE FROM drive_connexions_personnelles WHERE user_id = $1`, [
        req.session.userId,
      ]);
      await auditLog(db, {
        churchId: null,
        userId: req.session.userId,
        action: "drive.personnel.deconnecte",
        details: { email: connexion.email_compte, fichiers_conserves: true },
      });
      return reply.send({ ok: true, fichiers_conserves: true });
    } catch (e) {
      return reponseErreur(reply, e);
    }
  });
}
