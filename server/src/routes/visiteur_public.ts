import { Readable } from "node:stream";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { dbError } from "../middleware.js";
import {
  ErreurStockageAudio,
  stockageAudioDepuisEnv,
  type StockageAudio,
} from "../stockage_audio.js";

/**
 * Visiteur public, maquette exacte.
 * Code église seulement. Activités publiques publiées,
 * calendrier public, enseignements publics publiés.
 * Aucun membre, aucune finance, aucune carte.
 * Défaut membres, rien devient public sans choix admin.
 */
const codeSchema = z.string().trim().min(4).max(40);
const uuid = z.string().uuid();

async function egliseParCode(db: Pool, codeBrut: string) {
  const code = codeBrut.trim().toUpperCase();
  const { rows } = await db.query<{
    id: string;
    code: string;
    code_fidele: string;
    nom: string;
    nom_temple: string | null;
    temple_reduit: string | null;
    ville: string | null;
    commune: string | null;
    pays: string | null;
    country: string | null;
    logo_url: string | null;
  }>(
    `SELECT id, code, code_fidele, name AS nom, nom_temple,
            temple_reduit, city AS ville, commune, pays, country, logo_url
       FROM churches
      WHERE status = 'active'
        AND (upper(code) = $1 OR upper(code_fidele) = $1)
      LIMIT 1`,
    [code],
  );
  return rows[0] ?? null;
}

export function registerVisiteurPublicRoutes(
  app: FastifyInstance,
  db: Pool,
  stockage: StockageAudio = stockageAudioDepuisEnv(),
) {
  app.get("/public/eglises/:code", async (req, reply) => {
    const parsed = codeSchema.safeParse((req.params as { code: string }).code);
    if (!parsed.success) {
      return reply.code(400).send({ error: "invalid_input", message: "Code église invalide." });
    }
    try {
      const eglise = await egliseParCode(db, parsed.data);
      if (!eglise) {
        return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
      }
      const activites = await db.query(
        `SELECT id, titre, description, date_heure, lieu, responsable,
                statut, visibilite, photos, created_at
           FROM activites
          WHERE church_id = $1 AND statut = 'publié'
            AND visibilite = 'public' AND date_heure >= now() - interval '1 day'
          ORDER BY date_heure ASC LIMIT 100`,
        [eglise.id],
      );
      const enseignements = await db.query(
        `SELECT id, titre, orateur,
                to_char(date_predication, 'YYYY-MM-DD') AS date_predication,
                duree_secondes, duree_minutes, audio_mime,
                audio_taille_octets, statut, visibilite, created_at,
                CASE WHEN audio_cle_stockage IS NULL THEN false ELSE true END AS a_audio,
                url_audio, url_video
           FROM predications
          WHERE church_id = $1 AND statut = 'publie'
            AND visibilite = 'public'
          ORDER BY date_predication DESC, created_at DESC LIMIT 100`,
        [eglise.id],
      );
      return reply.send({
        eglise: {
          id: eglise.id,
          code: eglise.code,
          code_fidele: eglise.code_fidele,
          nom: eglise.nom_temple || eglise.nom,
          nom_complet: eglise.nom,
          temple_reduit: eglise.temple_reduit,
          ville: eglise.commune || eglise.ville,
          pays: eglise.pays || eglise.country,
          logo_url: eglise.logo_url,
        },
        activites: activites.rows,
        calendrier: activites.rows,
        enseignements: enseignements.rows.map((ligne) => ({
          ...ligne,
          duree_secondes:
            ligne.duree_secondes ??
            (ligne.duree_minutes ? ligne.duree_minutes * 60 : null),
          audio_taille_octets:
            ligne.audio_taille_octets === null
              ? null
              : Number(ligne.audio_taille_octets),
        })),
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get("/public/eglises/:code/enseignements/:id/audio", async (req, reply) => {
    const params = req.params as { code: string; id: string };
    if (!codeSchema.safeParse(params.code).success || !uuid.safeParse(params.id).success) {
      return reply.code(404).send({ error: "not_found", message: "Enseignement introuvable." });
    }
    try {
      const eglise = await egliseParCode(db, params.code);
      if (!eglise) {
        return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
      }
      const { rows } = await db.query<{
        audio_cle_stockage: string | null;
        audio_mime: string | null;
      }>(
        `SELECT audio_cle_stockage, audio_mime FROM predications
          WHERE id = $1 AND church_id = $2 AND statut = 'publie'
            AND visibilite = 'public' AND audio_cle_stockage IS NOT NULL`,
        [params.id, eglise.id],
      );
      const ligne = rows[0];
      if (!ligne?.audio_cle_stockage) {
        return reply.code(404).send({ error: "not_found", message: "Enseignement introuvable." });
      }
      const plage = typeof req.headers.range === "string" ? req.headers.range : undefined;
      const reponse = await stockage.lire(ligne.audio_cle_stockage, plage);
      if (reponse.statut !== 200 && reponse.statut !== 206) {
        return reply.code(502).send({ error: "stockage_audio", message: "Le fichier audio est indisponible pour le moment." });
      }
      reply.code(reponse.statut);
      reply.header("content-type", ligne.audio_mime ?? reponse.enTetes["content-type"] ?? "audio/mpeg");
      for (const nom of ["content-length", "content-range", "accept-ranges"]) {
        if (reponse.enTetes[nom]) reply.header(nom, reponse.enTetes[nom]);
      }
      if (!reponse.enTetes["accept-ranges"]) reply.header("accept-ranges", "bytes");
      if (!reponse.corps) return reply.send();
      return reply.send(Readable.fromWeb(reponse.corps as Parameters<typeof Readable.fromWeb>[0]));
    } catch (e) {
      if (e instanceof ErreurStockageAudio) {
        return reply.code(e.statut).send({ error: "stockage_audio", message: e.message });
      }
      return dbError(reply, e);
    }
  });
}
