import { randomBytes } from "node:crypto";
import { mkdir, readFile, unlink, writeFile } from "node:fs/promises";
import { basename, dirname, extname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import {
  READ_ALL,
  WRITE_ADMIN,
  WRITE_STD,
  existsInChurch,
  invalidInput,
  registerCrud,
} from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import {
  notifierActiviteApresEcriture,
  type ActiviteNotifiable,
} from "../notifications_activites.js";

/**
 * Module 2 — Cultes et programmes : types de culte, cultes, ordre de culte,
 * événements spéciaux (mariage, baptême d'eau, dédicace, funérailles…).
 */

// -- Photos d'une activité (migration 051) : même pattern que le logo
//    d'église (routes/profil_eglise.ts) en attendant la décision de
//    stockage durable. Fichiers sous server/uploads/activites/, servis
//    par GET /activites-photos/:fichier (public).
const PHOTOS_ACTIVITES_DIR = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "uploads",
  "activites",
);
const MAX_PHOTO_ACTIVITE_BYTES = 2 * 1024 * 1024; // 2 Mo, comme le logo
const MAX_PHOTOS_ACTIVITE = 4;

const PNG_MAGIC = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const JPG_MAGIC = Buffer.from([0xff, 0xd8, 0xff]);

function detectImage(buffer: Buffer): "png" | "jpg" | null {
  if (buffer.length >= 8 && buffer.subarray(0, 8).equals(PNG_MAGIC)) return "png";
  if (buffer.length >= 3 && buffer.subarray(0, 3).equals(JPG_MAGIC)) return "jpg";
  return null;
}

const photoActiviteSchema = z.object({
  image_base64: z.string().min(100).max(4 * 1024 * 1024),
  filename: z.string().max(120).optional(),
});

const uuid = z.string().uuid();

