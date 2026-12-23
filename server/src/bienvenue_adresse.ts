/**
 * Bienvenue église lot 1, logique pure adresse et WhatsApp.
 * Aucun fournisseur, aucune extraction de page map.
 * Seules coordonnées lisibles dans le lien collé sont reprises.
 */

export interface LienMapLu {
  latitude: number | null;
  longitude: number | null;
  placeId: string | null;
  lienCourt: boolean;
  hoteReconnu: boolean;
}

const HOTES_MAP = new Set([
  "google.com", "www.google.com", "maps.google.com", "maps.app.goo.gl",
  "goo.gl", "maps.apple.com", "openstreetmap.org", "www.openstreetmap.org",
]);

function coordonnee(latitude: number, longitude: number): boolean {
  return Number.isFinite(latitude) && Number.isFinite(longitude)
    && latitude >= -90 && latitude <= 90
    && longitude >= -180 && longitude <= 180
    && !(latitude === 0 && longitude === 0);
}

/** Lit coordonnées et identifiant présents dans un lien map collé. */
export function lireLienMap(brut: string): LienMapLu {
  let url: URL;
  try {
    url = new URL(brut.trim());
  } catch {
    return { latitude: null, longitude: null, placeId: null,
      lienCourt: false, hoteReconnu: false };
  }
  const hote = url.hostname.toLowerCase();
  const hoteReconnu = HOTES_MAP.has(hote)
    || /^www\.google\.[a-z.]+$/.test(hote);
  const texte = decodeURIComponent(`${url.pathname} ${url.search} ${url.hash}`);
  const motifs = [
    /!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)/,
    /@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)/,
    /[?&](?:q|query|ll|center|mlat|lat)=(-?\d+(?:\.\d+)?)[,%2C]+(-?\d+(?:\.\d+)?)/i,
    /#map=\d+(?:\.\d+)?\/(-?\d+(?:\.\d+)?)\/(-?\d+(?:\.\d+)?)/,
  ];
  let latitude: number | null = null;
  let longitude: number | null = null;
  for (const motif of motifs) {
    const trouve = texte.match(motif);
    if (!trouve) continue;
    const lat = Number(trouve[1]);
    const lon = Number(trouve[2]);
    if (coordonnee(lat, lon)) {
      latitude = lat;
      longitude = lon;
      break;
    }
  }
  // OpenStreetMap sépare mlat et mlon.
  if (latitude === null) {
    const lat = Number(url.searchParams.get("mlat"));
    const lon = Number(url.searchParams.get("mlon"));
    if (url.searchParams.has("mlat") && coordonnee(lat, lon)) {
      latitude = lat;
      longitude = lon;
    }
  }
  const placeId = url.searchParams.get("place_id")
    ?? url.searchParams.get("query_place_id")
    ?? texte.match(/place_id[:=]([A-Za-z0-9_-]{8,})/)?.[1]
    ?? null;
  return {
    latitude,
    longitude,
    placeId,
    lienCourt: hote === "maps.app.goo.gl" || hote === "goo.gl",
    hoteReconnu,
  };
}

/** Indicatifs pays fréquents, validation internationale sans fournisseur. */
const INDICATIFS: Record<string, string> = {
  CI: "225", FR: "33", CA: "1", US: "1", BE: "32", CH: "41",
  SN: "221", ML: "223", BF: "226", NE: "227", TG: "228", BJ: "229",
  CM: "237", GA: "241", CG: "242", CD: "243", GH: "233", NG: "234",
  MA: "212", DZ: "213", TN: "216", EG: "20", ZA: "27", KE: "254",
  GB: "44", DE: "49", ES: "34", IT: "39", PT: "351", BR: "55",
};

/** Pays gardant le zéro national dans le numéro international. */
const ZERO_GARDE = new Set(["CI"]);

/**
 * Normalise un numéro WhatsApp en chiffres internationaux.
 * Accepte plus, 00, ou numéro local avec pays ISO de l'église.
 * Retourne null si format invalide ou indicatif inconnu.
 */
