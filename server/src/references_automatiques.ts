import type { Pool, PoolClient } from "pg";

/**
 * Références automatiques uniques et séquentielles par église,
 * type et année. Le compteur est réservé atomiquement en base.
 * Un échec après réservation peut laisser un trou, jamais un doublon.
 * Le client ne choisit jamais la référence, elle est non modifiable.
 */
export async function prochaineReferenceAutomatique(
  db: Pool | PoolClient,
  churchId: string,
  type: string,
  prefixe: string,
  table: string,
  colonne: string,
  annee = new Date().getFullYear(),
): Promise<string> {
  const motif = `${prefixe}-${annee}-%`;
  const debut = prefixe.length + 7;
  const { rows: existantes } = await db.query<{ n: number }>(
    `SELECT coalesce(max(CAST(substr(${colonne}, ${debut}) AS int)), 0)::int AS n
       FROM ${table}
      WHERE church_id = $1
        AND ${colonne} LIKE $2
        AND substr(${colonne}, ${debut}) ~ '^[0-9]+$'`,
    [churchId, motif],
  );
  const base = Number(existantes[0]?.n ?? 0);
  const { rows } = await db.query<{ dernier: number }>(
    `INSERT INTO compteurs_references (church_id, type_reference, annee, dernier)
     VALUES ($1, $2, $3, $4 + 1)
     ON CONFLICT (church_id, type_reference, annee)
     DO UPDATE SET dernier = GREATEST(compteurs_references.dernier, $4) + 1
     RETURNING dernier`,
    [churchId, type, annee, base],
  );
  return `${prefixe}-${annee}-${String(rows[0].dernier).padStart(4, "0")}`;
}
