import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool, PoolClient } from "pg";
import { createHash } from "node:crypto";
import { z } from "zod";
import { auditLog, generateMatricule, logConsultationSensible, recordFailedAttempt, verifierChaineAudit } from "../auth.js";
import { ErreurMetier } from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { decryptSecret, encryptSecret } from "../paiements_crypto.js";
import { genererSecretTOTP, uriTOTP, verifierCodeTOTP } from "../totp.js";
import { confirmerContribution, creerContribution } from "./contributions.js";
import { statutsRichesAutorises } from "./us_restantes.js";
import { matriculeDepuisQrCarte } from "../qr_carte.js";
import {
  creerEnveloppeDrive,
  envoyerSauvegardeSurDrive,
  lireEnveloppeDrive,
  verifierEnveloppeDrive,
  DriveError,
} from "./drive.js";
import { pointerPresence, pointerSchema } from "./presences.js";
import { prochaineReferenceAutomatique } from "../references_automatiques.js";
import {
  creerDemandeCentreAccueil,
  formaterDemandeCentreAccueil,
  majDemandeCentreAccueil,
} from "./centre_accueil.js";

/**
 * Tranche T11 — Socle de confiance.
 *
 * - 2FA TOTP (Pasteur = responsable_culte, Trésorier, Admin) : secret
 *   chiffré AES-256-GCM, code exigé à la connexion quand il est actif.
 * - Journal d'audit immuable à hash chaîné (lecture seule, vérifiable),
 *   lectures sensibles journalisées à part (US17).
 * - Sauvegarde chiffrée (tables église liste blanche, secrets exclus) avec restauration
 *   testée, et sauvegarde automatique horaire (meilleur effort sur
 *   l'offre gratuite : le service s'endort, le déclenchement manuel
 *   reste toujours disponible).
 * - Notifications : boîte d'envoi configurable. AUCUN fournisseur n'est
 *   branché (choix d'Axel en attente) : tant qu'aucun adaptateur
 *   n'existe, l'envoi échoue proprement et rien ne part.
 * - File d'actions hors ligne (pointages et saisies) avec rejeu ordonné
 *   et idempotent (cle_client).
 * - RLS Postgres : politiques définies en migration 029, deuxième ligne
 *   de défense, sans effet tant que l'application se connecte avec le
 *   rôle propriétaire.
 */

const uuid = z.string().uuid();
const ADMIN = ["admin_eglise"];
const EQUIPE = ["admin_eglise", "tresorier", "responsable_culte"];
// File hors ligne: accueil et régie Centre Accueil inclus, contrôle fin par type ensuite.
const EQUIPE_FILE = [...EQUIPE, "accueil_culte", "regie_culte"];
const ROLES_2FA = ["admin_eglise", "tresorier", "responsable_culte"];

/** Compte verrouillé ? Même règle que la connexion (5 échecs → 15 min). */
async function compteVerrouille(db: Pool, userId: string): Promise<boolean> {
  const { rows } = await db.query<{ locked_until: Date | null }>(
    `SELECT locked_until FROM users WHERE id = $1`,
    [userId],
  );
  return (
    rows.length > 0 &&
    rows[0].locked_until !== null &&
    new Date(rows[0].locked_until) > new Date()
  );
}

/** Échec sur un code 2FA : compte l'échec (verrouillage éventuel, 423 si verrouillé). */
async function echecCode2fa(
  db: Pool,
  reply: FastifyReply,
  userId: string,
): Promise<boolean> {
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

const paginationSchema = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(50),
  offset: z.coerce.number().int().min(0).default(0),
});

function nomTableValide(nom: string): boolean {
  return /^[a-z_][a-z0-9_]*$/.test(nom);
}

// -- Paramètres de confiance (eglise_parametres) -----------------------------

async function assurerParametres(db: Pool, churchId: string): Promise<void> {
  await db.query(
    `INSERT INTO eglise_parametres (church_id) VALUES ($1)
     ON CONFLICT (church_id) DO NOTHING`,
    [churchId],
  );
}

interface ParametresConfiance {
  sauvegarde_frequence: string;
  sauvegarde_heure: string;
  sauvegarde_auto_derniere_at: string | null;
  notification_fournisseur: string | null;
  notification_plafond_mensuel: number;
  notifications_actives: boolean;
  notifications_configurees: boolean;
}

async function lireParametres(db: Pool, churchId: string): Promise<ParametresConfiance> {
  await assurerParametres(db, churchId);
  const { rows } = await db.query(
    `SELECT sauvegarde_frequence, sauvegarde_heure, sauvegarde_auto_derniere_at,
            notification_fournisseur, notification_plafond_mensuel, notifications_actives
       FROM eglise_parametres WHERE church_id = $1`,
    [churchId],
  );
  const r = rows[0];
  return {
    sauvegarde_frequence: r.sauvegarde_frequence as string,
    sauvegarde_heure: r.sauvegarde_heure as string,
    sauvegarde_auto_derniere_at: r.sauvegarde_auto_derniere_at
      ? (r.sauvegarde_auto_derniere_at as Date).toISOString()
      : null,
    notification_fournisseur: r.notification_fournisseur as string | null,
    notification_plafond_mensuel: r.notification_plafond_mensuel as number,
    notifications_actives: r.notifications_actives as boolean,
    notifications_configurees: r.notification_fournisseur !== null,
  };
}

// -- Sauvegarde : export et restauration -------------------------------------

async function listerTablesEglise(client: Pool | PoolClient): Promise<string[]> {
  // Seulement les vraies tables (BASE TABLE) : information_schema.columns
  // liste aussi les vues (v_radar_absences…), qu'on ne peut pas supprimer.
  // audit_logs et drive_connexions exclus, historique et jeton Drive gardés
  // (le déclencheur refuse DELETE, et réécrire l'historique casserait
  // la chaîne) ; il reste consultable, la sauvegarde archive le reste.
  const { rows } = await client.query<{ table_name: string }>(
    `SELECT c.table_name FROM information_schema.columns c
      JOIN information_schema.tables t
        ON t.table_schema = c.table_schema AND t.table_name = c.table_name
      WHERE c.table_schema = 'public' AND c.column_name = 'church_id'
        AND t.table_type = 'BASE TABLE'
        AND c.table_name NOT IN (
          'sauvegardes', 'audit_logs', 'drive_connexions',
          'codes_tutelle', 'eglise_paiement_secrets',
          'centre_accueil_sessions_qr', 'projection_tablette_sessions',
          'courriels_suppression_eglise', 'auth_2fa', 'refresh_tokens'
        )
      ORDER BY c.table_name`,
  );
  return rows.map((r) => r.table_name).filter(nomTableValide);
}

/** Ordre topologique des tables (parents avant enfants), par les clés étrangères. */
async function ordreTables(client: Pool | PoolClient, tables: string[]): Promise<string[]> {
  const ensemble = new Set(tables);
  const { rows } = await client.query<{ table_name: string; referenced: string }>(
    `SELECT tc.table_name, ccu.table_name AS referenced
       FROM information_schema.table_constraints tc
       JOIN information_schema.key_column_usage kcu
         ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
       JOIN information_schema.constraint_column_usage ccu
         ON ccu.constraint_name = tc.constraint_name AND ccu.table_schema = tc.table_schema
      WHERE tc.constraint_type = 'FOREIGN KEY' AND tc.table_schema = 'public'`,
  );
  const dependances = new Map<string, Set<string>>();
  for (const table of tables) dependances.set(table, new Set());
  for (const ligne of rows) {
    if (ensemble.has(ligne.table_name) && ensemble.has(ligne.referenced) && ligne.table_name !== ligne.referenced) {
      dependances.get(ligne.table_name)?.add(ligne.referenced);
    }
  }
  const ordre: string[] = [];
  const restantes = new Set(tables);
  while (restantes.size > 0) {
    const pretes = [...restantes].filter((t) => [...(dependances.get(t) ?? [])].every((d) => !restantes.has(d))).sort();
    if (pretes.length === 0) {
      // Cycle résiduel (référence circulaire) : on prend le reste par
      // ordre alphabétique, l'insertion lèvera une erreur claire.
      ordre.push(...[...restantes].sort());
      break;
    }
    for (const table of pretes) {
      ordre.push(table);
      restantes.delete(table);
    }
  }
  return ordre;
}

const COLONNE_SENSIBLE =
  /(secret|token|password|mot_de_passe|code_hash|cle_chiffree|valeur_chiffree|iv$|tag$|code_fidele)/i;

function ligneSansSecrets(
  ligne: Record<string, unknown>,
): Record<string, unknown> {
  return Object.fromEntries(
    Object.entries(ligne).filter(([c]) => !COLONNE_SENSIBLE.test(c)),
  );
}

async function insererLigne(client: PoolClient, table: string, ligne: Record<string, unknown>): Promise<void> {
  const colonnes = Object.keys(ligne).filter(nomTableValide);
  const valeurs = colonnes.map((c) => ligne[c]);
  const placeholders = colonnes.map((_, i) => `$${i + 1}`).join(", ");
  await client.query(
    `INSERT INTO ${table} (${colonnes.join(", ")}) VALUES (${placeholders})`,
    valeurs,
  );
}

/** Crée une sauvegarde chiffrée de l'église et la stocke. */
export async function creerSauvegarde(
  db: Pool,
  churchId: string,
  userId: string | null,
): Promise<Record<string, unknown>> {
  const client = await db.connect();
  let tables: string[];
  let ordre: string[];
  const contenu: Record<string, unknown[]> = {};
  try {
    await client.query("BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY");
    tables = await listerTablesEglise(client);
    ordre = await ordreTables(client, tables);
    const eglise = await client.query(
      `SELECT * FROM churches WHERE id = $1`,
      [churchId],
    );
    contenu["churches"] = eglise.rows.map(ligneSansSecrets);
    for (const table of tables) {
      const { rows } = await client.query(
        `SELECT * FROM ${table} WHERE church_id = $1`,
        [churchId],
      );
      contenu[table] = rows.map(ligneSansSecrets);
    }
    await client.query("COMMIT");
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
  const clair = JSON.stringify(contenu);
  const chiffre = encryptSecret(clair);
  const empreinte = createHash("sha256").update(clair, "utf8").digest("hex");
  const { rows } = await db.query(
    `INSERT INTO sauvegardes
       (church_id, cree_par, taille_octets, empreinte, nb_tables, tables, contenu_chiffre, iv, tag)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
     RETURNING id, church_id, cree_par, taille_octets, empreinte, nb_tables, tables, statut, created_at`,
    [
      churchId,
      userId,
      Buffer.byteLength(clair, "utf8"),
      empreinte,
      tables.length + 1,
      [...ordre, "churches"],
      chiffre.valeur_chiffree,
      chiffre.iv,
      chiffre.tag,
    ],
  );
  await db.query(
    `DELETE FROM sauvegardes
      WHERE church_id = $1 AND id NOT IN (
        SELECT id FROM sauvegardes WHERE church_id = $1
         ORDER BY created_at DESC LIMIT 10
      )`,
    [churchId],
  );
  return rows[0] as Record<string, unknown>;
}

/** Restaure une sauvegarde : remplace les données de l'église (transaction). */
export async function restaurerSauvegarde(
  db: Pool,
  churchId: string,
  sauvegardeId: string,
): Promise<{ tables: number; lignes: number }> {
  const { rows } = await db.query(
    `SELECT * FROM sauvegardes WHERE id = $1 AND church_id = $2`,
    [sauvegardeId, churchId],
  );
  if (rows.length === 0) {
    throw new ErreurMetier("not_found", "Sauvegarde introuvable.", 404);
  }
  const svg = rows[0];
  let clair: string;
  try {
    clair = decryptSecret({
      valeur_chiffree: svg.contenu_chiffre as string,
      iv: svg.iv as string,
      tag: svg.tag as string,
    });
  } catch {
    throw new ErreurMetier("invalid_input", "Sauvegarde illisible (chiffrement invalide).");
  }
  if (createHash("sha256").update(clair, "utf8").digest("hex") !== svg.empreinte) {
    throw new ErreurMetier("invalid_input", "Sauvegarde corrompue (empreinte différente).");
  }
  const contenu = JSON.parse(clair) as Record<string, Record<string, unknown>[]>;
  const autorisees = new Set(await listerTablesEglise(db));
  const tables = Object.keys(contenu).filter(
    (t) => t !== "churches" && nomTableValide(t) && autorisees.has(t),
  );
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    const ordre = await ordreTables(client, tables);
    // Suppression enfants d'abord, puis réinsertion parents d'abord.
    for (const table of [...ordre].reverse()) {
      await client.query(`DELETE FROM ${table} WHERE church_id = $1`, [churchId]);
    }
    let lignes = 0;
    for (const ligneBrute of contenu["churches"] ?? []) {
      if (ligneBrute["id"] !== churchId) continue;
      const ligne = ligneSansSecrets(ligneBrute);
      const colonnes = Object.keys(ligne).filter((c) => c !== "id" && nomTableValide(c));
      const valeurs = colonnes.map((c) => ligne[c]);
      const sets = colonnes.map((c, i) => `${c} = $${i + 2}`).join(", ");
      // UPDATE seulement : secrets exclus de la sauvegarde, dont
      // code_fidele NOT NULL, gardés tels quels en base.
      await client.query(
        `UPDATE churches SET ${sets} WHERE id = $1`,
        [ligne["id"], ...valeurs],
      );
      lignes += 1;
    }
    for (const table of ordre) {
      for (const ligne of contenu[table] ?? []) {
        await insererLigne(client, table, {
          ...ligneSansSecrets(ligne),
          church_id: churchId,
        });
        lignes += 1;
      }
    }
    await client.query(`UPDATE sauvegardes SET statut = 'restauree' WHERE id = $1`, [sauvegardeId]);
    await client.query("COMMIT");
    return { tables: tables.length + 1, lignes };
  } catch (e) {
    await client.query("ROLLBACK");
    throw e;
  } finally {
    client.release();
  }
}

