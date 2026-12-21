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
  | "belgique_ipm"
  | "suisse_formule_7"
  | "allemagne_kst1_gem"
  | "espagne_modelo_200"
  | "italie_redditi_enc"
  | "portugal_modelo_22"
  | "pays_bas_anbi_eglise"
  | "irlande_annual_report"
  | "autriche_k2"
  | "pologne_cit8"
  | "roumanie_etats_financiers"
  | "grece_formulaire_n"
  | "suede_inkomstdeklaration_3"
  | "norvege_organisations"
  | "danemark_oplysningsskema"
  | "finlande_veroilmoitus_6c"
  | "mexique_declaration_annuelle"
  | "bresil_ecf_sped"
  | "argentine_ganancias"
  | "chili_formulario_22_1945"
  | "colombie_formulario_110"
  | "perou_formulario_710"
  | "republique_dominicaine_isfl01"
  | "haiti_ong_employeur"
  | "coree_publication_reglement"
  | "japon_personne_morale_religieuse"
  | "philippines_bir_1702"
  | "indonesie_spt_badan"
  | "inde_form_10b_10bb"
  | "australie_acnc_ais"
  | "nouvelle_zelande_annual_return"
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
  BR: { devise: "BRL", modele_financier: "bresil_ecf_sped" },
  CA: { devise: "CAD", modele_financier: "canada_t3010" },
  HT: { devise: "HTG", modele_financier: "haiti_ong_employeur" },
  MX: { devise: "MXN", modele_financier: "mexique_declaration_annuelle" },
  US: { devise: "USD", modele_financier: "etats_unis_eglise" },
  // Europe.
  BE: { devise: "EUR", modele_financier: "belgique_ipm" },
  CH: { devise: "CHF", modele_financier: "suisse_formule_7" },
  DE: { devise: "EUR", modele_financier: "allemagne_kst1_gem" },
  ES: { devise: "EUR", modele_financier: "espagne_modelo_200" },
  FR: { devise: "EUR", modele_financier: "france_comptes" },
  GB: { devise: "GBP", modele_financier: "royaume_uni_annual_return" },
  IE: { devise: "EUR", modele_financier: "irlande_annual_report" },
  IT: { devise: "EUR", modele_financier: "italie_redditi_enc" },
  LU: GENERIQUE("EUR"),
  NL: { devise: "EUR", modele_financier: "pays_bas_anbi_eglise" },
  PT: { devise: "EUR", modele_financier: "portugal_modelo_22" },
  // Asie et Océanie.
  AU: { devise: "AUD", modele_financier: "australie_acnc_ais" },
  CN: GENERIQUE("CNY"),
  IN: { devise: "INR", modele_financier: "inde_form_10b_10bb" },
  JP: { devise: "JPY", modele_financier: "japon_personne_morale_religieuse" },
  LB: GENERIQUE("LBP"),
  NZ: { devise: "NZD", modele_financier: "nouvelle_zelande_annual_return" },
  AT: { devise: "EUR", modele_financier: "autriche_k2" },
  PL: { devise: "PLN", modele_financier: "pologne_cit8" },
  RO: { devise: "RON", modele_financier: "roumanie_etats_financiers" },
  GR: { devise: "EUR", modele_financier: "grece_formulaire_n" },
  SE: { devise: "SEK", modele_financier: "suede_inkomstdeklaration_3" },
  NO: { devise: "NOK", modele_financier: "norvege_organisations" },
  DK: { devise: "DKK", modele_financier: "danemark_oplysningsskema" },
  FI: { devise: "EUR", modele_financier: "finlande_veroilmoitus_6c" },
  AR: { devise: "ARS", modele_financier: "argentine_ganancias" },
  CL: { devise: "CLP", modele_financier: "chili_formulario_22_1945" },
  CO: { devise: "COP", modele_financier: "colombie_formulario_110" },
  PE: { devise: "PEN", modele_financier: "perou_formulario_710" },
  DO: { devise: "DOP", modele_financier: "republique_dominicaine_isfl01" },
  KR: { devise: "KRW", modele_financier: "coree_publication_reglement" },
  PH: { devise: "PHP", modele_financier: "philippines_bir_1702" },
  ID: { devise: "IDR", modele_financier: "indonesie_spt_badan" },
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
