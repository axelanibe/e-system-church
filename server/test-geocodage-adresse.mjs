/* Géocodage adresse, fournisseur simulé, aucune clé réelle. */
process.env.GOOGLE_MAPS_SERVER_KEY = "cle-test-non-reelle";
const {
  adresseInverse,
  confianceDepuisTypes,
  detailAdresse,
  preparerRequeteAdresse,
  suggestionsAdresse,
} = await import("./dist/geocodage_adresse.js");

let ok = 0, ko = 0;
function check(nom, cond, extra = "") {
  if (cond) { ok++; console.log(`  OK  ${nom}`); }
  else { ko++; console.log(`  KO  ${nom} ${extra}`); }
}

check("adresse informelle repère gardé, ville pays ajoutés",
  preparerRequeteAdresse("pres du marche derriere gare", "Bingerville", "CI")
    === "près du marché derrière gare, Bingerville, Côte d’Ivoire");
check("confiance types exact secteur probable",
  confianceDepuisTypes(["market"]) === "exact"
    && confianceDepuisTypes(["locality", "political"]) === "secteur"
    && confianceDepuisTypes(["neighborhood"]) === "probable");

const appels = [];
const fauxFetch = async (url, init = {}) => {
  appels.push({ url: String(url), init });
  if (String(url).includes("places:autocomplete")) {
    return Response.json({ suggestions: [{
      placePrediction: {
        placeId: "place-test-123456",
        structuredFormat: {
          mainText: { text: "Marché de Bingerville" },
          secondaryText: { text: "Bingerville, Côte d’Ivoire" },
        },
        types: ["market"],
        distanceMeters: 420,
      },
    }] });
  }
  if (String(url).includes("places/place-test")) {
    return Response.json({
      id: "place-test-123456",
      formattedAddress: "Marché de Bingerville, Côte d’Ivoire",
      shortFormattedAddress: "Marché de Bingerville",
      location: { latitude: 5.355, longitude: -3.889 },
      types: ["market"],
      addressComponents: [
        { longText: "Bingerville", shortText: "Bingerville", types: ["locality"] },
        { longText: "Côte d’Ivoire", shortText: "CI", types: ["country"] },
      ],
    });
  }
  return Response.json({ results: [{
    placeId: "place-inverse-123456",
    formattedAddress: "Bingerville, Côte d’Ivoire",
    types: ["street_address"],
    granularity: "ROOFTOP",
    addressComponents: [
      { longText: "Bingerville", shortText: "Bingerville", types: ["locality"] },
      { longText: "Côte d’Ivoire", shortText: "CI", types: ["country"] },
    ],
  }] });
};

const session = "11111111-1111-4111-8111-111111111111";
const suggestions = await suggestionsAdresse({
  acteur: "eglise-test:admin-test",
  requete: "pres du marche",
  sessionToken: session,
  ville: "Bingerville",
  paysIso: "CI",
  latitude: 5.35,
  longitude: -3.89,
}, fauxFetch);
check("suggestion Google normalisée confiance distance",
  suggestions.length === 1 && suggestions[0].confiance === "exact"
    && suggestions[0].distance_metres === 420);
const corps = JSON.parse(appels[0].init.body);
check("session pays langue biais envoyés, clé en-tête seulement",
  corps.sessionToken === session && corps.regionCode === "CI"
    && corps.languageCode === "fr"
    && corps.locationBias.circle.radius === 30000
    && appels[0].init.headers["X-Goog-Api-Key"] === "cle-test-non-reelle"
    && !appels[0].url.includes("cle-test"));

const detail = await detailAdresse({
  acteur: "eglise-test:admin-test",
  placeId: "place-test-123456",
  sessionToken: session,
}, fauxFetch);
check("détail Essentials coordonnées ville confiance",
  detail.latitude === 5.355 && detail.ville === "Bingerville"
    && detail.confiance === "exact"
    && detail.precision_fournisseur_metres === null);
check("displayName exclu masque Essentials",
  !appels[1].init.headers["X-Goog-FieldMask"].includes("displayName"));

const inverse = await adresseInverse({
  acteur: "eglise-test:admin-test",
  latitude: 5.355,
  longitude: -3.889,
}, fauxFetch);
check("inverse v4 adresse précision granularité",
  inverse.adresse.includes("Bingerville")
    && inverse.precision_fournisseur_metres === 10
    && appels[2].url.includes("geocode.googleapis.com/v4")
    && !appels[2].url.includes("cle-test"));

delete process.env.GOOGLE_MAPS_SERVER_KEY;
let nonConfigure = false;
try {
  await suggestionsAdresse({
    acteur: "autre:admin",
    requete: "marché",
    sessionToken: session,
  }, fauxFetch);
} catch (e) {
  nonConfigure = e.code === "geocodage_non_configure";
}
check("sans clé erreur claire, aucun faux résultat", nonConfigure);

console.log(`\nGéocodage adresse : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
