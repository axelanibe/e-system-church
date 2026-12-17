import type { FetchLike } from "./paiements_paypal.js";

/**
 * Taux du jour côté serveur, même source nommée que le client
 * (app/lib/services/taux_change.dart) : ExchangeRate-API,
 * https://open.er-api.com/v6/latest/XOF, taux quotidiens sans clé.
 *
 * Le serveur fige le total CAD avant la commande PayPal. Sans taux
 * réel, aucun total converti n'est produit et aucune commande ne
 * part. Aucun taux inventé, aucun repli silencieux.
 */

export interface TauxCad {
  /** CAD pour 1 FCFA (XOF). */
  taux: number;
  /** Date du taux, format AAAA-MM-JJ, fournie par la source. */
  dateTaux: string;
  source: string;
}

const SOURCE = "ExchangeRate-API";
const DUREE_CACHE_MS = 6 * 60 * 60 * 1000;

interface TauxBase {
  rates: Record<string, number>;
  dateTaux: string;
}

const cache = new Map<string, { valeur: TauxBase; expireAt: number }>();

/** Vide le cache, tests seulement. */
export function viderCacheTaux(): void {
  cache.clear();
}

function codeIso(devise: string): string {
  const code = devise.trim().toUpperCase();
  return code === "FCFA" ? "XOF" : code;
}

async function tauxBaseDuJour(
  base: string,
  fetchImpl: FetchLike,
  baseUrl: string,
): Promise<TauxBase | null> {
  const codeBase = codeIso(base);
  if (!/^[A-Z]{3}$/.test(codeBase)) return null;
  const cle = `${baseUrl}|${codeBase}`;
  const enCache = cache.get(cle);
  if (enCache && enCache.expireAt > Date.now()) return enCache.valeur;
  try {
    const reponse = await fetchImpl(
      `${baseUrl.replace(/\/+$/, "")}/v6/latest/${codeBase}`,
      { signal: AbortSignal.timeout(10_000) },
    );
    if (!reponse.ok) return null;
    const corps = (await reponse.json().catch(() => null)) as {
      result?: string;
      rates?: Record<string, unknown>;
      time_last_update_utc?: string;
    } | null;
    if (!corps || corps.result !== "success" || !corps.rates) return null;
    const rates: Record<string, number> = {};
    for (const [code, valeur] of Object.entries(corps.rates)) {
      if (typeof valeur === "number" && Number.isFinite(valeur) && valeur > 0) {
        rates[code] = valeur;
      }
    }
    if (Object.keys(rates).length === 0) return null;
    const maj = corps.time_last_update_utc
      ? new Date(corps.time_last_update_utc)
      : null;
    const valeur: TauxBase = {
      rates,
      dateTaux:
        maj && !Number.isNaN(maj.getTime())
          ? maj.toISOString().slice(0, 10)
          : new Date().toISOString().slice(0, 10),
    };
    cache.set(cle, { valeur, expireAt: Date.now() + DUREE_CACHE_MS });
    return valeur;
  } catch {
    return null;
  }
}

/**
 * Taux du jour, cible pour 1 unité de base. FCFA vaut XOF.
 * Null sans source réelle. Cache mémoire 6 heures par base.
 */
export async function tauxConversionDuJour(
  deviseBase: string,
  deviseCible: string,
  fetchImpl: FetchLike = fetch,
  baseUrl = "https://open.er-api.com",
): Promise<TauxCad | null> {
  const base = codeIso(deviseBase);
  const cible = codeIso(deviseCible);
  if (base === cible) {
    return {
      taux: 1,
      dateTaux: new Date().toISOString().slice(0, 10),
      source: SOURCE,
    };
  }
  const donnees = await tauxBaseDuJour(base, fetchImpl, baseUrl);
  const taux = donnees?.rates[cible];
  if (!donnees || !taux) return null;
  return { taux, dateTaux: donnees.dateTaux, source: SOURCE };
}

/**
 * Taux CAD du jour pour 1 FCFA, ou null si la source est absente,
 * en erreur, ou sans CAD exploitable.
 */
export async function tauxCadDuJour(
  fetchImpl: FetchLike = fetch,
  baseUrl = "https://open.er-api.com",
): Promise<TauxCad | null> {
  return tauxConversionDuJour("XOF", "CAD", fetchImpl, baseUrl);
}

/** Montant converti figé, arrondi au centime. */
export function montantConvertiFige(montant: number, taux: number): string {
  const centimes = Math.round(montant * taux * 100);
  return (centimes / 100).toFixed(2);
}

/**
 * Total CAD figé depuis un prix FCFA, arrondi au centime.
 * Chaîne décimale à deux décimales, forme attendue par PayPal.
 */
export function totalCadFige(montantFcfa: number, taux: number): string {
  return montantConvertiFige(montantFcfa, taux);
}
