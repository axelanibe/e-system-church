import { createHash, randomBytes, randomInt } from "node:crypto";
import argon2 from "argon2";
import jwt from "jsonwebtoken";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { decryptSecret } from "./paiements_crypto.js";
import { seedPostesPrevisibles } from "./postes_previsibles.js";
import { verifierCodeTOTP } from "./totp.js";
import { creerEssai } from "./lecture_seule.js";
import { deduirePaysFacturation } from "./pays_facturation.js";
import {
  evaluerPareFeuDepuisBase,
  type BlocagePareFeu,
} from "./pare_feu_ministere.js";
import {
  creerDemandeTutelle,
  normaliserCodeTutelle,
  notifierAdminsEglise,
  resoudreMereTutelle,
  type ResolutionTutelle,
} from "./tutelle.js";
import {
  configurationOrganisation,
  normaliserNiveauOrganisation,
  normaliserTypeOrganisation,
  type ConfigurationOrganisation,
  type NiveauOrganisation,
  type TypeOrganisation,
} from "./organisations.js";
import {
  envoyerCourrielsQuota,
  verifierQuotaAvantAjout,
  type AlerteQuota,
} from "./quota_abonnement.js";
import {
  lireRacinePlanGardeFous,
  verifierNouvelleSessionGardeFous,
  verrouillerRacineGardeFous,
} from "./garde_fous.js";

// ---------------------------------------------------------------------------
// Constantes (mêmes règles que SanteCI Connect)
// ---------------------------------------------------------------------------
export const MAX_FAILED_LOGINS = 5;
export const LOCK_MINUTES = 15;
/** Durée de vie du JWT : 30 min sur le web, 2 h sur mobile. */
const SESSION_TTL = { web: "30m", mobile: "2h" } as const;

export type Channel = keyof typeof SESSION_TTL;

// ---------------------------------------------------------------------------
// Schémas zod
// ---------------------------------------------------------------------------
export const registerSchema = z.object({
  eglise: z.object({
    name: z.string().min(2).max(200),
    city: z.string().min(2).max(120),
    phone: z.string().min(8).max(30).optional(),
    email: z.string().email().max(254).optional(),
    /**
     * Code d'invitation d'une église mère à rejoindre. L'église est alors
     * créée avec un rattachement EN ATTENTE : elle ne devient annexe
     * qu'une fois la demande acceptée par la mère (décision de Bouf :
     * inscription libre, rattachement validé par la mère).
     */
    parent_code: z.string().min(4).max(20).optional(),
    /** Code ESC-T à usage unique, accepté aussi dans parent_code. */
    code_tutelle: z.string().min(4).max(20).optional(),
    /** Code unifié, permanent ou ESC-T. */
    code: z.string().min(4).max(20).optional(),
    /**
     * Pack capacité enseignements, optionnel à l'inscription,
     * 5, 10 ou 25 Go. Crée une commande en attente de paiement
     * pour la nouvelle église mère. Le total se fige au paiement,
     * jamais à l'inscription. Ignoré si l'église rejoint une mère,
     * le pool et les packs appartiennent alors à la mère.
     */
    pays: z.string().regex(/^[A-Za-z]{2}$/).optional(),
    country: z.string().min(2).max(80).optional(),
    /**
     * Pare-feu ministère (migration 097) : déclaration d'affiliation,
     * nom du ministère, nom du temple et adresse. Tous optionnels,
     * les anciens clients sont évalués sur le nom d'église seul.
     */
    affiliation: z.enum(["independante", "annexe", "inconnu"]).optional(),
    /**
     * Organisations chrétiennes, choix à l'inscription. Défaut église,
     * anciens clients inchangés. Satellite, type de la racine exigé.
     */
    type_organisation: z
      .enum(["eglise", "mouvement", "cellule", "association"])
      .default("eglise"),
    nom_ministere: z.string().min(2).max(200).optional(),
    nom_temple: z.string().min(2).max(200).optional(),
    adresse: z.string().min(2).max(300).optional(),
    address: z.string().min(2).max(300).optional(),
    pack_capacite_go: z
      .union([z.literal(5), z.literal(10), z.literal(25)])
      .optional(),
  }),
  admin: z.object({
    full_name: z.string().min(2).max(200),
    email: z.string().email().max(254),
    phone: z.string().min(8).max(30).optional(),
    password: z.string().min(8).max(256),
  }),
  channel: z.enum(["web", "mobile"]).default("web"),
  confirmation_13_ans_plus: z.literal(true),
});

/**
 * Normalisation unique des numéros de téléphone (Côte d'Ivoire) :
 * espaces, tirets, points et parenthèses retirés ; `0XXXXXXXXX` devient
 * `+225XXXXXXXXX` ; `225XXXXXXXXX` devient `+225XXXXXXXXX` ; le 0 après
 * l'indicatif est retiré aussi (`+2250...` et `2250...` deviennent
 * `+225...`), pour qu'un même numéro n'ait qu'une seule forme ; un autre
 * numéro international `+...` est gardé tel quel. Renvoie null si le
 * numéro n'a pas une forme reconnue. Appliquée à l'inscription et à la connexion.
 */
export function normalizePhone(value: string): string | null {
  const nettoye = value.replace(/[\s\-.()]/g, "");
  if (nettoye.startsWith("+")) {
    if (/^\+2250[0-9]{7,9}$/.test(nettoye)) {
      return `+225${nettoye.slice(5)}`;
    }
    return /^\+[0-9]{8,15}$/.test(nettoye) ? nettoye : null;
  }
  if (/^0[0-9]{7,9}$/.test(nettoye)) {
    return `+225${nettoye.slice(1)}`;
  }
  if (/^2250[0-9]{7,9}$/.test(nettoye)) {
    return `+225${nettoye.slice(4)}`;
  }
  if (/^225[0-9]{7,9}$/.test(nettoye)) {
    return `+${nettoye}`;
  }
  return null;
}

export const loginSchema = z
  .object({
    /** Identifiant : e-mail ou numéro de téléphone. `email` est conservé
     *  pour les anciennes versions de l'application. */
    identifiant: z.string().min(1).max(254).optional(),
    email: z.string().max(254).optional(),
    password: z.string().min(1).max(256),
    channel: z.enum(["web", "mobile"]).default("web"),
    /** Choisir parmi ses églises (un utilisateur peut appartenir à plusieurs). */
    church_id: z.string().uuid().optional(),
    /** Code TOTP à 6 chiffres (2FA, T11) : exigé quand le compte a la
     *  double authentification active, ignoré sinon. */
    code_2fa: z.string().regex(/^\d{6}$/).optional(),
    /** Connexion Plateforme : seuls les comptes avec un accès Plateforme
     *  (super_admin ou aide_plateforme) sont acceptés ; la connexion
     *  normale refuse au contraire ces comptes (chaque interface est
     *  indépendante, 13/11/2026). */
    plateforme: z.boolean().optional(),
    /** Connexion logiciel bureau, administrateur direct reconnu. */
    bureau: z.boolean().optional(),
  })
  .refine((d) => d.identifiant !== undefined || d.email !== undefined, {
    message: "Identifiant manquant.",
  });

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------
export interface ChurchSummary {
  id: string;
  code: string;
  /** Code fidèle (ESC-F-…) : les membres l'utilisent pour s'inscrire
   *  dans cette église. Absent des anciennes réponses (avant la 010). */
  code_fidele?: string | null;
  name: string;
  /** Ville de l'église (sélecteur d'église en en-tête, maquette
   *  Charismatic OS) : « code · ville », code seul sans ville. */
  city?: string | null;
  parent_church_id: string | null;
  status: string;
  /** Module 13 — identité visuelle et présentation. */
  logo_url?: string | null;
  couleur_principale?: string | null;
  devise?: string;
  fuseau_horaire?: string;
  description?: string | null;
  horaires_cultes?: unknown;
  nom_temple?: string | null;
  nom_ministere?: string | null;
  affiliation_declaree?: string | null;
  temple_reduit?: string | null;
  abreviation?: string | null;
  commune?: string | null;
  pays?: string | null;
  country?: string | null;
  prefere_temple_reduit?: boolean;
  modele_financier?: string | null;
  pays_facturation_iso?: string | null;
  pays_facturation_date_effet?: string | null;
  /** Organisations chrétiennes, défaut église racine. */
  type_organisation?: TypeOrganisation;
  niveau_organisation?: NiveauOrganisation;
  configuration_organisation?: ConfigurationOrganisation;
}

export interface Membership {
  church: ChurchSummary;
  role: string;
}

/** Type, niveau et configuration séparée, réponse serveur unique. */
export function champsOrganisation(ligne: {
  type_organisation?: unknown;
  niveau_organisation?: unknown;
  parent_church_id?: string | null;
}): {
  type_organisation: TypeOrganisation;
  niveau_organisation: NiveauOrganisation;
  configuration_organisation: ConfigurationOrganisation;
} {
  const type = normaliserTypeOrganisation(ligne.type_organisation);
  const niveau = normaliserNiveauOrganisation(
    ligne.niveau_organisation,
    ligne.parent_church_id,
  );
  return {
    type_organisation: type,
    niveau_organisation: niveau,
    configuration_organisation: configurationOrganisation(type, niveau),
  };
}

export type LoginResult =
  | {
      ok: true;
      token: string;
      refreshToken: string;
      user: { id: string; full_name: string; email: string | null };
      church: ChurchSummary & { role: string };
      eglises: Membership[];
    }
  | {
      ok: false;
      reason:
        | "invalid_input"
        | "invalid_credentials"
        | "locked"
        | "invalid_church"
        | "password_not_set"
        | "pas_acces_plateforme"
        | "plateforme_seulement"
        | "code_2fa_requis"
        | "code_2fa_invalide"
        | "capacite_atteinte"
        | "no_church";
      /** Délai restant avant nouvel essai, compte verrouillé seulement. */
      retryAfterSeconds?: number;
    };

// ---------------------------------------------------------------------------
// Secrets et hachage
// ---------------------------------------------------------------------------
export function getJwtSecret(): string {
  const secret = process.env.JWT_SECRET;
  if (!secret || secret.length < 32) {
    throw new Error("JWT_SECRET manquant ou trop court (32 caractères minimum).");
  }
  return secret;
}

export const hashPassword = (password: string): Promise<string> =>
  argon2.hash(password, { type: argon2.argon2id });

export const verifyPassword = (hash: string, password: string): Promise<boolean> =>
  argon2.verify(hash, password).catch(() => false);

/** Hachage jetable pour égaliser le temps de réponse quand le compte n'existe pas. */
let dummyHash: Promise<string> | null = null;
const getDummyHash = () =>
  (dummyHash ??= argon2.hash(randomBytes(16).toString("hex"), { type: argon2.argon2id }));

