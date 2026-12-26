import type { Pool, PoolClient } from "pg";
import type { FetchLike } from "./paiements_paypal.js";
import { tauxConversionDuJour } from "./taux_change_serveur.js";
import { deduirePaysFacturation } from "./pays_facturation.js";

/**
 * Pack Go vendu avec l'abonnement, même facture, même commande.
 * Prix annuel de la grille pays et devise de l'église mère,
 * jamais un montant client. Devise hors FCFA, XOF et XAF,
 * ligne pack convertie en FCFA côté serveur au taux existant
 * puis figée sur la facture. Sans prix ou sans taux, refus
 * honnête, aucun prix ni taux inventé.
 */

export const TAILLES_PACK_GO = [5, 10, 25] as const;
export const DUREES_PACK_ANNEES = [1, 3, 10] as const;

export interface ChoixPackGo {
  taille_go: number;
  duree_annees: number;
}

export interface LignePackGo {
  pack_taille_go: number | null;
  pack_duree_annees: number | null;
  /** Prix annuel grille, dans pack_devise. */
  pack_prix_annuel: number | null;
  pack_devise: string | null;
  pack_pays: string | null;
  /** Ligne pack totale figée en FCFA, prix annuel fois durée. */
  montant_pack_fcfa: number;
}

export const LIGNE_PACK_VIDE: LignePackGo = {
  pack_taille_go: null,
  pack_duree_annees: null,
  pack_prix_annuel: null,
  pack_devise: null,
  pack_pays: null,
  montant_pack_fcfa: 0,
};

export interface CataloguePackGo {
  taille_go: number;
  prix_montant: number | null;
  prix_devise: string | null;
  pays: string | null;
  etat: "configure" | "a_configurer";
}

/** Choix client normalisé. Les deux champs ou aucun. */
export function choixPackGo(corps: {
  pack_taille_go?: number | null;
  pack_duree_annees?: number | null;
}): ChoixPackGo | null | "incoherent" {
  const taille = corps.pack_taille_go ?? null;
  const duree = corps.pack_duree_annees ?? null;
  if (taille === null && duree === null) return null;
  if (taille === null || duree === null) return "incoherent";
  return { taille_go: taille, duree_annees: duree };
}

function nombreOuNull(valeur: unknown): number | null {
  if (valeur === null || valeur === undefined || valeur === "") return null;
  const nombre = Number(valeur);
  return Number.isFinite(nombre) ? nombre : null;
}

/**
 * Champs pack exposés par aperçu, commande, facture, reçu et
 * historique. Anciennes factures sans ligne pack, abonnement
 * égal au total, pack à zéro, champs pack à null.
 */
export function champsPackFacture(facture: Record<string, unknown>) {
  const total = nombreOuNull(facture.montant_fcfa) ?? 0;
  const montantPack = nombreOuNull(facture.montant_pack_fcfa) ?? 0;
  const montantAbonnement =
    nombreOuNull(facture.montant_abonnement_fcfa) ?? total - montantPack;
  return {
    montant_abonnement_fcfa: montantAbonnement,
    montant_pack_fcfa: montantPack,
    montant_fcfa: total,
    pack_taille_go: nombreOuNull(facture.pack_taille_go),
    pack_duree_annees: nombreOuNull(facture.pack_duree_annees),
    pack_prix_annuel: nombreOuNull(facture.pack_prix_annuel),
    pack_devise:
      typeof facture.pack_devise === "string" ? facture.pack_devise : null,
    pack_pays:
      typeof facture.pack_pays === "string" ? facture.pack_pays : null,
  };
}

async function paysDeviseMere(
  db: Pool | PoolClient,
  mereId: string,
): Promise<{ pays: string | null; devise: string | null }> {
  const { rows } = await db.query<{
    pays: string | null;
    pays_facturation_iso: string | null;
    devise: string | null;
  }>(
    `SELECT pays, pays_facturation_iso, devise FROM churches WHERE id = $1`,
    [mereId],
  );
  const deduit = deduirePaysFacturation(
    rows[0]?.pays_facturation_iso ?? rows[0]?.pays,
  );
  return {
    pays: deduit?.pays_facturation_iso ?? rows[0]?.pays ?? null,
    devise: deduit?.devise ?? rows[0]?.devise ?? null,
  };
}

