import jwt from "jsonwebtoken";
import type { FastifyReply, FastifyRequest } from "fastify";
import type { Pool, PoolClient } from "pg";
import {
  REGLAGES_PLATEFORME_DEFAUTS,
  lireReglages,
} from "./reglages_plateforme.js";

/**
 * Verrouillage de l'essai et de l'abonnement (point O).
 *
 * Règles décidées par Axel :
 * - toute nouvelle église naît en Gratuit, 50 membres maximum,
 *   publication des enseignements fermée (voir `creerEssai`,
 *   appelé à la création de l'église) ;
 * - après l'expiration, la grâce des Réglages (grace_jours, 5 jours
 *   par défaut), puis lecture seule sur Android et le site ;
 * - iOS natif n'est jamais suspendu, accès continu décidé par Axel ;
 * - en lecture seule, le serveur refuse les écritures, sauf les routes
 *   d'abonnement et de paiement, pour que l'église puisse payer et
 *   débloquer ; les lectures restent libres ;
 * - l'abonnement appartient à l'église mère et couvre ses annexes :
 *   le verrouillage se calcule toujours sur la mère (premier ancêtre).
 *
 * Le verrouillage se calcule à la lecture, jamais par un cron : un
 * abonnement payé d'un an épuisé verrouille comme un essai expiré, dès
 * que sa date d'expiration + la grâce est dépassée, quel que soit le
 * statut stocké (aucun code ne passe le statut à 'expire').
 */

// Valeurs par défaut seulement (migration 068 pas encore appliquée).
// Les valeurs réelles viennent de reglages_plateforme, lues par
// lireReglages : essai, grâce et offre 1 an modifiables par le
// super_admin dans les Réglages Plateforme.
export const ESSAI_JOURS = REGLAGES_PLATEFORME_DEFAUTS.essai_jours;
export const GRACE_JOURS = REGLAGES_PLATEFORME_DEFAUTS.grace_jours;
export const MONTANT_ANNUEL_FCFA =
  REGLAGES_PLATEFORME_DEFAUTS.offre_1_an_fcfa;

/**
 * Fragment SQL : vrai quand l'abonnement est en lecture seule, c'est-à-dire
 * quand sa date d'expiration + la grâce est dépassée. `$1` vaut le nombre
 * de jours de grâce. Le statut stocké n'intervient pas : un essai expiré
 * verrouille comme un abonnement payé épuisé, sans transition en base.
 */
export const LECTURE_SEULE_SQL =
  `(date_expiration IS NOT NULL AND date_expiration + ($1 || ' days')::interval < CURRENT_DATE)`;

/**
 * Vrai si l'église (ou sa mère, pour une annexe) est en lecture seule.
 * Sans ligne d'abonnement, l'église est considérée active (défaut
 * « vierge » de GET /moi/abonnement) : jamais verrouillée.
 * Église inconnue : faux, `requireAuth` répondra 401 ensuite.
 */
export function estClientIos(headers: Record<string, string | string[] | undefined>): boolean {
  const valeur = headers["x-esystem-platform"];
  return typeof valeur === "string" && valeur.trim().toLowerCase() === "ios";
}

export async function estLectureSeule(
  db: Pool | PoolClient,
  churchId: string,
): Promise<boolean> {
  const { rows: racines } = await db.query<{ id: string }>(
    `WITH RECURSIVE ancetres AS (
       SELECT id, parent_church_id FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.parent_church_id FROM churches c
         JOIN ancetres a ON c.id = a.parent_church_id
     )
     SELECT id FROM ancetres WHERE parent_church_id IS NULL LIMIT 1`,
    [churchId],
  );
  if (racines.length === 0) return false;
  const reglages = await lireReglages(db);
  const { rows } = await db.query<{ lecture_seule: boolean }>(
    `SELECT ${LECTURE_SEULE_SQL} AS lecture_seule
       FROM abonnements WHERE church_id = $2`,
    [String(reglages.grace_jours), racines[0].id],
  );
  return rows.length > 0 && rows[0].lecture_seule === true;
}

/**
 * Crée la ligne Gratuit d'une nouvelle église, 50 membres maximum,
 * publication des enseignements fermée. Idempotente (ON CONFLICT).
 * Repli essai seulement avant migration 083.
 * À appeler dans la transaction de création de l'église.
 */
export async function creerEssai(
  client: PoolClient,
  churchId: string,
): Promise<void> {
  const { rows } = await client.query<{ existe: boolean }>(
    `SELECT EXISTS (SELECT 1 FROM information_schema.columns
      WHERE table_name='abonnements' AND column_name='plan_code') AS existe`);
  if (!rows[0]?.existe) {
    const reglages = await lireReglages(client);
    await client.query(
      `INSERT INTO abonnements (church_id,plan,duree_annees,montant_fcfa,statut,date_debut,date_expiration)
       VALUES ($1,'annuel',1,$2,'essai',CURRENT_DATE,CURRENT_DATE+$3::integer)
       ON CONFLICT(church_id) DO NOTHING`,
      [churchId,reglages.offre_1_an_fcfa,reglages.essai_jours]);
    return;
  }
  await client.query(
    `INSERT INTO abonnements
       (church_id,plan,plan_code,duree_annees,montant_fcfa,statut,date_debut,date_expiration,
        membres_max,annexes_max,stockage_octets,publication_enseignements)
     SELECT $1,'gratuit','gratuit',1,0,'gratuit',CURRENT_DATE,NULL,
            membres_max,annexes_max,stockage_octets,publication_enseignements
       FROM plans_abonnement WHERE code='gratuit'
     ON CONFLICT(church_id) DO NOTHING`,[churchId]);
}

