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
 * Recherche église et temple, code église.
 * Activités publiques publiées, calendrier public,
 * enseignements publics publiés.
 * Aucun membre, aucune finance, aucune carte.
 * Défaut membres, rien devient public sans choix admin.
 */
const codeSchema = z.string().trim().min(4).max(40);
const uuid = z.string().uuid();
const rechercheSchema = z.string().trim().min(2).max(80);

/** Minuscules sans accents, côté requête. */
function sansAccents(texte: string): string {
  return texte
    .toLowerCase()
    .replaceAll("œ", "oe")
    .replaceAll("æ", "ae")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

/**
 * Même pliage en SQL, sans extension unaccent.
 * La colonne comparée est une expression fixe du code.
 */
function colonnePliee(colonne: string): string {
  return `translate(replace(replace(replace(replace(lower(coalesce(${colonne}, '')), 'œ', 'oe'), 'æ', 'ae'), 'Œ', 'oe'), 'Æ', 'ae'), 'àáâäãåèéêëìíîïòóôöõùúûüýÿçñÀÁÂÄÃÅÈÉÊËÌÍÎÏÒÓÔÖÕÙÚÛÜÝŸÇÑ', 'aaaaaaeeeeiiiiooooouuuuyycnaaaaaaeeeeiiiiooooouuuuyycn')`;
}

async function egliseParCode(db: Pool, codeBrut: string) {
  const code = codeBrut.trim().toUpperCase();
  const { rows } = await db.query<{
    id: string;
    code: string;
    nom: string;
    nom_temple: string | null;
    temple_reduit: string | null;
    ville: string | null;
    commune: string | null;
    pays: string | null;
    country: string | null;
    logo_url: string | null;
    type_organisation: string;
    niveau_organisation: string;
  }>(
    `SELECT id, code, name AS nom, nom_temple,
            temple_reduit, city AS ville, commune, pays, country, logo_url,
            type_organisation, niveau_organisation
       FROM churches
      WHERE status = 'active'
        AND upper(code) = $1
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
  /**
   * Recherche publique ministère et temple.
   * Champs cherchés, accents ignorés : nom ministère, nom temple,
   * ville, code église. Codes fidèle et tutelle exacts seulement,
   * jamais cherchés par sous-chaîne, oracle public fermé.
   * Églises actives seulement. Le code fidèle n'est jamais renvoyé.
   * Le code tutelle n'est renvoyé qu'en correspondance exacte.
   * Ministère : racine parente ou soi. Temples : racine et enfants.
   * Vingt ministères maximum.
   */
  app.get("/public/recherche-eglises", async (req, reply) => {
    const parsed = rechercheSchema.safeParse(
      (req.query as { q?: unknown }).q,
    );
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Recherche de 2 caractères minimum.",
      });
    }
    const q = parsed.data;
    const motif = `%${sansAccents(q).replace(/[\\%_]/g, "\\$&")}%`;
    const champs = [
      "c.name",
      "c.nom_temple",
      "c.temple_reduit",
      "c.city",
      "c.commune",
      "c.code",
    ]
      .map((colonne) => `${colonnePliee(colonne)} LIKE $1 ESCAPE '\\'`)
      .join(" OR ");
    try {
      const { rows } = await db.query<{
        ministere_id: string;
        ministere_nom: string;
        logo_url: string | null;
        code_tutelle: string | null;
        temple_id: string;
        temple_nom: string;
        type_organisation: string;
        niveau_organisation: string;
        ville: string | null;
        pays: string | null;
        code: string;
      }>(
        `WITH RECURSIVE ancetres AS (
           SELECT c.id AS match_id, c.id AS racine_id,
                  c.parent_church_id, 0 AS niveau
             FROM churches c
            WHERE c.status = 'active'
              AND (${champs}
                   OR upper(coalesce(c.code_fidele, '')) = upper($2)
                   OR EXISTS (
                     SELECT 1 FROM codes_tutelle ct
                      WHERE ct.church_id = c.id AND ct.status = 'actif'
                        AND upper(ct.code) = upper($2)
                   ))
           UNION ALL
           SELECT a.match_id, parent.id, parent.parent_church_id,
                  a.niveau + 1
             FROM ancetres a
             JOIN churches parent ON parent.id = a.parent_church_id
            WHERE parent.status = 'active' AND a.niveau < 10
         ),
         racines AS (
           SELECT match_id, racine_id FROM ancetres
            WHERE parent_church_id IS NULL
         ),
         ministeres AS (
           SELECT r.id, r.name, r.logo_url,
                  (SELECT ct.code FROM codes_tutelle ct
                    WHERE ct.church_id IN (
                            SELECT match_id FROM racines
                             WHERE racine_id = r.id)
                      AND ct.status = 'actif'
                      AND upper(ct.code) = upper($2)
                    LIMIT 1) AS code_tutelle
             FROM churches r
            WHERE r.id IN (SELECT racine_id FROM racines)
            ORDER BY lower(r.name), r.id
            LIMIT 20
         )
         SELECT m.id AS ministere_id, m.name AS ministere_nom, m.logo_url,
                m.code_tutelle,
                t.id AS temple_id,
                coalesce(nullif(t.nom_temple, ''), t.name) AS temple_nom,
                coalesce(nullif(t.commune, ''), t.city) AS ville,
                coalesce(nullif(t.pays, ''), t.country) AS pays,
                t.code, t.type_organisation, t.niveau_organisation
           FROM ministeres m
           JOIN churches t
             ON (t.id = m.id OR t.parent_church_id = m.id)
            AND t.status = 'active'
          ORDER BY lower(m.name), m.id,
                   (t.id = m.id) DESC, lower(coalesce(nullif(t.nom_temple, ''), t.name)), t.id`,
        [motif, q],
      );
      const ministeres: Array<{
        id: string;
        nom: string;
        logo_url: string | null;
        code_tutelle?: string;
        temples: Array<{
          id: string;
          nom: string;
          ville: string | null;
          pays: string | null;
          code: string;
          type_organisation: string;
          niveau_organisation: string;
        }>;
      }> = [];
      for (const ligne of rows) {
        let ministere = ministeres.find((m) => m.id === ligne.ministere_id);
        if (!ministere) {
          ministere = {
            id: ligne.ministere_id,
            nom: ligne.ministere_nom,
            logo_url: ligne.logo_url,
            ...(ligne.code_tutelle
              ? { code_tutelle: ligne.code_tutelle }
              : {}),
            temples: [],
          };
          ministeres.push(ministere);
        }
        ministere.temples.push({
          id: ligne.temple_id,
          nom: ligne.temple_nom,
          ville: ligne.ville,
          pays: ligne.pays,
          code: ligne.code,
          type_organisation: ligne.type_organisation,
          niveau_organisation: ligne.niveau_organisation,
        });
      }
      return reply.send({ ministeres });
    } catch (e) {
      return dbError(reply, e);
    }
  });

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
          nom: eglise.nom_temple || eglise.nom,
          nom_complet: eglise.nom,
          temple_reduit: eglise.temple_reduit,
          ville: eglise.commune || eglise.ville,
          pays: eglise.pays || eglise.country,
          logo_url: eglise.logo_url,
          type_organisation: eglise.type_organisation,
          niveau_organisation: eglise.niveau_organisation,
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