// -- Sauvegarde automatique (meilleur effort, offre gratuite) -----------------

let planificateurDemarre = false;

export function minutesLocalesFuseau(date: Date, fuseau: string): number {
  try {
    const parties = new Intl.DateTimeFormat("fr-CA", {
      timeZone: fuseau || "Africa/Abidjan",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(date);
    const heure = Number(parties.find((p) => p.type === "hour")?.value ?? 0);
    const minute = Number(parties.find((p) => p.type === "minute")?.value ?? 0);
    return heure * 60 + minute;
  } catch {
    return date.getUTCHours() * 60 + date.getUTCMinutes();
  }
}

export function sauvegardeAutomatiqueDue(entree: {
  frequence: string;
  heure: string;
  fuseau: string;
  derniere: Date | null;
  maintenant: Date;
}): boolean {
  if (entree.frequence !== "quotidienne" && entree.frequence !== "hebdomadaire") return false;
  const periodeMs =
    entree.frequence === "quotidienne"
      ? 23 * 3600 * 1000
      : 6 * 24 * 3600 * 1000 + 20 * 3600 * 1000;
  const ageMs = entree.derniere
    ? entree.maintenant.getTime() - entree.derniere.getTime()
    : Number.POSITIVE_INFINITY;
  if (ageMs <= periodeMs) return false;
  if (ageMs > periodeMs + 24 * 3600 * 1000) return true;
  const [h, m] = entree.heure.split(":").map(Number);
  const voulues = (Number.isFinite(h) ? h : 6) * 60 + (Number.isFinite(m) ? m : 0);
  return minutesLocalesFuseau(entree.maintenant, entree.fuseau) >= voulues;
}

async function verifierSauvegardesAuto(db: Pool): Promise<void> {
  const { rows } = await db.query(
    `SELECT p.church_id, p.sauvegarde_frequence, p.sauvegarde_heure,
            p.sauvegarde_auto_derniere_at, c.fuseau_horaire
       FROM eglise_parametres p
       JOIN churches c ON c.id = p.church_id
      WHERE p.sauvegarde_frequence IN ('quotidienne', 'hebdomadaire')`,
  );
  const maintenant = new Date();
  for (const p of rows) {
    const frequence = String(p.sauvegarde_frequence);
    const periodeMs =
      frequence === "quotidienne"
        ? 23 * 3600 * 1000
        : 6 * 24 * 3600 * 1000 + 20 * 3600 * 1000;
    const due = sauvegardeAutomatiqueDue({
      frequence,
      heure: String(p.sauvegarde_heure),
      fuseau: String(p.fuseau_horaire ?? "Africa/Abidjan"),
      derniere: p.sauvegarde_auto_derniere_at
        ? new Date(p.sauvegarde_auto_derniere_at as Date)
        : null,
      maintenant,
    });
    if (!due) continue;
    // Réclamation atomique, une instance seulement. Échec réessayable
    // après quinze minutes, succès bloque toute la période.
    const claim = await db.query(
      `UPDATE eglise_parametres
          SET sauvegarde_auto_tentative_at = now(),
              sauvegarde_auto_statut = 'en_cours',
              sauvegarde_auto_erreur = NULL
        WHERE church_id = $1
          AND sauvegarde_frequence = $2
          AND (sauvegarde_auto_derniere_at IS NULL
               OR sauvegarde_auto_derniere_at <= now() - ($3::bigint * interval '1 millisecond'))
          AND (sauvegarde_auto_tentative_at IS NULL
               OR sauvegarde_auto_tentative_at <= now() - interval '15 minutes'
               OR sauvegarde_auto_statut = 'reussie')
        RETURNING sauvegarde_auto_tentative_at`,
      [p.church_id, frequence, periodeMs],
    );
    if (claim.rows.length === 0) continue;
    try {
      const svg = await creerSauvegarde(db, p.church_id as string, null);
      await db.query(
        `UPDATE eglise_parametres
            SET sauvegarde_auto_derniere_at = now(),
                sauvegarde_auto_statut = 'reussie',
                sauvegarde_auto_erreur = NULL
          WHERE church_id = $1`,
        [p.church_id],
      );
      await db.query(
        `INSERT INTO notifications (church_id, canal, titre, message, statut)
         VALUES ($1, 'push', 'Sauvegarde automatique', $2, 'en_attente')`,
        [
          p.church_id,
          `Sauvegarde automatique terminée (${svg.nb_tables} tables, ${svg.taille_octets} octets).`,
        ],
      );
      await auditLog(db, {
        churchId: p.church_id as string,
        userId: null,
        action: "sauvegarde.auto",
        details: { sauvegarde_id: svg.id },
      });
      try {
        await envoyerSauvegardeSurDrive(db, p.church_id as string, svg.id as string, {
          automatique: true,
        });
      } catch {
        // Statut Drive marqué par envoyerSauvegardeSurDrive.
        // Sauvegarde locale gardée, autres églises continuent.
      }
    } catch (e) {
      await db.query(
        `UPDATE eglise_parametres
            SET sauvegarde_auto_statut = 'echouee',
                sauvegarde_auto_erreur = $2
          WHERE church_id = $1`,
        [p.church_id, "Sauvegarde automatique échouée. Réessayez depuis Sauvegarde."],
      ).catch(() => undefined);
      void e;
    }
  }
}

/**
 * Purge des groupes expirés (tranche T1, maquette admin ESC) : un
 * groupe temporaire dont la date de fin est passée est supprimé avec
 * ses messages (suppression en cascade par les clés étrangères de
 * `messages` et `conversation_participants`), ainsi que ses pièces
 * jointes. Appelée par le balayage horaire, jamais lors d'une
 * lecture : la lecture masque seulement (filtre `date_fin`).
 */
async function purgerGroupesExpires(db: Pool): Promise<void> {
  try {
    await db.query(
      `DELETE FROM conversations
        WHERE duree_type = 'temporaire'
          AND date_fin IS NOT NULL AND date_fin <= now()`,
    );
  } catch {
    // Une purge en échec ne bloque pas la sauvegarde auto.
  }
}

function demarrerPlanificateurSauvegarde(db: Pool): void {
  if (planificateurDemarre) return;
  planificateurDemarre = true;
  if (process.env.SAUVEGARDE_AUTO === "off") return;
  const verifier = () => {
    // Démarrage immédiat : base pas encore migrée ou indisponible ne
    // doit jamais faire tomber l'API. Nouvel essai dans quinze minutes.
    void verifierSauvegardesAuto(db).catch(() => undefined);
    void purgerGroupesExpires(db).catch(() => undefined);
  };
  verifier();
  const timer = setInterval(verifier, 15 * 60 * 1000);
  timer.unref();
}

// -- Rejeu hors ligne ----------------------------------------------------------
//
// Lot 5 bureau : POST /file-hors-ligne exécute immédiatement, dans une
// transaction, et marque l'action rejouee dans la même transaction.
// Même cle_client déjà rejouee : succès sans réappliquer. Échec ou
// conflit : action echouee gardée avec la charge reçue, réponse 409
// exploitable, nouvel essai même cle_client avec charge mise à jour
// possible. Conflit de modification : charge.avant non vide et état
// serveur différent de avant et de apres. Jamais d'écrasement, sauf
// charge._resolution = "local" (force le conflit avant/apres seulement,
// jamais les rôles, la validation ni les machines à états finances).
// Périmètre : église de la session toujours, charge.eglise_id différent
// refusé. Rôles bureau seulement : finances admin/trésorier, autres
// admin/responsable_culte.

export const TYPES_REJEU_HORS_LIGNE = [
  "bureau.membre.creer",
  "bureau.membre.modifier",
  "bureau.membre.statut",
  "bureau.groupe.departement",
  "bureau.groupe.famille",
  "bureau.groupe.cellule",
  "bureau.groupe.affectation",
  "bureau.culte.creer",
  "bureau.culte.modifier",
  "presence.pointer",
  "bureau.presence.retirer",
  "bureau.visiteur.creer",
  "bureau.visiteur.modifier",
  "bureau.visiteur.membre",
  "contribution.creer",
  "bureau.depense.creer",
  "bureau.contribution.statut",
  "bureau.depense.statut",
  "bureau.caisse.mouvement",
  "centre_accueil.creer",
  "centre_accueil.maj",
] as const;
export type TypeRejeuHorsLigne = (typeof TYPES_REJEU_HORS_LIGNE)[number];

const TYPES_FINANCES_REJEU = new Set<string>([
  "contribution.creer",
  "bureau.depense.creer",
  "bureau.contribution.statut",
  "bureau.depense.statut",
  "bureau.caisse.mouvement",
]);

/** Rôles bureau autorisés pour un type d'action. Type inconnu : aucun. */
export function rolesRejeuHorsLigne(typeAction: string): string[] {
  if (!(TYPES_REJEU_HORS_LIGNE as readonly string[]).includes(typeAction)) {
    return [];
  }
  if (typeAction.startsWith("centre_accueil.")) {
    return ["super_admin", "admin_eglise", "responsable_culte", "accueil_culte", "regie_culte"];
  }
  return TYPES_FINANCES_REJEU.has(typeAction)
    ? ["admin_eglise", "tresorier"]
    : ["admin_eglise", "responsable_culte"];
}

type ChargeRejeu = Record<string, any>;

class ErreurRejeuDetails extends ErreurMetier {
  readonly details: unknown;
  constructor(code: string, message: string, details: unknown, statut = 409) {
    super(code, message, statut);
    this.details = details;
  }
}

function normaliserEtatRejeu(valeur: unknown): string {
  return String(valeur ?? "").trim().replace(/\s+/g, " ");
}

/**
 * Conflit avant/apres, fonction pure. Vrai seulement si avant est non
 * vide, sans résolution locale, et si aucun état serveur connu ne vaut
 * avant (rien n'a bougé) ni apres (déjà appliqué).
 */
export function conflitRejeuHorsLigne(
  avant: unknown,
  apres: unknown,
  etatsServeur: readonly string[],
  resolution?: unknown,
): boolean {
  const avantNorm = normaliserEtatRejeu(avant);
  if (avantNorm === "" || resolution === "local") return false;
  const apresNorm = normaliserEtatRejeu(apres);
  return !etatsServeur.some((etat) => {
    const etatNorm = normaliserEtatRejeu(etat);
    return etatNorm === avantNorm || etatNorm === apresNorm;
  });
}

function verifierConflitRejeu(
  data: ChargeRejeu,
  etatsServeur: string[],
  libelle: string,
): void {
  if (
    conflitRejeuHorsLigne(data.avant, data.apres, etatsServeur, data._resolution)
  ) {
    throw new ErreurRejeuDetails(
      "conflit_synchro",
      `Conflit de modification (${libelle}). Serveur : ${etatsServeur[0] ?? ""}. Local : ${data.apres}. Rien n'a été écrasé.`,
      {
        avant: data.avant,
        apres: data.apres,
        serveur: etatsServeur[0] ?? "",
        etats_serveur: etatsServeur,
        resolution_possible: true,
      },
    );
  }
}

// -- Validation stricte des charges -------------------------------------------

const metaTexte = (max: number) =>
  z
    .string()
    .max(max)
    .nullable()
    .optional()
    .transform((v) => v ?? "");
const texteVideNull = (max: number) =>
  z
    .string()
    .max(max)
    .nullable()
    .optional()
    .transform((v) => (v == null || v.trim() === "" ? null : v));
const texteMinVideNull = (min: number, max: number) =>
  z
    .string()
    .max(max)
    .nullable()
    .optional()
    .refine((v) => v == null || v.trim() === "" || v.trim().length >= min, {
      message: `Texte de ${min} caractères minimum, ou vide.`,
    })
    .transform((v) => (v == null || v.trim() === "" ? null : v));
const uuidVideNull = z
  .string()
  .max(36)
  .nullable()
  .optional()
  .refine((v) => v == null || v === "" || uuid.safeParse(v).success, {
    message: "Identifiant invalide.",
  })
  .transform((v) => (v ? v : null));
const dateVideNull = z
  .string()
  .max(10)
  .nullable()
  .optional()
  .refine(
    (v) =>
      v == null ||
      v === "" ||
      (/^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v))),
    { message: "Date au format AAAA-MM-JJ." },
  )
  .transform((v) => (v ? v : null));
