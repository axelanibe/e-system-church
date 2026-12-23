/**
 * Géocodage adresse serveur, Google Places API New.
 * Clé serveur seulement, jamais renvoyée application.
 * Suggestions session, détail après choix, inverse après épingle.
 * Aucune coordonnée fournisseur mise en cache durable ici.
 */

export type ConfianceAdresse = "exact" | "probable" | "secteur";

export interface SuggestionAdresse {
  place_id: string;
  titre: string;
  detail: string;
  types: string[];
  confiance: ConfianceAdresse;
  distance_metres: number | null;
}

export interface DetailAdresse {
  place_id: string;
  nom: string;
  adresse: string;
  ville: string | null;
  pays_iso: string | null;
  latitude: number;
  longitude: number;
  types: string[];
  confiance: ConfianceAdresse;
  precision_fournisseur_metres: number | null;
  fournisseur: "google_places";
}

export class ErreurGeocodage extends Error {
  constructor(
    readonly code:
      | "geocodage_non_configure"
      | "geocodage_limite"
      | "geocodage_indisponible"
      | "adresse_introuvable",
    message: string,
    readonly statut = 503,
  ) {
    super(message);
  }
}

type FetchLike = typeof fetch;

const TYPES_EXACTS = new Set([
  "street_address", "premise", "subpremise", "route", "intersection",
  "church", "place_of_worship", "school", "hospital", "pharmacy",
  "market", "store", "point_of_interest", "establishment",
]);
const TYPES_SECTEUR = new Set([
  "locality", "political", "administrative_area_level_1",
  "administrative_area_level_2", "administrative_area_level_3",
  "country", "postal_code",
]);

export function confianceDepuisTypes(types: string[]): ConfianceAdresse {
  if (types.some((t) => TYPES_EXACTS.has(t))) return "exact";
  if (types.length > 0 && types.every((t) => TYPES_SECTEUR.has(t))) {
    return "secteur";
  }
  return "probable";
}

/**
 * Adresses informelles CI, repères gardés, ville pays ajoutés.
 * Aucun mot retiré, aucun lieu inventé.
 */
export function preparerRequeteAdresse(
  requete: string,
  ville?: string | null,
  paysIso = "CI",
): string {
  let texte = requete.normalize("NFC").replace(/\s+/g, " ").trim();
  const remplacements: Array<[RegExp, string]> = [
    [/\bpres (de|du|des)\b/gi, "près $1"],
    [/\bderriere\b/gi, "derrière"],
    [/\bcarrefour\b/gi, "carrefour"],
    [/\bmarche\b/gi, "marché"],
    [/\becole\b/gi, "école"],
    [/\beglise\b/gi, "église"],
    [/\bst\b/gi, "saint"],
    [/\bste\b/gi, "sainte"],
  ];
  for (const [motif, valeur] of remplacements) texte = texte.replace(motif, valeur);
  const bas = texte.toLowerCase();
  const villePropre = ville?.trim();
  if (villePropre && !bas.includes(villePropre.toLowerCase())) {
    texte = `${texte}, ${villePropre}`;
  }
  if (paysIso.toUpperCase() === "CI"
      && !/côte d['’]ivoire|cote d['’]ivoire/i.test(texte)) {
    texte = `${texte}, Côte d’Ivoire`;
  }
  return texte.slice(0, 220);
}

function nombreEnv(nom: string, defaut: number): number {
  const valeur = Number(process.env[nom]);
  return Number.isFinite(valeur) && valeur > 0 ? valeur : defaut;
}

/** Plafonds mémoire, protection coût, réinitialisation quotidienne UTC. */
class PlafondsGeocodage {
  private jour = "";
  private totalJour = 0;
  private parActeur = new Map<string, { debut: number; total: number }>();

  verifier(acteur: string, type: "suggestions" | "detail" | "inverse") {
    const maintenant = Date.now();
    const jour = new Date(maintenant).toISOString().slice(0, 10);
    if (jour !== this.jour) {
      this.jour = jour;
      this.totalJour = 0;
      this.parActeur.clear();
    }
    const plafondJour = nombreEnv("GOOGLE_MAPS_PLAFOND_JOUR", 8000);
    if (this.totalJour >= plafondJour) {
      throw new ErreurGeocodage(
        "geocodage_limite",
        "Limite quotidienne de recherche d’adresse atteinte. Placez l’épingle.",
        429,
      );
    }
    const plafondMinute = type === "suggestions"
      ? nombreEnv("GOOGLE_MAPS_SUGGESTIONS_MINUTE", 60)
      : nombreEnv("GOOGLE_MAPS_DETAILS_MINUTE", 30);
    const cle = `${acteur}:${type}`;
    const actuel = this.parActeur.get(cle);
    if (!actuel || maintenant - actuel.debut >= 60_000) {
      this.parActeur.set(cle, { debut: maintenant, total: 1 });
    } else if (actuel.total >= plafondMinute) {
      throw new ErreurGeocodage(
        "geocodage_limite",
        "Recherches trop rapides. Attendez une minute.",
        429,
      );
    } else {
      actuel.total++;
    }
    this.totalJour++;
  }
}

