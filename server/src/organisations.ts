/**
 * Organisations chrétiennes, lot validé par Axel le 22 décembre 2026.
 *
 * Tenant interne unique, table churches réutilisée. Le type sépare
 * les configurations, le vocabulaire et les prix. Le niveau sépare
 * racine et satellite. Église inchangée, configuration historique.
 *
 * Mouvement, Leader seul au sommet, bureau, secrétariat, responsables.
 * Cellule simple locale, Président, responsables, réunions.
 * Association, Bureau national, Président, Vice-président,
 * secrétariat, responsables. Satellite association, président simple.
 *
 * Prix serveur seulement. Cellules gratuites, stockage payé seulement.
 * Mouvements, proposition ci-dessous, zéro gigaoctet inclus.
 * Facturation désactivée, confirmation Axel requise avant activation
 * des montants. Aucun blocage quota pendant cette désactivation.
 */

export type TypeOrganisation =
  | "eglise"
  | "mouvement"
  | "cellule"
  | "association";
export type NiveauOrganisation = "racine" | "satellite";

export const TYPES_ORGANISATION: readonly TypeOrganisation[] = [
  "eglise",
  "mouvement",
  "cellule",
  "association",
];

export function normaliserTypeOrganisation(
  valeur: unknown,
): TypeOrganisation {
  return valeur === "mouvement" || valeur === "cellule" || valeur === "association"
    ? valeur
    : "eglise";
}

export function normaliserNiveauOrganisation(
  valeur: unknown,
  parentChurchId?: string | null,
): NiveauOrganisation {
  if (valeur === "satellite" || valeur === "racine") return valeur;
  return parentChurchId ? "satellite" : "racine";
}

export interface ConfigurationOrganisation {
  type_organisation: TypeOrganisation;
  niveau_organisation: NiveauOrganisation;
  libelle: string;
  libelle_niveau: string;
  vocabulaire: {
    organisation: string;
    racine: string;
    satellite: string;
    membre: string;
    responsable: string;
    dirigeant: string;
    lieu: string;
  };
  gouvernance: string[];
  departements: Array<{ nom: string; pole: string }>;
  fonctions: string[];
  fonction_fondateur: string;
  departement_fondateur: string;
  /** Fonction sommitale unique dans toute l'organisation racine. */
  fonction_sommet_unique: string | null;
}

const VOCABULAIRE: Record<TypeOrganisation, ConfigurationOrganisation["vocabulaire"]> = {
  eglise: {
    organisation: "Église",
    racine: "Église mère",
    satellite: "Annexe",
    membre: "Fidèle",
    responsable: "Responsable",
    dirigeant: "Pasteur Principal",
    lieu: "Temple",
  },
  mouvement: {
    organisation: "Mouvement",
    racine: "Mouvement",
    satellite: "Satellite",
    membre: "Membre",
    responsable: "Responsable",
    dirigeant: "Leader",
    lieu: "Siège",
  },
  cellule: {
    organisation: "Cellule",
    racine: "Cellule",
    satellite: "Satellite",
    membre: "Membre",
    responsable: "Responsable",
    dirigeant: "Président",
    lieu: "Lieu de réunion",
  },
  association: {
    organisation: "Association",
    racine: "Bureau national",
    satellite: "Satellite",
    membre: "Membre",
    responsable: "Responsable",
    dirigeant: "Président",
    lieu: "Siège",
  },
};