const telephoneVideNull = z
  .string()
  .max(30)
  .nullable()
  .optional()
  .refine((v) => v == null || v.trim() === "" || v.trim().length >= 8, {
    message: "Téléphone de 8 caractères minimum, ou vide.",
  })
  .transform((v) => (v == null || v.trim() === "" ? null : v));
const emailVideNull = z
  .string()
  .max(254)
  .nullable()
  .optional()
  .refine(
    (v) => v == null || v.trim() === "" || z.string().email().safeParse(v.trim()).success,
    { message: "E-mail invalide." },
  )
  .transform((v) => (v == null || v.trim() === "" ? null : v.trim()));
const montantRejeu = z.number().int().positive().max(100_000_000);

const metaCharge = {
  avant: metaTexte(1000),
  apres: metaTexte(1000),
  motif: metaTexte(500),
  auteur: metaTexte(200),
  eglise_id: uuidVideNull,
  _resolution: z.enum(["local"]).optional(),
};

const membreCharge = {
  nom: z.string().trim().min(2).max(200),
  telephone: telephoneVideNull,
  email: emailVideNull,
  departement: texteMinVideNull(2, 120),
  fonction: texteMinVideNull(2, 120),
  cellule: texteMinVideNull(2, 120),
  statut: z.enum(["actif", "nouveau_converti", "inactif"]).default("actif"),
  ...metaCharge,
};
const groupeCharge = {
  id: uuidVideNull,
  nom: z.string().trim().min(2).max(200),
  detail: z.string().max(500).nullable().optional(),
  responsable_id: uuidVideNull,
  effacer: z.boolean().default(false),
  ...metaCharge,
};
const culteCharge = {
  titre: z.string().trim().min(2).max(200),
  debut: z.string().min(10).max(40),
  fin: z.string().min(10).max(40),
  lieu: texteVideNull(200),
  dirigeant: texteVideNull(200),
  orateur: texteVideNull(200).optional(),
  theme: texteVideNull(300).optional(),
  ...metaCharge,
};
const visiteurCharge = {
  nom: z.string().trim().min(2).max(200),
  telephone: texteVideNull(30),
  habitation: texteVideNull(300),
  salue: z.boolean().default(false),
  suivi: z.enum(["aucun", "appel", "message", "visite"]).default("aucun"),
  responsable_id: uuidVideNull,
  culte_id: uuidVideNull,
  ...metaCharge,
};

const schemasChargeRejeu: Record<TypeRejeuHorsLigne, z.ZodTypeAny> = {
  "bureau.membre.creer": z
    .object({ id: uuidVideNull.refine((v) => v === null), ...membreCharge })
    .strict(),
  "bureau.membre.modifier": z.object({ id: uuid, ...membreCharge }).strict(),
  "bureau.membre.statut": z
    .object({ id: uuid, statut: z.string().trim().min(2).max(120), ...metaCharge })
    .strict(),
  "bureau.groupe.departement": z.object(groupeCharge).strict(),
  "bureau.groupe.famille": z.object(groupeCharge).strict(),
  "bureau.groupe.cellule": z.object(groupeCharge).strict(),
  "bureau.groupe.affectation": z
    .object({
      type: z.enum(["departement", "famille", "cellule"]),
      membre_id: uuid,
      groupe_id: uuid,
      affectation_id: uuidVideNull,
      ...metaCharge,
    })
    .strict(),
  "bureau.culte.creer": z
    .object({ id: uuidVideNull.refine((v) => v === null), ...culteCharge })
    .strict(),
  "bureau.culte.modifier": z.object({ id: uuid, ...culteCharge }).strict(),
  "presence.pointer": z
    .object({
      culte_id: uuidVideNull,
      event_id: uuidVideNull.optional(),
      member_id: uuidVideNull,
      matricule: texteVideNull(200),
      statut: z.enum(["present", "absent", "excuse"]).default("present"),
      mode: z.enum(["manuel", "liste", "scan_qr"]).default("manuel"),
      ...metaCharge,
    })
    .strict(),
  "bureau.presence.retirer": z.object({ id: uuid, ...metaCharge }).strict(),
  "bureau.visiteur.creer": z
    .object({ id: uuidVideNull.refine((v) => v === null), ...visiteurCharge })
    .strict(),
  "bureau.visiteur.modifier": z.object({ id: uuid, ...visiteurCharge }).strict(),
  "bureau.visiteur.membre": z
    .object({ visiteur_id: uuid, accord: z.literal(true), ...metaCharge })
    .strict(),
  "contribution.creer": z
    .object({
      type: z.enum([
        "dime",
        "offrande",
        "don",
        "depense",
        "cotisation",
        "engagement",
        "appel_fonds",
        "don_nature",
      ]),
      amount_fcfa: montantRejeu,
      payment_method: z.enum([
        "wave",
        "orange_money",
        "mtn_momo",
        "especes",
        "virement",
        "cheque",
        "en_nature",
        "mobile_money",
      ]),
      payment_ref: texteVideNull(120),
      member_id: uuidVideNull,
      campagne_id: uuidVideNull,
      note: texteVideNull(500),
      date_contribution: dateVideNull,
      lieu_collecte: z
        .enum(["culte", "cellule", "campagne", "bureau", "autre"])
        .nullable()
        .optional()
        .transform((v) => v ?? null),
      lieu_collecte_id: uuidVideNull.optional(),
      ...metaCharge,
    })
    .strict(),
  "bureau.depense.creer": z
    .object({
      montant_fcfa: montantRejeu,
      mode_paiement: z
        .enum(["especes", "wave", "orange_money", "mtn_money", "mtn_momo", "virement", "cheque"])
        .nullable()
        .optional()
        .transform((v) => (v === "mtn_momo" ? "mtn_money" : (v ?? null))),
      justificatif_ref: texteVideNull(120),
      date_depense: dateVideNull,
      fournisseur_beneficiaire: texteVideNull(200),
      poste_id: uuidVideNull.optional(),
      departement_id: uuidVideNull.optional(),
      responsable_depense: texteVideNull(200).optional(),
      responsable_autorisation: texteVideNull(200).optional(),
      devise: z.string().trim().min(2).max(10).nullable().optional(),
      ...metaCharge,
    })
    .strict(),
  "bureau.contribution.statut": z
    .object({ id: uuid, statut: z.enum(["confirme", "annule"]), ...metaCharge })
    .strict(),
  "bureau.depense.statut": z
    .object({
      id: uuid,
      statut: z.enum(["validee_tresorier", "validee_pasteur", "payee", "refusee"]),
      ...metaCharge,
    })
    .strict(),
  "bureau.caisse.mouvement": z
    .object({
      type: z.enum(["entree", "sortie"]),
      montant_fcfa: montantRejeu,
      reference: texteVideNull(120),
      canal: z
        .enum(["wave", "orange_money", "mtn_momo", "especes", "virement", "cheque"])
        .nullable()
        .optional()
        .transform((v) => v ?? null),
      ...metaCharge,
    })
    .strict(),
  "centre_accueil.creer": z
    .object({
      type: z.enum([
        "temoignage",
        "nouvelle_personne",
        "priere",
        "assistance",
        "urgence_discrete",
      ]),
      nom: z.string().trim().min(2).max(120),
      source: z.enum(["main_levee", "qr_television", "accueil"]).default("accueil"),
      motif_demande: texteVideNull(500),
      afficher_nom_tv: z.boolean().default(false),
      partager_contact: z.boolean().default(false),
      telephone: texteVideNull(30),
      culte_id: uuidVideNull,
      temoignage_id: uuidVideNull.optional(),
      client_uuid: z.string().trim().min(8).max(120).nullable().optional(),
      ...metaCharge,
    })
    .strict(),
  "centre_accueil.maj": z
    .object({
      id: uuid,
      statut: z
        .enum(["en_attente", "validee", "en_cours", "terminee", "reportee", "ecartee"])
        .optional(),
      afficher_nom_tv: z.boolean().optional(),
      monter: z.boolean().optional(),
      saluee: z.boolean().optional(),
      message_envoye: z.boolean().optional(),
      appel_fait: z.boolean().optional(),
      ...metaCharge,
    })
    .strict(),
};

/**
 * Motif dépense : la charge bureau écrase motif par le motif de
 * journalisation, souvent vide. Le libellé reste dans apres
 * (« motif · montant · canal »), on le récupère sans l'inventer.
 */
export function motifDepenseRejeu(charge: ChargeRejeu): string {
  const motif = String(charge.motif ?? "").trim();
  if (motif !== "") return motif;
  const apres = String(charge.apres ?? "").trim();
  const suffixe = new RegExp(
    `\\s*·\\s*${charge.montant_fcfa}\\s*·.*$`,
  );
  const recupere = apres.replace(suffixe, "").trim();
  return recupere === apres && apres.includes(" · ")
    ? apres.split(" · ")[0].trim()
    : recupere;
}

export type ValidationChargeRejeu =
  | { ok: true; data: ChargeRejeu }
  | { ok: false; message: string; details: string[] };

/** Validation zod stricte d'une charge, fonction pure. */
export function validerChargeRejeuHorsLigne(
  typeAction: string,
  charge: unknown,
): ValidationChargeRejeu {
  const schema = schemasChargeRejeu[typeAction as TypeRejeuHorsLigne];
  if (!schema) {
    return { ok: false, message: "Type d'action inconnu.", details: [typeAction] };
  }
  if (charge === null || typeof charge !== "object" || Array.isArray(charge)) {
    return { ok: false, message: "Charge invalide.", details: ["charge"] };
  }
  const parsed = schema.safeParse(charge);
  if (!parsed.success) {
    return {
      ok: false,
      message: "Charge invalide pour ce type d'action.",
      details: parsed.error.issues.map(
        (i) => `${i.path.join(".") || "charge"} : ${i.message}`,
      ),
    };
  }
  const data = parsed.data as ChargeRejeu;
  if (typeAction === "bureau.culte.creer" || typeAction === "bureau.culte.modifier") {
    const debut = Date.parse(data.debut);
    const fin = Date.parse(data.fin);
    if (Number.isNaN(debut) || Number.isNaN(fin) || fin <= debut) {
      return {
        ok: false,
        message: "L'heure de fin du culte doit être après le début.",
        details: ["debut", "fin"],
      };
    }
  }
  if (typeAction === "presence.pointer") {
    if (!data.member_id && !data.matricule) {
      return { ok: false, message: "Matricule ou membre requis.", details: ["member_id"] };
    }
    if (!data.culte_id && !data.event_id) {
      return { ok: false, message: "Culte ou événement requis.", details: ["culte_id"] };
    }
    if (data.culte_id && data.event_id) {
      return {
        ok: false,
        message: "Un seul pointage à la fois : culte ou événement, pas les deux.",
        details: ["culte_id", "event_id"],
      };
    }
  }
  if (typeAction === "bureau.depense.creer") {
    data.motif = motifDepenseRejeu(data);
    if (data.motif.length < 2) {
      return {
        ok: false,
        message: "Motif de dépense manquant. Corrigez la charge puis réessayez avec la même clé.",
        details: ["motif"],
      };
    }
  }
  if (typeAction === "bureau.caisse.mouvement" && String(data.motif).trim().length < 2) {
    // Même écrasement côté bureau, sans libellé récupérable dans apres
    // (« type · montant »). Libellé générique assumé, montant et
    // référence gardés, auteur journalisé dans l'audit.
    data.motif = `Mouvement de caisse ${data.type} (hors ligne)`;
  }
  return { ok: true, data };
}

// -- Exécution métier, dans la transaction du rejeu ----------------------------

interface ContexteRejeu {
  churchId: string;
  userId: string;
  role: string;
  typeAction: string;
  cleClient: string;
  data: ChargeRejeu;
}

async function auditRejeu(
  client: PoolClient,
  ctx: ContexteRejeu,
  action: string,
  details: Record<string, unknown>,
): Promise<void> {
  await auditLog(client, {
    churchId: ctx.churchId,
    userId: ctx.userId,
    action,
    details: {
      ...details,
      hors_ligne: {
        cle_client: ctx.cleClient,
        type_action: ctx.typeAction,
        avant: ctx.data.avant,
        apres: ctx.data.apres,
        motif: ctx.data.motif,
        auteur: ctx.data.auteur,
        resolution: ctx.data._resolution ?? null,
      },
    },
  });
}

async function exigerMembreRejeu(
  client: PoolClient,
  churchId: string,
  membreId: string,
  libelle = "Ce membre n'appartient pas à votre église.",
): Promise<Record<string, unknown>> {
  const { rows } = await client.query(
    `SELECT id, full_name FROM members WHERE id = $1 AND church_id = $2`,
    [membreId, churchId],
  );
  if (rows.length === 0) throw new ErreurMetier("invalid_reference", libelle, 409);
  return rows[0];
}

async function exigerLigneRejeu(
  client: PoolClient,
  table: string,
  churchId: string,
  id: string,
  message: string,
): Promise<void> {
  const { rows } = await client.query(
    `SELECT 1 FROM ${table} WHERE id = $1 AND church_id = $2`,
    [id, churchId],
  );
  if (rows.length === 0) throw new ErreurMetier("invalid_reference", message, 409);
}