/** Catalogue des packs de la mère, prix grille ou à configurer. */
export async function cataloguePacksMere(
  db: Pool | PoolClient,
  mereId: string,
): Promise<CataloguePackGo[]> {
  const { pays, devise } = await paysDeviseMere(db, mereId);
  const grille =
    pays && devise
      ? (
          await db.query<{ taille_go: number; montant: string | number }>(
            `SELECT taille_go, montant
               FROM enseignements_audio_grille_prix
              WHERE pays = $1 AND devise = $2 AND actif = true`,
            [pays, devise],
          )
        ).rows
      : [];
  return TAILLES_PACK_GO.map((taille) => {
    const ligne = grille.find((g) => Number(g.taille_go) === taille);
    const prix = ligne ? Number(ligne.montant) : null;
    const configure = prix !== null && Number.isFinite(prix) && prix > 0;
    return {
      taille_go: taille,
      prix_montant: configure ? prix : null,
      prix_devise: configure ? devise : null,
      pays,
      etat: configure ? ("configure" as const) : ("a_configurer" as const),
    };
  });
}

export interface PrixPackAnnuel {
  montant: number;
  devise: string;
  pays: string;
}

/** Prix annuel grille d'une taille, pays et devise de la mère. */
export async function prixPackAnnuel(
  db: Pool | PoolClient,
  mereId: string,
  tailleGo: number,
): Promise<PrixPackAnnuel | null> {
  const { pays, devise } = await paysDeviseMere(db, mereId);
  if (!pays || !devise) return null;
  const { rows } = await db.query<{ montant: string | number }>(
    `SELECT montant FROM enseignements_audio_grille_prix
      WHERE pays = $1 AND devise = $2 AND taille_go = $3
        AND actif = true`,
    [pays, devise, tailleGo],
  );
  const montant = rows[0] ? Number(rows[0].montant) : null;
  if (montant === null || !Number.isFinite(montant) || montant <= 0) {
    return null;
  }
  return { montant, devise, pays };
}

export function estDeviseFcfa(devise: string): boolean {
  const code = devise.trim().toUpperCase();
  return code === "FCFA" || code === "XOF" || code === "XAF";
}

/**
 * Ligne pack figée en FCFA. Prix annuel fois durée, converti
 * au taux serveur existant si la devise grille n'est pas FCFA.
 * Arrondi au FCFA entier, total facture exact en lignes.
 * Null sans taux réel.
 */
export async function lignePackFcfa(
  prix: PrixPackAnnuel,
  choix: ChoixPackGo,
  fetchImpl: FetchLike,
  baseUrl?: string,
): Promise<LignePackGo | null> {
  const totalDevise = prix.montant * choix.duree_annees;
  let montantPackFcfa: number;
  if (estDeviseFcfa(prix.devise)) {
    montantPackFcfa = Math.round(totalDevise);
  } else {
    const taux = await tauxConversionDuJour(
      prix.devise,
      "XOF",
      fetchImpl,
      baseUrl,
    );
    if (!taux) return null;
    montantPackFcfa = Math.round(totalDevise * taux.taux);
  }
  if (montantPackFcfa <= 0) return null;
  return {
    pack_taille_go: choix.taille_go,
    pack_duree_annees: choix.duree_annees,
    pack_prix_annuel: prix.montant,
    pack_devise: prix.devise,
    pack_pays: prix.pays,
    montant_pack_fcfa: montantPackFcfa,
  };
}

export type ResultatLignePack =
  | { ligne: LignePackGo }
  | { erreur: "prix_a_configurer" | "taux_indisponible" };

/** Résout le choix pack d'une requête contre la grille mère. */
export async function resoudreLignePack(
  db: Pool | PoolClient,
  mereId: string,
  choix: ChoixPackGo | null,
  fetchImpl: FetchLike,
  baseUrl?: string,
): Promise<ResultatLignePack> {
  if (!choix) return { ligne: { ...LIGNE_PACK_VIDE } };
  const prix = await prixPackAnnuel(db, mereId, choix.taille_go);
  if (!prix) return { erreur: "prix_a_configurer" };
  const ligne = await lignePackFcfa(prix, choix, fetchImpl, baseUrl);
  if (!ligne) return { erreur: "taux_indisponible" };
  return { ligne };
}

