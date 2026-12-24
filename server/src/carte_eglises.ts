import { createHash, createHmac, randomUUID, timingSafeEqual } from "node:crypto";
import { getJwtSecret } from "./auth.js";
import { distanceMetres } from "./bienvenue_adresse.js";
import { libelleVotreOrganisation } from "./organisations.js";

/**
 * Carte églises Bienvenue, logique pure et QR temporaire.
 * Position membre transitoire seulement, jamais stockée ici.
 * QR signé 45 secondes, renouvelé côté client toutes les 30 secondes.
 */

export const RAYONS_CARTE_KM = [10, 25, 50, 100, 250, 500] as const;

export interface EgliseCarteBrute {
  id: string;
  code: string;
  name: string;
  nom_temple: string | null;
  ministere_nom: string | null;
  parent_church_id: string | null;
  city: string | null;
  country: string | null;
  pays: string | null;
  address: string | null;
  logo_url: string | null;
  latitude: number;
  longitude: number;
  annuaire_visibilite: "approximatif" | "exact";
  adresse_revendication_statut: string | null;
  bienvenue_active: boolean;
  bienvenue_rayon_metres: number | null;
  whatsapp_numero: string | null;
  whatsapp_consentement: boolean;
  prochain_culte_titre: string | null;
  prochain_culte_at: string | Date | null;
  propre_eglise: boolean;
  meme_ministere: boolean;
  visite_prevue: boolean;
  type_organisation?: string | null;
  niveau_organisation?: string | null;
}

/** Coordonnée approximative, grille environ 1,1 km. */
export function coordonneeApproximative(valeur: number): number {
  return Math.round(valeur * 100) / 100;
}

/** Exact seulement si consentement exact et fiche vérifiée. */
export function visibiliteEffective(
  ligne: Pick<EgliseCarteBrute,
    "annuaire_visibilite" | "adresse_revendication_statut" | "address">,
): "approximatif" | "exact" {
  return ligne.annuaire_visibilite === "exact"
      && ligne.adresse_revendication_statut === "verifiee"
      && Boolean(ligne.address?.trim())
    ? "exact"
    : "approximatif";
}

export function vueEgliseCarte(
  ligne: EgliseCarteBrute,
  position?: { latitude: number; longitude: number } | null,
) {
  const visibilite = visibiliteEffective(ligne);
  const latitude = visibilite === "exact"
    ? ligne.latitude
    : coordonneeApproximative(ligne.latitude);
  const longitude = visibilite === "exact"
    ? ligne.longitude
    : coordonneeApproximative(ligne.longitude);
  const distanceBrute = position
    ? distanceMetres(position.latitude, position.longitude, latitude, longitude)
    : null;
  const distance = distanceBrute === null
    ? null
    : visibilite === "exact"
      ? Math.round(distanceBrute)
      : Math.round(distanceBrute / 500) * 500;
  const whatsapp = ligne.whatsapp_consentement && ligne.whatsapp_numero
    ? ligne.whatsapp_numero
    : null;
  const nom = ligne.nom_temple || ligne.name;
  return {
    id: ligne.id,
    code: ligne.code,
    nom,
    ministere_nom: ligne.ministere_nom,
    ville: ligne.city,
    pays: ligne.country,
    pays_iso: ligne.pays,
    adresse: visibilite === "exact" ? ligne.address : null,
    logo_url: ligne.logo_url,
    latitude,
    longitude,
    visibilite,
    distance_metres: distance,
    propre_eglise: ligne.propre_eglise,
    type_organisation: ligne.type_organisation ?? "eglise",
    niveau_organisation: ligne.niveau_organisation ?? "racine",
    meme_ministere: ligne.meme_ministere,
    visite_prevue: ligne.visite_prevue,
    bienvenue_active: Boolean(ligne.bienvenue_active),
    bienvenue_rayon_metres: ligne.bienvenue_rayon_metres ?? 150,
    telephone: whatsapp ? `+${whatsapp}` : null,
    whatsapp_lien: whatsapp
      ? "https://api.whatsapp.com/send?phone=" + whatsapp + "&text="
        + encodeURIComponent(
          `Bonjour ${nom}, je souhaite visiter ${libelleVotreOrganisation(ligne.type_organisation)}.`)

      : null,
    prochain_culte: ligne.prochain_culte_at
      ? {
          titre: ligne.prochain_culte_titre,
          date_heure: new Date(ligne.prochain_culte_at).toISOString(),
        }
      : null,
  };
}

