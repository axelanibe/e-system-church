import type { Pool, PoolClient } from "pg";

/**
 * Tutelle après inscription unique.
 *
 * Le compte de l'église autonome ne change jamais d'identifiant.
 * Avant acceptation, parent_church_id reste nul et la mère ne voit
 * ni membres, ni finances, ni historique. À l'acceptation, seul
 * parent_church_id change. Toutes les données restent dans la même
 * église, avec les mêmes identifiants.
 */

export type OrigineTutelle = "inscription" | "code_eglise" | "code_tutelle";

export interface MereTutelle {
  id: string;
  code: string;
  name: string;
  city: string | null;
  parent_church_id: string | null;
  status: string;
  type_organisation: string;
  niveau_organisation: string;
}

export interface ResolutionTutelle {
  parent: MereTutelle;
  codeTutelleId: string | null;
  origine: OrigineTutelle;
}

export type ErreurTutelle = {
  ok: false;
  status: number;
  error: string;
  message: string;
};

export type ResultatResolutionTutelle =
  | ({ ok: true } & ResolutionTutelle)
  | ErreurTutelle;

export function normaliserCodeTutelle(code: string): string {
  return code.trim().toUpperCase().replace(/\s+/g, "");
}

function erreur(
  status: number,
  error: string,
  message: string,
): ErreurTutelle {
  return { ok: false, status, error, message };
}

async function lireEglise(
  client: Pool | PoolClient,
  id: string,
  verrouiller = false,
): Promise<MereTutelle | null> {
  const { rows } = await client.query<MereTutelle>(
    `SELECT id, code, name, city, parent_church_id, status,
            type_organisation, niveau_organisation
       FROM churches
      WHERE id = $1${verrouiller ? " FOR UPDATE" : ""}`,
    [id],
  );
  return rows[0] ?? null;
}

export async function resoudreMereTutelle(
  client: Pool | PoolClient,
  entree: {
    code?: string | null;
    parentChurchId?: string | null;
    origineInscription?: boolean;
    verrouiller?: boolean;
  },
): Promise<ResultatResolutionTutelle> {
  let parent: MereTutelle | null = null;
  let codeTutelleId: string | null = null;
  let origine: OrigineTutelle = entree.origineInscription
    ? "inscription"
    : "code_eglise";

  if (entree.parentChurchId) {
    parent = await lireEglise(
      client,
      entree.parentChurchId,
      entree.verrouiller !== false,
    );
  } else if (entree.code) {
    const code = normaliserCodeTutelle(entree.code);
    if (code.startsWith("ESC-T-")) {
      origine = entree.origineInscription ? "inscription" : "code_tutelle";
      const { rows } = await client.query<{
        id: string;
        church_id: string;
        status: string;
      }>(
        `SELECT id, church_id, status
           FROM codes_tutelle
          WHERE code = $1${entree.verrouiller === false ? "" : " FOR UPDATE"}`,
        [code],
      );
      const ligne = rows[0];
      if (!ligne) {
        return erreur(
          400,
          "code_tutelle_invalide",
          "Ce code de tutelle est inconnu.",
        );
      }
      if (ligne.status === "utilise") {
        return erreur(
          400,
          "code_tutelle_invalide",
          "Ce code de tutelle a déjà été utilisé, il n'est plus valide.",
        );
      }
      if (ligne.status === "annule") {
        return erreur(
          400,
          "code_tutelle_invalide",
          "Ce code de tutelle a été annulé.",
        );
      }
      codeTutelleId = ligne.id;
      parent = await lireEglise(
        client,
        ligne.church_id,
        entree.verrouiller !== false,
      );
    } else {
      const { rows } = await client.query<MereTutelle>(
        `SELECT id, code, name, city, parent_church_id, status,
                type_organisation, niveau_organisation
           FROM churches
          WHERE code = $1${entree.verrouiller === false ? "" : " FOR UPDATE"}`,
        [code],
      );
      parent = rows[0] ?? null;
    }
  }

  // Garde racine lot 1A, profondeur maximale un. Une tutelle ne
  // devient jamais mère. Réponse neutre identique, aucune identité
  // ni aucun statut d'une autre église révélé au demandeur.
  if (!parent || parent.status !== "active" || parent.parent_church_id !== null) {
    return erreur(
      400,
      "invalid_parent",
      "Église mère introuvable, inactive ou déjà sous tutelle.",
    );
  }
  return { ok: true, parent, codeTutelleId, origine };
}

export interface SnapshotTransfert {
  membres: number;
  contributions: number;
  depenses: number;
  mouvements_caisse: number;
  historique: number;
  pris_le: string;
}

/**
 * Comptes seulement. Aucun nom, aucun détail financier et aucun
 * historique ne partent vers la mère avant son acceptation.
 */