const plafonds = new PlafondsGeocodage();

function cleGoogle(): string {
  const cle = process.env.GOOGLE_MAPS_SERVER_KEY?.trim()
    || process.env.GOOGLE_PLACES_API_KEY?.trim()
    || "";
  if (!cle) {
    throw new ErreurGeocodage(
      "geocodage_non_configure",
      "Recherche d’adresse non branchée. Placez l’épingle ou Localise-moi.",
      503,
    );
  }
  return cle;
}

async function appelGoogle(
  fetchImpl: FetchLike,
  url: string,
  init: RequestInit,
): Promise<any> {
  let reponse: Response;
  try {
    reponse = await fetchImpl(url, {
      ...init,
      signal: AbortSignal.timeout(8000),
    });
  } catch {
    throw new ErreurGeocodage(
      "geocodage_indisponible",
      "Recherche d’adresse indisponible. Placez l’épingle.",
      503,
    );
  }
  const texte = await reponse.text();
  let json: any = null;
  try { json = JSON.parse(texte); } catch { /* réponse fournisseur invalide */ }
  if (!reponse.ok) {
    if (reponse.status === 429) {
      throw new ErreurGeocodage(
        "geocodage_limite",
        "Limite fournisseur atteinte. Placez l’épingle.",
        429,
      );
    }
    if (reponse.status === 404) {
      throw new ErreurGeocodage(
        "adresse_introuvable",
        "Adresse introuvable. Corrigez l’épingle.",
        404,
      );
    }
    throw new ErreurGeocodage(
      "geocodage_indisponible",
      "Recherche d’adresse indisponible. Placez l’épingle.",
      503,
    );
  }
  return json;
}

export async function suggestionsAdresse(entree: {
  acteur: string;
  requete: string;
  sessionToken: string;
  ville?: string | null;
  paysIso?: string | null;
  latitude?: number | null;
  longitude?: number | null;
}, fetchImpl: FetchLike = fetch): Promise<SuggestionAdresse[]> {
  plafonds.verifier(entree.acteur, "suggestions");
  const pays = (entree.paysIso || "CI").trim().toUpperCase();
  const corps: Record<string, unknown> = {
    input: preparerRequeteAdresse(entree.requete, entree.ville, pays),
    languageCode: "fr",
    regionCode: pays,
    includedRegionCodes: [pays],
    sessionToken: entree.sessionToken,
    includeQueryPredictions: false,
  };
  if (entree.latitude != null && entree.longitude != null) {
    corps.locationBias = {
      circle: {
        center: { latitude: entree.latitude, longitude: entree.longitude },
        radius: 30000,
      },
    };
  }
  const json = await appelGoogle(
    fetchImpl,
    "https://places.googleapis.com/v1/places:autocomplete",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Goog-Api-Key": cleGoogle(),
        "X-Goog-FieldMask":
          "suggestions.placePrediction.placeId,"
          + "suggestions.placePrediction.structuredFormat,"
          + "suggestions.placePrediction.types,"
          + "suggestions.placePrediction.distanceMeters",
      },
      body: JSON.stringify(corps),
    },
  );
  const suggestions = Array.isArray(json?.suggestions) ? json.suggestions : [];
  return suggestions.flatMap((item: any) => {
    const prediction = item?.placePrediction;
    const placeId = prediction?.placeId;
    if (typeof placeId !== "string" || !placeId) return [];
    const types = Array.isArray(prediction.types)
      ? prediction.types.filter((t: unknown) => typeof t === "string")
      : [];
    return [{
      place_id: placeId,
      titre: prediction.structuredFormat?.mainText?.text
        || prediction.text?.text || "Lieu",
      detail: prediction.structuredFormat?.secondaryText?.text || "",
      types,
      confiance: confianceDepuisTypes(types),
      distance_metres: Number.isFinite(prediction.distanceMeters)
        ? Math.round(prediction.distanceMeters) : null,
    }];
  }).slice(0, 8);
}