export function registerCultesRoutes(app: FastifyInstance, db: Pool) {
  registerCrud(app, db, {
    base: "/culte-types",
    table: "culte_types",
    columns: ["nom", "jour_semaine", "heure_debut", "duree_minutes", "lieu", "actif"],
    createSchema: z.object({
      nom: z.string().min(2).max(120),
      jour_semaine: z.number().int().min(0).max(6).optional(),
      heure_debut: z.string().max(10).optional(),
      duree_minutes: z.number().int().positive().max(600).optional(),
      lieu: z.string().max(200).optional(),
      actif: z.boolean().default(true),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "culte_type",
    searchColumn: "nom",
  });

  // -- Conflits de programmation (migration 069) : chevauchements de
  //    créneau dans la même église, avec la raison (même lieu, même
  //    dirigeant). Route statique déclarée avant le CRUD /cultes pour
  //    ne jamais être lue comme GET /cultes/:id.
  const conflitsQuerySchema = z.object({
    debut: z.string().min(10).max(40),
    fin: z.string().min(10).max(40),
    lieu: z.string().max(200).optional(),
    dirigeant: z.string().max(200).optional(),
    exclure_id: uuid.optional(),
  });
  app.get(
    "/cultes/conflits",
    { preHandler: [requireAuth(db), requireRole(...READ_ALL)] },
    async (req, reply) => {
      const parsed = conflitsQuerySchema.safeParse(req.query);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const { debut, fin, lieu, dirigeant, exclure_id } = parsed.data;
      const debutMs = Date.parse(debut);
      const finMs = Date.parse(fin);
      if (Number.isNaN(debutMs) || Number.isNaN(finMs) || finMs <= debutMs) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "L'heure de fin doit être après l'heure de début.",
        });
      }
      try {
        const { rows } = await db.query(
          `SELECT id, titre, date_heure, date_heure_fin, lieu, dirigeant
             FROM cultes
            WHERE church_id = $1
              AND ($2::uuid IS NULL OR id <> $2)
              AND date_heure < $4::timestamptz
              AND ((date_heure_fin IS NOT NULL AND date_heure_fin > $3::timestamptz)
                OR (date_heure_fin IS NULL AND date_heure >= $3::timestamptz))
            ORDER BY date_heure ASC`,
          [req.session.churchId, exclure_id ?? null, debut, fin],
        );
        const memeTexte = (a: unknown, b: string | undefined) =>
          typeof a === "string" &&
          typeof b === "string" &&
          b.trim().length > 0 &&
          a.trim().toLowerCase() === b.trim().toLowerCase();
        const items = rows.map((r) => {
          const raisons = ["chevauchement"];
          if (memeTexte(r.lieu, lieu)) raisons.push("meme_lieu");
          if (memeTexte(r.dirigeant, dirigeant)) raisons.push("meme_responsable");
          return { ...r, raisons };
        });
        return reply.send({ total: items.length, items });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Heure de fin explicite (migration 069) : strictement après le
  // début quand les deux sont présents, à la création comme au PATCH
  // (le PATCH ne porte parfois qu'un des deux, on relit l'autre).
  const finApresDebut = (debut: unknown, fin: unknown): string | null => {
    if (typeof debut !== "string" || typeof fin !== "string") return null;
    const debutMs = Date.parse(debut);
    const finMs = Date.parse(fin);
    if (Number.isNaN(debutMs) || Number.isNaN(finMs)) {
      return "Date ou heure illisible.";
    }
    if (finMs <= debutMs) {
      return "L'heure de fin doit être après l'heure de début.";
    }
    return null;
  };

  registerCrud(app, db, {
    base: "/cultes",
    table: "cultes",
    columns: [
      "culte_type_id", "titre", "date_heure", "date_heure_fin", "lieu",
      "orateur", "theme", "moderateur", "dirigeant", "programmation",
      "type_libelle",
    ],
    createSchema: z.object({
      culte_type_id: uuid.nullable().optional(),
      titre: z.string().min(2).max(200),
      date_heure: z.string().min(10).max(40),
      date_heure_fin: z.string().min(10).max(40).nullable().optional(),
      lieu: z.string().max(200).nullable().optional(),
      orateur: z.string().max(200).nullable().optional(),
      theme: z.string().max(300).nullable().optional(),
      moderateur: z.string().max(200).nullable().optional(),
      dirigeant: z.string().max(200).nullable().optional(),
      programmation: z.enum(["recurrent", "date"]).optional(),
      type_libelle: z.string().max(200).nullable().optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "culte",
    filters: { culte_type_id: "culte_type_id", programmation: "programmation" },
    searchColumn: "titre",
    orderBy: "date_heure ASC",
    validate: async (db2, churchId, data) => {
      if (data.culte_type_id && !(await existsInChurch(db2, "culte_types", churchId, data.culte_type_id as string))) {
        return "Type de culte introuvable dans votre église.";
      }
      return finApresDebut(data.date_heure, data.date_heure_fin);
    },
    validateUpdate: async (db2, churchId, id, data) => {
      if (data.culte_type_id && !(await existsInChurch(db2, "culte_types", churchId, data.culte_type_id as string))) {
        return "Type de culte introuvable dans votre église.";
      }
      const { rows } = await db2.query(
        `SELECT date_heure, date_heure_fin FROM cultes
          WHERE id = $1 AND church_id = $2`,
        [id, churchId],
      );
      if (rows.length === 0) return null; // le PATCH répondra 404
      const debut = "date_heure" in data ? data.date_heure : rows[0].date_heure;
      const fin = "date_heure_fin" in data ? data.date_heure_fin : rows[0].date_heure_fin;
      const debutIso = debut instanceof Date ? debut.toISOString() : debut;
      const finIso = fin instanceof Date ? fin.toISOString() : fin;
      return finApresDebut(debutIso, finIso);
    },
  });

  registerCrud(app, db, {
    base: "/ordre-culte",
    table: "ordre_culte_items",
    columns: ["culte_id", "ordre", "titre", "description", "intervenant", "duree_minutes"],
    createSchema: z.object({
      culte_id: uuid,
      ordre: z.number().int().min(0).default(0),
      titre: z.string().min(2).max(200),
      description: z.string().max(500).optional(),
      intervenant: z.string().max(200).optional(),
      duree_minutes: z.number().int().positive().max(600).optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "ordre_culte",
    filters: { culte_id: "culte_id" },
    orderBy: "ordre ASC, created_at ASC",
    validate: async (db2, churchId, data) => {
      if (!(await existsInChurch(db2, "cultes", churchId, data.culte_id as string))) {
        return "Culte introuvable dans votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/evenements-speciaux",
    table: "evenements_speciaux",
    columns: ["type", "titre", "description", "date_debut", "date_fin", "lieu", "responsable"],
    createSchema: z.object({
      type: z.enum(["mariage", "bapteme_eau", "dedicace_enfant", "funerailles", "conference", "campagne", "jeune", "autre"]),
      titre: z.string().min(2).max(200),
      description: z.string().max(1000).optional(),
      date_debut: z.string().min(10).max(40),
      date_fin: z.string().min(10).max(40).optional(),
      lieu: z.string().max(200).optional(),
      responsable: z.string().max(200).optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "evenement_special",
    filters: { type: "type" },
    searchColumn: "titre",
    orderBy: "date_debut ASC",
  });

  // -- Activités à venir (V1, migration 039) : titre, description,
  //    date et heure, lieu, responsable (nom libre), statut brouillon
  //    ou publié. Écriture réservée à l'admin de l'église ; les
  //    brouillons sont invisibles aux membres (readScope), la lecture
  //    fidèle passe par GET /moi/activites (publiées à venir seulement).
  registerCrud(app, db, {
    base: "/activites",
    table: "activites",
    columns: ["titre", "description", "date_heure", "lieu", "responsable", "type", "statut", "visibilite"],
    createSchema: z.object({
      titre: z.string().min(2).max(200),
      description: z.string().max(1000).optional(),
      date_heure: z.string().min(10).max(40),
      lieu: z.string().max(200).optional(),
      responsable: z.string().max(200).optional(),
      type: z
        .enum([
          "Campagne",
          "Jeunesse",
          "Cellule",
          "Formation",
          "Musical",
          "Social",
          "Programme",
          "Activité",
        ])
        .default("Activité"),
      statut: z.enum(["brouillon", "publié"]).default("brouillon"),
      visibilite: z.enum(["membres", "public"]).default("membres"),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_ADMIN,
    audit: "activite",
    filters: { statut: "statut" },
    searchColumn: "titre",
    orderBy: "date_heure ASC",
    readScope: async (_db, session) => {
      if (session.role === "membre") {
        return { condition: "statut = 'publié'", values: [] };
      }
      return null;
    },
    // Notification fidèle, activité publiée seulement. Même règle
    // mère et tutelle, destinataires de cette église seulement.
    afterCreate: async (row) => {
      await notifierActiviteApresEcriture(
        db,
        null,
        row as unknown as ActiviteNotifiable,
      );
    },
    afterUpdate: async (avant, apres) => {
      await notifierActiviteApresEcriture(
        db,
        avant as unknown as ActiviteNotifiable | null,
        apres as unknown as ActiviteNotifiable,
      );
    },
  });

  // -- Photos d'une activité (migration 051) : ajout (PNG/JPG, ≤ 2 Mo,
  //    4 au plus), retrait, service public du fichier. Écriture réservée
  //    à l'admin de l'église, comme le CRUD /activites.
  app.post(
    "/activites/:id/photos",
    { preHandler: [requireAuth(db), requireRole(...WRITE_ADMIN)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      const parsed = photoActiviteSchema.safeParse(req.body);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      try {
        const { rows } = await db.query<{ photos: string[] }>(
          `SELECT photos FROM activites WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Activité introuvable dans votre église.",
          });
        }
        const photos = rows[0].photos ?? [];
        if (photos.length >= MAX_PHOTOS_ACTIVITE) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "4 photos au plus par programme.",
          });
        }
        const buffer = Buffer.from(parsed.data.image_base64, "base64");
        if (buffer.length === 0 || buffer.length > MAX_PHOTO_ACTIVITE_BYTES) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Image invalide ou trop lourde (2 Mo maximum).",
          });
        }
        const ext = detectImage(buffer);
        if (!ext) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Image non reconnue : PNG ou JPG uniquement.",
          });
        }
        await mkdir(PHOTOS_ACTIVITES_DIR, { recursive: true });
        const filename = `${id}-${randomBytes(4).toString("hex")}.${ext}`;
        await writeFile(join(PHOTOS_ACTIVITES_DIR, filename), buffer);
        const photoUrl = `/activites-photos/${filename}`;
        const maj = await db.query<{ photos: string[] }>(
          `UPDATE activites SET photos = array_append(photos, $2)
            WHERE id = $1 AND church_id = $3 RETURNING photos`,
          [id, photoUrl, req.session.churchId],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "activite.photo_ajoutee",
          details: {
            activite_id: id,
            photo_url: photoUrl,
            taille_octets: buffer.length,
          },
        });
        return reply.send({ photo_url: photoUrl, photos: maj.rows[0].photos });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/activites/:id/photos/:fichier",
    { preHandler: [requireAuth(db), requireRole(...WRITE_ADMIN)] },
    async (req, reply) => {
      const { id, fichier } = req.params as { id: string; fichier: string };
      if (fichier !== basename(fichier) || !/^[A-Za-z0-9._-]+$/.test(fichier)) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Nom de fichier invalide.",
        });
      }
      try {
        const { rows } = await db.query<{ photos: string[] }>(
          `SELECT photos FROM activites WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Activité introuvable dans votre église.",
          });
        }
        const photoUrl = `/activites-photos/${fichier}`;
        if (!(rows[0].photos ?? []).includes(photoUrl)) {
          return reply.code(404).send({
            error: "not_found",
            message: "Photo introuvable sur cette activité.",
          });
        }
        const maj = await db.query<{ photos: string[] }>(
          `UPDATE activites SET photos = array_remove(photos, $2)
            WHERE id = $1 AND church_id = $3 RETURNING photos`,
          [id, photoUrl, req.session.churchId],
        );
        await unlink(join(PHOTOS_ACTIVITES_DIR, fichier)).catch(() => {});
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "activite.photo_retiree",
          details: { activite_id: id, photo_url: photoUrl },
        });
        return reply.send({ ok: true, photos: maj.rows[0].photos });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Service des photos d'activité (public ; nom de fichier nettoyé
  //    contre les traversées de chemin, comme /logos/:fichier). ---------
  app.get("/activites-photos/:fichier", async (req, reply) => {
    const fichier = (req.params as { fichier: string }).fichier;
    if (fichier !== basename(fichier) || !/^[A-Za-z0-9._-]+$/.test(fichier)) {
      return reply.code(400).send({ error: "invalid_input", message: "Nom de fichier invalide." });
    }
    try {
      const buffer = await readFile(join(PHOTOS_ACTIVITES_DIR, fichier));
      const type = extname(fichier).toLowerCase() === ".png" ? "image/png" : "image/jpeg";
      return reply.type(type).send(buffer);
    } catch {
      return reply.code(404).send({ error: "not_found", message: "Photo introuvable." });
    }
  });

  // -- Confirmations « Je serai présent » (lot 3b, migration 040) :
  //    qui a confirmé, pour un culte ou une activité, avec le compteur.
  //    Lecture admin + responsable de culte seulement : la liste nomme
  //    des membres. Ne touche pas au pointage (`presences`) : une
  //    confirmation n'est pas une présence pointée.
  app.get(
    "/cultes/:id/rsvp",
    { preHandler: [requireAuth(db), requireRole(...WRITE_STD)] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        const { rows: cibles } = await db.query(
          `SELECT id, titre, date_heure FROM cultes
            WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (cibles.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Culte introuvable dans votre église.",
          });
        }
        const { rows } = await db.query(
          `SELECT r.member_id, m.full_name AS membre_nom,
                  m.matricule AS membre_matricule, r.created_at
             FROM culte_rsvp r
             JOIN members m ON m.id = r.member_id
            WHERE r.culte_id = $1 AND r.church_id = $2
            ORDER BY r.created_at ASC`,
          [id, req.session.churchId],
        );
        return reply.send({
          culte: cibles[0],
          total: rows.length,
          confirmes: rows,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/activites/:id/rsvp",
    { preHandler: [requireAuth(db), requireRole(...WRITE_STD)] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        const { rows: cibles } = await db.query(
          `SELECT id, titre, date_heure FROM activites
            WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (cibles.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Activité introuvable dans votre église.",
          });
        }
        const { rows } = await db.query(
          `SELECT r.member_id, m.full_name AS membre_nom,
                  m.matricule AS membre_matricule, r.created_at
             FROM activite_rsvp r
             JOIN members m ON m.id = r.member_id
            WHERE r.activite_id = $1 AND r.church_id = $2
            ORDER BY r.created_at ASC`,
          [id, req.session.churchId],
        );
        return reply.send({
          activite: cibles[0],
          total: rows.length,
          confirmes: rows,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
