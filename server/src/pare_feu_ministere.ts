import type { Pool, PoolClient } from "pg";

/**
 * Pare-feu intelligent anti-fraude ministère.
 *
 * Une inscription qui reprend le nom exact d'une église racine active,
 * ou un nom fortement semblable accompagné de signaux concordants
 * (téléphone, courriel, pasteur, adresse, ville), est bloquée avant
 * toute création de compte. La personne choisit alors une demande
 * « annexe » ou « distincte », tranchée par la Plateforme.
 *
 * Les fonctions de normalisation, de similarité et d'évaluation sont
 * pures et exportées pour être testées sans base. Seul
 * `evaluerPareFeuDepuisBase` lit la base.
 */

export type AffiliationDeclaree = "independante" | "annexe" | "inconnu";
export type NiveauPareFeu = "exact" | "fort";
export type SignalPareFeu =
  | "nom_exact"
  | "nom_semblable"
  | "telephone"
  | "courriel"
  | "pasteur"
  | "adresse"
  | "ville";

export interface CandidatPareFeu {
  /** Nom d'église et nom de ministère déclarés, au moins un des deux. */
  noms: Array<string | null | undefined>;
  telephones?: Array<string | null | undefined>;
  courriels?: Array<string | null | undefined>;
  pasteur?: string | null;
  adresse?: string | null;
  ville?: string | null;
}

export interface RacinePareFeu {
  id: string;
  nom: string;
  ville: string | null;
  pays: string | null;
  noms: Array<string | null | undefined>;
  telephones?: Array<string | null | undefined>;
  courriels?: Array<string | null | undefined>;
  pasteurs?: Array<string | null | undefined>;
  adresses?: Array<string | null | undefined>;
}

export interface BlocagePareFeu {
  niveau: NiveauPareFeu;
  signaux: SignalPareFeu[];
  /** Similarité de nom retenue, de 0 à 1. */
  similarite: number;
  ministere: { id: string; nom: string; ville: string | null; pays: string | null };
  choix: ["annexe", "distincte"];
}

/**
 * Normalisation unique des textes comparés : accents retirés,
 * ponctuation remplacée par des espaces, espaces réduits, majuscules.
 * « Ministère  Alpha ! » et « MINISTERE ALPHA » deviennent égaux.
 */
export function normaliserTextePareFeu(
  valeur: string | null | undefined,
): string {
  if (!valeur) return "";
  return valeur
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/Œ/g, "OE").replace(/œ/g, "OE")
    .replace(/Æ/g, "AE").replace(/æ/g, "AE")
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, " ")
    .trim()
    .replace(/\s+/g, " ");
}

const MOTS_GENERIQUES = new Set([
  "A", "AU", "AUX", "DE", "DES", "DU", "EN", "ET", "LA", "LE", "LES",
  "EGLISE", "EGLISES", "MINISTERE", "MINISTERES", "TEMPLE", "CHAPELLE",
  "ASSEMBLEE", "COMMUNAUTE", "PAROISSE", "MISSION", "CENTRE", "MAISON",
  "INTERNATIONAL", "INTERNATIONALE",
]);

/** Mots distinctifs d'un nom, génériques retirés. Repli : tous les mots. */
export function motsDistinctifsPareFeu(nom: string | null | undefined): string[] {
  const mots = normaliserTextePareFeu(nom).split(" ").filter(Boolean);
  const distinctifs = mots.filter((m) => !MOTS_GENERIQUES.has(m));
  return distinctifs.length > 0 ? distinctifs : mots;
}

function distanceLevenshtein(a: string, b: string): number {
  const lignes = a.length + 1;
  const colonnes = b.length + 1;
  let precedent = Array.from({ length: colonnes }, (_, j) => j);
  for (let i = 1; i < lignes; i++) {
    const courant = [i];
    for (let j = 1; j < colonnes; j++) {
      courant[j] = Math.min(
        precedent[j] + 1,
        courant[j - 1] + 1,
        precedent[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1),
      );
    }
    precedent = courant;
  }
  return precedent[colonnes - 1];
}

/**
 * Similarité forte entre deux noms de ministère, de 0 à 1.
 * 1 quand les mots distinctifs sont identiques (« Ministère Alpha »
 * contre « Église Alpha International »). Forte dès 0,8 : recouvrement
 * des mots distinctifs, indice de Jaccard, ou faute de frappe proche.
 */
