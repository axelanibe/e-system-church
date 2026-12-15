/**
 * Lot 8, correction des erreurs par l'église, règles pures.
 * Aucune dépendance, testables sans base par
 * server/test-corrections-lot8.mjs.
 */

export const ENTITES_CORRECTION = [
  "membre",
  "contribution",
  "depense",
  "presence",
  "acte",
  "activite",
  "departement",
  "famille",
  "cellule",
] as const;
export type EntiteCorrection = (typeof ENTITES_CORRECTION)[number];

/** Motif obligatoire, même règle que la correction d'attestation. */
export function motifCorrectionValide(motif: unknown): boolean {
  return (
    typeof motif === "string" &&
    motif.trim().length >= 2 &&
    motif.trim().length <= 500
  );
}

/**
 * Diff avant après, limité aux champs demandés. Une valeur identique
 * ne produit aucune ligne.
 */
export function diffCorrection(
  avant: Record<string, unknown>,
  champs: Record<string, unknown>,
): { avant: Record<string, unknown>; apres: Record<string, unknown> } {
  const a: Record<string, unknown> = {};
  const b: Record<string, unknown> = {};
  for (const [cle, valeur] of Object.entries(champs)) {
    const ancienne = avant[cle] ?? null;
    const nouvelle = valeur ?? null;
    const meme =
      ancienne instanceof Date || nouvelle instanceof Date
        ? String(ancienne) === String(nouvelle)
        : ancienne === nouvelle;
    if (!meme) {
      a[cle] = ancienne;
      b[cle] = nouvelle;
    }
  }
  return { avant: a, apres: b };
}

/** Normalise une ligne d'audit pour l'écran Historique. */
export function normaliserHistorique(ligne: {
  id: string;
  action: string;
  details: Record<string, unknown> | null;
  user_nom: string | null;
  created_at: string;
}): {
  id: string;
  action: string;
  motif: string | null;
  avant: Record<string, unknown> | null;
  apres: Record<string, unknown> | null;
  auteur: string | null;
  date: string;
} {
  const d = ligne.details ?? {};
  const objet = (v: unknown): Record<string, unknown> | null =>
    v !== null && typeof v === "object" && !Array.isArray(v)
      ? (v as Record<string, unknown>)
      : null;
  return {
    id: ligne.id,
    action: ligne.action,
    motif: typeof d.motif === "string" ? d.motif : null,
    avant: objet(d.avant),
    apres: objet(d.apres),
    auteur: ligne.user_nom,
    date: ligne.created_at,
  };
}