export type VueEgliseCarte = ReturnType<typeof vueEgliseCarte>;

/** Propre église, même ministère, distance, prochain culte, nom. */
export function trierEglisesCarte(eglises: VueEgliseCarte[]): VueEgliseCarte[] {
  return [...eglises].sort((a, b) => {
    if (a.propre_eglise !== b.propre_eglise) return a.propre_eglise ? -1 : 1;
    if (a.meme_ministere !== b.meme_ministere) return a.meme_ministere ? -1 : 1;
    const da = a.distance_metres ?? Number.POSITIVE_INFINITY;
    const db = b.distance_metres ?? Number.POSITIVE_INFINITY;
    if (da !== db) return da - db;
    const ca = a.prochain_culte?.date_heure ?? "9999";
    const cb = b.prochain_culte?.date_heure ?? "9999";
    if (ca !== cb) return ca.localeCompare(cb);
    return a.nom.localeCompare(b.nom, "fr");
  });
}

/**
 * Élargissement automatique seulement si aucun résultat dans le rayon.
 * Recherche texte sans position, aucun rayon appliqué.
 */
export function filtrerRayonCarte(
  eglises: VueEgliseCarte[],
  rayonDemandeKm: number,
  avecPosition: boolean,
): { eglises: VueEgliseCarte[]; rayonUtiliseKm: number | null } {
  if (!avecPosition) return { eglises, rayonUtiliseKm: null };
  const depart = RAYONS_CARTE_KM.find((r) => r >= rayonDemandeKm)
    ?? RAYONS_CARTE_KM[RAYONS_CARTE_KM.length - 1];
  for (const rayon of RAYONS_CARTE_KM.filter((r) => r >= depart)) {
    const dedans = eglises.filter(
      (e) => (e.distance_metres ?? Number.POSITIVE_INFINITY) <= rayon * 1000,
    );
    if (dedans.length > 0 || rayon === 500) {
      return { eglises: dedans, rayonUtiliseKm: rayon };
    }
  }
  return { eglises: [], rayonUtiliseKm: 500 };
}

export interface ChargeCarteBienvenue {
  v: 1;
  type: "carte_bienvenue";
  uid: string;
  cid: string;
  jti: string;
  iat: number;
  exp: number;
}

function cleCarte(): Buffer {
  return createHmac("sha256", getJwtSecret())
    .update("e-system-church:carte-bienvenue:v1")
    .digest();
}

export function emettreQrCarteBienvenue(
  userId: string,
  churchId: string,
  maintenantMs: number = Date.now(),
) {
  const iat = Math.floor(maintenantMs / 1000);
  const charge: ChargeCarteBienvenue = {
    v: 1,
    type: "carte_bienvenue",
    uid: userId,
    cid: churchId,
    jti: randomUUID(),
    iat,
    exp: iat + 45,
  };
  const corps = Buffer.from(JSON.stringify(charge), "utf8").toString("base64url");
  const signature = createHmac("sha256", cleCarte())
    .update(corps)
    .digest("base64url");
  return {
    jeton: `ESC-BIENVENUE:${corps}.${signature}`,
    expire_at: new Date(charge.exp * 1000).toISOString(),
    renouvelle_dans_secondes: 30,
    jti: charge.jti,
  };
}

export function verifierQrCarteBienvenue(
  brut: string,
  maintenantMs: number = Date.now(),
): ChargeCarteBienvenue | null {
  const texte = brut.trim().replace(/^ESC-BIENVENUE:/, "");
  const point = texte.lastIndexOf(".");
  if (point <= 0 || point === texte.length - 1) return null;
  const corps = texte.slice(0, point);
  const signature = texte.slice(point + 1);
  const attendue = createHmac("sha256", cleCarte())
    .update(corps)
    .digest("base64url");
  const a = Buffer.from(signature);
  const b = Buffer.from(attendue);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  let charge: ChargeCarteBienvenue;
  try {
    charge = JSON.parse(Buffer.from(corps, "base64url").toString("utf8"));
  } catch {
    return null;
  }
  if (charge.v !== 1 || charge.type !== "carte_bienvenue"
      || typeof charge.uid !== "string" || typeof charge.cid !== "string"
      || typeof charge.jti !== "string" || typeof charge.exp !== "number"
      || charge.exp * 1000 <= maintenantMs) {
    return null;
  }
  return charge;
}

export function empreinteJtiCarte(jti: string): string {
  return createHash("sha256").update(jti).digest("hex");
}
