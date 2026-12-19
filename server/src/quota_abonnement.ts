import type { Pool, PoolClient } from "pg";
import {
  lirePlansAbonnement,
  lireUsageAbonnement,
  type CodePlanAbonnement,
} from "./grille_abonnement.js";
import { appUrlPublique, sendMail } from "./mailer.js";

/**
 * Avertissement quota avant demande, décision Axel 19 décembre 2026.
 * Contrôle serveur avant tutelle, pare-feu, création et import.
 * Quota plein, aucune demande ni compte inutile créé.
 * Église mère avertie application et courriel, quota actuel et
 * maximum, bouton Abonnement, anti-répétition sept jours.
 * Demandeur, message neutre seulement, aucune donnée de la mère.
 */

export type TypeQuota = "annexes" | "membres";

export interface QuotaAbonnement {
  racine_id: string;
  plan_code: CodePlanAbonnement;
  plan_nom: string;
  annexes: number;
  annexes_max: number | null;
  membres: number;
  membres_max: number | null;
}

export interface AlerteQuota {
  quota: QuotaAbonnement;
  type: TypeQuota;
  actuel: number;
  maximum: number;
  ajouts: number;
  message_mere: string;
  notification_creee: boolean;
  courriels: string[];
}

export const MESSAGE_QUOTA_DEMANDEUR =
  "Cette demande ne peut pas être envoyée pour le moment. " +
  "L’église mère a été informée. Réessayez plus tard.";

const PERIODE_ANTI_REPETITION_MS = 7 * 24 * 60 * 60 * 1000;

export function messageQuotaMere(
  quota: QuotaAbonnement,
  type: TypeQuota,
): string {
  const actuel = type === "annexes" ? quota.annexes : quota.membres;
  const maximum = type === "annexes" ? quota.annexes_max : quota.membres_max;
  const libelle = type === "annexes" ? "annexes" : "membres";
  return (
    `Quota ${libelle} atteint, ${actuel} sur ${maximum}. ` +
    "Mettez votre abonnement à jour et passez au niveau supérieur " +
    "pour ajouter des annexes ou des membres."
  );
}

export function quotaPlein(
  quota: QuotaAbonnement,
  type: TypeQuota,
  ajouts = 1,
): boolean {
  const actuel = type === "annexes" ? quota.annexes : quota.membres;
  const maximum = type === "annexes" ? quota.annexes_max : quota.membres_max;
  return maximum !== null && actuel + Math.max(ajouts, 0) > maximum;
}

export async function lireQuotaAbonnement(
  db: Pool | PoolClient,
  churchId: string,
): Promise<QuotaAbonnement | null> {
  const usage = await lireUsageAbonnement(db, churchId);
  if (!usage) return null;

  // Même source de vérité que le déclencheur base, limites_abonnement.
  // Repli lecture abonnement et grille avant migration 083.
  const { rows: fonction } = await db.query<{ existe: boolean }>(
    `SELECT EXISTS (
       SELECT 1 FROM pg_proc WHERE proname = 'limites_abonnement'
     ) AS existe`,
  );
  let planCode: CodePlanAbonnement = "base";
  let membresMax: number | null = 5000;
  let annexesMax: number | null = 10;
  if (fonction[0]?.existe) {
    const { rows } = await db.query<{
      plan_code: CodePlanAbonnement;
      membres_max: number | null;
      annexes_max: number | null;
    }>(`SELECT plan_code, membres_max, annexes_max
          FROM limites_abonnement($1)`, [churchId]);
    if (rows[0]) {
      planCode = rows[0].plan_code;
      membresMax = rows[0].membres_max === null ? null : Number(rows[0].membres_max);
      annexesMax = rows[0].annexes_max === null ? null : Number(rows[0].annexes_max);
    }
  } else {
    const plans = await lirePlansAbonnement(db);
    const { rows } = await db.query<{
      plan_code: CodePlanAbonnement | null;
      membres_max: number | null;
      annexes_max: number | null;
    }>(
      `SELECT plan_code, membres_max, annexes_max
         FROM abonnements WHERE church_id = $1`,
      [usage.racine_id],
    );
    planCode = rows[0]?.plan_code ?? "base";
    const plan = plans.find((p) => p.code === planCode) ??
      plans.find((p) => p.code === "base")!;
    membresMax = planCode === "gratuit"
      ? plan.membres_max
      : rows[0]?.membres_max ?? plan.membres_max;
    annexesMax = planCode === "gratuit"
      ? plan.annexes_max
      : rows[0]?.annexes_max ?? plan.annexes_max;
  }
  const plans = await lirePlansAbonnement(db);
  const planNom = plans.find((p) => p.code === planCode)?.nom ?? planCode;
  return {
    racine_id: usage.racine_id,
    plan_code: planCode,
    plan_nom: planNom,
    annexes: usage.annexes,
    annexes_max: annexesMax,
    membres: usage.membres,
    membres_max: membresMax,
  };
}

function cleAntiRepetition(
  quota: QuotaAbonnement,
  type: TypeQuota,
  maintenant = new Date(),
): string {
  const periode = Math.floor(maintenant.getTime() / PERIODE_ANTI_REPETITION_MS);
  const actuel = type === "annexes" ? quota.annexes : quota.membres;
  const maximum = type === "annexes" ? quota.annexes_max : quota.membres_max;
  return [
    "quota_abonnement",
    type,
    quota.racine_id,
    quota.plan_code,
    actuel,
    maximum,
    periode,
  ].join(":");
}