function signToken(
  payload: { sub: string; churchId: string; role: string; v: number },
  channel: Channel,
): string {
  return jwt.sign({ ...payload, typ: "session" }, getJwtSecret(), {
    expiresIn: SESSION_TTL[channel],
  });
}

/** Ticket URL court, jamais JWT session dans une URL. */
export async function creerTicketUrl(
  db: Pool,
  session: { userId: string; churchId: string; role: string },
): Promise<{ ticket: string; expiresIn: number }> {
  const { rows } = await db.query<{ token_version: number }>(
    `SELECT token_version FROM users WHERE id = $1`,
    [session.userId],
  );
  const expiresIn = 600;
  const ticket = jwt.sign(
    {
      sub: session.userId,
      churchId: session.churchId,
      role: session.role,
      v: rows[0]?.token_version ?? 0,
      typ: "ticket_url",
      jti: randomBytes(16).toString("hex"),
    },
    getJwtSecret(),
    { expiresIn },
  );
  return { ticket, expiresIn };
}

/**
 * Module 13 — changement d'église active : émet un nouveau JWT pour une
 * autre église de l'utilisateur (sélecteur d'église), sans ressaisir le
 * mot de passe. Le canal (web / mobile) fixe la durée du jeton.
 */
export async function issueTokenForChurch(
  db: Pool,
  userId: string,
  churchId: string,
  channel: Channel = "mobile",
): Promise<
  | { ok: true; token: string; church: ChurchSummary & { role: string } }
  | { ok: false; reason: "invalid_church" }
> {
  const { rows } = await db.query(
    `SELECT cu.role, c.id, c.code, c.code_fidele, c.name, c.parent_church_id, c.status,
            c.type_organisation, c.niveau_organisation,
            c.logo_url, c.couleur_principale, c.devise, c.fuseau_horaire,
            c.description, c.horaires_cultes
       FROM church_users cu
       JOIN churches c ON c.id = cu.church_id
      WHERE cu.user_id = $1 AND cu.church_id = $2`,
    [userId, churchId],
  );
  if (rows.length === 0) return { ok: false, reason: "invalid_church" };
  const m = rows[0];
  const { rows: versionRows } = await db.query<{ token_version: number }>(
    `SELECT token_version FROM users WHERE id = $1`,
    [userId],
  );
  const tokenVersion = versionRows[0]?.token_version ?? 0;
  const church: ChurchSummary & { role: string } = {
    id: m.id as string,
    code: m.code as string,
    code_fidele: m.code_fidele as string | null,
    name: m.name as string,
    parent_church_id: m.parent_church_id as string | null,
    status: m.status as string,
    role: m.role as string,
    logo_url: m.logo_url as string | null,
    couleur_principale: m.couleur_principale as string | null,
    devise: m.devise as string,
    fuseau_horaire: m.fuseau_horaire as string,
    description: m.description as string | null,
    horaires_cultes: m.horaires_cultes as unknown,
    ...champsOrganisation(m),
  };
  const token = signToken(
    { sub: userId, churchId, role: church.role, v: tokenVersion },
    channel,
  );
  await auditLog(db, {
    churchId,
    userId,
    action: "auth.eglise_active_changee",
    details: { channel },
  });
  return { ok: true, token, church };
}

// ---------------------------------------------------------------------------
// Codes et matricules
// ---------------------------------------------------------------------------
/**
 * Code d'invitation unique par église, ex. ESC-0411 : `ESC-` + 4 chiffres.
 * Les anciens codes (6 caractères alphanumériques, ex. ESC-XZ2SCA)
 * restent valides : la recherche se fait par valeur exacte, sans
 * validation de format stricte.
 */
export function prefixeCodeOrganisation(type: unknown): string {
  return type === "cellule"
    ? "CEL"
    : type === "association"
      ? "ASS"
      : type === "mouvement"
        ? "MOV"
        : "ESC";
}

export function generateChurchCode(type: unknown = "eglise"): string {
  return `${prefixeCodeOrganisation(type)}-${String(randomInt(0, 10000)).padStart(4, "0")}`;
}

/**
 * Code fidèle aléatoire indépendant, ex. ESC-F-K7M2QX : les membres
 * l'utilisent pour s'inscrire dans cette église. Jamais dérivé du code
 * de tutelle, jamais exposé publiquement. Six caractères sans ambiguïté
 * visuelle, lettre en tête comme la migration 072. Unicité vérifiée
 * avant insertion.
 */
const ALPHABET_CODE_FIDELE = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const LETTRES_CODE_FIDELE = "ABCDEFGHJKMNPQRSTUVWXYZ";
export function generateCodeFidele(type: unknown = "eglise"): string {
  let suffixe = LETTRES_CODE_FIDELE[randomInt(LETTRES_CODE_FIDELE.length)];
  for (let i = 0; i < 5; i++) {
    suffixe += ALPHABET_CODE_FIDELE[randomInt(ALPHABET_CODE_FIDELE.length)];
  }
  return type === "eglise" ? `ESC-F-${suffixe}` : `${prefixeCodeOrganisation(type)}-${suffixe}`;
}

/** Tire un code fidèle libre, unique entre les deux colonnes codes. */
export async function tirerCodeFideleLibre(
  requete: (sql: string, params: unknown[]) => Promise<{ rowCount: number | null }>,
  type: unknown = "eglise",
): Promise<string> {
  for (let attempt = 0; attempt < 50; attempt++) {
    const candidat = generateCodeFidele(type);
    const clash = await requete(
      `SELECT 1 FROM churches WHERE upper(code) = $1 OR upper(code_fidele) = $1`,
      [candidat],
    );
    if (clash.rowCount === 0) return candidat;
  }
  throw new Error("Impossible de générer un code fidèle unique.");
}

/**
 * Initiales québécoises d'un nom complet : F = 1re lettre du NOM DE
 * FAMILLE (dernier mot), G = 1re lettre du PRÉNOM (premier mot), sans
 * accent, en majuscules (ex. « KATIA CAMARA LAURENT » → { nom: "L",
 * prenom: "K" }). Un seul mot → prénom X. Aucune lettre latine → XX.
 * C'est la version transparente du système du permis québécois (la
 * SAAQ ajoute un code interne de 4 chiffres non officiel, non repris
 * ici). La règle « +50 au mois pour les femmes » est appliquée via le
 * champ `sexe` du membre (décision de Bouf, 11 nov. 2026, migration
 * 011) — voir `dobSegment`.
 */
export function quebecInitials(fullName: string): { nom: string; prenom: string } {
  const mots = fullName
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .toUpperCase()
    .split(/[^A-Z]+/)
    .filter((m) => m.length > 0);
  if (mots.length === 0) return { nom: "X", prenom: "X" };
  const nom = mots[mots.length - 1][0];
  const prenom = mots.length > 1 ? mots[0][0] : "X";
  return { nom, prenom };
}

/**
 * Sexe normalisé pour le matricule québécois : 'F' ou 'M' (accepte
 * 'femme', 'féminin', 'homme', 'masculin', avec ou sans accent, en
 * minuscules ou majuscules) ; toute autre valeur (y compris l'absence)
 * → null, et le mois de naissance reste alors tel quel.
 */
export function normalizeSexe(value: unknown): "F" | "M" | null {
  if (typeof value !== "string") return null;
  const v = value
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .trim()
    .toUpperCase();
  if (v === "F" || v === "FEMME" || v === "FEMININ") return "F";
  if (v === "M" || v === "HOMME" || v === "MASCULIN") return "M";
  return null;
}

/**
 * Segment date de naissance du matricule, JJMMAA : jour (2) + mois (2)
 * + 2 derniers chiffres de l'année, ex. 1968-12-17 → 171268. Règle
 * québécoise « +50 au mois pour les femmes » (décision de Bouf, 11 nov.
 * 2026) : femme née en décembre → mois 62, ex. 1968-12-17 → 176268.
 * Sans date de naissance (champ facultatif) → 000000 ; la séquence
 * distingue quand même les homonymes.
 */
export function dobSegment(birthDate: string | Date | null | undefined, sexe?: unknown): string {
  if (!birthDate) return "000000";
  const d = birthDate instanceof Date ? birthDate : new Date(birthDate);
  if (Number.isNaN(d.getTime())) return "000000";
  const jj = String(d.getUTCDate()).padStart(2, "0");
  let mois = d.getUTCMonth() + 1;
  if (normalizeSexe(sexe) === "F") mois += 50;
  const mm = String(mois).padStart(2, "0");
  const aa = String(d.getUTCFullYear() % 100).padStart(2, "0");
  return `${jj}${mm}${aa}`;
}

/**
 * Matricule normalisé (forme canonique) : sans espaces ni tirets, en
 * majuscules, tirets réinsérés quand le format est reconnu — québécois
 * M-LA-171268-01, ancien M-KA-0001, ancien M-0001. Sinon, la valeur
 * dépouillée en majuscules, telle quelle.
 */
export function normalizeMatricule(value: string): string {
  const nu = value.trim().toUpperCase().replace(/[\s-]/g, "");
  const quebec = /^M([A-Z]{2})([0-9]{6})([0-9]{2})$/.exec(nu);
  if (quebec) return `M-${quebec[1]}-${quebec[2]}-${quebec[3]}`;
  const lettres = /^M([A-Z]{2})([0-9]{4})$/.exec(nu);
  if (lettres) return `M-${lettres[1]}-${lettres[2]}`;
  const chiffres = /^M([0-9]{4})$/.exec(nu);
  if (chiffres) return `M-${chiffres[1]}`;
  return nu;
}

/**
 * Matricule unique dans TOUT le système, système du permis du Québec
 * (version transparente, décision de Bouf, 11 nov. 2026) :
 * `M-` + initiale du nom de famille + initiale du prénom + `-` +
 * date de naissance JJMMAA + `-` + 2 chiffres séquentiels, ex.
 * LAPOINTE ANNE MARIE, née le 17/12/1968 → M-LA-171268-01 (homme) ;
 * même personne, femme → M-LA-176268-01 (mois 12 + 50 = 62) ;
 * KATIA CAMARA LAURENT, née le 15/03/1990 → M-LK-150390-01.
 * La séquence NN (01, 02, …) est le prochain numéro libre pour cette
 * combinaison (initiales + date de naissance), dans tout le système ;
 * plafond 99 par combinaison → erreur explicite si épuisé. La date de
 * naissance devient visible dans le matricule, comme sur un permis
 * québécois. Les anciens matricules M-XXXX et M-KA-0001 restent
 * valides et ne bloquent pas les nouveaux. La contrainte UNIQUE
 * (church_id, matricule) protège des courses dans la même église :
 * l'appelant réessaie en cas de conflit. Sans changement de schéma,
 * une course entre deux églises différentes reste théoriquement
 * possible — la vérification préalable rend le risque négligeable.
 */