/**
 * Crée le pack en attente lié à la facture, à la commande
 * seulement. Idempotent par l'index unique partiel, une
 * reprise de facture pending ne crée jamais un deuxième pack.
 */
export async function creerPackLieFacture(
  db: Pool | PoolClient,
  factureId: string,
  mereId: string,
  ligne: LignePackGo,
): Promise<void> {
  if (ligne.pack_taille_go === null || ligne.pack_duree_annees === null) {
    return;
  }
  await db.query(
    `INSERT INTO enseignements_audio_packs
       (church_id, taille_go, duree_annees, statut, origine,
        prix_montant, prix_devise, pays, montant_fcfa,
        facture_abonnement_id)
     VALUES ($1,$2,$3,'en_attente_paiement','paiement',$4,$5,$6,$7,$8)
     ON CONFLICT (facture_abonnement_id)
       WHERE facture_abonnement_id IS NOT NULL
     DO NOTHING`,
    [
      mereId,
      ligne.pack_taille_go,
      ligne.pack_duree_annees,
      ligne.pack_prix_annuel,
      ligne.pack_devise,
      ligne.pack_pays,
      ligne.montant_pack_fcfa,
      factureId,
    ],
  );
}

/** Annulation facture pending, pack lié en attente annulé aussi. */
export async function annulerPackLieFacture(
  db: Pool | PoolClient,
  factureId: string,
): Promise<void> {
  await db.query(
    `UPDATE enseignements_audio_packs SET statut = 'annule'
      WHERE facture_abonnement_id = $1
        AND statut = 'en_attente_paiement'`,
    [factureId],
  );
}

/**
 * Activation du pack lié, dans la transaction du paiement
 * vérifié. Expiration selon la durée propre du pack. Pack
 * déjà actif, dates gardées. Ligne absente malgré une facture
 * avec pack, pack actif créé depuis les champs figés facture.
 */
export async function activerPackLieFacture(
  client: PoolClient,
  facture: Record<string, unknown> & { id: string; church_id: string },
  moyenPaiement: string,
  paypalCaptureId?: string | null,
): Promise<void> {
  const { rows } = await client.query(
    `UPDATE enseignements_audio_packs
        SET statut = 'actif', moyen_paiement = $2,
            paypal_capture_id = COALESCE($3, paypal_capture_id),
            total_fige_montant = montant_fcfa,
            total_fige_devise = 'FCFA', paye_le = now(),
            date_debut = CURRENT_DATE,
            date_expiration =
              CURRENT_DATE + (COALESCE(duree_annees, 1) * INTERVAL '1 year')
      WHERE facture_abonnement_id = $1
        AND statut = 'en_attente_paiement'
     RETURNING id`,
    [facture.id, moyenPaiement, paypalCaptureId ?? null],
  );
  if (rows.length > 0) return;
  const champs = champsPackFacture(facture);
  if (champs.pack_taille_go === null || champs.pack_duree_annees === null) {
    return;
  }
  await client.query(
    `INSERT INTO enseignements_audio_packs
       (church_id, taille_go, duree_annees, statut, origine,
        prix_montant, prix_devise, pays, montant_fcfa,
        moyen_paiement, paypal_capture_id,
        total_fige_montant, total_fige_devise, paye_le,
        date_debut, date_expiration, facture_abonnement_id)
     VALUES ($1,$2,$3,'actif','paiement',$4,$5,$6,$7,$8,$9,$7,
             'FCFA',now(),CURRENT_DATE,
             CURRENT_DATE + ($3 * INTERVAL '1 year'),$10)
     ON CONFLICT (facture_abonnement_id)
       WHERE facture_abonnement_id IS NOT NULL
     DO NOTHING`,
    [
      facture.church_id,
      champs.pack_taille_go,
      champs.pack_duree_annees,
      champs.pack_prix_annuel,
      champs.pack_devise,
      champs.pack_pays,
      champs.montant_pack_fcfa,
      moyenPaiement,
      paypalCaptureId ?? null,
      facture.id,
    ],
  );
}
