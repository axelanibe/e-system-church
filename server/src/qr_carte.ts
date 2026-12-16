import type { Pool } from "pg";
import { ErreurMetier } from "./crud.js";

/**
 * QR de la carte de membre, lecture serveur (lot C, écart E-01).
 *
 * Nouveau format généré par l'application : le matricule seul.
 * Le code de tutelle de l'église n'est plus encodé, pour ne jamais
 * être exposé au fidèle qui présente ou partage sa carte.
 *
 * Compatibilité lecture, sans casser le pointage existant :
 * - ancien QR `CODE_EGLISE:MATRICULE` (cartes déjà émises) ;
 * - ancien export portefeuille JSON
 *   `{"type":"carte_membre","matricule":...,"eglise":...}`.
 * Quand un ancien QR porte un code d'église, il est comparé au code
 * de l'église de la session : un QR d'une autre église est refusé,
 * même si le matricule existe aussi ici, et le code lu n'est jamais
 * renvoyé dans le message d'erreur. Sans code (nouveau format),
 * l'isolation repose sur la recherche du membre dans la seule
 * église de la session, comme avant.
 */

export interface QrCarteLu {
  matricule: string;
  /** Code d'église porté par un ancien QR, null pour le nouveau format. */
  codeEglise: string | null;
}

/** Parse un payload QR brut ; null si le format est invalide. */
export function lireQrCarte(brut: string): QrCarteLu | null {
  const contenu = brut.trim();
  if (!contenu) return null;

  if (contenu.startsWith("{")) {
    let decode: unknown;
    try {
      decode = JSON.parse(contenu);
    } catch {
      return null;
    }
    if (
      typeof decode !== "object" ||
      decode === null ||
      (decode as Record<string, unknown>).type !== "carte_membre" ||
      typeof (decode as Record<string, unknown>).matricule !== "string"
    ) {
      return null;
    }
    const objet = decode as Record<string, unknown>;
    const matricule = (objet.matricule as string).trim().toUpperCase();
    if (!matricule) return null;
    const eglise = objet.eglise;
    return {
      matricule,
      codeEglise:
        typeof eglise === "string" && eglise.trim()
          ? eglise.trim().toUpperCase()
          : null,
    };
  }

  const deuxPoints = contenu.indexOf(":");
  if (deuxPoints < 0) {
    return { matricule: contenu.toUpperCase(), codeEglise: null };
  }
  const codeEglise = contenu.slice(0, deuxPoints).trim().toUpperCase();
  const matricule = contenu.slice(deuxPoints + 1).trim().toUpperCase();
  if (!codeEglise || !matricule) return null;
  return { matricule, codeEglise };
}

/**
 * Matricule à pointer depuis un payload QR (ancien ou nouveau),
 * vérifié contre l'église de la session. Lève `ErreurMetier`
 * `autre_eglise` (403) si un ancien QR porte le code d'une autre
 * église, `invalid_input` (400) si le payload est illisible.
 */
export async function matriculeDepuisQrCarte(
  db: Pool,
  churchId: string,
  brut: string,
): Promise<string> {
  const lu = lireQrCarte(brut);
  if (!lu) {
    throw new ErreurMetier("invalid_input", "QR de carte invalide.");
  }
  if (lu.codeEglise) {
    const { rows } = await db.query(
      `SELECT code FROM churches WHERE id = $1`,
      [churchId],
    );
    const codeSession = String(rows[0]?.code ?? "").trim().toUpperCase();
    if (!codeSession || lu.codeEglise !== codeSession) {
      throw new ErreurMetier(
        "autre_eglise",
        "Cette carte appartient à une autre église. Elle ne peut pas être pointée ici.",
        403,
      );
    }
  }
  return lu.matricule;
}