export function similariteNomPareFeu(
  a: string | null | undefined,
  b: string | null | undefined,
): number {
  const normA = normaliserTextePareFeu(a);
  const normB = normaliserTextePareFeu(b);
  if (!normA || !normB) return 0;
  if (normA === normB) return 1;
  const motsA = new Set(motsDistinctifsPareFeu(a));
  const motsB = new Set(motsDistinctifsPareFeu(b));
  if (motsA.size === 0 || motsB.size === 0) return 0;
  const communs = [...motsA].filter((m) => motsB.has(m)).length;
  const recouvrement = communs / Math.min(motsA.size, motsB.size);
  const jaccard = communs / new Set([...motsA, ...motsB]).size;
  const jointA = [...motsA].sort().join(" ");
  const jointB = [...motsB].sort().join(" ");
  const plusLong = Math.max(jointA.length, jointB.length);
  const frappe =
    plusLong >= 5 ? 1 - distanceLevenshtein(jointA, jointB) / plusLong : 0;
  // Le recouvrement total d'un nom court dans un nom long est fort,
  // mais un seul mot commun sur plusieurs ne suffit pas.
  const recouvrementRetenu =
    recouvrement === 1 || communs >= 2 ? recouvrement : recouvrement * 0.7;
  return Math.max(recouvrementRetenu, jaccard, frappe >= 0.88 ? frappe : 0);
}

export const SEUIL_SIMILARITE_FORTE = 0.8;

/** Vrai quand les deux noms sont égaux après normalisation. */
export function nomExactPareFeu(
  a: string | null | undefined,
  b: string | null | undefined,
): boolean {
  const normA = normaliserTextePareFeu(a);
  return normA !== "" && normA === normaliserTextePareFeu(b);
}

/** Neuf derniers chiffres : les variantes +225, 225 et 0 initial se rejoignent. */
export function normaliserTelephoneSignal(
  valeur: string | null | undefined,
): string {
  const chiffres = (valeur ?? "").replace(/\D/g, "");
  return chiffres.length >= 9 ? chiffres.slice(-9) : "";
}

function ensembleNormalise(
  valeurs: Array<string | null | undefined> | undefined,
  normaliser: (v: string | null | undefined) => string,
): Set<string> {
  const ensemble = new Set<string>();
  for (const valeur of valeurs ?? []) {
    const normalisee = normaliser(valeur);
    if (normalisee) ensemble.add(normalisee);
  }
  return ensemble;
}

function intersectionNonVide(a: Set<string>, b: Set<string>): boolean {
  for (const valeur of a) if (b.has(valeur)) return true;
  return false;
}

/** Nom de personne : égalité normalisée, ordre des mots indifférent. */
export function memePersonnePareFeu(
  a: string | null | undefined,
  b: string | null | undefined,
): boolean {
  const normA = normaliserTextePareFeu(a);
  const normB = normaliserTextePareFeu(b);
  if (!normA || !normB) return false;
  if (normA === normB) return true;
  const tri = (texte: string) => texte.split(" ").sort().join(" ");
  return tri(normA) === tri(normB);
}

/** Adresse : égalité normalisée ou inclusion franche d'au moins 10 caractères. */
export function memeAdressePareFeu(
  a: string | null | undefined,
  b: string | null | undefined,
): boolean {
  const normA = normaliserTextePareFeu(a);
  const normB = normaliserTextePareFeu(b);
  if (!normA || !normB) return false;
  if (normA === normB) return true;
  const [court, long] = normA.length <= normB.length ? [normA, normB] : [normB, normA];
  return court.length >= 10 && long.includes(court);
}

/** Signaux concordants entre un candidat et une racine, hors nom. */
export function signauxPareFeu(
  candidat: CandidatPareFeu,
  racine: RacinePareFeu,
): SignalPareFeu[] {
  const signaux: SignalPareFeu[] = [];
  if (
    intersectionNonVide(
      ensembleNormalise(candidat.telephones, normaliserTelephoneSignal),
      ensembleNormalise(racine.telephones, normaliserTelephoneSignal),
    )
  ) {
    signaux.push("telephone");
  }
  const courriel = (v: string | null | undefined) => (v ?? "").trim().toLowerCase();
  if (
    intersectionNonVide(
      ensembleNormalise(candidat.courriels, courriel),
      ensembleNormalise(racine.courriels, courriel),
    )
  ) {
    signaux.push("courriel");
  }
  if ((racine.pasteurs ?? []).some((p) => memePersonnePareFeu(candidat.pasteur, p))) {
    signaux.push("pasteur");
  }
  if ((racine.adresses ?? []).some((a) => memeAdressePareFeu(candidat.adresse, a))) {
    signaux.push("adresse");
  }
  const ville = normaliserTextePareFeu(candidat.ville);
  if (ville && ville === normaliserTextePareFeu(racine.ville)) {
    signaux.push("ville");
  }
  return signaux;
}

const SIGNAUX_FORTS: SignalPareFeu[] = ["telephone", "courriel", "pasteur", "adresse"];

/**
 * Décision pure du pare-feu.
 * - Nom exact d'une racine active : bloqué, niveau « exact ».
 * - Nom fortement semblable et signaux forts : bloqué, niveau « fort »,
 *   dès 2 signaux forts, ou 1 signal fort plus la même ville.
 * - Au moins 3 signaux concordants, même avec un nom différent : bloqué.
 * - Semblable faible, ou semblable fort sans signaux suffisants : passe.
 */