export async function generateMatricule(
  client: Pool | PoolClient,
  fullName: string,
  birthDate?: string | Date | null,
  sexe?: unknown,
): Promise<string> {
  const { nom, prenom } = quebecInitials(fullName);
  const dob = dobSegment(birthDate, sexe);
  const base = `M-${nom}${prenom}-${dob}`;
  const { rows } = await client.query<{ m: string | null }>(
    `SELECT max(right(matricule, 2)) AS m FROM members WHERE matricule ~ $1`,
    [`^${base}-[0-9]{2}$`],
  );
  const start = Number(rows[0]?.m ?? "0") + 1;
  for (let i = 0; i < 99; i++) {
    const seq = start + i;
    if (seq > 99) break;
    const matricule = `${base}-${String(seq).padStart(2, "0")}`;
    const clash = await client.query(`SELECT 1 FROM members WHERE matricule = $1`, [matricule]);
    if (clash.rowCount === 0) return matricule;
  }
  throw new Error(
    `Aucun numéro de matricule disponible pour ${base} : les 99 séquences sont toutes utilisées.`,
  );
}

// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Journal d'audit (table audit_logs : church_id, user_id, action, details)
// Tranche T11 — immuabilité et hash chaîné :
// - chaque ligne porte hash = SHA-256 de son contenu + hash_precedent
//   (le hash de la ligne précédente de la même église) : toute
//   modification d'une ligne casse la chaîne, détectée par
//   GET /audit/verifier ;
// - un verrou consultatif par église sérialise les écritures, sinon deux
//   insertions concurrentes liraient le même hash précédent et la chaîne
//   bifurquerait ;
// - un déclencheur base (migration 029) refuse UPDATE et DELETE ;
// - les lignes créées avant T11 ont un hash NULL (avant la chaîne) et
//   sont ignorées par la vérification.
// ---------------------------------------------------------------------------

/** JSON canonique : clés triées récursivement, pour un hash stable. */
function jsonCanonique(valeur: unknown): string {
  if (valeur === null || typeof valeur !== "object") {
    return JSON.stringify(valeur) ?? "null";
  }
  if (Array.isArray(valeur)) {
    return `[${valeur.map(jsonCanonique).join(",")}]`;
  }
  const objet = valeur as Record<string, unknown>;
  return `{${Object.keys(objet)
    .sort()
    .map((k) => `${JSON.stringify(k)}:${jsonCanonique(objet[k])}`)
    .join(",")}}`;
}

/** Empreinte SHA-256 d'une ligne d'audit (même calcul à l'écriture et à la vérification). */
export function empreinteAudit(entree: {
  hashPrecedent: string | null;
  churchId: string | null;
  userId: string | null;
  action: string;
  details: unknown;
  createdAt: string;
}): string {
  return createHash("sha256")
    .update(
      jsonCanonique({
        hash_precedent: entree.hashPrecedent,
        church_id: entree.churchId,
        user_id: entree.userId,
        action: entree.action,
        details: entree.details,
        created_at: entree.createdAt,
      }),
    )
    .digest("hex");
}