/**
 * Crée la notification application des admins de la mère.
 * Anti-répétition, une alerte par type, quota et période de sept
 * jours. Courriel préparé seulement si notification nouvelle.
 * À appeler dans la transaction quand il y en a une, puis
 * envoyerCourrielsQuota après commit.
 */
export async function alerterQuotaMere(
  db: Pool | PoolClient,
  quota: QuotaAbonnement,
  type: TypeQuota,
  ajouts = 1,
): Promise<AlerteQuota> {
  const actuel = type === "annexes" ? quota.annexes : quota.membres;
  const maximum = (type === "annexes" ? quota.annexes_max : quota.membres_max) ?? 0;
  const message = messageQuotaMere(quota, type);
  const cle = cleAntiRepetition(quota, type);
  const { rows: creees } = await db.query<{ id: string }>(
    `INSERT INTO notifications
       (church_id, user_id, canal, titre, message, statut, type,
        reference_id, cle_dedoublonnage)
     SELECT $1, cu.user_id, 'application',
            'Abonnement à mettre à jour', $2, 'en_attente',
            'quota_abonnement', $1, $3
       FROM church_users cu
      WHERE cu.church_id = $1 AND cu.role = 'admin_eglise'
     ON CONFLICT DO NOTHING
     RETURNING id`,
    [quota.racine_id, message, cle],
  );
  const notificationCreee = creees.length > 0;
  let courriels: string[] = [];
  if (notificationCreee) {
    const { rows } = await db.query<{ email: string | null }>(
      `SELECT email FROM churches WHERE id = $1
       UNION
       SELECT u.email
         FROM church_users cu JOIN users u ON u.id = cu.user_id
        WHERE cu.church_id = $1 AND cu.role = 'admin_eglise'`,
      [quota.racine_id],
    );
    courriels = [...new Set(
      rows.map((r) => r.email?.trim().toLowerCase()).filter(
        (e): e is string => Boolean(e && e.includes("@")),
      ),
    )];
  }
  return {
    quota,
    type,
    actuel,
    maximum,
    ajouts,
    message_mere: message,
    notification_creee: notificationCreee,
    courriels,
  };
}

/** Courriel mère après commit. Échec envoi sans effet sur le blocage. */
export async function envoyerCourrielsQuota(
  alerte: AlerteQuota | null,
): Promise<boolean> {
  if (!alerte || alerte.courriels.length === 0) return false;
  const lien = `${appUrlPublique()}/#/menu/abonnement`;
  const texte =
    "Bonjour,\n\n" +
    `${alerte.message_mere}\n\n` +
    `Forfait actuel, ${alerte.quota.plan_nom}. ` +
    `Annexes, ${alerte.quota.annexes} sur ${alerte.quota.annexes_max ?? "illimité"}. ` +
    `Membres, ${alerte.quota.membres} sur ${alerte.quota.membres_max ?? "illimité"}.\n\n` +
    `Abonnement, ${lien}\n\n` +
    "e-System Church";
  const resultats = await Promise.all(
    alerte.courriels.map((to) =>
      sendMail(to, "e-System Church : abonnement à mettre à jour", texte)
        .catch(() => false),
    ),
  );
  return resultats.some(Boolean);
}

/**
 * Contrôle complet. Retourne null si quota disponible.
 * Si plein, notification mère créée et alerte retournée.
 */
export async function verifierQuotaAvantAjout(
  db: Pool | PoolClient,
  churchId: string,
  type: TypeQuota,
  ajouts = 1,
): Promise<AlerteQuota | null> {
  if (ajouts <= 0) return null;
  const premier = await lireQuotaAbonnement(db, churchId);
  if (!premier) return null;
  // Même verrou que déclencheur plafond. En transaction, deux
  // demandes simultanées ne passent pas ensemble quota plein.
  await db.query(
    "SELECT pg_advisory_xact_lock(hashtext('abonnement:' || $1))",
    [premier.racine_id],
  );
  const quota = await lireQuotaAbonnement(db, churchId) ?? premier;
  if (!quotaPlein(quota, type, ajouts)) return null;
  return alerterQuotaMere(db, quota, type, ajouts);
}

export function quotaJson(quota: QuotaAbonnement) {
  return {
    plan_code: quota.plan_code,
    plan_nom: quota.plan_nom,
    annexes: quota.annexes,
    annexes_max: quota.annexes_max,
    membres: quota.membres,
    membres_max: quota.membres_max,
  };
}

/** Réponse mère ou Plateforme, quota visible, bouton Abonnement. */
export function reponseQuotaMere(alerte: AlerteQuota) {
  return {
    error: alerte.type === "annexes"
      ? "plafond_abonnement_annexes"
      : "plafond_abonnement_membres",
    message: alerte.message_mere,
    quota: quotaJson(alerte.quota),
    action: "abonnement",
    action_libelle: "Abonnement",
  };
}

/** Réponse demandeur, neutre, aucune donnée de la mère. */
export function reponseQuotaDemandeur() {
  return {
    error: "demande_indisponible",
    message: MESSAGE_QUOTA_DEMANDEUR,
  };
}

/** Acteur racine voit quota et bouton. Acteur annexe, neutre. */
export function reponseQuotaActeur(
  alerte: AlerteQuota,
  acteurChurchId: string,
) {
  return acteurChurchId === alerte.quota.racine_id
    ? reponseQuotaMere(alerte)
    : reponseQuotaDemandeur();
}