function composantAdresse(composants: any[], types: string[]): string | null {
  const trouve = composants.find((c) =>
    Array.isArray(c?.types) && types.some((t) => c.types.includes(t)));
  return trouve?.longText || trouve?.shortText || null;
}

export async function detailAdresse(entree: {
  acteur: string;
  placeId: string;
  sessionToken: string;
}, fetchImpl: FetchLike = fetch): Promise<DetailAdresse> {
  plafonds.verifier(entree.acteur, "detail");
  const url = new URL(
    `https://places.googleapis.com/v1/places/${encodeURIComponent(entree.placeId)}`,
  );
  url.searchParams.set("languageCode", "fr");
  url.searchParams.set("sessionToken", entree.sessionToken);
  const json = await appelGoogle(fetchImpl, url.toString(), {
    method: "GET",
    headers: {
      "X-Goog-Api-Key": cleGoogle(),
      "X-Goog-FieldMask":
        "id,formattedAddress,shortFormattedAddress,location,types,addressComponents,plusCode,viewport",
    },
  });
  const latitude = Number(json?.location?.latitude);
  const longitude = Number(json?.location?.longitude);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    throw new ErreurGeocodage(
      "adresse_introuvable",
      "Coordonnées absentes pour ce lieu. Placez l’épingle.",
      404,
    );
  }
  const composants = Array.isArray(json.addressComponents)
    ? json.addressComponents : [];
  const types = Array.isArray(json.types)
    ? json.types.filter((t: unknown) => typeof t === "string") : [];
  const confiance = confianceDepuisTypes(types);
  return {
    place_id: String(json.id || entree.placeId),
    nom: json.shortFormattedAddress || json.formattedAddress || "Lieu",
    adresse: json.formattedAddress || json.shortFormattedAddress || "",
    ville: composantAdresse(composants, [
      "locality", "postal_town", "administrative_area_level_2",
    ]),
    pays_iso: composants.find((c: any) =>
      Array.isArray(c?.types) && c.types.includes("country"))?.shortText || null,
    latitude,
    longitude,
    types,
    confiance,
    // Google ne donne pas précision métrique Places, jamais inventée.
    precision_fournisseur_metres: null,
    fournisseur: "google_places",
  };
}

export async function adresseInverse(entree: {
  acteur: string;
  latitude: number;
  longitude: number;
}, fetchImpl: FetchLike = fetch): Promise<{
  adresse: string;
  ville: string | null;
  pays_iso: string | null;
  place_id: string | null;
  confiance: ConfianceAdresse;
  precision_fournisseur_metres: number | null;
}> {
  plafonds.verifier(entree.acteur, "inverse");
  const url = new URL(
    `https://geocode.googleapis.com/v4/geocode/location/${entree.latitude},${entree.longitude}`,
  );
  url.searchParams.set("languageCode", "fr");
  url.searchParams.set("regionCode", "CI");
  const json = await appelGoogle(fetchImpl, url.toString(), {
    method: "GET",
    headers: {
      "X-Goog-Api-Key": cleGoogle(),
      "X-Goog-FieldMask":
        "results.placeId,results.formattedAddress,results.addressComponents,"
        + "results.location,results.types,results.granularity,results.plusCode",
    },
  });
  const resultat = Array.isArray(json?.results) ? json.results[0] : null;
  if (!resultat) {
    throw new ErreurGeocodage(
      "adresse_introuvable", "Aucune adresse près de l’épingle.", 404);
  }
  const composants = (resultat.addressComponents || []).map((c: any) => ({
    longText: c.longText || c.long_name,
    shortText: c.shortText || c.short_name,
    types: c.types,
  }));
  const types = Array.isArray(resultat.types) ? resultat.types : [];
  const granularite = String(resultat.granularity || "").toUpperCase();
  const precision = granularite.includes("ROOFTOP") ? 10
    : granularite.includes("RANGE_INTERPOLATED") ? 50
    : granularite.includes("GEOMETRIC_CENTER") ? 150
    : granularite.includes("APPROXIMATE") ? 500 : null;
  return {
    adresse: resultat.formattedAddress || "",
    ville: composantAdresse(composants, [
      "locality", "postal_town", "administrative_area_level_2",
    ]),
    pays_iso: composants.find((c: any) => c.types?.includes("country"))
      ?.shortText || null,
    place_id: resultat.placeId || null,
    confiance: confianceDepuisTypes(types),
    precision_fournisseur_metres: precision,
  };
}