export async function auditLog(
  client: Pool | PoolClient,
  opts: { churchId: string | null; userId: string | null; action: string; details?: unknown },
): Promise<void> {
  const ecrire = async (c: PoolClient) => {
    await c.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
      opts.churchId ?? "plateforme",
    ]);
    const precedent = await c.query<{ hash: string | null }>(
      `SELECT hash FROM audit_logs WHERE church_id IS NOT DISTINCT FROM $1 ORDER BY seq DESC LIMIT 1`,
      [opts.churchId],
    );
    const hashPrecedent = precedent.rows[0]?.hash ?? null;
    const createdAt = new Date().toISOString();
    const details = opts.details ?? {};
    const hash = empreinteAudit({
      hashPrecedent,
      churchId: opts.churchId,
      userId: opts.userId,
      action: opts.action,
      details,
      createdAt,
    });
    await c.query(
      `INSERT INTO audit_logs (church_id, user_id, action, details, hash, hash_precedent, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [opts.churchId, opts.userId, opts.action, JSON.stringify(details), hash, hashPrecedent, createdAt],
    );
  };
  // Client déjà en transaction (ex. inscription) : on écrit dans sa
  // transaction, le verrou est libéré à son commit. Sinon on ouvre
  // notre propre transaction.
  if (typeof (client as PoolClient).release === "function") {
    await ecrire(client as PoolClient);
    return;
  }
  const pool = client as Pool;
  const c = await pool.connect();
  try {
    await c.query("BEGIN");
    await ecrire(c);
    await c.query("COMMIT");
  } catch (e) {
    await c.query("ROLLBACK");
    throw e;
  } finally {
    c.release();
  }
}

/** Vérifie la chaîne d'audit d'une église, dans l'ordre des écritures. */
export function verifierChaineAudit(lignes: {
  id: string;
  church_id: string | null;
  user_id: string | null;
  action: string;
  details: unknown;
  hash: string | null;
  hash_precedent: string | null;
  created_at: string | Date;
}[]): { ok: boolean; total: number; verifies: number; ruptureId: string | null } {
  let dernierHash: string | null = null;
  let verifies = 0;
  for (const ligne of lignes) {
    if (!ligne.hash) continue; // Avant la chaîne (lignes antérieures à T11).
    verifies += 1;
    const cree = ligne.created_at instanceof Date ? ligne.created_at.toISOString() : ligne.created_at;
    const anonymise =
      ligne.details !== null &&
      typeof ligne.details === "object" &&
      !Array.isArray(ligne.details) &&
      Object.keys(ligne.details as Record<string, unknown>).length === 1 &&
      (ligne.details as Record<string, unknown>).anonymise === true;
    if (anonymise) {
      if (ligne.hash_precedent !== dernierHash) {
        return { ok: false, total: lignes.length, verifies, ruptureId: ligne.id };
      }
      dernierHash = ligne.hash;
      continue;
    }
    const attendu = empreinteAudit({
      hashPrecedent: ligne.hash_precedent,
      churchId: ligne.church_id,
      userId: ligne.user_id,
      action: ligne.action,
      details: ligne.details,
      createdAt: cree,
    });
    if (ligne.hash_precedent !== dernierHash || ligne.hash !== attendu) {
      return { ok: false, total: lignes.length, verifies, ruptureId: ligne.id };
    }
    dernierHash = ligne.hash;
  }
  return { ok: true, total: lignes.length, verifies, ruptureId: null };
}

// ---------------------------------------------------------------------------
// Lectures sensibles (US17, T11) : la lecture d'une fiche sensible est
// journalisée à part, consultable par l'admin (GET /audit/consultations).
// ---------------------------------------------------------------------------
export async function logConsultationSensible(
  db: Pool,
  opts: { churchId: string; userId: string | null; ressource: string; ressourceId?: string | null },
): Promise<void> {
  await db.query(
    `INSERT INTO consultations_sensibles (church_id, user_id, ressource, ressource_id)
     VALUES ($1, $2, $3, $4)`,
    [opts.churchId, opts.userId, opts.ressource, opts.ressourceId ?? null],
  );
}

// ---------------------------------------------------------------------------
// Inscription : crée l'église + son admin (transaction). Décisions de Bouf :
// inscription libre (église créée ACTIVE) ; rattachement à une mère validé
// par la mère ; dons sur le compte de chaque église (aucune centralisation).
// ---------------------------------------------------------------------------
export async function registerChurch(
  db: Pool,
  rawInput: unknown,
): Promise<
  | { ok: true; token: string; refreshToken: string; user: { id: string; full_name: string; email: string }; church: ChurchSummary & { role: "admin_eglise" }; eglises: Membership[]; rattachement: { id: string; status: string; parent_church_id: string; parent_nom: string; origine: string } | null; pack_capacite: { taille_go: number; statut: string } | null }
  | { ok: false; reason: "invalid_input" | "email_taken" | "phone_taken" | "invalid_parent_code" | "quota_indisponible" | "type_organisation_different" }
  | { ok: false; reason: "pare_feu_ministere"; pare_feu: BlocagePareFeu }
> {
  const parsed = registerSchema.safeParse(rawInput);
  if (!parsed.success) return { ok: false, reason: "invalid_input" };
  const { eglise, admin, channel } = parsed.data;
  const emailNorm = admin.email.toLowerCase();
  const eglisePhone = eglise.phone ? normalizePhone(eglise.phone) : null;
  if (eglise.phone && !eglisePhone) return { ok: false, reason: "invalid_input" };
  const adminPhone = admin.phone ? normalizePhone(admin.phone) : null;
  if (admin.phone && !adminPhone) return { ok: false, reason: "invalid_input" };

  const client = await db.connect();
  try {
    await client.query("BEGIN");

    // Inscription unique. Sans code, église autonome en essai.
    // Avec le code d'une autre église, même inscription, puis demande
    // de tutelle en attente. Isolation avant acceptation.
    const codeTutelleSaisi =
      eglise.code_tutelle ?? eglise.code ?? eglise.parent_code;
    let resolutionTutelle: ResolutionTutelle | null = null;
    if (codeTutelleSaisi) {
      const resolution = await resoudreMereTutelle(client, {
        code: normaliserCodeTutelle(codeTutelleSaisi),
        origineInscription: true,
      });
      if (!resolution.ok) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "invalid_parent_code" };
      }
      if (resolution.codeTutelleId) {
        const enAttente = await client.query(
          `SELECT id FROM rattachements
            WHERE code_tutelle_id = $1 AND status = 'en_attente'`,
          [resolution.codeTutelleId],
        );
        if ((enAttente.rowCount ?? 0) > 0) {
          await client.query("ROLLBACK");
          return { ok: false, reason: "invalid_parent_code" };
        }
      }
      resolutionTutelle = resolution;
    }
    const parent = resolutionTutelle?.parent ?? null;

    // Satellite, même type que la racine seulement. Isolation des
    // configurations, aucun rattachement entre types différents.
    if (
      parent &&
      (eglise.type_organisation === "cellule" ||
        normaliserTypeOrganisation(parent.type_organisation) !==
          eglise.type_organisation)
    ) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "type_organisation_different" };
    }
    const niveauOrganisation: NiveauOrganisation = parent
      ? "satellite"
      : "racine";
    const configuration = configurationOrganisation(
      eglise.type_organisation,
      niveauOrganisation,
    );

    // Pare-feu intelligent ministère : nom exact d'une racine active,
    // ou nom fortement semblable avec signaux concordants, bloqué
    // avant toute création d'église ou de compte. Un code de tutelle
    // valide de la mère visée vaut preuve et laisse passer la demande
    // de rattachement existante. Anciens clients évalués sur name.
    // Verrou de transaction : deux inscriptions simultanées du même
    // ministère ne peuvent pas passer toutes les deux avant commit.
    await client.query("SELECT pg_advisory_xact_lock(hashtext('pare_feu_ministere'))");

    // Contact admin déjà rattaché à un compte : réponse précise avant
    // le pare-feu. Une demande pare-feu avec ce courriel ou ce téléphone
    // serait refusée ensuite, donc l'envoyer là serait une impasse.
    const existing = await client.query(`SELECT id FROM users WHERE lower(email) = $1`, [emailNorm]);
    if (existing.rowCount && existing.rowCount > 0) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "email_taken" };
    }
    if (adminPhone) {
      const phonePris = await client.query(`SELECT id FROM users WHERE phone = $1`, [adminPhone]);
      if (phonePris.rowCount && phonePris.rowCount > 0) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "phone_taken" };
      }
    }

    const blocage = await evaluerPareFeuDepuisBase(client, {
      noms: [eglise.nom_ministere, eglise.name],
      telephones: [eglisePhone, adminPhone],
      courriels: [eglise.email, emailNorm],
      pasteur: admin.full_name,
      adresse: eglise.adresse ?? eglise.address ?? null,
      ville: eglise.city,
    });
    // Affiliation annexe déclarée, mère absente ou attente seulement.
    // Compte autonome complet, isolé, aucune restriction fonction.
    // Rattachement réel seulement après acceptation mère.
    if (
      blocage &&
      blocage.ministere.id !== parent?.id &&
      eglise.affiliation !== "annexe"
    ) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "pare_feu_ministere", pare_feu: blocage };
    }

    // Code tutelle valide mais quota mère plein, refus neutre avant
    // création. Sans code, mère absente, compte autonome complet.
    let alerteQuotaTutelle: AlerteQuota | null = null;
    if (parent) {
      alerteQuotaTutelle =
        (await verifierQuotaAvantAjout(client, parent.id, "annexes")) ??
        (await verifierQuotaAvantAjout(client, parent.id, "membres"));
      if (alerteQuotaTutelle) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "quota_indisponible" };
      }
    }

    // Deux codes uniques (réessai en cas de collision) : le code de
    // tutelle (ESC-…) pour rattacher une annexe, et le code fidèle
    // (ESC-F-…) pour inscrire les membres dans la bonne église.
    // 4 chiffres = 10 000 valeurs possibles : 50 tentatives, la
    // contrainte UNIQUE reste le filet de sécurité.
    // Garantie de Bouf : un même nombre à 4 chiffres ne sert qu'une seule
    // fois, dans un seul rôle — le suffixe est vérifié entre les deux
    // colonnes `code` et `code_fidele` uniquement (les matricules portent
    // désormais leurs propres initiales + date de naissance,
    // M-LA-171268-01, et ne croisent plus les codes).
    let code = "";
    for (let attempt = 0; attempt < 50; attempt++) {
      code = generateChurchCode(eglise.type_organisation);
      const clash = await client.query(
        `SELECT 1 FROM churches WHERE right(code, 4) = $1 OR right(code_fidele, 4) = $1`,
        [code.slice(-4)],
      );
      if (clash.rowCount === 0) break;
      if (attempt === 49) throw new Error("Impossible de générer un code d'église unique.");
    }
    // Code fidèle aléatoire indépendant, jamais dérivé du tutelle.
    const codeFidele = await tirerCodeFideleLibre(
      (sql, params) => client.query(sql, params),
      eglise.type_organisation,
    );

    // Inscription libre : l'église naît ACTIVE. Le parent n'est rattaché
    // qu'après acceptation de la demande (voir rattachements.ts).
    const paysIso = eglise.pays?.trim().toUpperCase() ?? null;
    const modele = paysIso
      ? (deduirePaysFacturation(paysIso)?.modele_financier ?? "generique")
      : null;
    const { rows: churchRows } = await client.query<ChurchSummary>(
      `INSERT INTO churches (code, code_fidele, name, city, phone, email, status,
                             pays, country, modele_financier,
                             nom_ministere, nom_temple, affiliation_declaree,
                             address, type_organisation, niveau_organisation)
       VALUES ($1, $2, $3, $4, $5, $6, 'active', $7,
               COALESCE($8, 'Côte d’Ivoire'), $9, $10, $11, $12, $13, $14, $15)
       RETURNING id, code, code_fidele, name, parent_church_id, status,
                 type_organisation, niveau_organisation,
                 logo_url, couleur_principale, devise, fuseau_horaire,
                 description, horaires_cultes, pays, country, modele_financier,
                 nom_ministere, nom_temple, affiliation_declaree`,
      [code, codeFidele, eglise.name, eglise.city, eglisePhone,
       eglise.email ?? null, paysIso, eglise.country ?? null, modele,
       eglise.nom_ministere ?? null, eglise.nom_temple ?? null,
       eglise.affiliation ?? "inconnu",
       eglise.adresse ?? eglise.address ?? null,
       eglise.type_organisation, niveauOrganisation],
    );
    const church = { ...churchRows[0], ...champsOrganisation(churchRows[0]) };

    // Essai gratuit 30 jours (point O) : la nouvelle église naît avec
    // une ligne d'abonnement 'essai' ; après l'expiration + 30 jours
    // de grâce, le serveur la met en lecture seule (voir lecture_seule.ts).
    await creerEssai(client, church.id);

    // Départements, fonctions et postes pré-enregistrés (listes par défaut).
    await seedCatalogues(client, church.id);

    const passwordHash = await hashPassword(admin.password);
    const { rows: userRows } = await client.query<{ id: string; full_name: string; email: string }>(
      `INSERT INTO users (email, password_hash, full_name, phone)
       VALUES ($1, $2, $3, $4) RETURNING id, full_name, email`,
      [emailNorm, passwordHash, admin.full_name, adminPhone],
    );
    const user = userRows[0];

    await client.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'admin_eglise')`,
      [user.id, church.id],
    );

    // Fondateur selon configuration séparée. Église, Pasteur
    // Principal, Conseil de l'église, inchangé. Mouvement racine,
    // Leader, Bureau. Cellule, Président. Association racine, Bureau national.
    // Cellule, Président. Satellite, responsable ou président simple.
    const matriculeFondateur = await generateMatricule(
      client,
      admin.full_name,
      null,
      null,
    );
    const { rows: membreFondateur } = await client.query<{ id: string }>(
      `INSERT INTO members
         (church_id, user_id, matricule, full_name, phone, email,
          department, fonction, status)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,'actif')
       RETURNING id`,
      [church.id, user.id, matriculeFondateur, admin.full_name,
       adminPhone, emailNorm, configuration.departement_fondateur,
       configuration.fonction_fondateur],
    );
    await client.query(
      `UPDATE users SET member_id = $2 WHERE id = $1`,
      [user.id, membreFondateur[0].id],
    );
    await client.query(
      `INSERT INTO membre_departements (church_id, member_id, departement_id)
       SELECT $1, $2, id FROM departements
        WHERE church_id = $1 AND nom = $3
       ON CONFLICT DO NOTHING`,
      [church.id, membreFondateur[0].id, configuration.departement_fondateur],
    );

    let rattachement: {
      id: string;
      status: string;
      parent_church_id: string;
      parent_nom: string;
      origine: string;
    } | null = null;
    if (resolutionTutelle && !alerteQuotaTutelle) {
      const demande = await creerDemandeTutelle(client, {
        churchId: church.id,
        churchName: church.name,
        demandeurUserId: user.id,
        resolution: resolutionTutelle,
      });
      rattachement = {
        id: demande.id,
        status: demande.status,
        parent_church_id: demande.parent_church_id,
        parent_nom: demande.parent_nom,
        origine: demande.origine,
      };
    }

    // Pack capacité optionnel choisi à l'inscription. Commande en
    // attente de paiement, total figé au paiement seulement.
    // Table absente avant la migration 065, inscription inchangée.
    let packCapacite: { taille_go: number; statut: string } | null = null;
    if (eglise.pack_capacite_go) {
      const { rows: tableRows } = await client.query<{ existe: boolean }>(
        `SELECT to_regclass('enseignements_audio_packs') IS NOT NULL AS existe`,
      );
      if (tableRows[0]?.existe) {
        const { rows } = await client.query<{
          taille_go: number;
          statut: string;
        }>(
          `INSERT INTO enseignements_audio_packs
             (church_id, taille_go, statut, origine)
           VALUES ($1, $2, 'en_attente_paiement', 'inscription')
           RETURNING taille_go, statut`,
          [church.id, eglise.pack_capacite_go],
        );
        packCapacite = rows[0] ?? null;
      }
    }

    await auditLog(client, {
      churchId: church.id,
      userId: user.id,
      action: "eglise.inscrite",
      details: {
        church_name: church.name,
        rattachement_demande: rattachement !== null,
        type_organisation: eglise.type_organisation,
        niveau_organisation: niveauOrganisation,
      },
    });

    await client.query("COMMIT");
    if (alerteQuotaTutelle) await envoyerCourrielsQuota(alerteQuotaTutelle);

    const token = signToken(
      { sub: user.id, churchId: church.id, role: "admin_eglise", v: 0 },
      channel,
    );
    const refreshToken = await createRefreshToken(db, user.id, church.id, channel, 0);
    const churchAdmin = { ...church, role: "admin_eglise" as const };
    return {
      ok: true,
      token,
      refreshToken,
      user,
      church: churchAdmin,
      eglises: [{ church: churchAdmin, role: "admin_eglise" }],
      rattachement,
      pack_capacite: packCapacite,
    };
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}

/**
 * 16 départements de départ, en 4 pôles (document d'architecture, §3).
 * Catalogue de départ, pas une structure rigide : modifiable ensuite par
 * l'administrateur. Le pôle est conservé en description du département.
 */
export const DEPARTEMENTS_DEFAUT: ReadonlyArray<{ nom: string; pole: string }> = [
  { nom: "Conseil de l’église", pole: "Gouvernance" },
  { nom: "Collège pastoral", pole: "Gouvernance" },
  { nom: "Secrétariat", pole: "Gouvernance" },
  { nom: "Écodim", pole: "Vie de l’église" },
  { nom: "Jeunesse", pole: "Vie de l’église" },
  { nom: "Musical et choral", pole: "Vie de l’église" },
  { nom: "Accueil", pole: "Vie de l’église" },
  { nom: "Prière et intercession", pole: "Vie de l’église" },
  { nom: "Évangélisation et missions", pole: "Vie de l’église" },
  { nom: "Département social", pole: "Service" },
  { nom: "Département financier", pole: "Service" },
  { nom: "Formation biblique", pole: "Service" },
  { nom: "Femmes, hommes et familles", pole: "Service" },
  { nom: "Logistique et patrimoine", pole: "Service" },
  { nom: "Communication et médias", pole: "Service" },
];

