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

let cache: { valeur: TauxCad; expireAt: number } | null = null;

/** Vide le cache, tests seulement. */
export function viderCacheTaux(): void {
  cache = null;
}

/**
 * Taux CAD du jour pour 1 FCFA, ou null si la source est absente,
 * en erreur, ou sans CAD exploitable. Cache mémoire 6 heures, le
 * taux de la source est quotidien.
 */
export async function tauxCadDuJour(
  fetchImpl: FetchLike = fetch,
  baseUrl = "https://open.er-api.com",
): Promise<TauxCad | null> {
  if (cache && cache.expireAt > Date.now()) return cache.valeur;
  try {
    const reponse = await fetchImpl(`${baseUrl.replace(/\/+$/, "")}/v6/latest/XOF`, {
      signal: AbortSignal.timeout(10_000),
    });
    if (!reponse.ok) return null;
    const corps = (await reponse.json().catch(() => null)) as {
      result?: string;
      rates?: Record<string, unknown>;
      time_last_update_utc?: string;
    } | null;
    if (!corps || corps.result !== "success") return null;
    const taux = corps.rates?.CAD;
    if (typeof taux !== "number" || !Number.isFinite(taux) || taux <= 0) {
      return null;
    }
    const maj = corps.time_last_update_utc
      ? new Date(corps.time_last_update_utc)
      : null;
    const dateTaux =
      maj && !Number.isNaN(maj.getTime())
        ? maj.toISOString().slice(0, 10)
        : new Date().toISOString().slice(0, 10);
    const valeur: TauxCad = { taux, dateTaux, source: SOURCE };
    cache = { valeur, expireAt: Date.now() + DUREE_CACHE_MS };
    return valeur;
  } catch {
    return null;
  }
}

/**
 * Total CAD figé depuis un prix FCFA, arrondi au centime.
 * Chaîne décimale à deux décimales, forme attendue par PayPal.
 */
export function totalCadFige(montantFcfa: number, taux: number): string {
  const centimes = Math.round(montantFcfa * taux * 100);
  return (centimes / 100).toFixed(2);
}
