import { randomBytes } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { basename, dirname, extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Photo de profil membre, même motif que le logo église.
 * POST /membres/:id/photo, admin et responsable culte, propre église.
 * POST /moi/photo, le membre lié seulement.
 * GET /photos-membres/:fichier, nom imprévisible, PNG ou JPG, 2 Mo.
 * Stockage disque local, comme les logos. Limite connue, fragile au
 * redéploiement tant que R2 n'est pas branché.
 */
const DIR = join(dirname(fileURLToPath(import.meta.url)), "..", "uploads", "photos-membres");
const MAX = 2 * 1024 * 1024;
const schema = z.object({
  image_base64: z.string().min(100).max(3 * 1024 * 1024),
  filename: z.string().max(120).optional(),
});

function detecter(buffer: Buffer): "png" | "jpg" | null {
  if (buffer.length >= 8 && buffer.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return "png";
  if (buffer.length >= 3 && buffer.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return "jpg";
  return null;
}

export function registerPhotoMembreRoutes(app: FastifyInstance, db: Pool) {
  async function enregistrer(membreId: string, churchId: string, body: unknown) {
    const parsed = schema.safeParse(body);
    if (!parsed.success) return { erreur: "invalide" as const };
    const buffer = Buffer.from(parsed.data.image_base64, "base64");
    if (buffer.length === 0 || buffer.length > MAX) return { erreur: "taille" as const };
    const ext = detecter(buffer);
    if (!ext) return { erreur: "format" as const };
    await mkdir(DIR, { recursive: true });
    const fichier = `${membreId}-${randomBytes(8).toString("hex")}.${ext}`;
    await writeFile(join(DIR, fichier), buffer);
    const url = `/photos-membres/${fichier}`;
    const { rows } = await db.query(
      `UPDATE members SET photo_url = $3 WHERE id = $1 AND church_id = $2 RETURNING id, photo_url`,
      [membreId, churchId, url],
    );
    if (rows.length === 0) return { erreur: "introuvable" as const };
    return { url };
  }

  app.post("/membres/:id/photo",
    { preHandler: [requireAuth(db), requireRole("admin_eglise", "responsable_culte")] },
    async (req, reply) => {
      try {
        const r = await enregistrer((req.params as { id: string }).id, req.session.churchId, req.body);
        if ("erreur" in r) {
          if (r.erreur === "introuvable") return reply.code(404).send({ error: "not_found", message: "Membre introuvable." });
          return reply.code(400).send({ error: "invalid_input", message: "Photo PNG ou JPG, 2 Mo maximum." });
        }
        return reply.send({ photo_url: r.url });
      } catch (e) { return dbError(reply, e); }
    });

  app.post("/moi/photo",
    { preHandler: [requireAuth(db), requireRole("admin_eglise", "tresorier", "responsable_culte", "membre")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query<{ id: string }>(
          `SELECT id FROM members WHERE user_id = $1 AND church_id = $2 LIMIT 1`,
          [req.session.userId, req.session.churchId],
        );
        if (rows.length === 0) return reply.code(404).send({ error: "not_found", message: "Aucune fiche membre liée." });
        const r = await enregistrer(rows[0].id, req.session.churchId, req.body);
        if ("erreur" in r) return reply.code(400).send({ error: "invalid_input", message: "Photo PNG ou JPG, 2 Mo maximum." });
        return reply.send({ photo_url: r.url });
      } catch (e) { return dbError(reply, e); }
    });

  app.get("/photos-membres/:fichier", async (req, reply) => {
    const fichier = (req.params as { fichier: string }).fichier;
    if (fichier !== basename(fichier) || !/^[A-Za-z0-9._-]+$/.test(fichier)) {
      return reply.code(400).send({ error: "invalid_input", message: "Nom de fichier invalide." });
    }
    try {
      const buffer = await readFile(join(DIR, fichier));
      return reply.type(extname(fichier).toLowerCase() === ".png" ? "image/png" : "image/jpeg").send(buffer);
    } catch {
      return reply.code(404).send({ error: "not_found", message: "Photo introuvable." });
    }
  });
}