/**
 * Fonctions habituelles dans les églises (liste d'Axel, pas celle de
 * CONNEXION PROPHÉTIQUE). « Aucun » veut dire sans fonction précise.
 */
export const FONCTIONS_DEFAUT = [
  "Pasteur Principal",
  "Pasteur",
  "Ancien",
  "Diacre",
  "Diaconesse",
  "Intercesseur",
  "Chantre",
  "Responsable",
  "Secrétaire",
  "Trésorier",
  "Leader",
  "Membre",
  "Aucun",
] as const;

/** Postes d'exemple (document d'architecture, §4). */
export const POSTES_DEFAUT = [
  "Directeur de département",
  "Directeur adjoint",
  "Chef de service ou d'équipe",
  "Responsable d'activité",
  "Collaborateur ou bénévole",
] as const;

/**
 * Amorce les départements, les fonctions et les postes d'une église qui
 * vient d'être créée (listes par défaut, modifiables ensuite par
 * l'administrateur). Idempotente (ON CONFLICT DO NOTHING).
 */
export async function seedCatalogues(
  client: Pool | PoolClient,
  churchId: string,
): Promise<void> {
  // Configuration séparée lue en base, tous les chemins de création
  // couverts. Église, catalogues historiques inchangés. Mouvement et
  // cellule, départements et fonctions de leur gouvernance seulement.
  const { rows: orgRows } = await client.query<{
    type_organisation: string;
    niveau_organisation: string;
    parent_church_id: string | null;
  }>(
    `SELECT type_organisation, niveau_organisation, parent_church_id
       FROM churches WHERE id = $1`,
    [churchId],
  );
  const configuration = configurationOrganisation(
    orgRows[0]?.type_organisation,
    orgRows[0]?.niveau_organisation,
    orgRows[0]?.parent_church_id,
  );
  const departements =
    configuration.type_organisation === "eglise"
      ? DEPARTEMENTS_DEFAUT
      : configuration.departements;
  const fonctions: readonly string[] =
    configuration.type_organisation === "eglise"
      ? FONCTIONS_DEFAUT
      : configuration.fonctions;
  for (const d of departements) {
    await client.query(
      `INSERT INTO departements (church_id, nom, description) VALUES ($1, $2, $3)
       ON CONFLICT (church_id, nom) DO NOTHING`,
      [churchId, d.nom, `Pôle : ${d.pole}`],
    );
  }
  for (const nom of fonctions) {
    await client.query(
      `INSERT INTO fonctions (church_id, nom) VALUES ($1, $2)
       ON CONFLICT (church_id, nom) DO NOTHING`,
      [churchId, nom],
    );
  }
  for (const nom of POSTES_DEFAUT) {
    await client.query(
      `INSERT INTO postes (church_id, nom) VALUES ($1, $2)
       ON CONFLICT (church_id, nom) DO NOTHING`,
      [churchId, nom],
    );
  }

  // Postes de dépense prévisibles, déjà prêts pour la trésorerie.
  await seedPostesPrevisibles(client, churchId);
}

export function ageAuMoins13Ans(birthDate: string, maintenant = new Date()): boolean {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(birthDate);
  if (!m) return false;
  const naissance = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])));
  if (
    naissance.getUTCFullYear() !== Number(m[1]) ||
    naissance.getUTCMonth() !== Number(m[2]) - 1 ||
    naissance.getUTCDate() !== Number(m[3])
  ) return false;
  const limite = new Date(Date.UTC(
    maintenant.getUTCFullYear() - 13,
    maintenant.getUTCMonth(),
    maintenant.getUTCDate(),
  ));
  return naissance <= limite;
}

export const inscriptionMembreSchema = z.object({
  nom_prenom: z.string().min(2).max(200),
  /** E-mail ou téléphone : au moins l'un des deux (voir le refine). */
  email: z.string().email().max(254).optional(),
  telephone: z.string().min(8).max(30).optional(),
  mot_de_passe: z.string().min(8).max(256),
  /** Code fidèle de l'église (ESC-F-…), il fait foi : aucune validation. */
  code_eglise: z.string().min(4).max(20).optional(),
  /**
   * Église choisie dans la recherche publique, alternative au code.
   * Inscription automatique, église notifiée, retrait possible ensuite.
   */
  eglise_id: z.string().uuid().optional(),
  /** Invitation de groupe ESC-G-…, arrivée automatique église et groupe. */
  invitation_code: z.string().min(8).max(30).optional(),
  /** Date de naissance (AAAA-MM-JJ), facultative : elle entre dans le
   * matricule québécois (JJMMAA) ; sans elle, le segment vaut 000000. */
  birth_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Date au format AAAA-MM-JJ.").optional(),
  annee_naissance_visible: z.boolean().optional(),
  /** Sexe (M ou F), facultatif : il entre dans le matricule québécois
   * (règle +50 au mois pour les femmes) ; sans lui, le mois reste tel quel. */
  sexe: z.string().max(20).optional(),
  /** Département et fonction choisis à l'inscription (facultatifs). */
  department: z.string().min(2).max(120).optional(),
  fonction: z.string().min(2).max(120).optional(),
  confirmation_13_ans_plus: z.literal(true),
  channel: z.enum(["web", "mobile"]).default("web"),
}).refine((d) => d.code_eglise !== undefined || d.eglise_id !== undefined || d.invitation_code !== undefined, {
  message: "Code église, église choisie ou invitation requis.",
}).refine((d) => d.email !== undefined || d.telephone !== undefined, {
  message: "E-mail ou téléphone requis.",
});

export type InscriptionMembreResult =
  | {
      ok: true;
      token: string;
      refreshToken: string;
      user: { id: string; full_name: string; email: string | null };
      church: ChurchSummary & { role: string };
      eglises: Membership[];
      matricule: string;
    }
  | { ok: false; reason: "invalid_input" | "invalid_code" | "email_taken" | "phone_taken" | "quota_indisponible" | "capacite_atteinte" };

/**
 * Inscription d'un membre par code fidèle, sans validation (décision de
 * Bouf, 11 nov. 2026) : le code fait foi. Comme CONNEXION PROPHÉTIQUE,
 * le membre saisit nom et prénom, e-mail ou téléphone, mot de passe et le
 * code fidèle de son église à la place du matricule. Le code fidèle
 * (ESC-F-…) désigne une seule église, sans ambiguïté — le code de
 * tutelle (ESC-…) ne sert qu'aux églises qui se rattachent à une mère.
 * Alternative : eglise_id, église choisie dans la recherche publique.
 * Inscription automatique dans les deux cas. L'église est notifiée
 * « Nouveau membre », l'audit garde la source, le retrait du membre
 * par l'église reste possible ensuite.
 * Le matricule est attribué automatiquement (unique dans tout le système), la fiche
 * membre et la carte sont créées tout de suite, le compte est lié
 * immédiatement.
 */
