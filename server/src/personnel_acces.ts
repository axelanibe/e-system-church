import type { FastifyReply, FastifyRequest } from "fastify";
import type { Pool } from "pg";

/**
 * Accès au module Personnel, confidentiel.
 * Admin église et trésorier gardent la gestion complète.
 * Un accès nommé actif ajoute lecture ou gestion à une personne
 * précise de la même église. Révocation effective immédiatement,
 * le niveau est relu en base à chaque requête.
 * Lecture seule pour les requêtes GET, gestion pour les écritures.
 */

export type NiveauPersonnel = "lecture" | "gestion";

export async function niveauPersonnel(
  db: Pool,
  session: { userId: string; churchId: string; role: string },
): Promise<NiveauPersonnel | null> {
  if (
    session.role === "admin_eglise" ||
    session.role === "super_admin" ||
    session.role === "tresorier"
  ) {
    return "gestion";
  }
  const { rows } = await db.query<{ niveau: NiveauPersonnel }>(
    `SELECT niveau FROM acces_personnel
      WHERE church_id = $1 AND user_id = $2 AND statut = 'actif'`,
    [session.churchId, session.userId],
  );
  return rows[0]?.niveau ?? null;
}

/**
 * preHandler après requireAuth. GET exige lecture, toute écriture
 * exige gestion. Avec gestionSeule, même la lecture exige gestion.
 */
export function requirePersonnel(db: Pool, gestionSeule = false) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    const niveau = await niveauPersonnel(db, req.session);
    const lectureSuffit = !gestionSeule && req.method === "GET";
    if (niveau === "gestion" || (lectureSuffit && niveau === "lecture")) {
      return;
    }
    reply.code(403).send({
      error: "forbidden",
      message: "Accès Personnel refusé pour ce compte.",
    });
  };
}