export function evaluerPareFeu(
  candidat: CandidatPareFeu,
  racines: RacinePareFeu[],
): BlocagePareFeu | null {
  let meilleur: BlocagePareFeu | null = null;
  const rang = (b: BlocagePareFeu) =>
    (b.niveau === "exact" ? 1000 : 0) + b.signaux.length * 10 + b.similarite;
  for (const racine of racines) {
    let exact = false;
    let similarite = 0;
    for (const nomCandidat of candidat.noms) {
      for (const nomRacine of racine.noms) {
        if (nomExactPareFeu(nomCandidat, nomRacine)) exact = true;
        similarite = Math.max(similarite, similariteNomPareFeu(nomCandidat, nomRacine));
      }
    }
    const signaux = signauxPareFeu(candidat, racine);
    const forts = signaux.filter((s) => SIGNAUX_FORTS.includes(s)).length;
    const memeVille = signaux.includes("ville");
    const semblableFort = similarite >= SEUIL_SIMILARITE_FORTE;
    let niveau: NiveauPareFeu | null = null;
    if (exact) niveau = "exact";
    else if (semblableFort && (forts >= 2 || (forts >= 1 && memeVille))) niveau = "fort";
    else if (signaux.length >= 3) niveau = "fort";
    if (!niveau) continue;
    const blocage: BlocagePareFeu = {
      niveau,
      signaux: [
        ...(exact ? ["nom_exact" as const] : semblableFort ? ["nom_semblable" as const] : []),
        ...signaux,
      ],
      similarite: exact ? 1 : similarite,
      ministere: {
        id: racine.id,
        nom: racine.nom,
        ville: racine.ville,
        pays: racine.pays,
      },
      choix: ["annexe", "distincte"],
    };
    if (!meilleur || rang(blocage) > rang(meilleur)) meilleur = blocage;
  }
  return meilleur;
}

/** Corps 409 commun à l'inscription et à la revalidation d'une demande. */
export function reponseBlocagePareFeu(blocage: BlocagePareFeu) {
  return {
    error: "pare_feu_ministere",
    message:
      "Ce ministère semble déjà présent sur e-System Church. Choisissez une demande annexe ou distincte pour vérification.",
    pare_feu: {
      niveau: blocage.niveau,
      signaux: blocage.signaux,
      ministere: blocage.ministere,
      choix: blocage.choix,
    },
  };
}

interface LigneRacine {
  id: string;
  name: string;
  nom_ministere: string | null;
  city: string | null;
  country: string | null;
  pays: string | null;
  phone: string | null;
  email: string | null;
  address: string | null;
  telephones: Array<string | null> | null;
  courriels: Array<string | null> | null;
  pasteurs: Array<string | null> | null;
}

/**
 * Racines actives avec leurs signaux : téléphone et courriel de
 * l'église, de ses admins et de son Pasteur Principal, nom du pasteur.
 * Les annexes ne sont jamais une référence du pare-feu.
 */
export async function chargerRacinesActives(
  db: Pool | PoolClient,
): Promise<RacinePareFeu[]> {
  const { rows } = await db.query<LigneRacine>(
    `SELECT c.id, c.name, c.nom_ministere, c.city, c.country, c.pays,
            c.phone, c.email, c.address,
            (SELECT array_agg(DISTINCT t) FROM (
               SELECT u.phone AS t FROM church_users cu
                 JOIN users u ON u.id = cu.user_id
                WHERE cu.church_id = c.id AND cu.role = 'admin_eglise'
               UNION
               SELECT m.phone FROM members m
                WHERE m.church_id = c.id
                  AND m.fonction = 'Pasteur Principal'
             ) s WHERE t IS NOT NULL) AS telephones,
            (SELECT array_agg(DISTINCT t) FROM (
               SELECT u.email AS t FROM church_users cu
                 JOIN users u ON u.id = cu.user_id
                WHERE cu.church_id = c.id AND cu.role = 'admin_eglise'
             ) s WHERE t IS NOT NULL) AS courriels,
            (SELECT array_agg(DISTINCT t) FROM (
               SELECT m.full_name AS t FROM members m
                WHERE m.church_id = c.id
                  AND m.fonction = 'Pasteur Principal'
               UNION
               SELECT u.full_name FROM church_users cu
                 JOIN users u ON u.id = cu.user_id
                WHERE cu.church_id = c.id AND cu.role = 'admin_eglise'
             ) s WHERE t IS NOT NULL) AS pasteurs
       FROM churches c
      WHERE c.parent_church_id IS NULL AND c.status = 'active'`,
  );
  return rows.map((r) => ({
    id: r.id,
    nom: r.nom_ministere ?? r.name,
    ville: r.city,
    pays: r.country ?? r.pays,
    noms: [r.name, r.nom_ministere],
    telephones: [r.phone, ...(r.telephones ?? [])],
    courriels: [r.email, ...(r.courriels ?? [])],
    pasteurs: r.pasteurs ?? [],
    adresses: [r.address],
  }));
}

export async function evaluerPareFeuDepuisBase(
  db: Pool | PoolClient,
  candidat: CandidatPareFeu,
): Promise<BlocagePareFeu | null> {
  return evaluerPareFeu(candidat, await chargerRacinesActives(db));
}