async function creerMembreRejeu(
  client: PoolClient,
  ctx: ContexteRejeu,
  valeurs: {
    nom: string;
    telephone: string | null;
    email: string | null;
    departement: string | null;
    fonction: string | null;
    cellule: string | null;
    statut: string;
  },
): Promise<Record<string, unknown>> {
  let derniereErreur: unknown = null;
  for (let essai = 0; essai < 3; essai += 1) {
    await client.query("SAVEPOINT rejeu_membre");
    try {
      const matricule = await generateMatricule(client, valeurs.nom, null, null);
      const { rows } = await client.query(
        `INSERT INTO members
           (church_id, matricule, full_name, phone, email, department, fonction, cell_group, status)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
         RETURNING id, church_id, matricule, full_name, phone, email,
                   department, fonction, cell_group, status, created_at`,
        [
          ctx.churchId,
          matricule,
          valeurs.nom,
          valeurs.telephone,
          valeurs.email,
          valeurs.departement,
          valeurs.fonction,
          valeurs.cellule,
          valeurs.statut,
        ],
      );
      await client.query("RELEASE SAVEPOINT rejeu_membre");
      await auditRejeu(client, ctx, "membre.cree", {
        membre_id: rows[0].id,
        matricule,
        nom: valeurs.nom,
      });
      return rows[0];
    } catch (e) {
      await client.query("ROLLBACK TO SAVEPOINT rejeu_membre");
      await client.query("RELEASE SAVEPOINT rejeu_membre");
      derniereErreur = e;
      if ((e as { code?: string }).code !== "23505") throw e;
    }
  }
  throw derniereErreur ?? new Error("Création du membre impossible.");
}

function libelleStatutMembre(statut: unknown): string {
  switch (statut) {
    case "actif":
      return "Actif";
    case "nouveau_converti":
      return "Nouveau converti";
    case "inactif":
      return "Inactif";
    case "ancien":
      return "Ancien";
    default:
      return String(statut ?? "");
  }
}

const GROUPES_REJEU: Record<
  string,
  { table: string; detail: string; responsable: string; audit: string; detailMax: number }
> = {
  departement: {
    table: "departements",
    detail: "description",
    responsable: "responsable_member_id",
    audit: "departement",
    detailMax: 500,
  },
  famille: {
    table: "familles",
    detail: "adresse",
    responsable: "chef_famille_id",
    audit: "famille",
    detailMax: 300,
  },
  cellule: {
    table: "cellules",
    detail: "quartier",
    responsable: "responsable_member_id",
    audit: "cellule",
    detailMax: 120,
  },
};

const AFFECTATIONS_REJEU: Record<
  string,
  { table: string; colonneGroupe: string; tableGroupe: string; audit: string }
> = {
  departement: {
    table: "membre_departements",
    colonneGroupe: "departement_id",
    tableGroupe: "departements",
    audit: "membre_departement",
  },
  famille: {
    table: "membre_familles",
    colonneGroupe: "famille_id",
    tableGroupe: "familles",
    audit: "membre_famille",
  },
  cellule: {
    table: "membre_cellules",
    colonneGroupe: "cellule_id",
    tableGroupe: "cellules",
    audit: "membre_cellule",
  },
};

function variantesDateRejeu(valeur: unknown): string[] {
  if (valeur == null || valeur === "") return [""];
  const date = valeur instanceof Date ? valeur : new Date(String(valeur));
  if (Number.isNaN(date.getTime())) return [String(valeur)];
  const iso = date.toISOString();
  return [iso, iso.replace(/\.000Z$/, "Z"), iso.slice(0, 19), iso.slice(0, 16)];
}