export async function inscriptionMembreParCode(
  db: Pool,
  rawInput: unknown,
): Promise<InscriptionMembreResult> {
  const parsed = inscriptionMembreSchema.safeParse(rawInput);
  if (!parsed.success) return { ok: false, reason: "invalid_input" };
  if (parsed.data.birth_date && !ageAuMoins13Ans(parsed.data.birth_date)) {
    return { ok: false, reason: "invalid_input" };
  }
  const { nom_prenom, email, telephone, mot_de_passe, code_eglise, eglise_id, invitation_code, birth_date, annee_naissance_visible, sexe, department, fonction, channel } = parsed.data;
  const sexeNorm = normalizeSexe(sexe);
  // E-mail ou téléphone : au moins l'un des deux (garanti par le
  // refine du schéma). Un téléphone fourni mais non normalisable
  // (ex. lettres) est invalide ; un contact absent saute son contrôle
  // d'unicité et s'insère à null (`users.email` est nullable depuis
  // la migration 050).
  const emailNorm = email ? email.toLowerCase() : null;
  const telephoneNorm = telephone ? normalizePhone(telephone) : null;
  if (telephone !== undefined && telephoneNorm === null) return { ok: false, reason: "invalid_input" };
  const codeNorm = (code_eglise ?? "").trim().toUpperCase();
  const invitationNorm = (invitation_code ?? "").trim().toUpperCase();
  // « Aucun » veut dire sans fonction précise : on ne stocke rien, la
  // carte affichera alors « Membre ».
  const fonctionNorm = fonction && fonction !== "Aucun" ? fonction : null;

  const client = await db.connect();
  try {
    await client.query("BEGIN");

    // Seul le code fidèle enregistré, aléatoire, est accepté.
    // Aucun code dérivé du tutelle ne passe, lot 1 sécurité.
    let invitation: { church_id: string; type_groupe: string; groupe_id: string | null; nom_groupe: string } | null = null;
    if (invitationNorm) {
      const inv = await client.query(
        `SELECT church_id, type_groupe, groupe_id, nom_groupe
           FROM invitations_groupe WHERE code = $1 AND actif`,
        [invitationNorm],
      );
      invitation = inv.rows[0] ?? null;
      if (!invitation) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "invalid_code" };
      }
    }
    // Priorité : invitation, puis église choisie, puis code fidèle.
    // Église active seulement, quelle que soit la source.
    const sourceInscription = invitation
      ? "invitation"
      : eglise_id
        ? "eglise_id"
        : "code";
    const { rows: churchRows } = invitation || eglise_id
      ? await client.query(
          `SELECT id, code, code_fidele, name, parent_church_id, status,
                  type_organisation, niveau_organisation,
                  logo_url, couleur_principale, devise, fuseau_horaire,
                  description, horaires_cultes
             FROM churches WHERE id = $1 AND status = 'active'`,
          [invitation ? invitation.church_id : eglise_id],
        )
      : await client.query(
          `SELECT id, code, code_fidele, name, parent_church_id, status,
                  type_organisation, niveau_organisation,
                  logo_url, couleur_principale, devise, fuseau_horaire,
                  description, horaires_cultes
             FROM churches WHERE upper(code_fidele) = $1 AND status = 'active'`,
          [codeNorm],
        );
    const church = churchRows[0];
    if (!church) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "invalid_code" };
    }

    if (emailNorm !== null) {
      const emailPris = await client.query(
        `SELECT id FROM users WHERE lower(email) = $1`,
        [emailNorm],
      );
      if (emailPris.rowCount && emailPris.rowCount > 0) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "email_taken" };
      }
    }
    if (telephoneNorm !== null) {
      const phonePris = await client.query(
        `SELECT id FROM users WHERE phone = $1`,
        [telephoneNorm],
      );
      if (phonePris.rowCount && phonePris.rowCount > 0) {
        await client.query("ROLLBACK");
        return { ok: false, reason: "phone_taken" };
      }
    }

    // Quota membres avant compte : ensemble mère plein, aucun
    // compte inutile, mère avertie, demandeur message neutre.
    const alerteQuota = await verifierQuotaAvantAjout(client, church.id, "membres");
    if (alerteQuota) {
      await client.query("COMMIT");
      await envoyerCourrielsQuota(alerteQuota);
      return { ok: false, reason: "quota_indisponible" };
    }

    const passwordHash = await hashPassword(mot_de_passe);
    const { rows: userRows } = await client.query<{ id: string }>(
      `INSERT INTO users (email, password_hash, full_name, phone)
       VALUES ($1, $2, $3, $4) RETURNING id`,
      [emailNorm, passwordHash, nom_prenom, telephoneNorm],
    );
    const userId = userRows[0].id;

    // Matricule automatique (système du permis du Québec :
    // M-LK-150390-01 pour KATIA CAMARA LAURENT née le 15/03/1990),
    // unique dans tout le système. En cas de course sur le compteur, la
    // contrainte UNIQUE déclenche un réessai (SAVEPOINT, la transaction
    // n'est pas perdue).
    let memberId = "";
    let matricule = "";
    for (let attempt = 0; attempt < 5; attempt++) {
      matricule = await generateMatricule(client, nom_prenom, birth_date ?? null, sexeNorm);
      await client.query("SAVEPOINT matricule");
      try {
        const { rows: memberRows } = await client.query<{ id: string }>(
          `INSERT INTO members (church_id, user_id, matricule, full_name, phone, email, birth_date, annee_naissance_visible, sexe, department, fonction, status)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, 'actif') RETURNING id`,
          [church.id, userId, matricule, nom_prenom, telephoneNorm, emailNorm, birth_date ?? null, annee_naissance_visible ?? true, sexeNorm, department ?? null, fonctionNorm],
        );
        memberId = memberRows[0].id;
        await client.query("RELEASE SAVEPOINT matricule");
        break;
      } catch (e) {
        await client.query("ROLLBACK TO SAVEPOINT matricule");
        await client.query("RELEASE SAVEPOINT matricule");
        if ((e as { code?: string }).code !== "23505" || attempt === 4) throw e;
      }
    }

    await client.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
      [userId, church.id],
    );
    if (invitation?.groupe_id) {
      // Affectation automatique, groupe revérifié dans la même église.
      const tables: Record<string, [string, string]> = {
        departement: ["membre_departements", "departement_id"],
        famille: ["membre_familles", "famille_id"],
        tribu: ["membre_tribus", "tribu_id"],
        cellule: ["membre_cellules", "cellule_id"],
      };
      const cible = tables[invitation.type_groupe];
      const groupes: Record<string, string> = {
        departement: "departements", famille: "familles",
        tribu: "tribus", cellule: "cellules",
      };
      if (cible && groupes[invitation.type_groupe]) {
        const okGroupe = await client.query(
          `SELECT 1 FROM ${groupes[invitation.type_groupe]} WHERE id = $1 AND church_id = $2`,
          [invitation.groupe_id, church.id],
        );
        if ((okGroupe.rowCount ?? 0) > 0) {
          await client.query(
            `INSERT INTO ${cible[0]} (church_id, member_id, ${cible[1]})
             VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`,
            [church.id, memberId, invitation.groupe_id],
          );
          if (invitation.type_groupe === "departement") {
            await client.query(`UPDATE members SET department = $2 WHERE id = $1`, [memberId, invitation.nom_groupe]);
          }
          if (invitation.type_groupe === "cellule") {
            await client.query(`UPDATE members SET cell_group = $2 WHERE id = $1`, [memberId, invitation.nom_groupe]);
          }
        }
      }
    }
    await client.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [userId, memberId]);
    // Inscription automatique : l'église est notifiée tout de suite.
    // Elle peut retirer le membre ensuite, retrait existant gardé.
    await notifierAdminsEglise(client, {
      churchId: church.id as string,
      type: "membre.nouveau",
      referenceId: memberId,
      titre: "Nouveau membre",
      message: `${nom_prenom} vient de s'inscrire dans votre ${configurationOrganisation(church.type_organisation, church.niveau_organisation, church.parent_church_id).vocabulaire.organisation.toLowerCase()}. Matricule ${matricule}.`,
    });
    await auditLog(client, {
      churchId: church.id as string,
      userId,
      action: "fidele.inscrit_par_code",
      details: {
        member_id: memberId,
        matricule,
        source: sourceInscription,
        department: department ?? null,
        fonction: fonctionNorm,
        type_organisation: normaliserTypeOrganisation(church.type_organisation),
        niveau_organisation: normaliserNiveauOrganisation(
          church.niveau_organisation,
          church.parent_church_id,
        ),
      },
    });
    await client.query("COMMIT");

    // Connexion immédiate (même réponse que /auth/login, + matricule).
    const result = await login(db, { identifiant: emailNorm ?? telephoneNorm!, password: mot_de_passe, channel });
    if (!result.ok) {
      if (result.reason === "capacite_atteinte") {
        return { ok: false, reason: "capacite_atteinte" };
      }
      throw new Error("Compte créé, mais la connexion a échoué.");
    }
    return {
      ok: true,
      token: result.token,
      refreshToken: result.refreshToken,
      user: result.user,
      church: result.church,
      eglises: result.eglises,
      matricule,
    };
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}

/** Églises d'un utilisateur, avec son rôle dans chacune (ordre d'arrivée). */
export async function chargerEglises(
  db: Pool | PoolClient,
  userId: string,
): Promise<Membership[]> {
  const { rows: memberships } = await db.query(
    `SELECT cu.role, c.id, c.code, c.code_fidele, c.name, c.city, c.parent_church_id, c.status,
            c.type_organisation, c.niveau_organisation,
            c.logo_url, c.couleur_principale, c.devise, c.fuseau_horaire,
            c.description, c.horaires_cultes, c.nom_temple, c.temple_reduit,
            c.abreviation, c.commune, c.pays, c.country, c.prefere_temple_reduit,
            c.modele_financier, c.pays_facturation_iso,
            c.pays_facturation_date_effet::text AS pays_facturation_date_effet
       FROM church_users cu
       JOIN churches c ON c.id = cu.church_id
      WHERE cu.user_id = $1
      ORDER BY cu.created_at ASC`,
    [userId],
  );
  return memberships.map((m) => ({
    role: m.role as string,
    church: {
      id: m.id as string,
      code: m.code as string,
      code_fidele: m.code_fidele as string | null,
      name: m.name as string,
      city: m.city as string | null,
      parent_church_id: m.parent_church_id as string | null,
      status: m.status as string,
      logo_url: m.logo_url as string | null,
      couleur_principale: m.couleur_principale as string | null,
      devise: m.devise as string,
      fuseau_horaire: m.fuseau_horaire as string,
      description: m.description as string | null,
      horaires_cultes: m.horaires_cultes as unknown,
      nom_temple: m.nom_temple as string | null,
      temple_reduit: m.temple_reduit as string | null,
      abreviation: m.abreviation as string | null,
      commune: m.commune as string | null,
      pays: m.pays as string | null,
      country: m.country as string | null,
      prefere_temple_reduit: m.prefere_temple_reduit as boolean,
      modele_financier: m.modele_financier as string | null,
      pays_facturation_iso: m.pays_facturation_iso as string | null,
      pays_facturation_date_effet:
        m.pays_facturation_date_effet as string | null,
      ...champsOrganisation(m),
    },
  }));
}

// ---------------------------------------------------------------------------
// Espaces indépendants (13/11/2026) : la Plateforme ne bascule pas en
// église, l'église mère ne bascule pas en église locale, l'église locale
// ne bascule pas en membre. Une bascule d'église ne change jamais
// d'espace ; dans l'espace annexe ou membre, la tutelle (l'église mère
// de rattachement) ne change pas non plus.
// ---------------------------------------------------------------------------
export type Espace = "plateforme" | "mere" | "annexe" | "membre";

export function espaceDe(role: string, parentChurchId: string | null): Espace {
  if (role === "super_admin" || role === "aide_plateforme") return "plateforme";
  if (role === "membre") return "membre";
  return parentChurchId === null ? "mere" : "annexe";
}

/** Ancre de tutelle : l'église mère de rattachement (elle-même pour une mère). */
export function ancreTutelle(parentChurchId: string | null, churchId: string): string {
  return parentChurchId ?? churchId;
}

export type AppartenanceEspace = {
  role: string;
  parentChurchId: string | null;
  churchId: string;
};

/** Vrai si la bascule de l'appartenance actuelle vers la cible reste dans
 *  le même espace, sans changer de tutelle (annexe et membre). */
export function basculeAutorisee(
  actuel: AppartenanceEspace,
  cible: AppartenanceEspace,
): boolean {
  const espaceActuel = espaceDe(actuel.role, actuel.parentChurchId);
  const espaceCible = espaceDe(cible.role, cible.parentChurchId);
  if (espaceActuel !== espaceCible) return false;
  if (espaceActuel === "annexe") {
    // Tutelle autonome, ni mère ni sœurs depuis son espace.
    return actuel.churchId === cible.churchId;
  }
  if (espaceActuel === "membre") {
    return (
      ancreTutelle(actuel.parentChurchId, actuel.churchId) ===
      ancreTutelle(cible.parentChurchId, cible.churchId)
    );
  }
  return true; // mère, plateforme : l'espace ne change pas.
}

/** Rôles d'administration d'une église (ni Plateforme, ni membre). */
export const ROLES_ADMIN_EGLISE = ["admin_eglise", "tresorier", "responsable_culte"] as const;

/** Rôles de la Plateforme (accès spécial, hors églises). */
export const ROLES_PLATEFORME = ["super_admin", "aide_plateforme"] as const;

/**
 * Église ouverte par défaut à la connexion normale.
 * Créateur admin d'une église indépendante jamais réduit à une
 * ancienne appartenance fidèle. Choix explicite church_id inchangé.
 * Isolation inchangée, candidates appartiennent déjà à l'utilisateur.
 */
export function choisirAppartenanceConnexion(
  candidates: Membership[],
): Membership | undefined {
  const priorites = [
    (e: Membership) =>
      e.role === "admin_eglise" && e.church.parent_church_id === null,
    (e: Membership) => e.role === "admin_eglise",
    (e: Membership) => e.role === "responsable_culte",
    (e: Membership) => e.role === "tresorier",
    (e: Membership) => e.role === "regie_culte",
    (e: Membership) => e.role === "accueil_culte",
  ];
  for (const priorite of priorites) {
    const trouvee = candidates.find(priorite);
    if (trouvee) return trouvee;
  }
  return candidates[0];
}