export function configurationOrganisation(
  typeBrut: unknown,
  niveauBrut: unknown,
  parentChurchId?: string | null,
): ConfigurationOrganisation {
  const type = normaliserTypeOrganisation(typeBrut);
  const niveau = normaliserNiveauOrganisation(niveauBrut, parentChurchId);
  const racine = niveau === "racine";

  if (type === "mouvement") {
    return {
      type_organisation: type,
      niveau_organisation: niveau,
      libelle: "Mouvement",
      libelle_niveau: racine ? "Mouvement" : "Satellite",
      vocabulaire: VOCABULAIRE.mouvement,
      gouvernance: racine
        ? ["Leader", "Bureau", "Secrétariat", "Responsables"]
        : ["Responsable du satellite", "Bureau", "Secrétariat", "Responsables"],
      departements: [
        { nom: "Bureau", pole: "Gouvernance" },
        { nom: "Secrétariat", pole: "Gouvernance" },
        { nom: "Responsables", pole: "Gouvernance" },
        { nom: "Prière et intercession", pole: "Vie du mouvement" },
        { nom: "Évangélisation et missions", pole: "Vie du mouvement" },
        { nom: "Formation biblique", pole: "Service" },
        { nom: "Communication et médias", pole: "Service" },
        { nom: "Département financier", pole: "Service" },
      ],
      fonctions: racine
        ? ["Leader", "Secrétaire", "Responsable", "Membre", "Aucun"]
        : ["Responsable", "Secrétaire", "Membre", "Aucun"],
      fonction_fondateur: racine ? "Leader" : "Responsable",
      departement_fondateur: "Bureau",
      fonction_sommet_unique: racine ? "Leader" : null,
    };
  }

  if (type === "cellule") {
    return {
      type_organisation: type,
      niveau_organisation: "racine",
      libelle: "Cellule",
      libelle_niveau: "Cellule",
      vocabulaire: VOCABULAIRE.cellule,
      gouvernance: ["Président", "Responsables", "Réunions"],
      departements: [
        { nom: "Bureau", pole: "Gouvernance" },
        { nom: "Prière et intercession", pole: "Vie de l’association" },
        { nom: "Évangélisation et missions", pole: "Vie de l’association" },
        { nom: "Formation biblique", pole: "Service" },
        { nom: "Communication et médias", pole: "Service" },
      ],
      fonctions: ["Président", "Secrétaire", "Responsable", "Membre", "Aucun"],
      fonction_fondateur: "Président",
      departement_fondateur: "Bureau",
      fonction_sommet_unique: null,
    };
  }

  if (type === "association") {
    return {
      type_organisation: type,
      niveau_organisation: niveau,
      libelle: "Association",
      libelle_niveau: racine ? "Bureau national" : "Satellite",
      vocabulaire: VOCABULAIRE.association,
      gouvernance: racine
        ? [
            "Bureau national",
            "Président",
            "Vice-président",
            "Secrétariat",
            "Responsables",
          ]
        : ["Président", "Secrétariat", "Responsables"],
      departements: racine
        ? [
            { nom: "Bureau national", pole: "Gouvernance" },
            { nom: "Secrétariat", pole: "Gouvernance" },
            { nom: "Responsables", pole: "Gouvernance" },
            { nom: "Prière et intercession", pole: "Vie de l’association" },
            { nom: "Évangélisation et missions", pole: "Vie de l’association" },
            { nom: "Formation biblique", pole: "Service" },
            { nom: "Communication et médias", pole: "Service" },
            { nom: "Département financier", pole: "Service" },
          ]
        : [
            { nom: "Bureau", pole: "Gouvernance" },
            { nom: "Secrétariat", pole: "Gouvernance" },
            { nom: "Responsables", pole: "Gouvernance" },
            { nom: "Prière et intercession", pole: "Vie de l’association" },
            { nom: "Évangélisation et missions", pole: "Vie de l’association" },
            { nom: "Formation biblique", pole: "Service" },
            { nom: "Communication et médias", pole: "Service" },
            { nom: "Département financier", pole: "Service" },
          ],
      fonctions: racine
        ? [
            "Président",
            "Vice-président",
            "Secrétaire",
            "Responsable",
            "Membre",
            "Aucun",
          ]
        : ["Président", "Secrétaire", "Responsable", "Membre", "Aucun"],
      fonction_fondateur: "Président",
      departement_fondateur: racine ? "Bureau national" : "Bureau",
      fonction_sommet_unique: null,
    };
  }

  // Église, configuration historique inchangée. Les catalogues
  // historiques restent amorcés par seedCatalogues dans auth.ts.
  return {
    type_organisation: "eglise",
    niveau_organisation: niveau,
    libelle: "Église",
    libelle_niveau: racine ? "Église mère" : "Annexe",
    vocabulaire: VOCABULAIRE.eglise,
    gouvernance: ["Conseil de l’église", "Collège pastoral", "Secrétariat"],
    departements: [],
    fonctions: [],
    fonction_fondateur: "Pasteur Principal",
    departement_fondateur: "Conseil de l’église",
    fonction_sommet_unique: null,
  };
}

