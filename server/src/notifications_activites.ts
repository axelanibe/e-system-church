import type { Pool, PoolClient } from "pg";
import { notifierMembresActivite } from "./fcm.js";

/**
 * Notification fidèle, activité publiée seulement.
 *
 * Règle unique, mère et tutelle pareilles. Chaque église notifie ses
 * propres fidèles seulement, rôle membre dans cette église, fiche
 * membre non inactive quand elle existe, préférence « Ne pas rappeler
 * les activités » respectée. Aucun fidèle de la mère ne reçoit une
 * activité de la tutelle, aucun fidèle de la tutelle ne reçoit une
 * activité de la mère.
 *
 * Déclencheurs, rien d'autre.
 * Publication, création publiée ou passage brouillon vers publié,
 * activité à venir seulement. Brouillon silencieux, activité passée
 * publiée en historique silencieuse.
 * Modification importante seulement, activité déjà publiée et date ou
 * lieu changé. Titre, description, responsable, photo et visibilité
 * ne notifient jamais.
 * Aucun doublon. Publication une fois par activité et par fidèle,
 * même après dépublication et republication. Modification une fois
 * par couple date et lieu atteint, par activité et par fidèle.
 *
 * Cloche d'abord, ligne application réelle, badge des non lues.
 * Push ensuite, seulement aux fidèles nouvellement notifiés et
 * seulement si un jeton FCM actif de cette église existe.
 */

export interface ActiviteNotifiable {
  id: string;
  church_id: string;
  titre: string;
  date_heure: string | Date;
  lieu?: string | null;
  statut: string;
}

export interface NotificationActiviteCreee {
  churchId: string;
  activiteId: string;
  type: "activite_publiee" | "activite_modifiee";
  titre: string;
  message: string;
  memberIds: string[];
  destinataires: number;
}

type Executeur = Pool | PoolClient;

const instant = (valeur: string | Date): number =>
  valeur instanceof Date ? valeur.getTime() : Date.parse(valeur);

const lieuNormalise = (lieu: string | null | undefined): string =>
  (lieu ?? "").trim().replace(/\s+/g, " ").toLowerCase();

/** Événement à notifier, ou null. Fonction pure, règle ci-dessus. */
export function evenementNotificationActivite(
  avant: ActiviteNotifiable | null,
  apres: ActiviteNotifiable,
  maintenant = new Date(),
): { type: "activite_publiee" | "activite_modifiee"; cle: string } | null {
  if (apres.statut !== "publié") return null;
  const dateApres = instant(apres.date_heure);
  if (Number.isNaN(dateApres)) return null;

  if (!avant || avant.statut !== "publié") {
    if (dateApres < maintenant.getTime()) return null;
    return { type: "activite_publiee", cle: `activite_publiee:${apres.id}` };
  }

  const dateChangee = instant(avant.date_heure) !== dateApres;
  const lieuChange = lieuNormalise(avant.lieu) !== lieuNormalise(apres.lieu);
  if (!dateChangee && !lieuChange) return null;
  // Une activité déjà passée ne rappelle personne. Un report depuis
  // une date à venir notifie, même vers une date déjà passée.
  if (instant(avant.date_heure) < maintenant.getTime()) return null;
  return {
    type: "activite_modifiee",
    cle:
      `activite_modifiee:${apres.id}:` +
      `${new Date(dateApres).toISOString()}|${lieuNormalise(apres.lieu)}`,
  };
}

function messageActivite(
  activite: ActiviteNotifiable,
  fuseau: string,
): string {
  let quand = "";
  try {
    quand = new Intl.DateTimeFormat("fr-FR", {
      timeZone: fuseau,
      day: "numeric",
      month: "long",
      hour: "2-digit",
      minute: "2-digit",
    }).format(new Date(instant(activite.date_heure)));
  } catch {
    quand = new Date(instant(activite.date_heure)).toISOString();
  }
  const lieu = (activite.lieu ?? "").trim();
  return lieu
    ? `${activite.titre}, le ${quand}, ${lieu}.`
    : `${activite.titre}, le ${quand}.`;
}

/**
 * Crée les lignes cloche des destinataires éligibles. Peut tourner
 * dans une transaction, correction comprise. Le push part après,
 * par envoyerPushNotificationActivite, jamais avant un commit.
 */
export async function creerNotificationsActivite(
  db: Executeur,
  avant: ActiviteNotifiable | null,
  apres: ActiviteNotifiable,
): Promise<NotificationActiviteCreee | null> {
  const evenement = evenementNotificationActivite(avant, apres);
  if (!evenement) return null;

  const { rows: eglises } = await db.query<{ fuseau_horaire: string | null }>(
    `SELECT fuseau_horaire FROM churches WHERE id = $1`,
    [apres.church_id],
  );
  const titre =
    evenement.type === "activite_publiee"
      ? "Nouvelle activité"
      : "Activité modifiée";
  const message = messageActivite(
    apres,
    eglises[0]?.fuseau_horaire ?? "Africa/Abidjan",
  );

  const { rows } = await db.query<{ user_id: string; member_id: string | null }>(
    `WITH destinataires AS (
       SELECT cu.user_id, m.id AS member_id
         FROM church_users cu
         JOIN users u ON u.id = cu.user_id
         LEFT JOIN members m
           ON m.id = u.member_id AND m.church_id = cu.church_id
        WHERE cu.church_id = $1
          AND cu.role = 'membre'
          AND (m.id IS NULL OR m.status <> 'inactif')
          AND coalesce(m.activites_ne_pas_rappeler, false) = false
     ), inserees AS (
       INSERT INTO notifications
         (church_id, user_id, canal, titre, message, statut, type,
          reference_id, cle_dedoublonnage)
       SELECT $1, d.user_id, 'application', $2, $3, 'en_attente', $4, $5, $6
         FROM destinataires d
       ON CONFLICT DO NOTHING
       RETURNING user_id
     )
     SELECT i.user_id, d.member_id
       FROM inserees i
       JOIN destinataires d ON d.user_id = i.user_id`,
    [apres.church_id, titre, message, evenement.type, apres.id, evenement.cle],
  );

  return {
    churchId: apres.church_id,
    activiteId: apres.id,
    type: evenement.type,
    titre,
    message,
    memberIds: rows
      .map((r) => r.member_id)
      .filter((id): id is string => typeof id === "string" && id.length > 0),
    destinataires: rows.length,
  };
}

/** Push aux seuls nouveaux destinataires. Ne relance jamais. */
export async function envoyerPushNotificationActivite(
  db: Pool,
  notification: NotificationActiviteCreee | null,
): Promise<void> {
  if (!notification || notification.destinataires === 0) return;
  await notifierMembresActivite(db, {
    churchId: notification.churchId,
    memberIds: notification.memberIds,
    titre: notification.titre,
    corps: notification.message,
    type: notification.type,
    activiteId: notification.activiteId,
  });
}

/**
 * Chemin CRUD. La publication ne tombe jamais pour une notification.
 * Échec journalisé, activité conservée, aucun doublon au rejeu.
 */
export async function notifierActiviteApresEcriture(
  db: Pool,
  avant: ActiviteNotifiable | null,
  apres: ActiviteNotifiable,
): Promise<void> {
  try {
    const notification = await creerNotificationsActivite(db, avant, apres);
    await envoyerPushNotificationActivite(db, notification);
  } catch (e) {
    console.error(
      "Notification activité impossible, activité conservée.",
      e instanceof Error ? e.message : e,
    );
  }
}
