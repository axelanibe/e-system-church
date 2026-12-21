import type { Pool } from "pg";
import { deduirePaysFacturation } from "./pays_facturation.js";

/** Modèle rapport propre au pays. SYCEBNL Côte d'Ivoire seulement. */
export function modelePourPays(pays: string | null, stocke: string | null): string {
  const iso = (pays ?? "").trim().toUpperCase();
  if (iso === "CI") return "sycebnl";
  if (iso === "CA") return "canada_t3010";
  if (iso === "FR") return "france_comptes";
  const code = (stocke ?? "").trim();
  return code && code !== "sycebnl" ? code : "generique";
}

export function nomCourtModele(code: string): string {
  return switchNom(code);
}
function switchNom(code: string): string {
  switch (code) {
    case "sycebnl": return "SYCEBNL";
    case "canada_t3010": return "T3010";
    case "france_comptes": return "comptes annuels";
    case "generique": return "rapport";
    default: return code.replaceAll("_", " ");
  }
}

export async function modeleEglise(db: Pool, churchId: string) {
  const { rows } = await db.query(
    "SELECT pays, pays_facturation_iso, modele_financier FROM churches WHERE id=$1",
    [churchId],
  );
  const brut = String(rows[0]?.pays_facturation_iso ?? rows[0]?.pays ?? "").trim();
  const pays = /^[A-Za-z]{2}$/.test(brut) ? brut.toUpperCase() : "";
  const deduit = pays ? deduirePaysFacturation(pays)?.modele_financier : null;
  // SYCEBNL Côte d'Ivoire seulement, jamais un autre pays connu.
  const code = deduit && !(deduit === "sycebnl" && pays !== "CI")
    ? deduit
    : modelePourPays(pays, rows[0]?.modele_financier ?? null);
  return { pays, code, nomCourt: nomCourtModele(code) };
}

/** Échéance officielle seulement. Canada six mois après fin exercice
 * si fin exercice connue, organisme enregistré conditionnel.
 * Côte d'Ivoire 30 mai année suivante. Autres pays, aucune inventée. */
export function echeanceRapport(code: string, exercice: number, finExercice: string | null): string | null {
  if (code === "sycebnl") return `${exercice + 1}-05-30`;
  if (code === "canada_t3010" && finExercice) {
    const d = new Date(`${finExercice}T00:00:00Z`);
    if (Number.isNaN(d.getTime())) return null;
    const jour = d.getUTCDate();
    d.setUTCDate(1);
    d.setUTCMonth(d.getUTCMonth() + 6);
    const dernier = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
    d.setUTCDate(Math.min(jour, dernier));
    return d.toISOString().slice(0, 10);
  }
  return null;
}

export function rappelsEcheance(echeance: string | null, depose: boolean): string[] {
  if (!echeance || depose) return [];
  const d = new Date(`${echeance}T00:00:00Z`);
  return [30, 7, 1].map((j) => {
    const r = new Date(d); r.setUTCDate(r.getUTCDate() - j);
    return r.toISOString().slice(0, 10);
  });
}
