/**
 * Pays de facturation d'une église mère (migration 076).
 *
 * Le pays de facturation est distinct du pays du temple
 * (`churches.pays`, `churches.country`) : une église peut garder son
 * temple en Côte d'Ivoire et facturer depuis le Canada. Le client ne
 * choisit que le code ISO alpha-2, avec confirmation et date d'effet.
 * La devise et le modèle financier sont déduits ici, côté serveur,
 * jamais reçus du client.
 *
 * Devise : les zones XOF et XAF gardent le libellé historique de
 * l'application, FCFA (défaut de `eglise_parametres.devise`, contrôle
 * `estFcfa` des abonnements). Les autres pays portent leur code ISO
 * 4217. Un pays hors table est refusé, aucune devise devinée.
 *
 * Modèle financier : valeurs de la migration 058. SYCEBNL pour la
 * zone OHADA, modèles nommés pour CA, FR, GB et US, générique sinon.
 */

export type ModeleFinancier =
  | "sycebnl"
  | "canada_t3010"
  | "france_comptes"
  | "royaume_uni_annual_return"
  | "etats_unis_eglise"
  | "generique";

export interface PaysFacturation {
  pays_facturation_iso: string;
  devise: string;
  modele_financier: ModeleFinancier;
}

const FCFA = { devise: "FCFA", modele_financier: "sycebnl" } as const;
const GENERIQUE = (devise: string) =>
  ({ devise, modele_financier: "generique" }) as const;

/** Table serveur pays ISO alpha-2 vers devise et modèle financier. */
export const PAYS_FACTURATION: Record<
  string,
  { devise: string; modele_financier: ModeleFinancier }
> = {
  // Zone XOF, OHADA.
  BJ: FCFA,
  BF: FCFA,
  CI: FCFA,
  GW: FCFA,
  ML: FCFA,
  NE: FCFA,
  SN: FCFA,
  TG: FCFA,
  // Zone XAF, OHADA.
  CM: FCFA,
  CF: FCFA,
  CG: FCFA,
  GA: FCFA,
  GQ: FCFA,
  TD: FCFA,
  // Autres pays OHADA, devise propre.
  CD: { devise: "CDF", modele_financier: "sycebnl" },
  KM: { devise: "KMF", modele_financier: "sycebnl" },
  // Afrique hors OHADA.
  AO: GENERIQUE("AOA"),
  DZ: GENERIQUE("DZD"),
  EG: GENERIQUE("EGP"),
  ET: GENERIQUE("ETB"),
  GH: GENERIQUE("GHS"),
  GN: GENERIQUE("GNF"),
  KE: GENERIQUE("KES"),
  LR: GENERIQUE("LRD"),
  MA: GENERIQUE("MAD"),
  MR: GENERIQUE("MRU"),
  NG: GENERIQUE("NGN"),
  SL: GENERIQUE("SLE"),
  TN: GENERIQUE("TND"),
  ZA: GENERIQUE("ZAR"),
  // Amériques.
  BR: GENERIQUE("BRL"),
  CA: { devise: "CAD", modele_financier: "canada_t3010" },
  HT: GENERIQUE("HTG"),
  MX: GENERIQUE("MXN"),
  US: { devise: "USD", modele_financier: "etats_unis_eglise" },
  // Europe.
  BE: GENERIQUE("EUR"),
  CH: GENERIQUE("CHF"),
  DE: GENERIQUE("EUR"),
  ES: GENERIQUE("EUR"),
  FR: { devise: "EUR", modele_financier: "france_comptes" },
  GB: { devise: "GBP", modele_financier: "royaume_uni_annual_return" },
  IE: GENERIQUE("EUR"),
  IT: GENERIQUE("EUR"),
  LU: GENERIQUE("EUR"),
  NL: GENERIQUE("EUR"),
  PT: GENERIQUE("EUR"),
  // Asie et Océanie.
  AU: GENERIQUE("AUD"),
  CN: GENERIQUE("CNY"),
  IN: GENERIQUE("INR"),
  JP: GENERIQUE("JPY"),
  LB: GENERIQUE("LBP"),
  NZ: GENERIQUE("NZD"),
};

/**
 * Déduit devise et modèle depuis un code ISO alpha-2, ou null si le
 * pays n'est pas pris en charge. Casse et espaces ignorés.
 */
export function deduirePaysFacturation(
  valeur: unknown,
): PaysFacturation | null {
  if (typeof valeur !== "string") return null;
  const iso = valeur.trim().toUpperCase();
  if (!/^[A-Z]{2}$/.test(iso)) return null;
  const ligne = PAYS_FACTURATION[iso];
  if (!ligne) return null;
  return {
    pays_facturation_iso: iso,
    devise: ligne.devise,
    modele_financier: ligne.modele_financier,
  };
}

/**
 * Date d'effet valide : format AAAA-MM-JJ, date réelle, pas dans le
 * passé. Un changement rétroactif est refusé, les anciennes factures
 * restent intactes. Le jour courant est calculé en UTC, la date
 * d'effet est une date civile sans heure.
 */
export function dateEffetValide(
  valeur: unknown,
  aujourdHui: Date = new Date(),
): string | null {
  if (typeof valeur !== "string") return null;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(valeur.trim());
  if (!m) return null;
  const [, a, mo, j] = m;
  const date = new Date(Date.UTC(Number(a), Number(mo) - 1, Number(j)));
  if (
    date.getUTCFullYear() !== Number(a) ||
    date.getUTCMonth() !== Number(mo) - 1 ||
    date.getUTCDate() !== Number(j)
  ) {
    return null;
  }
  const jour = aujourdHui.toISOString().slice(0, 10);
  if (valeur.trim() < jour) return null;
  return valeur.trim();
}