// ---------------------------------------------------------------------------
// Connexion : argon2id + verrouillage après 5 échecs → 15 min.
// Le JWT embarque l'église choisie (churchId) et son rôle dans cette église.
// ---------------------------------------------------------------------------
export async function login(db: Pool, rawInput: unknown): Promise<LoginResult> {
  const parsed = loginSchema.safeParse(rawInput);
  if (!parsed.success) return { ok: false, reason: "invalid_input" };
  const { identifiant, email, password, channel, church_id, plateforme, bureau, code_2fa } = parsed.data;
  // Identifiant : e-mail ou numéro de téléphone. Un e-mail saisi en
  // majuscules trouve son compte (minuscules) ; un téléphone est
  // normalisé avant la recherche. Un même message d'erreur couvre les
  // deux cas, sans révéler si le compte existe.
  const idBrut = (identifiant ?? email ?? "").trim();
  const telephoneNorm = idBrut.includes("@") ? null : normalizePhone(idBrut);

  const { rows } = await db.query(
    `SELECT id, password_hash, failed_logins, locked_until, full_name, email,
            token_version
       FROM users WHERE lower(email) = $1 OR phone = $2 LIMIT 1`,
    [idBrut.toLowerCase(), telephoneNorm ?? idBrut],
  );
  const user = rows[0];

  if (!user) {
    await verifyPassword(await getDummyHash(), password);
    return { ok: false, reason: "invalid_credentials" };
  }
  if (user.locked_until && new Date(user.locked_until) > new Date()) {
    return {
      ok: false,
      reason: "locked",
      retryAfterSeconds: Math.max(
        1,
        Math.ceil((new Date(user.locked_until).getTime() - Date.now()) / 1000),
      ),
    };
  }
  // Compte créé par invitation, mot de passe pas encore initialisé :
  // la connexion est refusée (sans compter d'échec) et l'utilisateur est
  // renvoyé vers le lien reçu.
  if (!user.password_hash) {
    return { ok: false, reason: "password_not_set" };
  }

  const passwordOk = await verifyPassword(user.password_hash as string, password);
  if (!passwordOk) return recordFailure(db, user);

  // Double authentification (T11) : quand le compte l'a activée, la
  // connexion exige en plus le code TOTP à 6 chiffres. Un code faux
  // compte comme un échec (verrouillage après 5 échecs, même règle).
  const deuxFa = await db.query(
    `SELECT secret_chiffre, secret_iv, secret_tag FROM auth_2fa WHERE user_id = $1 AND actif = TRUE`,
    [user.id],
  );
  if ((deuxFa.rowCount ?? 0) > 0) {
    if (!code_2fa) return { ok: false, reason: "code_2fa_requis" };
    let secretClair: string;
    try {
      secretClair = decryptSecret({
        valeur_chiffree: deuxFa.rows[0].secret_chiffre as string,
        iv: deuxFa.rows[0].secret_iv as string,
        tag: deuxFa.rows[0].secret_tag as string,
      });
    } catch {
      return { ok: false, reason: "code_2fa_invalide" };
    }
    if (!verifierCodeTOTP(secretClair, code_2fa)) {
      // Code faux : il compte comme un échec, avec le vrai compteur
      // (jamais remis à zéro avant ce contrôle, sinon le verrouillage
      // après 5 échecs ne serait jamais atteint).
      const verrouille = await recordFailedAttempt(db, {
        id: user.id as string,
        failed_logins: user.failed_logins as number,
      });
      return verrouille
        ? { ok: false, reason: "locked", retryAfterSeconds: LOCK_MINUTES * 60 }
        : { ok: false, reason: "code_2fa_invalide" };
    }
  }

  // Mot de passe correct et, le cas échéant, code 2FA correct : le
  // compteur d'échecs est remis à zéro seulement maintenant.
  const resetCompteur = await db.query(
    `UPDATE users SET failed_logins = 0, locked_until = NULL
      WHERE id = $1 AND (locked_until IS NULL OR locked_until <= now())
      RETURNING id`,
    [user.id],
  );
  if ((resetCompteur.rowCount ?? 0) === 0) {
    return { ok: false, reason: "locked", retryAfterSeconds: LOCK_MINUTES * 60 };
  }

  const eglises = await chargerEglises(db, user.id as string);

  // Connexion Plateforme / connexion églises : deux entrées séparées.
  // La connexion Plateforme ne choisit que parmi les accès Plateforme
  // (super_admin d'abord), la connexion normale que parmi les églises.
  const estPlateforme = (role: string) =>
    (ROLES_PLATEFORME as readonly string[]).includes(role);
  const rolesBureau = [
    "admin_eglise",
    "super_admin",
    "tresorier",
    "responsable_culte",
    "accueil_culte",
    "regie_culte",
  ];
  const candidates = bureau === true
    ? eglises.filter((e) => rolesBureau.includes(e.role))
    : plateforme === true
      ? eglises.filter((e) => estPlateforme(e.role))
      : eglises.filter((e) => !estPlateforme(e.role));
  if (plateforme === true && candidates.length === 0) {
    return { ok: false, reason: "pas_acces_plateforme" };
  }
  if (plateforme !== true && bureau !== true && candidates.length === 0) {
    // Compte sans église, ou compte Plateforme seulement : fidèle en
    // attente de validation, compte orphelin, ou accès Plateforme à
    // utiliser par la connexion Plateforme.
    return {
      ok: false,
      reason: eglises.length > 0 ? "plateforme_seulement" : "no_church",
    };
  }

  let chosen: Membership | undefined =
    bureau === true
      ? (candidates.find((e) => e.role === "admin_eglise") ??
        candidates.find((e) => e.role === "super_admin") ??
        candidates[0])
      : plateforme === true
        ? (candidates.find((e) => e.role === "super_admin") ?? candidates[0])
        : choisirAppartenanceConnexion(candidates);
  if (church_id) {
    chosen = candidates.find((e) => e.church.id === church_id);
    if (!chosen) return { ok: false, reason: "invalid_church" };
  }
  if (!chosen) {
    return { ok: false, reason: "no_church" };
  }

  const token = signToken(
    {
      sub: user.id as string,
      churchId: chosen.church.id,
      role: chosen.role,
      v: (user.token_version as number) ?? 0,
    },
    channel,
  );
  // Nouvelle activation verrouillée par racine. Session existante,
  // compte déjà actif et rôles culte gardés, aucun culte coupé.
  const clientSession = await db.connect();
  let refreshToken: string;
  try {
    await clientSession.query("BEGIN");
    const racine = await lireRacinePlanGardeFous(
      clientSession, chosen.church.id, true,
    );
    if (racine) await verrouillerRacineGardeFous(clientSession, racine.racine_id);
    const controle = await verifierNouvelleSessionGardeFous(
      clientSession, chosen.church.id, user.id as string, chosen.role,
    );
    if (controle.bloque) {
      await clientSession.query("ROLLBACK");
      return { ok: false, reason: "capacite_atteinte" };
    }
    refreshToken = await createRefreshToken(
      clientSession,
      user.id as string,
      chosen.church.id,
      channel,
      (user.token_version as number) ?? 0,
    );
    await auditLog(clientSession, {
      churchId: chosen.church.id,
      userId: user.id as string,
      action: "auth.login",
      details: { channel },
    });
    await clientSession.query("COMMIT");
  } catch (e) {
    await clientSession.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    clientSession.release();
  }

  return {
    ok: true,
    token,
    refreshToken,
    user: { id: user.id as string, full_name: user.full_name as string, email: user.email as string | null },
    church: { ...chosen.church, role: chosen.role },
    eglises,
  };
}

/**
 * Un échec d'authentification : compteur +1, verrouillage 15 min au 5e
 * échec (même règle que le login). Renvoie vrai si le compte vient d'être
 * verrouillé. Utilisé par le login et par les tentatives sur les jetons
 * (réinitialisation / initialisation).
 */
export async function recordFailedAttempt(
  db: Pool,
  user: { id: string; failed_logins: number },
): Promise<boolean> {
  const { rows } = await db.query<{ verrouille: boolean }>(
    `UPDATE users
        SET failed_logins = CASE
              WHEN failed_logins + 1 >= $2 THEN 0
              ELSE failed_logins + 1
            END,
            locked_until = CASE
              WHEN failed_logins + 1 >= $2
                THEN now() + make_interval(mins => $3)
              ELSE locked_until
            END
      WHERE id = $1
      RETURNING locked_until > now() AS verrouille`,
    [user.id, MAX_FAILED_LOGINS, LOCK_MINUTES],
  );
  const lock = rows[0]?.verrouille === true;
  await auditLog(db, {
    churchId: null,
    userId: user.id,
    action: "auth.login_failed",
    details: { locked: lock },
  });
  return lock;
}

async function recordFailure(
  db: Pool,
  user: { id: string; failed_logins: number },
): Promise<LoginResult> {
  const lock = await recordFailedAttempt(db, user);
  return lock
    ? { ok: false, reason: "locked", retryAfterSeconds: LOCK_MINUTES * 60 }
    : { ok: false, reason: "invalid_credentials" };
}

// ---------------------------------------------------------------------------
// Jetons à usage unique (modules 15-16) : invitation et réinitialisation.
// Seul le hash SHA-256 est stocké ; le jeton brut (32 octets aléatoires,
// hex) n'existe qu'au moment de sa création.
// ---------------------------------------------------------------------------
export type AuthTokenType = "invitation" | "reinitialisation";

export const TOKEN_TTL_HOURS: Record<AuthTokenType, number> = {
  invitation: 24 * 7,
  reinitialisation: 1,
};

/** SHA-256 hex d'un jeton brut (ce qui est stocké en base). */
export function hashAuthToken(rawToken: string): string {
  return createHash("sha256").update(rawToken).digest("hex");
}

/** Invalide tous les jetons encore utilisables d'un compte et d'un type. */
export async function invalidateAuthTokens(
  db: Pool | PoolClient,
  userId: string,
  type: AuthTokenType,
): Promise<void> {
  await db.query(
    `UPDATE auth_tokens SET used_at = now()
      WHERE user_id = $1 AND type = $2 AND used_at IS NULL`,
    [userId, type],
  );
}

/**
 * Crée un jeton et le stocke hashé. Toute nouvelle demande invalide
 * d'abord les anciens jetons du même type, sous verrou transactionnel
 * pour empêcher deux demandes simultanées de rester valables ensemble.
 * Renvoie le jeton brut, à transmettre une seule fois.
 */
export async function createAuthToken(
  db: Pool | PoolClient,
  userId: string,
  type: AuthTokenType,
  ttlHours: number = TOKEN_TTL_HOURS[type],
): Promise<{ token: string; expiresAt: Date }> {
  const raw = randomBytes(32).toString("hex");
  const creer = async (client: PoolClient) => {
    await client.query(
      `SELECT pg_advisory_xact_lock(hashtextextended($1, 0))`,
      [`auth-token:${userId}:${type}`],
    );
    await invalidateAuthTokens(client, userId, type);
    const { rows } = await client.query<{ expires_at: Date }>(
      `INSERT INTO auth_tokens (user_id, token_hash, type, expires_at)
       VALUES ($1, $2, $3, now() + make_interval(hours => $4))
       RETURNING expires_at`,
      [userId, hashAuthToken(raw), type, ttlHours],
    );
    return { token: raw, expiresAt: rows[0].expires_at };
  };

  if (!("release" in db)) {
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const resultat = await creer(client);
      await client.query("COMMIT");
      return resultat;
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }
  return creer(db);
}

