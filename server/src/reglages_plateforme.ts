import type { Pool, PoolClient } from "pg";

/**
 * Réglages Plateforme réels (migration 068) : offres d'abonnement
 * en FCFA, durée d'essai gratuit, jours de grâce avant la lecture
 * seule. Une seule ligne en base (id = 1), modifiée par le
 * super_admin seulement via PUT /plateforme/reglages.
 *
 * Lecture seule ici, aucune écriture : table absente (migration pas
 * encore appliquée) ou ligne absente, les valeurs par défaut
 * validées par Axel le 12 novembre 2026 s'appliquent, comme avant.
 */

export interface ReglagesPlateforme {
  offre_1_an_fcfa: number;
  offre_3_ans_fcfa: number;
  offre_10_ans_fcfa: number;
  essai_jours: number;
  grace_jours: number;
  updated_at: string | Date | null;
  updated_by: string | null;
}

/** Valeurs par défaut, repli quand la table ou la ligne manque. */
export const REGLAGES_PLATEFORME_DEFAUTS: ReglagesPlateforme = {
  offre_1_an_fcfa: 150000,
  offre_3_ans_fcfa: 405000,
  offre_10_ans_fcfa: 1200000,
  essai_jours: 30,
  grace_jours: 5,
  updated_at: null,
  updated_by: null,
};

/** Tarifs par durée en années, forme attendue par l'application. */
export function tarifsDepuisReglages(
  reglages: ReglagesPlateforme,
): Record<number, number> {
  return {
    1: reglages.offre_1_an_fcfa,
    3: reglages.offre_3_ans_fcfa,
    10: reglages.offre_10_ans_fcfa,
  };
}

/**
 * Lit les réglages. `db` peut être le pool ou un client déjà en
 * transaction (création d'église, prolongation). L'existence de la
 * table est vérifiée par to_regclass avant la lecture : interroger
 * une table absente dans une transaction l'avorterait, le repli
 * doit rester propre. Erreur 42P01 rattrapée aussi, au cas où la
 * table disparaît entre les deux requêtes. Toute autre erreur
 * remonte, aucun repli silencieux.
 */
export async function lireReglages(
  db: Pool | PoolClient,
): Promise<ReglagesPlateforme> {
  const { rows: tableRows } = await db.query<{ existe: boolean }>(
    `SELECT to_regclass('reglages_plateforme') IS NOT NULL AS existe`,
  );
  if (!tableRows[0]?.existe) return { ...REGLAGES_PLATEFORME_DEFAUTS };
  try {
    const { rows } = await db.query<ReglagesPlateforme>(
      `SELECT offre_1_an_fcfa, offre_3_ans_fcfa, offre_10_ans_fcfa,
              essai_jours, grace_jours, updated_at, updated_by
         FROM reglages_plateforme WHERE id = 1`,
    );
    const ligne = rows[0];
    if (!ligne) return { ...REGLAGES_PLATEFORME_DEFAUTS };
    return {
      offre_1_an_fcfa: Number(ligne.offre_1_an_fcfa),
      offre_3_ans_fcfa: Number(ligne.offre_3_ans_fcfa),
      offre_10_ans_fcfa: Number(ligne.offre_10_ans_fcfa),
      essai_jours: Number(ligne.essai_jours),
      grace_jours: Number(ligne.grace_jours),
      updated_at: ligne.updated_at ?? null,
      updated_by: ligne.updated_by ?? null,
    };
  } catch (e) {
    if ((e as { code?: string })?.code === "42P01") {
      return { ...REGLAGES_PLATEFORME_DEFAUTS };
    }
    throw e;
  }
}

export interface PrixPackEspace { taille_go: number; montant_fcfa: number; }
export const PRIX_PACKS_ESPACE_DEFAUTS: PrixPackEspace[] = [
  { taille_go: 5, montant_fcfa: 10000 },
  { taille_go: 10, montant_fcfa: 18000 },
  { taille_go: 25, montant_fcfa: 40000 },
];

export async function lirePrixPacksEspace(db: Pool | PoolClient): Promise<PrixPackEspace[]> {
  const { rows: tableRows } = await db.query<{ existe: boolean }>(
    `SELECT to_regclass('enseignements_audio_grille_prix') IS NOT NULL AS existe`);
  if (!tableRows[0]?.existe) return PRIX_PACKS_ESPACE_DEFAUTS.map(p => ({...p}));
  const { rows } = await db.query<{ taille_go:number; montant:string }>(
    `SELECT taille_go, montant FROM enseignements_audio_grille_prix
      WHERE pays='CI' AND devise='FCFA' AND actif=true ORDER BY taille_go`);
  return PRIX_PACKS_ESPACE_DEFAUTS.map(defaut => {
    const ligne = rows.find(r => Number(r.taille_go) === defaut.taille_go);
    return { taille_go: defaut.taille_go,
      montant_fcfa: ligne ? Number(ligne.montant) : defaut.montant_fcfa };
  });
}

export interface PrixPackCanada { taille_go: number; montant_cad: number; }
export const PRIX_PACKS_CANADA_DEFAUTS: PrixPackCanada[] = [
  { taille_go: 5, montant_cad: 60 },
  { taille_go: 10, montant_cad: 100 },
  { taille_go: 25, montant_cad: 200 },
];

export async function lirePrixPacksCanada(db: Pool | PoolClient): Promise<PrixPackCanada[]> {
  const { rows: tableRows } = await db.query<{ existe: boolean }>(
    `SELECT to_regclass('enseignements_audio_grille_prix') IS NOT NULL AS existe`);
  if (!tableRows[0]?.existe) return PRIX_PACKS_CANADA_DEFAUTS.map(p => ({...p}));
  const { rows } = await db.query<{ taille_go:number; montant:string }>(
    `SELECT taille_go, montant FROM enseignements_audio_grille_prix
      WHERE pays='CA' AND devise='CAD' AND actif=true ORDER BY taille_go`);
  return PRIX_PACKS_CANADA_DEFAUTS.map(defaut => {
    const ligne = rows.find(r => Number(r.taille_go) === defaut.taille_go);
    return { taille_go: defaut.taille_go,
      montant_cad: ligne ? Number(ligne.montant) : defaut.montant_cad };
  });
}
