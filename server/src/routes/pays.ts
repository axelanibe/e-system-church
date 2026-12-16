import type { FastifyInstance } from "fastify";
import { paysDepuisEntetes } from "../pays_ip.js";

/**
 * Pays de la requête, route publique de présélection.
 * GET /public/pays, aucune authentification, aucune lecture en
 * base, aucune écriture. Réponse { pays, source } : pays est un
 * code ISO alpha-2 (CA, CI, FR...) quand l'hébergeur ou le CDN
 * pose un en-tête pays, null sinon. L'adresse IP n'est jamais
 * renvoyée. Aucun cache, le pays dépend de la requête.
 */
export function registerPaysRoutes(app: FastifyInstance) {
  app.get("/public/pays", async (req, reply) => {
    const pays = paysDepuisEntetes(req.headers);
    return reply
      .header("cache-control", "no-store")
      .send({ pays, source: pays ? "en-tete" : "inconnu" });
  });
}
