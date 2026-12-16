/**
 * Pays déduit de la requête, sans GPS et sans dépendance GeoIP.
 *
 * Aucune bibliothèque GeoIP n'est présente dans package.json et
 * aucune base d'adresses n'est embarquée : l'adresse IP seule ne
 * suffit donc pas à nommer un pays. La source fiable disponible
 * est l'en-tête pays posé par l'hébergeur ou le CDN placé devant
 * l'API (Cloudflare, Vercel, CloudFront, App Engine, Fastly).
 * Sans cet en-tête, le résultat est null et l'application retombe
 * sur la locale de l'appareil, puis sur le dernier pays réussi.
 *
 * L'adresse IP n'est jamais renvoyée au client ni journalisée ici.
 * Le pays ne sert qu'à présélectionner un indicatif, le choix
 * manuel de l'utilisateur reste prioritaire côté application.
 */

/** En-têtes pays connus, du plus répandu au plus rare. */
export const ENTETES_PAYS = [
  "cf-ipcountry",
  "x-vercel-ip-country",
  "cloudfront-viewer-country",
  "x-appengine-country",
  "x-geoip-country",
  "x-geo-country",
  "x-country-code",
  "x-country",
] as const;

/** Codes renvoyés par les CDN quand le pays est inconnu. */
const CODES_INCONNUS = new Set(["XX", "T1", "A1", "A2", "O1", "ZZ"]);

/**
 * Code ISO alpha-2 propre, ou null. Accepte une valeur d'en-tête
 * simple ou multiple (premier élément), casse et espaces ignorés.
 */
export function normaliserCodePays(valeur: unknown): string | null {
  const brut = Array.isArray(valeur) ? valeur[0] : valeur;
  if (typeof brut !== "string") return null;
  const code = brut.trim().toUpperCase().split(",")[0]?.trim() ?? "";
  if (!/^[A-Z]{2}$/.test(code)) return null;
  if (CODES_INCONNUS.has(code)) return null;
  return code;
}

/**
 * Pays de la requête depuis ses en-têtes. Le premier en-tête
 * connu qui donne un code valide gagne, dans l'ordre ci-dessus.
 */
export function paysDepuisEntetes(
  entetes: Record<string, string | string[] | undefined>,
): string | null {
  for (const nom of ENTETES_PAYS) {
    const code = normaliserCodePays(entetes[nom]);
    if (code) return code;
  }
  return null;
}