// Méthodes HTTP qui écrivent : refusées en lecture seule.
const METHODES_ECRITURE = new Set(["POST", "PATCH", "PUT", "DELETE"]);

// Préfixes toujours ouverts en écriture, même en lecture seule :
// - /auth/ : connexion, inscription, rafraîchissement, mot de passe,
//   changement d'église active (gestion de session, pas du contenu) ;
// - /webhooks/ : notifications des moyens de paiement (sans jeton) ;
// - /plateforme/ : gestion de la plateforme par le super admin ;
// - /moi/abonnement : validation d'un code promo, et futurs paiements
//   d'abonnement, pour débloquer ;
// - /paiements/ : exécution d'un paiement (dons, cotisations).
const PREFIXES_EXEMPTES = [
  "/auth/",
  "/webhooks/",
  "/plateforme/",
  "/moi/abonnement",
  // Lot 7 : droits personnels et sécurité, jamais bloqués par
  // l'abonnement. Modifier son profil, supprimer son compte,
  // bloquer un utilisateur et signaler restent toujours possibles.
  "/moi/profil",
  "/moi/compte",
  "/messagerie/blocages",
  "/messagerie/signalements",
  "/paiements/",
  // Tutelle : une église autonome en essai expiré doit pouvoir
  // demander sa mère, puis être couverte par son abonnement.
  "/rattachements",
];

/** Vrai si le chemin de route reste ouvert en écriture en lecture seule. */
export function estRouteExemptee(chemin: string): boolean {
  if (PREFIXES_EXEMPTES.some((prefixe) => chemin.startsWith(prefixe))) {
    return true;
  }
  // /eglises/:id/paiements... : configuration et test des moyens de
  // paiement de l'église.
  return chemin.split("/").includes("paiements");
}

/**
 * preHandler global (point O) : refuse les écritures Android et site
 * quand l'église de la session (ou sa mère) est en lecture seule, avec
 * 403 `lecture_seule`. iOS natif reste toujours ouvert en écriture.
 * Les lectures passent toujours. Sans jeton, ou jeton invalide, on laisse
 * passer : `requireAuth` répondra 401 ensuite. Le secret JWT est lu par
 * `lireSecret`, à chaque requête, pour ne pas le résoudre au démarrage
 * (le serveur doit démarrer sans lui, comme aujourd'hui).
 */
const PREFIXES_CYCLE_EXEMPTES = [
  "/auth/",
  "/webhooks/",
  "/plateforme/",
  "/eglise/cycle/",
  "/eglise/cycle",
  "/moi/profil",
  "/moi/compte",
  "/messagerie/blocages",
  "/messagerie/signalements",
];

export async function etatCycleEglise(
  db: Pool | PoolClient,
  churchId: string,
): Promise<string> {
  try {
    const { rows } = await db.query<{ cycle_etat: string }>(
      `SELECT cycle_etat FROM churches WHERE id = $1`,
      [churchId],
    );
    return rows[0]?.cycle_etat ?? "active";
  } catch {
    return "active";
  }
}

export function requireEcritureAutorisee(
  db: Pool,
  lireSecret: () => string,
) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    if (!METHODES_ECRITURE.has(req.method)) return;
    const chemin = req.routeOptions?.url ?? req.url;
    const autorisation = req.headers.authorization ?? "";
    if (!autorisation.startsWith("Bearer ")) return;
    let contenu: unknown;
    try {
      contenu = jwt.verify(autorisation.slice(7), lireSecret());
    } catch {
      return;
    }
    const egliseId = (contenu as { churchId?: string }).churchId;
    if (!egliseId) return;
    const cycle = await etatCycleEglise(db, egliseId);
    if (
      cycle !== "active" &&
      !PREFIXES_CYCLE_EXEMPTES.some((prefixe) => chemin.startsWith(prefixe))
    ) {
      reply.code(403).send({
        error: "eglise_masquee",
        cycle_etat: cycle,
        message:
          cycle === "desactivee"
            ? "Église désactivée. Écritures bloquées jusqu’à réactivation."
            : cycle === "suppression_en_cours"
              ? "Suppression en cours. Écritures bloquées, annulation admin possible."
              : "Église suspendue par la Plateforme. Contestation possible.",
      });
      return;
    }
    if (estClientIos(req.headers)) return;
    if (estRouteExemptee(chemin)) return;
    if (await estLectureSeule(db, egliseId)) {
      reply.code(403).send({
        error: "lecture_seule",
        message:
          "Abonnement expiré : l'application est en lecture seule. Renouvelez l'abonnement pour écrire de nouveau.",
      });
    }
  };
}