/** Proposition mouvements, montants non activés. */
export interface ForfaitMouvement {
  code: string;
  nom: string;
  membres_min: number;
  membres_max: number | null;
  prix_annuel_fcfa: number;
  stockage_inclus_octets: number;
}

export const FORFAITS_MOUVEMENT_PROPOSITION: readonly ForfaitMouvement[] = [
  { code: "mouvement_0_100", nom: "Mouvement 0 à 100", membres_min: 0, membres_max: 100, prix_annuel_fcfa: 0, stockage_inclus_octets: 0 },
  { code: "mouvement_101_300", nom: "Mouvement 101 à 300", membres_min: 101, membres_max: 300, prix_annuel_fcfa: 15000, stockage_inclus_octets: 0 },
  { code: "mouvement_301_500", nom: "Mouvement 301 à 500", membres_min: 301, membres_max: 500, prix_annuel_fcfa: 25000, stockage_inclus_octets: 0 },
  { code: "mouvement_501_1000", nom: "Mouvement 501 à 1 000", membres_min: 501, membres_max: 1000, prix_annuel_fcfa: 40000, stockage_inclus_octets: 0 },
  { code: "mouvement_1001_2000", nom: "Mouvement 1 001 à 2 000", membres_min: 1001, membres_max: 2000, prix_annuel_fcfa: 60000, stockage_inclus_octets: 0 },
];

export function forfaitMouvementRecommande(
  membres: number,
): ForfaitMouvement | null {
  return (
    FORFAITS_MOUVEMENT_PROPOSITION.find(
      (f) => membres >= f.membres_min && (f.membres_max === null || membres <= f.membres_max),
    ) ?? null
  );
}

/**
 * Prix serveur par type. Église, grille historique ailleurs, null ici.
 * Facturation mouvement, cellule et association désactivée jusqu'à confirmation
 * explicite d'Axel sur les montants. Stockage payé séparément, packs
 * existants. Aucun prix client accepté.
 */
export function tarificationOrganisation(
  typeBrut: unknown,
  membres: number,
) {
  const type = normaliserTypeOrganisation(typeBrut);
  if (type === "eglise") return null;
  if (type === "cellule") {
    return {
      type_organisation: type,
      facturation_active: false,
      confirmation_requise: true,
      gratuit: true,
      membres_max: null,
      stockage_inclus_octets: 0,
      stockage_paye_seulement: true,
      forfaits: [
        {
          code: "cellule_gratuit",
          nom: "Cellule, gratuit",
          membres_min: 0,
          membres_max: null,
          prix_annuel_fcfa: 0,
          stockage_inclus_octets: 0,
        },
      ],
      forfait_recommande: "cellule_gratuit",
      message: "Cellule gratuite. Stockage payé seulement, en pack séparé.",
    };
  }
  if (type === "association") {
    return {
      type_organisation: type,
      facturation_active: false,
      confirmation_requise: true,
      gratuit: false,
      membres_max: null,
      stockage_inclus_octets: 0,
      stockage_paye_seulement: true,
      forfaits: [],
      forfait_recommande: null,
      message:
        "Association, facturation désactivée. Montants à confirmer. Stockage payé seulement, en pack séparé.",
    };
  }
  const recommande = forfaitMouvementRecommande(membres);
  return {
    type_organisation: type,
    facturation_active: false,
    confirmation_requise: true,
    gratuit: recommande?.prix_annuel_fcfa === 0,
    membres_max: recommande?.membres_max ?? null,
    stockage_inclus_octets: 0,
    stockage_paye_seulement: true,
    forfaits: FORFAITS_MOUVEMENT_PROPOSITION.map((f) => ({ ...f })),
    forfait_recommande: recommande?.code ?? null,
    message:
      "Proposition de forfaits mouvement. Facturation désactivée, confirmation requise avant activation des montants. Zéro gigaoctet inclus.",
  };
}

export function libelleVotreOrganisation(typeBrut: unknown): string {
  const type = normaliserTypeOrganisation(typeBrut);
  return type === "mouvement"
    ? "votre mouvement"
    : type === "cellule"
      ? "votre cellule"
      : type === "association"
        ? "votre association"
        : "votre église";
}