async function executerChargeRejeu(
  client: PoolClient,
  ctx: ContexteRejeu,
): Promise<unknown> {
  const { data } = ctx;
  const churchId = ctx.churchId;
  switch (ctx.typeAction) {
    case "bureau.membre.creer":
      return creerMembreRejeu(client, ctx, {
        nom: data.nom,
        telephone: data.telephone,
        email: data.email,
        departement: data.departement,
        fonction: data.fonction,
        cellule: data.cellule,
        statut: data.statut,
      });

    case "bureau.membre.modifier": {
      const { rows: avantRows } = await client.query(
        `SELECT id, full_name, phone, email, department, fonction, cell_group, status
           FROM members WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.id, churchId],
      );
      if (avantRows.length === 0) {
        throw new ErreurMetier("not_found", "Membre introuvable dans votre église.", 409);
      }
      const avant = avantRows[0];
      verifierConflitRejeu(
        data,
        [
          `${avant.full_name} · ${avant.department ?? ""} · ${avant.fonction ?? ""}`,
          `${avant.full_name} · ${avant.department ?? ""} · ${avant.fonction ?? ""} · ${avant.status}`,
          `${avant.full_name} · ${avant.department ?? ""} · ${avant.fonction ?? ""} · ${libelleStatutMembre(avant.status)}`,
        ],
        "membre",
      );
      const { rows } = await client.query(
        `UPDATE members
            SET full_name = $3, phone = $4, email = $5, department = $6,
                fonction = $7, cell_group = $8, status = $9, updated_at = now()
          WHERE id = $1 AND church_id = $2
          RETURNING id, church_id, matricule, full_name, phone, email,
                    department, fonction, cell_group, status, created_at`,
        [
          data.id,
          churchId,
          data.nom,
          data.telephone,
          data.email,
          data.departement,
          data.fonction,
          data.cellule,
          data.statut,
        ],
      );
      await auditRejeu(client, ctx, "membre.modifie", {
        membre_id: data.id,
        avant,
        apres: {
          full_name: data.nom,
          phone: data.telephone,
          email: data.email,
          department: data.departement,
          fonction: data.fonction,
          cell_group: data.cellule,
          status: data.statut,
        },
      });
      return rows[0];
    }

    case "bureau.membre.statut": {
      const { rows } = await client.query(
        `SELECT m.id, m.status,
                (SELECT ms.statut FROM membre_statuts ms
                  WHERE ms.member_id = m.id AND ms.church_id = $2
                  ORDER BY ms.created_at DESC, ms.id DESC LIMIT 1) AS statut_riche
           FROM members m WHERE m.id = $1 AND m.church_id = $2
           FOR UPDATE OF m`,
        [data.id, churchId],
      );
      if (rows.length === 0) {
        throw new ErreurMetier("not_found", "Membre introuvable dans votre église.", 409);
      }
      const membre = rows[0];
      if (membre.statut_riche === data.statut) {
        return {
          membre_id: data.id,
          statut: data.statut,
          statut_simple: membre.status,
          deja: true,
        };
      }
      verifierConflitRejeu(
        data,
        [
          String(membre.statut_riche ?? ""),
          String(membre.status ?? ""),
          libelleStatutMembre(membre.statut_riche),
          libelleStatutMembre(membre.status),
        ].filter((e) => e !== ""),
        "statut membre",
      );
      const autorises = await statutsRichesAutorises(client as unknown as Pool, churchId);
      if (!autorises.includes(data.statut)) {
        throw new ErreurMetier(
          "invalid_input",
          "Statut non configuré pour cette église.",
          409,
        );
      }
      const simple =
        data.statut === "nouveau_converti"
          ? "nouveau_converti"
          : ["suspendu", "parti", "ancien"].includes(data.statut)
            ? "inactif"
            : "actif";
      await client.query(
        `INSERT INTO membre_statuts (church_id, member_id, statut, ancien_statut, motif, change_par)
         VALUES ($1, $2, $3, $4, $5, $6)`,
        [churchId, data.id, data.statut, membre.status, data.motif || null, ctx.userId],
      );
      await client.query(
        `UPDATE members SET status = $3, updated_at = now()
          WHERE id = $1 AND church_id = $2`,
        [data.id, churchId, simple],
      );
      await auditRejeu(client, ctx, "membre.statut_change", {
        membre_id: data.id,
        statut: data.statut,
      });
      return { membre_id: data.id, statut: data.statut, statut_simple: simple };
    }

    case "bureau.groupe.departement":
    case "bureau.groupe.famille":
    case "bureau.groupe.cellule": {
      const typeGroupe = ctx.typeAction.split(".")[2];
      const config = GROUPES_REJEU[typeGroupe];
      if (typeof data.detail === "string" && data.detail.length > config.detailMax) {
        throw new ErreurMetier(
          "invalid_input",
          `Détail trop long pour ce groupe (${config.detailMax} caractères maximum).`,
          409,
        );
      }
      if (data.responsable_id) {
        await exigerMembreRejeu(
          client,
          churchId,
          data.responsable_id,
          "Le responsable n'appartient pas à votre église.",
        );
      }
      const detail =
        data.detail === undefined || data.detail === null || String(data.detail).trim() === ""
          ? null
          : data.detail;
      if (!data.id) {
        const { rows } = await client.query(
          `INSERT INTO ${config.table} (church_id, nom, ${config.detail}, ${config.responsable})
           VALUES ($1, $2, $3, $4) RETURNING *`,
          [churchId, data.nom, detail, data.effacer ? null : data.responsable_id],
        );
        await auditRejeu(client, ctx, `${config.audit}.cree`, { id: rows[0].id });
        return rows[0];
      }
      const { rows: avantRows } = await client.query(
        `SELECT g.*, r.full_name AS responsable_nom
           FROM ${config.table} g
           LEFT JOIN members r
             ON r.id = g.${config.responsable} AND r.church_id = g.church_id
          WHERE g.id = $1 AND g.church_id = $2
          FOR UPDATE OF g`,
        [data.id, churchId],
      );
      if (avantRows.length === 0) {
        throw new ErreurMetier("not_found", "Groupe introuvable dans votre église.", 409);
      }
      const avant = avantRows[0];
      verifierConflitRejeu(
        data,
        [
          `${avant.nom} · ${avant.responsable_nom ?? ""}`,
          `${avant.nom} · ${avant[config.responsable] ?? ""}`,
        ],
        "groupe",
      );
      const responsable = data.effacer
        ? null
        : (data.responsable_id ?? avant[config.responsable] ?? null);
      const detailFinal = data.detail === undefined ? avant[config.detail] : detail;
      const { rows } = await client.query(
        `UPDATE ${config.table}
            SET nom = $3, ${config.detail} = $4, ${config.responsable} = $5
          WHERE id = $1 AND church_id = $2 RETURNING *`,
        [data.id, churchId, data.nom, detailFinal, responsable],
      );
      await auditRejeu(client, ctx, `${config.audit}.modifie`, {
        id: data.id,
        avant: {
          nom: avant.nom,
          [config.detail]: avant[config.detail],
          [config.responsable]: avant[config.responsable],
        },
        apres: { nom: data.nom, [config.detail]: detailFinal, [config.responsable]: responsable },
      });
      return rows[0];
    }

    case "bureau.groupe.affectation": {
      const config = AFFECTATIONS_REJEU[data.type as string];
      await exigerMembreRejeu(client, churchId, data.membre_id);
      await exigerLigneRejeu(
        client,
        config.tableGroupe,
        churchId,
        data.groupe_id,
        "Groupe introuvable dans votre église.",
      );
      if (data.affectation_id) {
        const { rows } = await client.query(
          `SELECT * FROM ${config.table} WHERE id = $1 AND church_id = $2 FOR UPDATE`,
          [data.affectation_id, churchId],
        );
        if (rows.length === 0) {
          return { id: data.affectation_id, retiree: false, deja_retiree: true };
        }
        if (rows[0].member_id !== data.membre_id || rows[0][config.colonneGroupe] !== data.groupe_id) {
          throw new ErreurRejeuDetails(
            "conflit_synchro",
            "Cette affectation ne correspond plus au membre et au groupe de la charge. Rien n'a été retiré.",
            {
              serveur: `${rows[0].member_id} · ${rows[0][config.colonneGroupe]}`,
              resolution_possible: false,
            },
          );
        }
        await client.query(
          `DELETE FROM ${config.table} WHERE id = $1 AND church_id = $2`,
          [data.affectation_id, churchId],
        );
        await auditRejeu(client, ctx, `${config.audit}.supprime`, {
          id: data.affectation_id,
        });
        return { id: data.affectation_id, retiree: true };
      }
      const { rows: existantes } = await client.query(
        `SELECT * FROM ${config.table}
          WHERE church_id = $1 AND member_id = $2 AND ${config.colonneGroupe} = $3`,
        [churchId, data.membre_id, data.groupe_id],
      );
      if (existantes.length > 0) {
        if (existantes[0].statut === "terminee") {
          const { rows: reactivees } = await client.query(
            `UPDATE ${config.table} SET statut = 'active', date_fin = NULL
              WHERE id = $1 AND church_id = $2 RETURNING *`,
            [existantes[0].id, churchId],
          );
          await auditRejeu(client, ctx, `${config.audit}.cree`, {
            id: existantes[0].id,
            reactivee: true,
          });
          return { ...reactivees[0], reactivee: true };
        }
        return { ...existantes[0], deja: true };
      }
      const { rows } = await client.query(
        `INSERT INTO ${config.table} (church_id, member_id, ${config.colonneGroupe})
         VALUES ($1, $2, $3) RETURNING *`,
        [churchId, data.membre_id, data.groupe_id],
      );
      await auditRejeu(client, ctx, `${config.audit}.cree`, { id: rows[0].id });
      return rows[0];
    }

    case "bureau.culte.creer": {
      const { rows } = await client.query(
        `INSERT INTO cultes (church_id, titre, date_heure, date_heure_fin, lieu, dirigeant, orateur, theme)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING *`,
        [
          churchId,
          data.titre,
          data.debut,
          data.fin,
          data.lieu,
          data.dirigeant,
          data.orateur ?? null,
          data.theme ?? null,
        ],
      );
      await auditRejeu(client, ctx, "culte.cree", { id: rows[0].id });
      return rows[0];
    }

    case "bureau.culte.modifier": {
      const { rows: avantRows } = await client.query(
        `SELECT * FROM cultes WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.id, churchId],
      );
      if (avantRows.length === 0) {
        throw new ErreurMetier("not_found", "Culte introuvable dans votre église.", 409);
      }
      const avant = avantRows[0];
      const etats: string[] = [];
      for (const debut of variantesDateRejeu(avant.date_heure)) {
        for (const fin of variantesDateRejeu(avant.date_heure_fin)) {
          etats.push(`${debut} → ${fin} · ${avant.lieu ?? ""}`);
        }
      }
      verifierConflitRejeu(data, etats, "culte");
      const { rows } = await client.query(
        `UPDATE cultes
            SET titre = $3, date_heure = $4, date_heure_fin = $5, lieu = $6,
                dirigeant = $7, orateur = $8, theme = $9
          WHERE id = $1 AND church_id = $2 RETURNING *`,
        [
          data.id,
          churchId,
          data.titre,
          data.debut,
          data.fin,
          data.lieu,
          data.dirigeant,
          data.orateur === undefined ? avant.orateur : data.orateur,
          data.theme === undefined ? avant.theme : data.theme,
        ],
      );
      await auditRejeu(client, ctx, "culte.modifie", {
        id: data.id,
        avant: {
          titre: avant.titre,
          date_heure: avant.date_heure,
          date_heure_fin: avant.date_heure_fin,
          lieu: avant.lieu,
          dirigeant: avant.dirigeant,
        },
        apres: {
          titre: data.titre,
          date_heure: data.debut,
          date_heure_fin: data.fin,
          lieu: data.lieu,
          dirigeant: data.dirigeant,
        },
      });
      return rows[0];
    }

    case "presence.pointer": {
      // Déjà pointé : même statut, succès sans double pointage.
      // Statut différent : conflit, force locale met à jour.
      let membrePointe: string | null = data.member_id ?? null;
      if (!membrePointe && data.matricule) {
        try {
          const matricule = await matriculeDepuisQrCarte(
            client as unknown as Pool,
            churchId,
            data.matricule,
          );
          const { rows: membres } = await client.query(
            `SELECT id FROM members WHERE matricule = $1 AND church_id = $2`,
            [matricule, churchId],
          );
          membrePointe = membres[0]?.id ?? null;
        } catch {
          membrePointe = null; // pointerPresence donnera la vraie erreur.
        }
      }
      if (membrePointe) {
        const { rows: existantes } = await client.query(
          `SELECT * FROM presences
            WHERE church_id = $1 AND member_id = $2
              AND (($3::uuid IS NOT NULL AND culte_id = $3)
                OR ($4::uuid IS NOT NULL AND event_id = $4))
            FOR UPDATE`,
          [churchId, membrePointe, data.culte_id ?? null, data.event_id ?? null],
        );
        if (existantes.length > 0) {
          if (existantes[0].statut === data.statut) {
            return { ...existantes[0], deja: true };
          }
          if (data._resolution !== "local") {
            throw new ErreurRejeuDetails(
              "conflit_synchro",
              `Présence déjà pointée. Serveur : ${existantes[0].statut}. Local : ${data.statut}. Rien n'a été écrasé.`,
              {
                avant: data.avant,
                apres: data.statut,
                serveur: String(existantes[0].statut),
                resolution_possible: true,
              },
            );
          }
          const { rows: maj } = await client.query(
            `UPDATE presences SET statut = $3, mode = $4, pointe_par = $5
              WHERE id = $1 AND church_id = $2 RETURNING *`,
            [existantes[0].id, churchId, data.statut, data.mode, ctx.userId],
          );
          await auditRejeu(client, ctx, "presence.pointee", {
            membre_id: membrePointe,
            statut: data.statut,
            mode: data.mode,
            forcee: true,
          });
          return maj[0];
        }
      }
      return pointerPresence(client as unknown as Pool, churchId, ctx.userId, {
        culte_id: data.culte_id ?? undefined,
        event_id: data.event_id ?? undefined,
        member_id: data.member_id ?? undefined,
        matricule: data.matricule ?? undefined,
        statut: data.statut,
        mode: data.mode,
      });
    }

    case "bureau.presence.retirer": {
      const { rows } = await client.query(
        `DELETE FROM presences WHERE id = $1 AND church_id = $2 RETURNING id`,
        [data.id, churchId],
      );
      if (rows.length > 0) {
        await auditRejeu(client, ctx, "presence.supprime", { id: data.id });
      }
      return { id: data.id, retiree: rows.length > 0, deja_absente: rows.length === 0 };
    }

    case "bureau.visiteur.creer":
    case "bureau.visiteur.modifier": {
      if (data.responsable_id) {
        await exigerMembreRejeu(
          client,
          churchId,
          data.responsable_id,
          "Le responsable n'appartient pas à votre église.",
        );
      }
      if (data.culte_id) {
        await exigerLigneRejeu(
          client,
          "cultes",
          churchId,
          data.culte_id,
          "Culte introuvable dans votre église.",
        );
      }
      if (ctx.typeAction === "bureau.visiteur.creer") {
        const { rows } = await client.query(
          `INSERT INTO visiteurs
             (church_id, nom, telephone, lieu_habitation, salue, suivi, responsable_member_id, culte_id)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING *`,
          [
            churchId,
            data.nom,
            data.telephone,
            data.habitation,
            data.salue,
            data.suivi,
            data.responsable_id,
            data.culte_id,
          ],
        );
        await auditRejeu(client, ctx, "visiteur.cree", { id: rows[0].id });
        return rows[0];
      }
      const { rows: avantRows } = await client.query(
        `SELECT * FROM visiteurs WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.id, churchId],
      );
      if (avantRows.length === 0) {
        throw new ErreurMetier("not_found", "Visiteur introuvable dans votre église.", 409);
      }
      const avant = avantRows[0];
      verifierConflitRejeu(
        data,
        [`salué ${avant.salue === true} · suivi ${avant.suivi ?? "aucun"}`],
        "visiteur",
      );
      const { rows } = await client.query(
        `UPDATE visiteurs
            SET nom = $3, telephone = $4, lieu_habitation = $5, salue = $6,
                suivi = $7, responsable_member_id = $8, culte_id = $9
          WHERE id = $1 AND church_id = $2 RETURNING *`,
        [
          data.id,
          churchId,
          data.nom,
          data.telephone,
          data.habitation,
          data.salue,
          data.suivi,
          data.responsable_id,
          data.culte_id,
        ],
      );
      await auditRejeu(client, ctx, "visiteur.modifie", { id: data.id });
      return rows[0];
    }

    case "bureau.visiteur.membre": {
      const { rows: visiteurRows } = await client.query(
        `SELECT * FROM visiteurs WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.visiteur_id, churchId],
      );
      if (visiteurRows.length === 0) {
        throw new ErreurMetier("not_found", "Visiteur introuvable dans votre église.", 409);
      }
      const visiteur = visiteurRows[0];
      if (visiteur.statut === "devenu_membre") {
        throw new ErreurRejeuDetails(
          "conflit_synchro",
          "Ce visiteur est déjà devenu membre. Aucun second membre n'a été créé, même en résolution locale.",
          { serveur: String(visiteur.member_id ?? ""), resolution_possible: false },
        );
      }
      const membre = await creerMembreRejeu(client, ctx, {
        nom: visiteur.nom,
        telephone: visiteur.telephone ?? null,
        email: visiteur.email ?? null,
        departement: null,
        fonction: null,
        cellule: null,
        statut: "nouveau_converti",
      });
      const { rows } = await client.query(
        `UPDATE visiteurs SET statut = 'devenu_membre', member_id = $3
          WHERE id = $1 AND church_id = $2 RETURNING *`,
        [data.visiteur_id, churchId, membre.id],
      );
      await auditRejeu(client, ctx, "visiteur.devenu_membre", {
        visiteur_id: data.visiteur_id,
        member_id: membre.id,
      });
      return { ...rows[0], membre };
    }

    case "contribution.creer":
      return creerContribution(client as unknown as Pool, churchId, ctx.userId, {
        type: data.type,
        amount_fcfa: data.amount_fcfa,
        payment_method: data.payment_method,
        payment_ref: data.payment_ref ?? undefined,
        member_id: data.member_id ?? undefined,
        campagne_id: data.campagne_id ?? undefined,
        note: data.note ?? undefined,
        date_contribution: data.date_contribution ?? undefined,
        lieu_collecte: data.lieu_collecte ?? undefined,
        lieu_collecte_id: data.lieu_collecte_id ?? undefined,
      });

    case "bureau.depense.creer": {
      if (data.poste_id) {
        await exigerLigneRejeu(
          client,
          "postes_budgetaires",
          churchId,
          data.poste_id,
          "Poste budgétaire introuvable dans votre église.",
        );
      }
      if (data.departement_id) {
        await exigerLigneRejeu(
          client,
          "departements",
          churchId,
          data.departement_id,
          "Département introuvable dans votre église.",
        );
      }
      const dateDepense = data.date_depense ?? new Date().toISOString().slice(0, 10);
      const annee = Number(dateDepense.slice(0, 4));
      let derniereErreur: unknown = null;
      for (let essai = 0; essai < 3; essai += 1) {
        await client.query("SAVEPOINT rejeu_depense");
        try {
          const reference = await prochaineReferenceAutomatique(
            client, churchId, "depense", "DEP", "depenses", "reference", annee,
          );
          const { rows } = await client.query(
            `INSERT INTO depenses (church_id, poste_id, montant_fcfa, motif,
                justificatif_ref, statut, demande_par, date_depense, reference,
                departement_id, mode_paiement, fournisseur_beneficiaire,
                responsable_depense, responsable_autorisation, devise)
             VALUES ($1, $2, $3, $4, $5, 'soumise', $6, $7, $8, $9, $10, $11, $12, $13, $14)
             RETURNING *`,
            [
              churchId,
              data.poste_id ?? null,
              data.montant_fcfa,
              data.motif,
              data.justificatif_ref,
              ctx.userId,
              dateDepense,
              reference,
              data.departement_id ?? null,
              data.mode_paiement,
              data.fournisseur_beneficiaire,
              data.responsable_depense ?? null,
              data.responsable_autorisation ?? null,
              data.devise ?? "FCFA",
            ],
          );
          await client.query("RELEASE SAVEPOINT rejeu_depense");
          await auditRejeu(client, ctx, "depense.plan_comptable_creee", {
            depense_id: rows[0].id,
            reference,
          });
          return rows[0];
        } catch (e) {
          await client.query("ROLLBACK TO SAVEPOINT rejeu_depense");
          await client.query("RELEASE SAVEPOINT rejeu_depense");
          derniereErreur = e;
          if ((e as { code?: string }).code !== "23505") throw e;
        }
      }
      throw derniereErreur ?? new Error("Création de la dépense impossible.");
    }

    case "bureau.contribution.statut": {
      const { rows } = await client.query(
        `SELECT id, type, amount_fcfa, status FROM contributions
          WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.id, churchId],
      );
      if (rows.length === 0) {
        throw new ErreurMetier(
          "not_found",
          "Contribution introuvable dans votre église.",
          409,
        );
      }
      const contribution = rows[0];
      if (contribution.status === data.statut) {
        return { ...contribution, deja: true };
      }
      verifierConflitRejeu(data, [String(contribution.status)], "statut contribution");
      if (contribution.status !== "en_attente") {
        throw new ErreurRejeuDetails(
          "conflit_synchro",
          "Contribution déjà confirmée ou annulée. Son statut ne se renverse pas, même en résolution locale.",
          { serveur: String(contribution.status), resolution_possible: false },
        );
      }
      if (data.statut === "confirme") {
        if (ctx.role !== "admin_eglise") {
          throw new ErreurMetier(
            "forbidden",
            "Seul le pasteur (admin de l'église) valide une contribution. Action gardée en échec, un admin peut la rejouer avec la même clé.",
            409,
          );
        }
        const confirme = await confirmerContribution(client, churchId, data.id, {
          validePar: ctx.userId,
        });
        if (!confirme.ok) {
          throw new ErreurMetier(
            "conflit_synchro",
            "Contribution introuvable, ou déjà confirmée / annulée.",
            409,
          );
        }
        return confirme.contribution;
      }
      const { rows: annulees } = await client.query(
        `UPDATE contributions SET status = 'annule'
          WHERE id = $1 AND church_id = $2
          RETURNING id, type, amount_fcfa, status, recu_numero`,
        [data.id, churchId],
      );
      await auditRejeu(client, ctx, "contribution.annulee", {
        contribution_id: data.id,
        type: annulees[0].type,
        amount_fcfa: annulees[0].amount_fcfa,
      });
      return annulees[0];
    }

    case "bureau.depense.statut": {
      const transitions: Record<string, { from: string; roles: string[] }> = {
        validee_tresorier: { from: "soumise", roles: ["tresorier", "admin_eglise"] },
        validee_pasteur: { from: "validee_tresorier", roles: ["admin_eglise"] },
        payee: { from: "validee_pasteur", roles: ["tresorier", "admin_eglise"] },
        refusee: { from: "soumise", roles: ["tresorier", "admin_eglise"] },
      };
      const regle = transitions[data.statut as string];
      const { rows } = await client.query(
        `SELECT id, montant_fcfa, statut, motif, reference, mode_paiement
           FROM depenses WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [data.id, churchId],
      );
      if (rows.length === 0) {
        throw new ErreurMetier("not_found", "Dépense introuvable dans votre église.", 409);
      }
      const depense = rows[0];
      if (depense.statut === data.statut) return { ...depense, deja: true };
      verifierConflitRejeu(data, [String(depense.statut)], "statut dépense");
      if (depense.statut !== regle.from) {
        throw new ErreurRejeuDetails(
          "conflit_synchro",
          `Dépense à l'étape « ${depense.statut} », étape « ${regle.from} » requise avant « ${data.statut} ». Rien n'a été forcé.`,
          { serveur: String(depense.statut), resolution_possible: false },
        );
      }
      if (!regle.roles.includes(ctx.role)) {
        throw new ErreurMetier(
          "forbidden",
          `Cette étape exige le rôle ${regle.roles.join(" ou ")}. Action gardée en échec, un rôle autorisé peut la rejouer avec la même clé.`,
          409,
        );
      }
      const { rows: maj } = await client.query(
        `UPDATE depenses SET statut = $3, valide_par = $4
          WHERE id = $1 AND church_id = $2 AND statut = $5
          RETURNING id, montant_fcfa, statut, motif, reference, mode_paiement`,
        [data.id, churchId, data.statut, ctx.userId, regle.from],
      );
      if (data.statut === "payee") {
        const canal =
          maj[0].mode_paiement === "mtn_money" ? "mtn_momo" : maj[0].mode_paiement;
        await client.query(
          `INSERT INTO caisse_mouvements
             (church_id, type, montant_fcfa, motif, reference, source, source_id, canal)
           VALUES ($1, 'sortie', $2, $3, $4, 'depense', $5, $6)`,
          [
            churchId,
            maj[0].montant_fcfa,
            `Dépense payée — ${maj[0].motif}${maj[0].reference ? ` (${maj[0].reference})` : ""}`,
            maj[0].reference ?? null,
            maj[0].id,
            canal,
          ],
        );
      }
      await auditRejeu(client, ctx, `depense.${data.statut}`, {
        depense_id: data.id,
        montant_fcfa: maj[0].montant_fcfa,
      });
      return maj[0];
    }

    case "bureau.caisse.mouvement": {
      const reference = await prochaineReferenceAutomatique(
        client, churchId, "caisse", "CAI", "caisse_mouvements", "reference",
      );
      const { rows } = await client.query(
        `INSERT INTO caisse_mouvements (church_id, type, montant_fcfa, motif, reference, canal)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
        [churchId, data.type, data.montant_fcfa, data.motif, reference, data.canal],
      );
      await auditRejeu(client, ctx, "caisse.cree", { id: rows[0].id });
      return rows[0];
    }

    case "centre_accueil.creer": {
      const demande = await creerDemandeCentreAccueil(client, {
        churchId,
        userId: ctx.userId,
        role: ctx.role,
        data: {
          type: data.type,
          nom: data.nom,
          source: data.source,
          motif: data.motif_demande,
          afficher_nom_tv: data.afficher_nom_tv,
          partager_contact: data.partager_contact,
          telephone: data.telephone,
          culte_id: data.culte_id,
          temoignage_id: data.temoignage_id ?? null,
          client_uuid: data.client_uuid ?? ctx.cleClient,
        },
      });
      return formaterDemandeCentreAccueil(demande, ctx.role);
    }

    case "centre_accueil.maj": {
      const demande = await majDemandeCentreAccueil(client, {
        churchId,
        userId: ctx.userId,
        role: ctx.role,
        id: data.id,
        data: {
          statut: data.statut,
          afficher_nom_tv: data.afficher_nom_tv,
          monter: data.monter,
          saluee: data.saluee,
          message_envoye: data.message_envoye,
          appel_fait: data.appel_fait,
        },
      });
      if (!demande) {
        throw new ErreurMetier("not_found", "Demande Centre Accueil introuvable.", 409);
      }
      return formaterDemandeCentreAccueil(demande, ctx.role);
    }

    default:
      throw new ErreurMetier("invalid_input", "Type d'action inconnu.", 409);
  }
}

/** Erreur de rejeu exploitable, sans détail SQL interne. Fonction pure. */
export function erreurRejeuHorsLigne(e: unknown): {
  error: string;
  message: string;
  details?: unknown;
} {
  if (e instanceof ErreurMetier) {
    return {
      error: e.code,
      message: e.message,
      details: (e as ErreurRejeuDetails).details,
    };
  }
  const code = (e as { code?: string })?.code;
  if (code === "23505") {
    return {
      error: "duplicate",
      message:
        "Doublon refusé par le serveur. Corrigez la charge puis réessayez avec la même clé.",
    };
  }
  if (code === "23503" || code === "23514" || code === "22P02") {
    return {
      error: "invalid_reference",
      message:
        "Référence ou valeur refusée par le serveur. Corrigez la charge puis réessayez avec la même clé.",
    };
  }
  return {
    error: "echec_rejeu",
    message:
      "Échec du rejeu. Action gardée en échec, réessayez avec la même clé.",
  };
}

export interface ResultatRejeuStocke {
  ok: boolean;
  deja_rejouee?: boolean;
  action?: Record<string, unknown>;
  resultat?: unknown;
  error?: string;
  message?: string;
  details?: unknown;
}

/**
 * Exécute une action stockée, une seule fois. Transaction unique :
 * verrou de la ligne, écritures métier, audit, marque rejouee.
 * Échec : rollback métier, puis marque echouee avec la raison.
 */
export async function executerActionHorsLigneStockee(
  db: Pool,
  actionId: string,
  churchId: string,
  acteur: { userId: string; role: string },
): Promise<ResultatRejeuStocke> {
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    const { rows } = await client.query(
      `SELECT * FROM actions_hors_ligne
        WHERE id = $1 AND church_id = $2 FOR UPDATE`,
      [actionId, churchId],
    );
    if (rows.length === 0) {
      await client.query("ROLLBACK");
      return { ok: false, error: "not_found", message: "Action introuvable." };
    }
    const action = rows[0];
    if (action.statut === "rejouee") {
      await client.query("COMMIT");
      return { ok: true, deja_rejouee: true, action };
    }
    const typeAction = action.type_action as string;
    if (!rolesRejeuHorsLigne(typeAction).includes(acteur.role)) {
      throw new ErreurMetier(
        "forbidden",
        `Action non autorisée pour le rôle « ${acteur.role} ».`,
        409,
      );
    }
    const validation = validerChargeRejeuHorsLigne(typeAction, action.charge);
    if (!validation.ok) {
      throw new ErreurRejeuDetails("invalid_input", validation.message, {
        champs: validation.details,
        resolution_possible: true,
      });
    }
    const data = validation.data;
    if (data.eglise_id && data.eglise_id !== churchId) {
      throw new ErreurRejeuDetails(
        "eglise_differente",
        "Charge saisie pour une autre église que celle de la session. Rien n'a été appliqué.",
        { resolution_possible: true },
      );
    }
    const ctx: ContexteRejeu = {
      churchId,
      userId: acteur.userId,
      role: acteur.role,
      typeAction,
      cleClient: action.cle_client as string,
      data,
    };
    const resultat = await executerChargeRejeu(client, ctx);
    const { rows: maj } = await client.query(
      `UPDATE actions_hors_ligne
          SET statut = 'rejouee', rejoue_at = now(), erreur = NULL
        WHERE id = $1 AND church_id = $2 RETURNING *`,
      [actionId, churchId],
    );
    await auditRejeu(client, ctx, "action_hors_ligne.rejouee", {
      action_id: actionId,
    });
    await client.query("COMMIT");
    return { ok: true, deja_rejouee: false, action: maj[0], resultat };
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    const erreur = erreurRejeuHorsLigne(e);
    let action: Record<string, unknown> | undefined;
    try {
      const { rows } = await db.query(
        `UPDATE actions_hors_ligne SET statut = 'echouee', erreur = $3
          WHERE id = $1 AND church_id = $2 AND statut <> 'rejouee'
          RETURNING *`,
        [actionId, churchId, erreur.message],
      );
      action = rows[0];
      if (!action) {
        const relu = await db.query(
          `SELECT * FROM actions_hors_ligne WHERE id = $1 AND church_id = $2`,
          [actionId, churchId],
        );
        action = relu.rows[0];
        if (action?.statut === "rejouee") {
          return { ok: true, deja_rejouee: true, action };
        }
      }
    } catch {
      // Le marquage echouee a lui-même échoué : l'erreur d'origine
      // reste la réponse, l'action demeure en_attente et rejouable.
    }
    return { ok: false, action, ...erreur };
  } finally {
    client.release();
  }
}


export function registerConfianceRoutes(app: FastifyInstance, db: Pool) {
  demarrerPlanificateurSauvegarde(db);

  // -- Double authentification TOTP -------------------------------------------
  // Alias « /2fa/... » : l'application appelle le chemin court, le serveur ne définissait que « /auth/2fa/... » (Route inconnue).
  const etat2fa = async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const { rows } = await db.query(
        `SELECT actif FROM auth_2fa WHERE user_id = $1`,
        [req.session.userId],
      );
      return reply.send({ actif: rows[0]?.actif === true });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/auth/2fa/etat", "/2fa/etat"]) {
    app.get(chemin, { preHandler: [requireAuth(db)] }, etat2fa);
  }

  const demarrer2fa = async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const existant = await db.query(
        `SELECT actif FROM auth_2fa WHERE user_id = $1`,
        [req.session.userId],
      );
      if (existant.rows[0]?.actif === true) {
        return reply.code(409).send({ error: "deja_active", message: "La double authentification est déjà active." });
      }
      const { rows: users } = await db.query(
        `SELECT email FROM users WHERE id = $1`,
        [req.session.userId],
      );
      const secret = genererSecretTOTP();
      const chiffre = encryptSecret(secret);
      await db.query(
        `INSERT INTO auth_2fa (user_id, church_id, secret_chiffre, secret_iv, secret_tag, actif)
         VALUES ($1, $2, $3, $4, $5, FALSE)
         ON CONFLICT (user_id) DO UPDATE
           SET secret_chiffre = EXCLUDED.secret_chiffre, secret_iv = EXCLUDED.secret_iv,
               secret_tag = EXCLUDED.secret_tag, actif = FALSE, verified_at = NULL`,
        [req.session.userId, req.session.churchId, chiffre.valeur_chiffree, chiffre.iv, chiffre.tag],
      );
      // Le secret n'est renvoyé qu'ici, une seule fois, pour le QR Code.
      return reply.send({
        otpauth_uri: uriTOTP(secret, users[0]?.email as string),
        secret,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/auth/2fa/demarrer", "/2fa/demarrer"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...ROLES_2FA)] }, demarrer2fa);
  }

  const verifier2fa = async (req: FastifyRequest, reply: FastifyReply) => {
    const parsed = z.object({ code: z.string().regex(/^\d{6}$/) }).safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({ error: "invalid_input", message: "Code à 6 chiffres requis." });
    }
    try {
      if (await compteVerrouille(db, req.session.userId)) {
        return reply.code(423).send({
          error: "locked",
          message: "Compte verrouillé 15 minutes après 5 échecs.",
        });
      }
      const { rows } = await db.query(
        `SELECT secret_chiffre, secret_iv, secret_tag, actif FROM auth_2fa WHERE user_id = $1`,
        [req.session.userId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Aucune activation en cours. Démarrez d'abord la double authentification." });
      }
      if (rows[0].actif === true) {
        return reply.code(409).send({ error: "deja_active", message: "La double authentification est déjà active." });
      }
      const secret = decryptSecret({
        valeur_chiffree: rows[0].secret_chiffre as string,
        iv: rows[0].secret_iv as string,
        tag: rows[0].secret_tag as string,
      });
      if (!verifierCodeTOTP(secret, parsed.data.code)) {
        if (await echecCode2fa(db, reply, req.session.userId)) return;
        return reply.code(401).send({ error: "code_invalide", message: "Code incorrect." });
      }
      await db.query(
        `UPDATE auth_2fa SET actif = TRUE, verified_at = now() WHERE user_id = $1`,
        [req.session.userId],
      );
      // Code juste : il prouve l'identité, le compteur d'échecs est remis à zéro.
      await db.query(`UPDATE users SET failed_logins = 0, locked_until = NULL WHERE id = $1`, [req.session.userId]);
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "auth.2fa_activee",
        details: {},
      });
      return reply.send({ ok: true, actif: true });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/auth/2fa/verifier", "/2fa/verifier"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...ROLES_2FA)] }, verifier2fa);
  }

  const desactiver2fa = async (req: FastifyRequest, reply: FastifyReply) => {
    const parsed = z.object({ code: z.string().regex(/^\d{6}$/) }).safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({ error: "invalid_input", message: "Code à 6 chiffres requis." });
    }
    try {
      if (await compteVerrouille(db, req.session.userId)) {
        return reply.code(423).send({
          error: "locked",
          message: "Compte verrouillé 15 minutes après 5 échecs.",
        });
      }
      const { rows } = await db.query(
        `SELECT secret_chiffre, secret_iv, secret_tag FROM auth_2fa WHERE user_id = $1 AND actif = TRUE`,
        [req.session.userId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "La double authentification n'est pas active." });
      }
      const secret = decryptSecret({
        valeur_chiffree: rows[0].secret_chiffre as string,
        iv: rows[0].secret_iv as string,
        tag: rows[0].secret_tag as string,
      });
      if (!verifierCodeTOTP(secret, parsed.data.code)) {
        if (await echecCode2fa(db, reply, req.session.userId)) return;
        return reply.code(401).send({ error: "code_invalide", message: "Code incorrect." });
      }
      await db.query(`DELETE FROM auth_2fa WHERE user_id = $1`, [req.session.userId]);
      // Code juste : il prouve l'identité, le compteur d'échecs est remis à zéro.
      await db.query(`UPDATE users SET failed_logins = 0, locked_until = NULL WHERE id = $1`, [req.session.userId]);
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "auth.2fa_desactivee",
        details: {},
      });
      return reply.send({ ok: true, actif: false });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/auth/2fa/desactiver", "/2fa/desactiver"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...ROLES_2FA)] }, desactiver2fa);
  }

  // -- Journal d'audit (lecture seule) -----------------------------------------
  app.get(
    "/audit",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = paginationSchema
        .extend({
          action: z.string().max(120).optional(),
          user_id: uuid.optional(),
        })
        .safeParse(req.query);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
      }
      const { limit, offset, action, user_id } = parsed.data;
      try {
        const conditions = [`a.church_id = $1`];
        const valeurs: unknown[] = [req.session.churchId];
        if (action) {
          valeurs.push(action);
          conditions.push(`a.action = $${valeurs.length}`);
        }
        if (user_id) {
          valeurs.push(user_id);
          conditions.push(`a.user_id = $${valeurs.length}`);
        }
        const where = `WHERE ${conditions.join(" AND ")}`;
        const total = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM audit_logs a ${where}`,
          valeurs,
        );
        const { rows } = await db.query(
          `SELECT a.id, a.church_id, a.user_id, u.full_name AS user_nom, a.action,
                  a.details, a.hash, a.hash_precedent, a.created_at
             FROM audit_logs a LEFT JOIN users u ON u.id = a.user_id
            ${where} ORDER BY a.seq DESC
            LIMIT $${valeurs.length + 1} OFFSET $${valeurs.length + 2}`,
          [...valeurs, limit, offset],
        );
        return reply.send({ total: Number(total.rows[0]?.n ?? 0), items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/audit/verifier",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, church_id, user_id, action, details, hash, hash_precedent, created_at
             FROM audit_logs WHERE church_id = $1 ORDER BY seq ASC`,
          [req.session.churchId],
        );
        const resultat = verifierChaineAudit(rows);
        return reply.send(resultat);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/audit/consultations",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = paginationSchema.safeParse(req.query);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
      }
      const { limit, offset } = parsed.data;
      try {
        const total = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM consultations_sensibles WHERE church_id = $1`,
          [req.session.churchId],
        );
        const { rows } = await db.query(
          `SELECT c.id, c.church_id, c.user_id, u.full_name AS user_nom, c.ressource,
                  c.ressource_id, m.full_name AS ressource_nom, c.action, c.created_at
             FROM consultations_sensibles c
             LEFT JOIN users u ON u.id = c.user_id
             LEFT JOIN members m ON m.id = c.ressource_id AND c.ressource = 'membre'
            WHERE c.church_id = $1 ORDER BY c.created_at DESC
            LIMIT $2 OFFSET $3`,
          [req.session.churchId, limit, offset],
        );
        return reply.send({ total: Number(total.rows[0]?.n ?? 0), items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Paramètres de confiance ---------------------------------------------------
  app.get(
    "/confiance/parametres",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        return reply.send(await lireParametres(db, req.session.churchId));
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.patch(
    "/confiance/parametres",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = z
        .object({
          sauvegarde_frequence: z.enum(["jamais", "quotidienne", "hebdomadaire"]).optional(),
          sauvegarde_heure: z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/).optional(),
          notification_fournisseur: z.string().max(60).nullable().optional(),
          notification_cle: z.string().min(8).max(500).optional(),
          notification_plafond_mensuel: z.number().int().min(0).max(1_000_000).optional(),
          notifications_actives: z.boolean().optional(),
        })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
      }
      const data = parsed.data;
      try {
        await assurerParametres(db, req.session.churchId);
        const sets: string[] = [];
        const valeurs: unknown[] = [req.session.churchId];
        if (data.sauvegarde_frequence !== undefined) {
          valeurs.push(data.sauvegarde_frequence);
          sets.push(`sauvegarde_frequence = $${valeurs.length}`);
        }
        if (data.sauvegarde_heure !== undefined) {
          valeurs.push(data.sauvegarde_heure);
          sets.push(`sauvegarde_heure = $${valeurs.length}`);
        }
        if (data.notification_fournisseur !== undefined) {
          valeurs.push(data.notification_fournisseur);
          sets.push(`notification_fournisseur = $${valeurs.length}`);
        }
        if (data.notification_cle !== undefined) {
          const chiffre = encryptSecret(data.notification_cle);
          valeurs.push(chiffre.valeur_chiffree, chiffre.iv, chiffre.tag);
          sets.push(
            `notification_cle_chiffree = $${valeurs.length - 2}`,
            `notification_cle_iv = $${valeurs.length - 1}`,
            `notification_cle_tag = $${valeurs.length}`,
          );
        }
        if (data.notification_plafond_mensuel !== undefined) {
          valeurs.push(data.notification_plafond_mensuel);
          sets.push(`notification_plafond_mensuel = $${valeurs.length}`);
        }
        if (data.notifications_actives !== undefined) {
          valeurs.push(data.notifications_actives);
          sets.push(`notifications_actives = $${valeurs.length}`);
        }
        if (sets.length === 0) {
          return reply.code(400).send({ error: "invalid_input", message: "Rien à modifier." });
        }
        await db.query(
          `UPDATE eglise_parametres SET ${sets.join(", ")}, updated_at = now() WHERE church_id = $1`,
          valeurs,
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "confiance.parametres_modifies",
          details: { champs: Object.keys(data) },
        });
        return reply.send(await lireParametres(db, req.session.churchId));
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Sauvegardes ---------------------------------------------------------------
  app.post(
    "/sauvegardes",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const svg = await creerSauvegarde(db, req.session.churchId, req.session.userId);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "sauvegarde.creee",
          details: { sauvegarde_id: svg.id, taille_octets: svg.taille_octets },
        });
        return reply.code(201).send(svg);
      } catch (e) {
        if (e instanceof ErreurMetier) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/sauvegardes",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = paginationSchema.safeParse(req.query);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
      }
      const { limit, offset } = parsed.data;
      try {
        const total = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM sauvegardes WHERE church_id = $1`,
          [req.session.churchId],
        );
        const { rows } = await db.query(
          `SELECT id, church_id, cree_par, taille_octets, empreinte, nb_tables,
                  tables, statut, created_at
             FROM sauvegardes WHERE church_id = $1 ORDER BY created_at DESC
            LIMIT $2 OFFSET $3`,
          [req.session.churchId, limit, offset],
        );
        return reply.send({ total: Number(total.rows[0]?.n ?? 0), items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/sauvegardes/:id/telecharger",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, contenu_chiffre, iv, tag, empreinte, tables, created_at
             FROM sauvegardes WHERE id = $1 AND church_id = $2`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Sauvegarde introuvable." });
        }
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/sauvegardes/:id/exporter",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, contenu_chiffre, iv, tag, empreinte, taille_octets,
                  nb_tables, tables, created_at
             FROM sauvegardes WHERE id = $1 AND church_id = $2`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Sauvegarde introuvable." });
        }
        const r = rows[0];
        const creee = new Date(r.created_at as Date);
        const enveloppe = creerEnveloppeDrive({
          type: "eglise",
          proprietaire_id: req.session.churchId,
          sauvegarde_id: String(r.id),
          created_at: creee.toISOString(),
          taille_octets: Number(r.taille_octets ?? 0),
          empreinte: String(r.empreinte),
          nb_tables: Number(r.nb_tables ?? 0),
          tables: Array.isArray(r.tables) ? r.tables.map(String) : [],
          contenu_chiffre: String(r.contenu_chiffre),
          iv: String(r.iv),
          tag: String(r.tag),
        });
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "sauvegarde.exportee",
          details: { sauvegarde_id: r.id },
        });
        return reply
          .header("content-type", "application/json; charset=utf-8")
          .header(
            "content-disposition",
            `attachment; filename="sauvegarde-eglise-${creee.toISOString().replace(/[:.]/g, "-")}.chiffre.json"`,
          )
          .send(enveloppe);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/sauvegardes/importer",
    {
      preHandler: [requireAuth(db), requireRole(...ADMIN)],
      bodyLimit: 64 * 1024 * 1024,
    },
    async (req, reply) => {
      const parsed = z.object({
        enveloppe: z.union([z.record(z.string(), z.unknown()), z.string().max(64 * 1024 * 1024)]),
        confirmation: z.literal("RESTAURER"),
      }).safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "confirmation_requise",
          message: "Confirmation forte requise. Écris RESTAURER.",
        });
      }
      try {
        const brut = typeof parsed.data.enveloppe === "string"
          ? parsed.data.enveloppe
          : JSON.stringify(parsed.data.enveloppe);
        if (Buffer.byteLength(brut, "utf8") > 64 * 1024 * 1024) {
          return reply.code(422).send({ error: "drive_fichier_trop_gros", message: "Cette sauvegarde est trop volumineuse." });
        }
        const enveloppe = lireEnveloppeDrive(Buffer.from(brut, "utf8"));
        if (enveloppe.type !== "eglise" || enveloppe.proprietaire_id !== req.session.churchId) {
          return reply.code(403).send({ error: "forbidden", message: "Cette sauvegarde appartient à une autre église." });
        }
        if (!enveloppe.sauvegarde_id || !uuid.safeParse(enveloppe.sauvegarde_id).success) {
          return reply.code(422).send({ error: "drive_fichier_illisible", message: "Cette sauvegarde est incomplète." });
        }
        verifierEnveloppeDrive(enveloppe);
        const existante = await db.query(
          `SELECT church_id, empreinte FROM sauvegardes WHERE id = $1`,
          [enveloppe.sauvegarde_id],
        );
        if (existante.rows.length > 0 && existante.rows[0].church_id !== req.session.churchId) {
          return reply.code(403).send({ error: "forbidden", message: "Cette sauvegarde appartient à une autre église." });
        }
        if (existante.rows.length > 0 && existante.rows[0].empreinte !== enveloppe.empreinte) {
          return reply.code(409).send({ error: "conflit", message: "Cette sauvegarde existe déjà avec une autre empreinte." });
        }
        if (existante.rows.length === 0) {
          await db.query(
            `INSERT INTO sauvegardes
               (id, church_id, cree_par, taille_octets, empreinte, nb_tables, tables,
                contenu_chiffre, iv, tag, created_at)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
            [
              enveloppe.sauvegarde_id,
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
        const resultat = await restaurerSauvegarde(
          db,
          req.session.churchId,
          enveloppe.sauvegarde_id,
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "sauvegarde.importee_restauree",
          details: { sauvegarde_id: enveloppe.sauvegarde_id, ...resultat },
        });
        return reply.send({ ok: true, sauvegarde_id: enveloppe.sauvegarde_id, ...resultat });
      } catch (e) {
        if (e instanceof DriveError) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        if (e instanceof ErreurMetier) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/sauvegardes/restaurer",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = z.object({ sauvegarde_id: uuid, confirmation: z.literal("RESTAURER").optional() }).safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Sauvegarde requise." });
      }
      try {
        const resultat = await restaurerSauvegarde(db, req.session.churchId, parsed.data.sauvegarde_id);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "sauvegarde.restauree",
          details: { sauvegarde_id: parsed.data.sauvegarde_id, ...resultat },
        });
        return reply.send({ ok: true, ...resultat });
      } catch (e) {
        if (e instanceof ErreurMetier) {
          return reply.code(e.statut).send({ error: e.code, message: e.message });
        }
        return dbError(reply, e);
      }
    },
  );

  // -- Notifications (boîte d'envoi) ----------------------------------------------
  app.get(
    "/notifications",
    { preHandler: [requireAuth(db), requireRole(...EQUIPE)] },
    async (req, reply) => {
      const parsed = paginationSchema
        .extend({
          statut: z.string().max(30).optional(),
          canal: z.enum(["push", "sms"]).optional(),
        })
        .safeParse(req.query);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
      }
      const { limit, offset, statut, canal } = parsed.data;
      try {
        const conditions = [`church_id = $1`];
        const valeurs: unknown[] = [req.session.churchId];
        if (statut) {
          valeurs.push(statut);
          conditions.push(`statut = $${valeurs.length}`);
        }
        if (canal) {
          valeurs.push(canal);
          conditions.push(`canal = $${valeurs.length}`);
        }
        const where = `WHERE ${conditions.join(" AND ")}`;
        const total = await db.query<{ n: string }>(
          `SELECT count(*)::text AS n FROM notifications ${where}`,
          valeurs,
        );
        const { rows } = await db.query(
          `SELECT id, church_id, user_id, canal, titre, message, statut, erreur, created_at, envoyee_at
             FROM notifications ${where} ORDER BY created_at DESC
            LIMIT $${valeurs.length + 1} OFFSET $${valeurs.length + 2}`,
          [...valeurs, limit, offset],
        );
        return reply.send({ total: Number(total.rows[0]?.n ?? 0), items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/notifications",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      const parsed = z
        .object({
          canal: z.enum(["push", "sms"]).default("push"),
          titre: z.string().min(2).max(200),
          message: z.string().min(2).max(1000),
          user_id: uuid.optional(),
        })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Notification invalide." });
      }
      const data = parsed.data;
      try {
        if (data.user_id) {
          const membre = await db.query(
            `SELECT 1 FROM church_users WHERE user_id = $1 AND church_id = $2`,
            [data.user_id, req.session.churchId],
          );
          if (membre.rowCount === 0) {
            return reply.code(400).send({ error: "invalid_reference", message: "Destinataire hors de votre église." });
          }
        }
        const { rows } = await db.query(
          `INSERT INTO notifications (church_id, user_id, canal, titre, message)
           VALUES ($1, $2, $3, $4, $5) RETURNING *`,
          [req.session.churchId, data.user_id ?? null, data.canal, data.titre, data.message],
        );
        return reply.code(201).send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/notifications/:id/envoyer",
    { preHandler: [requireAuth(db), requireRole(...ADMIN)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, statut FROM notifications WHERE id = $1 AND church_id = $2`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Notification introuvable." });
        }
        if (rows[0].statut === "envoyee") {
          return reply.code(409).send({ error: "deja_envoyee", message: "Notification déjà envoyée." });
        }
        // Aucun fournisseur n'est branché (choix d'Axel en attente) :
        // l'envoi échoue proprement, rien ne part, la notification
        // reste en file avec la raison.
        const params = await lireParametres(db, req.session.churchId);
        const raison = !params.notification_fournisseur
          ? "Indisponible pour le moment."
          : `Fournisseur « ${params.notification_fournisseur} » sans adaptateur pour le moment.`;
        await db.query(
          `UPDATE notifications SET statut = 'non_configurée', erreur = $2 WHERE id = $1`,
          [rows[0].id, raison],
        );
        return reply.code(409).send({ error: "fournisseur_non_configure", message: raison });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- File d'actions hors ligne ----------------------------------------------------
  // Alias « /file-hors-ligne* » : l'application appelle la file par ce nom, le serveur ne définissait que « /actions-hors-ligne* » (Route inconnue).
  // Lot 5 : POST exécute immédiatement. Doublon déjà rejoué : succès
  // sans réappliquer. Échec ou conflit : 409, action echouee gardée,
  // nouvel essai même cle_client avec charge mise à jour possible.
  const reponseRejeu = (
    reply: FastifyReply,
    resultat: ResultatRejeuStocke,
    codeSucces: number,
    extra: Record<string, unknown> = {},
  ) => {
    if (resultat.ok) {
      return reply.code(codeSucces).send({
        ...(resultat.action ?? {}),
        ok: true,
        deja_rejouee: resultat.deja_rejouee === true,
        ...extra,
        resultat: resultat.resultat ?? null,
      });
    }
    const details = resultat.details as Record<string, unknown> | undefined;
    return reply.code(409).send({
      ...(resultat.action ?? {}),
      ok: false,
      error: resultat.error ?? "echec_rejeu",
      message: resultat.message ?? "Échec du rejeu.",
      erreur: resultat.message ?? "Échec du rejeu.",
      details: resultat.details ?? null,
      conflit:
        resultat.error === "conflit_synchro" ? (resultat.details ?? null) : null,
      serveur: typeof details?.serveur === "string" ? details.serveur : null,
      avant: typeof details?.avant === "string" ? details.avant : null,
      apres: typeof details?.apres === "string" ? details.apres : null,
      resolution_possible: details?.resolution_possible === true,
      ...extra,
    });
  };

  const creerActionHorsLigne = async (req: FastifyRequest, reply: FastifyReply) => {
    const parsed = z
      .object({
        type_action: z.enum(TYPES_REJEU_HORS_LIGNE),
        charge: z.record(z.string(), z.unknown()),
        cle_client: z.string().min(8).max(120),
        _resolution: z.enum(["local"]).optional(),
      })
      .strict()
      .safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Action hors ligne invalide.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const data = parsed.data;
    const charge: Record<string, unknown> = {
      ...data.charge,
      ...(data._resolution ? { _resolution: data._resolution } : {}),
    };
    if (JSON.stringify(charge).length > 20_000) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Charge trop volumineuse.",
      });
    }
    if (!rolesRejeuHorsLigne(data.type_action).includes(req.session.role)) {
      return reply.code(403).send({
        error: "forbidden",
        message: `Action non autorisée pour le rôle « ${req.session.role} ».`,
      });
    }
    try {
      const { rows } = await db.query(
        `INSERT INTO actions_hors_ligne (church_id, user_id, type_action, charge, cle_client)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (church_id, cle_client) DO NOTHING RETURNING *`,
        [
          req.session.churchId,
          req.session.userId,
          data.type_action,
          JSON.stringify(charge),
          data.cle_client,
        ],
      );
      let action = rows[0];
      const nouvelle = rows.length > 0;
      if (!nouvelle) {
        const existant = await db.query(
          `SELECT * FROM actions_hors_ligne WHERE church_id = $1 AND cle_client = $2`,
          [req.session.churchId, data.cle_client],
        );
        action = existant.rows[0];
        if (!action) {
          return reply.code(409).send({
            error: "echec_rejeu",
            message: "Action introuvable après conflit de clé. Réessayez.",
          });
        }
        if (
          req.session.role !== "admin_eglise" &&
          action.user_id !== req.session.userId
        ) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Cette clé appartient à un autre utilisateur.",
          });
        }
        if (action.type_action !== data.type_action) {
          return reply.code(409).send({
            ...action,
            ok: false,
            error: "cle_reutilisee",
            message:
              "Cette clé cliente porte déjà un autre type d'action. Rien n'a été appliqué.",
            erreur:
              "Cette clé cliente porte déjà un autre type d'action. Rien n'a été appliqué.",
            resolution_possible: false,
          });
        }
        if (action.statut === "rejouee") {
          return reply.send({
            ...action,
            ok: true,
            deja_enregistree: true,
            deja_rejouee: true,
            resultat: null,
          });
        }
        // Nouvel essai : la charge mise à jour remplace l'ancienne,
        // gardée même si ce nouvel essai échoue encore.
        const maj = await db.query(
          `UPDATE actions_hors_ligne SET charge = $3, erreur = NULL
            WHERE id = $1 AND church_id = $2 AND statut IN ('en_attente', 'echouee')
            RETURNING *`,
          [action.id, req.session.churchId, JSON.stringify(charge)],
        );
        if (maj.rows.length === 0) {
          const relu = await db.query(
            `SELECT * FROM actions_hors_ligne WHERE id = $1 AND church_id = $2`,
            [action.id, req.session.churchId],
          );
          if (relu.rows[0]?.statut === "rejouee") {
            return reply.send({
              ...relu.rows[0],
              ok: true,
              deja_enregistree: true,
              deja_rejouee: true,
              resultat: null,
            });
          }
          return reply.code(409).send({
            error: "echec_rejeu",
            message: "Action en cours de rejeu. Réessayez avec la même clé.",
          });
        }
        action = maj.rows[0];
      }
      const resultat = await executerActionHorsLigneStockee(
        db,
        action.id as string,
        req.session.churchId,
        { userId: req.session.userId, role: req.session.role },
      );
      return reponseRejeu(reply, resultat, nouvelle ? 201 : 200, {
        deja_enregistree: !nouvelle,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/actions-hors-ligne", "/file-hors-ligne"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...EQUIPE_FILE)] }, creerActionHorsLigne);
  }

  const listerActionsHorsLigne = async (req: FastifyRequest, reply: FastifyReply) => {
    const parsed = paginationSchema
      .extend({ statut: z.string().max(30).optional() })
      .safeParse(req.query);
    if (!parsed.success) {
      return reply.code(400).send({ error: "invalid_input", message: "Paramètres invalides." });
    }
    const { limit, offset, statut } = parsed.data;
    try {
      const conditions = [`church_id = $1`];
      const valeurs: unknown[] = [req.session.churchId];
      // Seul l'admin voit la file de toute l'église ; les autres ne
      // voient que leurs propres actions.
      if (req.session.role !== "admin_eglise") {
        valeurs.push(req.session.userId);
        conditions.push(`user_id = $${valeurs.length}`);
      }
      if (statut) {
        valeurs.push(statut);
        conditions.push(`statut = $${valeurs.length}`);
      }
      const where = `WHERE ${conditions.join(" AND ")}`;
      const total = await db.query<{ n: string }>(
        `SELECT count(*)::text AS n FROM actions_hors_ligne ${where}`,
        valeurs,
      );
      const { rows } = await db.query(
        `SELECT * FROM actions_hors_ligne ${where} ORDER BY created_at ASC
         LIMIT $${valeurs.length + 1} OFFSET $${valeurs.length + 2}`,
        [...valeurs, limit, offset],
      );
      return reply.send({ total: Number(total.rows[0]?.n ?? 0), items: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/actions-hors-ligne", "/file-hors-ligne"]) {
    app.get(chemin, { preHandler: [requireAuth(db), requireRole(...EQUIPE_FILE)] }, listerActionsHorsLigne);
  }

  const rejouerToutHorsLigne = async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const { rows } = await db.query(
        `SELECT id, type_action, cle_client FROM actions_hors_ligne
          WHERE church_id = $1 AND statut IN ('en_attente', 'echouee')
          ORDER BY created_at ASC`,
        [req.session.churchId],
      );
      const details: Record<string, unknown>[] = [];
      for (const action of rows) {
        const resultat = await executerActionHorsLigneStockee(
          db,
          action.id as string,
          req.session.churchId,
          { userId: req.session.userId, role: req.session.role },
        );
        details.push({
          id: action.id,
          type_action: action.type_action,
          cle_client: action.cle_client,
          ok: resultat.ok,
          statut: resultat.action?.statut ?? (resultat.ok ? "rejouee" : "echouee"),
          deja_rejouee: resultat.deja_rejouee === true,
          ...(resultat.ok
            ? {}
            : {
                error: resultat.error,
                message: resultat.message,
                erreur: resultat.message,
                details: resultat.details ?? null,
              }),
        });
      }
      const rejouees = details.filter((d) => d.ok).length;
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "actions_hors_ligne.rejouees",
        details: { rejouees, echouees: details.length - rejouees },
      });
      return reply.send({ rejouees, echouees: details.length - rejouees, details });
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/actions-hors-ligne/rejouer-tout", "/file-hors-ligne/rejouer-tout"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...ADMIN)] }, rejouerToutHorsLigne);
  }

  const rejouerActionHorsLigne = async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const { rows } = await db.query(
        `SELECT * FROM actions_hors_ligne WHERE id = $1 AND church_id = $2`,
        [(req.params as { id: string }).id, req.session.churchId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Action introuvable." });
      }
      const action = rows[0];
      if (req.session.role !== "admin_eglise" && action.user_id !== req.session.userId) {
        return reply.code(403).send({ error: "forbidden", message: "Cette action appartient à un autre utilisateur." });
      }
      if (!rolesRejeuHorsLigne(action.type_action as string).includes(req.session.role)) {
        return reply.code(403).send({
          error: "forbidden",
          message: `Action non autorisée pour le rôle « ${req.session.role} ».`,
        });
      }
      const resultat = await executerActionHorsLigneStockee(
        db,
        action.id as string,
        req.session.churchId,
        { userId: req.session.userId, role: req.session.role },
      );
      return reponseRejeu(reply, resultat, 200);
    } catch (e) {
      return dbError(reply, e);
    }
  };
  for (const chemin of ["/actions-hors-ligne/:id/rejouer", "/file-hors-ligne/:id/rejouer"]) {
    app.post(chemin, { preHandler: [requireAuth(db), requireRole(...EQUIPE_FILE)] }, rejouerActionHorsLigne);
  }
}