export type TokenCheck =
  | { ok: true; tokenId: string; userId: string }
  | { ok: false; reason: "introuvable" | "type" | "expire" | "utilise"; userId?: string };

/** Vérifie un jeton brut : hash, type, expiration, usage unique. */
export async function checkAuthToken(
  db: Pool,
  rawToken: string,
  type: AuthTokenType,
): Promise<TokenCheck> {
  const { rows } = await db.query(
    `SELECT id, user_id, type, expires_at, used_at
       FROM auth_tokens WHERE token_hash = $1`,
    [hashAuthToken(rawToken)],
  );
  const t = rows[0];
  if (!t) return { ok: false, reason: "introuvable" };
  if (t.type !== type) return { ok: false, reason: "type", userId: t.user_id as string };
  if (t.used_at) return { ok: false, reason: "utilise", userId: t.user_id as string };
  if (new Date(t.expires_at as string) <= new Date()) {
    return { ok: false, reason: "expire", userId: t.user_id as string };
  }
  return { ok: true, tokenId: t.id as string, userId: t.user_id as string };
}

/** Marque un jeton comme utilisé (usage unique). */
export async function consumeAuthToken(db: Pool, tokenId: string): Promise<void> {
  await db.query(`UPDATE auth_tokens SET used_at = now() WHERE id = $1`, [tokenId]);
}

// ---------------------------------------------------------------------------
// Jetons de rafraîchissement (session gardée, migration 014) : un par
// appareil, web 14 jours plafond 30, natif 90 jours plafond 180.
// Rotation à chaque usage. Seul le hash SHA-256 est
// stocké, jamais le jeton en clair (même principe que `auth_tokens`).
// ---------------------------------------------------------------------------
const REFRESH_TTL_JOURS: Record<Channel, number> = { web: 14, mobile: 90 };
const REFRESH_PLAFOND_JOURS: Record<Channel, number> = {
  web: 30,
  mobile: 180,
};

/** Crée un jeton de rafraîchissement et le stocke hashé. Renvoie le jeton brut. */
export async function createRefreshToken(
  db: Pool | PoolClient,
  userId: string,
  churchId: string,
  channel: Channel,
  tokenVersion: number,
  debutSession: Date = new Date(),
): Promise<string> {
  const raw = randomBytes(32).toString("hex");
  const plafond =
    debutSession.getTime() + REFRESH_PLAFOND_JOURS[channel] * 86_400_000;
  const expiration = Math.min(
    Date.now() + REFRESH_TTL_JOURS[channel] * 86_400_000,
    plafond,
  );
  await db.query(
    `INSERT INTO refresh_tokens
       (user_id, token_hash, church_id, channel, token_version, expires_at,
        session_created_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7)`,
    [
      userId,
      hashAuthToken(raw),
      churchId,
      channel,
      tokenVersion,
      new Date(expiration),
      debutSession,
    ],
  );
  return raw;
}

/** Révoque un jeton de rafraîchissement (déconnexion d'un appareil). */
export async function revokeRefreshToken(db: Pool, rawToken: string, userId: string): Promise<void> {
  await db.query(`DELETE FROM refresh_tokens WHERE token_hash = $1 AND user_id = $2`, [
    hashAuthToken(rawToken),
    userId,
  ]);
}

/** Révoque tous les jetons de rafraîchissement d'un utilisateur (tous les appareils). */
export async function revokeAllRefreshTokens(db: Pool, userId: string): Promise<void> {
  await db.query(`DELETE FROM refresh_tokens WHERE user_id = $1`, [userId]);
}

export type RefreshResult =
  | {
      ok: true;
      token: string;
      refreshToken: string;
      user: { id: string; full_name: string; email: string };
      church: ChurchSummary & { role: string };
      eglises: Membership[];
    }
  | { ok: false; reason: "introuvable" | "expire" | "utilise" | "version" | "sans_eglise" };

/**
 * Renouvelle une session par jeton de rafraîchissement : le jeton présenté
 * est marqué utilisé et un nouveau jeton est émis (rotation), avec un
 * nouveau JWT pour la même église. Un jeton déjà utilisé est le signe
 * d'un vol possible : tous les jetons de l'utilisateur sont révoqués.
 * La lecture et la rotation se font dans une transaction verrouillée, pour
 * qu'un même jeton ne serve pas deux fois en parallèle.
 */
export async function refreshSession(db: Pool, rawToken: string): Promise<RefreshResult> {
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    const { rows } = await client.query(
      `SELECT rt.id, rt.user_id, rt.church_id, rt.channel, rt.token_version,
              rt.expires_at, rt.used_at, rt.session_created_at,
              u.token_version AS version_actuelle, u.full_name, u.email
         FROM refresh_tokens rt JOIN users u ON u.id = rt.user_id
        WHERE rt.token_hash = $1 FOR UPDATE`,
      [hashAuthToken(rawToken)],
    );
    const t = rows[0];
    if (!t) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "introuvable" };
    }
    const userId = t.user_id as string;
    if (t.used_at) {
      await client.query(`DELETE FROM refresh_tokens WHERE user_id = $1`, [userId]);
      await client.query("COMMIT");
      return { ok: false, reason: "utilise" };
    }
    if (new Date(t.expires_at as string) <= new Date()) {
      await client.query(`DELETE FROM refresh_tokens WHERE id = $1`, [t.id]);
      await client.query("COMMIT");
      return { ok: false, reason: "expire" };
    }
    const versionActuelle = (t.version_actuelle as number) ?? 0;
    if ((t.token_version as number) !== versionActuelle) {
      await client.query(`DELETE FROM refresh_tokens WHERE id = $1`, [t.id]);
      await client.query("COMMIT");
      return { ok: false, reason: "version" };
    }
    const eglises = await chargerEglises(client, userId);
    const chosen = eglises.find((e) => e.church.id === (t.church_id as string)) ?? eglises[0];
    if (!chosen) {
      await client.query("ROLLBACK");
      return { ok: false, reason: "sans_eglise" };
    }
    const channel = (t.channel as Channel) ?? "mobile";
    const debutSession = t.session_created_at
      ? new Date(t.session_created_at as string)
      : new Date();
    if (
      debutSession.getTime() + REFRESH_PLAFOND_JOURS[channel] * 86_400_000 <=
      Date.now()
    ) {
      await client.query(`DELETE FROM refresh_tokens WHERE id = $1`, [t.id]);
      await client.query("COMMIT");
      return { ok: false, reason: "expire" };
    }
    const refreshToken = await createRefreshToken(
      client,
      userId,
      chosen.church.id,
      channel,
      versionActuelle,
      debutSession,
    );
    await client.query(`UPDATE refresh_tokens SET used_at = now() WHERE id = $1`, [t.id]);
    const token = signToken(
      { sub: userId, churchId: chosen.church.id, role: chosen.role, v: versionActuelle },
      channel,
    );
    await auditLog(client, {
      churchId: chosen.church.id,
      userId,
      action: "auth.rafraichi",
      details: { channel },
    });
    await client.query("COMMIT");
    return {
      ok: true,
      token,
      refreshToken,
      user: { id: userId, full_name: t.full_name as string, email: t.email as string },
      church: { ...chosen.church, role: chosen.role },
      eglises,
    };
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}

/**
 * Rotation du jeton de rafraîchissement lors d'un changement d'église
 * active : l'ancien est marqué utilisé, un nouveau est émis pour la
 * nouvelle église. Renvoie null si le jeton fourni est absent ou invalide.
 */
export async function rotateRefreshTokenForChurch(
  db: Pool,
  rawToken: string,
  userId: string,
  churchId: string,
): Promise<string | null> {
  const { rows } = await db.query(
    `SELECT rt.id, rt.channel, rt.token_version, rt.expires_at, rt.used_at,
            rt.session_created_at,
            u.token_version AS version_actuelle
       FROM refresh_tokens rt JOIN users u ON u.id = rt.user_id
      WHERE rt.token_hash = $1 AND rt.user_id = $2`,
    [hashAuthToken(rawToken), userId],
  );
  const t = rows[0];
  if (!t || t.used_at) return null;
  if (new Date(t.expires_at as string) <= new Date()) return null;
  const versionActuelle = (t.version_actuelle as number) ?? 0;
  if ((t.token_version as number) !== versionActuelle) return null;
  const claim = await db.query(
    `UPDATE refresh_tokens SET used_at = now()
      WHERE id = $1 AND used_at IS NULL RETURNING id`,
    [t.id],
  );
  if ((claim.rowCount ?? 0) === 0) return null;
  return createRefreshToken(
    db,
    userId,
    churchId,
    (t.channel as Channel) ?? "mobile",
    versionActuelle,
    t.session_created_at ? new Date(t.session_created_at as string) : new Date(),
  );
}

/**
 * Invalide toutes les sessions d'un utilisateur : les JWT émis avant
 * (version `v` inférieure) sont refusés par requireAuth.
 */
export async function invalidateSessions(db: Pool, userId: string): Promise<void> {
  await db.query(`UPDATE users SET token_version = token_version + 1 WHERE id = $1`, [userId]);
  await revokeAllRefreshTokens(db, userId);
}

/**
 * Définit (ou redéfinit) le mot de passe : hash argon2id, compteurs
 * d'échecs remis à zéro, sessions existantes invalidées.
 */
export async function setPassword(db: Pool, userId: string, password: string): Promise<void> {
  const hash = await hashPassword(password);
  await db.query(
    `UPDATE users
        SET password_hash = $2, failed_logins = 0, locked_until = NULL,
            token_version = token_version + 1, updated_at = now()
      WHERE id = $1`,
    [userId, hash],
  );
  await revokeAllRefreshTokens(db, userId);
}

/** Claim atomique jeton usage unique avant changement mot de passe. */
export async function claimAuthToken(
  db: Pool,
  rawToken: string,
  type: AuthTokenType,
): Promise<{ ok: true; userId: string } | { ok: false }> {
  const { rows } = await db.query<{ user_id: string }>(
    `UPDATE auth_tokens SET used_at = now()
      WHERE token_hash = $1 AND type = $2
        AND used_at IS NULL AND expires_at > now()
      RETURNING user_id`,
    [hashAuthToken(rawToken), type],
  );
  return rows[0] ? { ok: true, userId: rows[0].user_id } : { ok: false };
}