export function normaliserWhatsapp(
  brut: string,
  paysIso?: string | null,
): string | null {
  const texte = brut.trim();
  if (!texte || /[A-Za-z]/.test(texte)) return null;
  let chiffres = texte.replace(/\D/g, "");
  if (texte.startsWith("+")) {
    // déjà international
  } else if (chiffres.startsWith("00")) {
    chiffres = chiffres.slice(2);
  } else {
    const iso = (paysIso ?? "").trim().toUpperCase();
    const indicatif = INDICATIFS[iso];
    if (!indicatif) return null;
    if (chiffres.startsWith(indicatif) && chiffres.length > 10) {
      // déjà international sans plus
    } else {
      const local = ZERO_GARDE.has(iso)
        ? chiffres
        : chiffres.replace(/^0+/, "");
      chiffres = indicatif + local;
    }
  }
  if (!/^[1-9][0-9]{7,14}$/.test(chiffres)) return null;
  const indicatifsConnus = [...new Set(Object.values(INDICATIFS))]
    .sort((a, b) => b.length - a.length);
  if (!indicatifsConnus.some((i) => chiffres.startsWith(i))) return null;
  return chiffres;
}

/** Lien officiel WhatsApp, message visite prérempli, aucun envoi. */
export function lienWhatsappVisite(numero: string, egliseNom: string): string {
  const message = `Bonjour ${egliseNom}, je souhaite visiter votre église.`;
  return "https://api.whatsapp.com/send?phone=" + numero
    + "&text=" + encodeURIComponent(message);
}

export interface QualiteAdresse {
  score: number;
  niveau: "a_confirmer" | "faible" | "moyenne" | "bonne";
  raisons: string[];
}

/** Score transparent, jamais bonne par défaut. */
export function qualiteAdresse(entree: {
  adresse?: string | null;
  ville?: string | null;
  latitude?: number | null;
  longitude?: number | null;
  precisionMetres?: number | null;
  source?: string | null;
  confiance?: string | null;
  confirmee?: boolean;
  revendication?: string | null;
  whatsappConsenti?: boolean;
}): QualiteAdresse {
  let score = 0;
  const raisons: string[] = [];
  if ((entree.adresse ?? "").trim().length >= 8) {
    score += 20;
    raisons.push("Adresse renseignée");
  } else raisons.push("Adresse à compléter");
  if ((entree.ville ?? "").trim()) {
    score += 15;
    raisons.push("Ville renseignée");
  } else raisons.push("Ville manquante");
  if (entree.latitude != null && entree.longitude != null) {
    score += 25;
    raisons.push("Épingle placée");
  } else raisons.push("Épingle manquante");
  if (entree.precisionMetres != null && entree.precisionMetres <= 30) {
    score += 15;
    raisons.push("Précision 30 m ou mieux");
  } else if (entree.precisionMetres != null && entree.precisionMetres <= 100) {
    score += 8;
    raisons.push("Précision à améliorer");
  } else raisons.push("Précision non mesurée");
  if (entree.revendication === "verifiee") {
    score += 15;
    raisons.push("Propriété vérifiée");
  } else raisons.push("Propriété à vérifier");
  if (entree.source === "localise_moi") {
    score += 5;
    raisons.push("Épingle Localise-moi");
  }
  if (entree.source === "google_places" || entree.source === "google_geocoding") {
    score += entree.confiance === "exact" ? 5 : 2;
    raisons.push(entree.confiance === "exact"
      ? "Lieu reconnu précisément" : "Lieu à confirmer sur carte");
  }
  if (entree.confirmee) {
    score += 5;
    raisons.push("Épingle confirmée par admin");
  } else if (entree.latitude != null && entree.longitude != null) {
    raisons.push("Épingle à confirmer par admin");
  }
  if (entree.whatsappConsenti) {
    score += 5;
    raisons.push("WhatsApp consenti");
  }
  score = Math.min(100, score);
  const niveau = score >= 80 ? "bonne"
    : score >= 55 ? "moyenne"
    : score >= 30 ? "faible" : "a_confirmer";
  return { score, niveau, raisons };
}

/** Distance mètres, doublons proches. */
export function distanceMetres(
  latA: number, lonA: number, latB: number, lonB: number,
): number {
  const rad = (d: number) => d * Math.PI / 180;
  const dLat = rad(latB - latA);
  const dLon = rad(lonB - lonA);
  const a = Math.sin(dLat / 2) ** 2
    + Math.cos(rad(latA)) * Math.cos(rad(latB)) * Math.sin(dLon / 2) ** 2;
  return 6371000 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** Nom normalisé, signaux doublon pare-feu. */
export function nomNormalise(nom: string): string {
  return nom.normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
}