export async function snapshotTransfert(
  client: Pool | PoolClient,
  churchId: string,
): Promise<SnapshotTransfert> {
  const { rows } = await client.query<{
    membres: number;
    contributions: number;
    depenses: number;
    mouvements_caisse: number;
    historique: number;
  }>(
    `SELECT
       (SELECT count(*)::int FROM members WHERE church_id = $1) AS membres,
       (SELECT count(*)::int FROM contributions WHERE church_id = $1) AS contributions,
       (SELECT count(*)::int FROM depenses WHERE church_id = $1) AS depenses,
       (SELECT count(*)::int FROM caisse_mouvements WHERE church_id = $1) AS mouvements_caisse,
       (SELECT count(*)::int FROM audit_logs WHERE church_id = $1) AS historique`,
    [churchId],
  );
  const ligne = rows[0];
  return {
    membres: ligne?.membres ?? 0,
    contributions: ligne?.contributions ?? 0,
    depenses: ligne?.depenses ?? 0,
    mouvements_caisse: ligne?.mouvements_caisse ?? 0,
    historique: ligne?.historique ?? 0,
    pris_le: new Date().toISOString(),
  };
}

/**
 * Garde racine lot 1A pour l'église actrice. Une église sous
 * tutelle garde tous ses autres modules, mais ne crée, n'accepte,
 * n'importe et ne génère aucun code d'annexe. Ligne verrouillée
 * dans la transaction appelante, aucune course avec un rattachement.
 */
export async function verifierEgliseRacine(
  client: Pool | PoolClient,
  churchId: string,
): Promise<ErreurTutelle | null> {
  const eglise = await lireEglise(client, churchId, true);
  if (!eglise || eglise.status !== "active") {
    return erreur(400, "invalid_church", "Église introuvable ou inactive.");
  }
  if (eglise.parent_church_id !== null) {
    return erreur(
      403,
      "tutelle_sans_annexe",
      "Une église sous tutelle ne peut pas avoir d'annexe.",
    );
  }
  return null;
}

export async function verifierEgliseAutonomeSansAnnexe(
  client: Pool | PoolClient,
  churchId: string,
): Promise<ErreurTutelle | null> {
  const eglise = await lireEglise(client, churchId, true);
  if (!eglise || eglise.status !== "active") {
    return erreur(400, "invalid_church", "Église introuvable ou inactive.");
  }
  if (eglise.parent_church_id !== null) {
    return erreur(
      409,
      "deja_sous_tutelle",
      "Cette église est déjà sous tutelle. Aucun second compte ne sera créé.",
    );
  }
  const { rows } = await client.query<{ n: number }>(
    `SELECT count(*)::int AS n FROM churches WHERE parent_church_id = $1`,
    [churchId],
  );
  if ((rows[0]?.n ?? 0) > 0) {
    return erreur(
      409,
      "eglise_avec_annexes",
      "Une église qui a déjà des annexes ne peut pas devenir annexe.",
    );
  }
  return null;
}

export async function notifierAdminsEglise(
  client: Pool | PoolClient,
  entree: {
    churchId: string;
    type: string;
    referenceId: string;
    titre: string;
    message: string;
  },
): Promise<void> {
  await client.query(
    `INSERT INTO notifications
       (church_id, user_id, canal, titre, message, statut, type, reference_id,
        cle_dedoublonnage)
     SELECT $1, cu.user_id, 'application', $2, $3, 'en_attente', $4, $5,
            $6
       FROM church_users cu
      WHERE cu.church_id = $1 AND cu.role = 'admin_eglise'
     ON CONFLICT DO NOTHING`,
    [
      entree.churchId,
      entree.titre,
      entree.message,
      entree.type,
      entree.referenceId,
      `${entree.type}:${entree.referenceId}`,
    ],
  );
}

export async function creerDemandeTutelle(
  client: PoolClient,
  entree: {
    churchId: string;
    churchName: string;
    demandeurUserId: string;
    resolution: ResolutionTutelle;
    message?: string | null;
  },
): Promise<{
  id: string;
  status: string;
  parent_church_id: string;
  parent_nom: string;
  origine: OrigineTutelle;
  transfert_snapshot: SnapshotTransfert;
  created_at: string;
}> {
  const snapshot = await snapshotTransfert(client, entree.churchId);
  const { rows } = await client.query<{
    id: string;
    status: string;
    created_at: string;
  }>(
    `INSERT INTO rattachements
       (church_id, parent_church_id, status, code_tutelle_id, origine,
        demandeur_user_id, message, transfert_snapshot)
     VALUES ($1, $2, 'en_attente', $3, $4, $5, $6, $7::jsonb)
     RETURNING id, status, created_at`,
    [
      entree.churchId,
      entree.resolution.parent.id,
      entree.resolution.codeTutelleId,
      entree.resolution.origine,
      entree.demandeurUserId,
      entree.message?.trim() || null,
      JSON.stringify(snapshot),
    ],
  );
  const demande = rows[0];
  await notifierAdminsEglise(client, {
    churchId: entree.resolution.parent.id,
    type: "tutelle.demande",
    referenceId: demande.id,
    titre: `Demande de tutelle de ${entree.churchName}`,
    message:
      `${entree.churchName} demande à passer sous votre tutelle. ` +
      "Acceptez ou refusez dans Notifications.",
  });
  return {
    id: demande.id,
    status: demande.status,
    parent_church_id: entree.resolution.parent.id,
    parent_nom: entree.resolution.parent.name,
    origine: entree.resolution.origine,
    transfert_snapshot: snapshot,
    created_at: demande.created_at,
  };
}
