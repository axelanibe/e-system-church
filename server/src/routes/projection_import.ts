import { createHash, randomUUID } from "node:crypto";
import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Import projection, paroles de chants et Bible importée.
 *
 * Lecture : tout membre de l'église de session. Contenus propres, plus
 * contenus partagés des ancêtres récursifs. Aucune écriture en lecture.
 * Écriture : admin_eglise seulement, toujours dans son église.
 * Idempotence : cle_client unique par église et lot_id fourni par le
 * client. Doublon sémantique chant, même titre, recueil et langue.
 * Doublon Bible, même code et langue. Choix garder, remplacer ou copie.
 */

const ROLES_LECTURE = ["admin_eglise", "tresorier", "responsable_culte", "membre"] as const;
const MAX_CHANTS = 5000;
const MAX_VERSETS = 40000;
const LIMITE_CORPS_CHANTS = 32 * 1024 * 1024;
const LIMITE_CORPS_BIBLE = 64 * 1024 * 1024;

const texteOptionnel = z.union([z.string(), z.number(), z.null()]).optional();
const booleenOptionnel = z
  .union([z.boolean(), z.enum(["true", "false", "1", "0"]), z.null()])
  .optional();

const chantSchema = z
  .object({
    cle_client: texteOptionnel,
    client_key: texteOptionnel,
    id_client: texteOptionnel,
    recueil: texteOptionnel,
    titre: texteOptionnel,
    title: texteOptionnel,
    paroles: texteOptionnel,
    lyrics: texteOptionnel,
    auteur: texteOptionnel,
    author: texteOptionnel,
    copyright: texteOptionnel,
    ccli: texteOptionnel,
    langue: texteOptionnel,
    language: texteOptionnel,
    tonalite: texteOptionnel,
    key: texteOptionnel,
    source: texteOptionnel,
    partage_annexes: booleenOptionnel,
    partager_annexes: booleenOptionnel,
  })
  .passthrough();

const recueilImportSchema = z
  .object({
    nom: texteOptionnel,
    recueil: texteOptionnel,
    langue: texteOptionnel,
    source: texteOptionnel,
    partage_annexes: booleenOptionnel,
    partager_annexes: booleenOptionnel,
    chants: z.array(chantSchema).max(MAX_CHANTS).optional(),
  })
  .passthrough();

const importChantsSchema = z
  .object({
    lot_id: texteOptionnel,
    lotId: texteOptionnel,
    choix_doublons: texteOptionnel,
    mode_doublons: texteOptionnel,
    doublons: texteOptionnel,
    on_duplicate: texteOptionnel,
    recueil: z.union([z.string(), recueilImportSchema, z.null()]).optional(),
    langue: texteOptionnel,
    source: texteOptionnel,
    partage_annexes: booleenOptionnel,
    partager_annexes: booleenOptionnel,
    chants: z.array(chantSchema).max(MAX_CHANTS).optional(),
    items: z.array(chantSchema).max(MAX_CHANTS).optional(),
    recueils: z.array(recueilImportSchema).max(1000).optional(),
  })
  .passthrough();

const versionSchema = z
  .object({
    cle_client: texteOptionnel,
    client_key: texteOptionnel,
    id_client: texteOptionnel,
    code: texteOptionnel,
    abreviation: texteOptionnel,
    nom: texteOptionnel,
    name: texteOptionnel,
    titre: texteOptionnel,
    langue: texteOptionnel,
    language: texteOptionnel,
    licence: texteOptionnel,
    license: texteOptionnel,
    copyright: texteOptionnel,
    partage_annexes: booleenOptionnel,
    partager_annexes: booleenOptionnel,
  })
  .passthrough();

const versetSchema = z
  .object({
    livre: texteOptionnel,
    book: texteOptionnel,
    chapitre: z.coerce.number().int().min(1).max(200).optional(),
    chapter: z.coerce.number().int().min(1).max(200).optional(),
    verset: z.coerce.number().int().min(1).max(500).optional(),
    verse: z.coerce.number().int().min(1).max(500).optional(),
    texte: texteOptionnel,
    text: texteOptionnel,
  })
  .passthrough();

const importBibleSchema = z
  .object({
    lot_id: texteOptionnel,
    lotId: texteOptionnel,
    choix_doublons: texteOptionnel,
    mode_doublons: texteOptionnel,
    doublons: texteOptionnel,
    on_duplicate: texteOptionnel,
    version: versionSchema.optional(),
    bible: versionSchema.optional(),
    versets: z.array(versetSchema).min(1).max(MAX_VERSETS).optional(),
    items: z.array(versetSchema).min(1).max(MAX_VERSETS).optional(),
  })
  .passthrough()
  .and(versionSchema.partial());

type ChoixDoublons = "garder" | "remplacer" | "copie";

interface ChantNormalise {
  cleClient: string;
  recueil: string | null;
  titre: string;
  paroles: string;
  auteur: string | null;
  copyright: string | null;
  ccli: string | null;
  langue: string | null;
  tonalite: string | null;
  source: string | null;
  partageAnnexes: boolean;
}

interface ChantExistant {
  id: string;
  recueil_id: string | null;
  recueil: string | null;
  titre: string;
  paroles: string;
  auteur: string | null;
  copyright: string | null;
  ccli: string | null;
  langue: string | null;
  tonalite: string | null;
  source: string | null;
  partage_annexes: boolean;
  cle_client: string;
  lot_id: string | null;
}

interface VersionNormalisee {
  cleClient: string;
  code: string;
  nom: string;
  langue: string | null;
  licence: string | null;
  partageAnnexes: boolean;
}

interface VersionExistante {
  id: string;
  code: string;
  nom: string;
  langue: string | null;
  licence: string | null;
  partage_annexes: boolean;
  cle_client: string;
  lot_id: string | null;
}

interface VersetNormalise {
  livre: string;
  chapitre: number;
  verset: number;
  texte: string;
}

const CTE_ANCETRES = `
  WITH RECURSIVE ancetres AS (
    SELECT id, parent_church_id FROM churches WHERE id = $1
    UNION
    SELECT c.id, c.parent_church_id
      FROM churches c
      JOIN ancetres a ON c.id = a.parent_church_id
  )`;

function texteOuNull(valeur: unknown): string | null {
  if (valeur === null || valeur === undefined) return null;
  const texte = String(valeur).trim();
  return texte === "" ? null : texte;
}

function booleen(valeur: unknown, defaut = false): boolean {
  if (valeur === null || valeur === undefined) return defaut;
  return valeur === true || valeur === "true" || valeur === "1";
}

function normaliserComparaison(valeur: string | null): string {
  return (valeur ?? "")
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .trim()
    .replace(/\s+/g, " ")
    .toLowerCase();
}

function empreinte(valeur: unknown): string {
  return createHash("sha256").update(JSON.stringify(valeur)).digest("hex");
}

function cleCopie(cleClient: string, lotId: string): string {
  const suffixe = `#copie-${empreinte([lotId, cleClient]).slice(0, 16)}`;
  return `${cleClient.slice(0, 300 - suffixe.length)}${suffixe}`;
}

function choixDoublons(
  body: Record<string, unknown>,
  defaut: ChoixDoublons = "garder",
): ChoixDoublons | null {
  const brut = texteOuNull(
    body.choix_doublons ?? body.mode_doublons ?? body.doublons ?? body.on_duplicate,
  );
  if (brut === null) return defaut;
  const choix = normaliserComparaison(brut);
  if (["garder", "keep", "ignorer", "ignore"].includes(choix)) return "garder";
  if (["remplacer", "replace", "ecraser"].includes(choix)) return "remplacer";
  if (["copie", "copy", "dupliquer"].includes(choix)) return "copie";
  return null;
}

function lotId(body: Record<string, unknown>): string | null {
  const brut = texteOuNull(body.lot_id ?? body.lotId);
  if (brut === null) return randomUUID();
  return brut.length <= 128 ? brut : null;
}

function erreurEntree(reply: FastifyReply, message: string, details?: string[]) {
  return reply.code(400).send({ error: "invalid_input", message, details });
}

function entierQuery(
  valeur: unknown,
  defaut: number,
  minimum: number,
  maximum: number,
): number | null {
  if (valeur === undefined || valeur === "") return defaut;
  const nombre = Number(valeur);
  if (!Number.isInteger(nombre) || nombre < minimum || nombre > maximum) return null;
  return nombre;
}

async function transaction<T>(
  db: Pool,
  travail: (client: PoolClient) => Promise<T>,
): Promise<T> {
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    const resultat = await travail(client);
    await client.query("COMMIT");
    return resultat;
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}

function normaliserChant(
  brut: z.infer<typeof chantSchema>,
  defauts: {
    recueil: string | null;
    langue: string | null;
    source: string | null;
    partageAnnexes: boolean;
  },
): ChantNormalise | string {
  const titre = texteOuNull(brut.titre ?? brut.title);
  const parolesBrutes = brut.paroles ?? brut.lyrics;
  const paroles = typeof parolesBrutes === "string" ? parolesBrutes.trim() : null;
  if (!titre || titre.length > 300) return "Titre de chant obligatoire, 300 caractères maximum.";
  if (!paroles || paroles.length > 200000) {
    return `Paroles obligatoires pour « ${titre} », 200000 caractères maximum.`;
  }
  const chant: ChantNormalise = {
    cleClient: "",
    recueil: texteOuNull(brut.recueil) ?? defauts.recueil,
    titre,
    paroles,
    auteur: texteOuNull(brut.auteur ?? brut.author),
    copyright: texteOuNull(brut.copyright),
    ccli: texteOuNull(brut.ccli),
    langue: texteOuNull(brut.langue ?? brut.language) ?? defauts.langue,
    tonalite: texteOuNull(brut.tonalite ?? brut.key),
    source: texteOuNull(brut.source) ?? defauts.source,
    partageAnnexes: booleen(
      brut.partage_annexes ?? brut.partager_annexes,
      defauts.partageAnnexes,
    ),
  };
  const longueurs: Array<[string, string | null, number]> = [
    ["Recueil", chant.recueil, 300],
    ["Auteur", chant.auteur, 300],
    ["Copyright", chant.copyright, 1000],
    ["CCLI", chant.ccli, 100],
    ["Langue", chant.langue, 40],
    ["Tonalité", chant.tonalite, 40],
    ["Source", chant.source, 500],
  ];
  for (const [nom, valeur, maximum] of longueurs) {
    if (valeur !== null && valeur.length > maximum) {
      return `${nom} trop long pour « ${titre} », ${maximum} caractères maximum.`;
    }
  }
  const cle = texteOuNull(brut.cle_client ?? brut.client_key ?? brut.id_client);
  if (cle !== null && cle.length > 300) return `cle_client trop longue pour « ${titre} ».`;
  chant.cleClient =
    cle ??
    `auto-${empreinte([
      normaliserComparaison(chant.recueil),
      normaliserComparaison(chant.titre),
      normaliserComparaison(chant.langue),
      normaliserComparaison(chant.auteur),
    ])}`;
  return chant;
}

function memeChant(existant: ChantExistant, chant: ChantNormalise): boolean {
  return (
    normaliserComparaison(existant.recueil) === normaliserComparaison(chant.recueil) &&
    existant.titre === chant.titre &&
    existant.paroles === chant.paroles &&
    existant.auteur === chant.auteur &&
    existant.copyright === chant.copyright &&
    existant.ccli === chant.ccli &&
    existant.langue === chant.langue &&
    existant.tonalite === chant.tonalite &&
    existant.source === chant.source &&
    existant.partage_annexes === chant.partageAnnexes
  );
}

async function assurerRecueil(
  client: PoolClient,
  churchId: string,
  userId: string,
  lot: string,
  chant: ChantNormalise,
): Promise<string | null> {
  if (chant.recueil === null) return null;
  const cle = `recueil:${empreinte([
    normaliserComparaison(chant.recueil),
    normaliserComparaison(chant.langue),
  ])}`;
  const { rows } = await client.query<{ id: string }>(
    `INSERT INTO recueils_projection
       (church_id, nom, langue, source, partage_annexes, cle_client, lot_id, created_by)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
     ON CONFLICT (church_id, cle_client) DO UPDATE SET
       nom = EXCLUDED.nom,
       source = COALESCE(EXCLUDED.source, recueils_projection.source),
       partage_annexes = recueils_projection.partage_annexes OR EXCLUDED.partage_annexes,
       updated_at = now()
     RETURNING id`,
    [
      churchId,
      chant.recueil,
      chant.langue,
      chant.source,
      chant.partageAnnexes,
      cle,
      lot,
      userId,
    ],
  );
  return rows[0].id;
}

async function insererChant(
  client: PoolClient,
  churchId: string,
  userId: string,
  lot: string,
  chant: ChantNormalise,
  cleClient: string,
): Promise<void> {
  const recueilId = await assurerRecueil(client, churchId, userId, lot, chant);
  await client.query(
    `INSERT INTO chants_projection
       (church_id, recueil_id, recueil, titre, paroles, auteur, copyright,
        ccli, langue, tonalite, source, partage_annexes, cle_client, lot_id, created_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15)`,
    [
      churchId,
      recueilId,
      chant.recueil,
      chant.titre,
      chant.paroles,
      chant.auteur,
      chant.copyright,
      chant.ccli,
      chant.langue,
      chant.tonalite,
      chant.source,
      chant.partageAnnexes,
      cleClient,
      lot,
      userId,
    ],
  );
}

async function remplacerChant(
  client: PoolClient,
  churchId: string,
  userId: string,
  lot: string,
  existant: ChantExistant,
  chant: ChantNormalise,
  cleClient: string,
): Promise<void> {
  const recueilId = await assurerRecueil(client, churchId, userId, lot, chant);
  await client.query(
    `UPDATE chants_projection SET
       recueil_id = $3, recueil = $4, titre = $5, paroles = $6,
       auteur = $7, copyright = $8, ccli = $9, langue = $10,
       tonalite = $11, source = $12, partage_annexes = $13,
       cle_client = $14, lot_id = $15, updated_at = now()
     WHERE id = $1 AND church_id = $2`,
    [
      existant.id,
      churchId,
      recueilId,
      chant.recueil,
      chant.titre,
      chant.paroles,
      chant.auteur,
      chant.copyright,
      chant.ccli,
      chant.langue,
      chant.tonalite,
      chant.source,
      chant.partageAnnexes,
      cleClient,
      lot,
    ],
  );
}

function normaliserVersion(
  brut: z.infer<typeof versionSchema>,
  partageDefaut: boolean,
): VersionNormalisee | string {
  const code = texteOuNull(brut.code ?? brut.abreviation);
  const nom = texteOuNull(brut.nom ?? brut.name ?? brut.titre);
  if (!code || code.length > 60) return "Code de version biblique obligatoire, 60 caractères maximum.";
  if (!nom || nom.length > 300) return "Nom de version biblique obligatoire, 300 caractères maximum.";
  const version: VersionNormalisee = {
    cleClient: "",
    code,
    nom,
    langue: texteOuNull(brut.langue ?? brut.language),
    licence: texteOuNull(brut.licence ?? brut.license ?? brut.copyright),
    partageAnnexes: booleen(
      brut.partage_annexes ?? brut.partager_annexes,
      partageDefaut,
    ),
  };
  if (version.langue !== null && version.langue.length > 40) return "Langue trop longue.";
  if (version.licence !== null && version.licence.length > 2000) return "Licence trop longue.";
  const cle = texteOuNull(brut.cle_client ?? brut.client_key ?? brut.id_client);
  if (cle !== null && cle.length > 300) return "cle_client de version trop longue.";
  version.cleClient =
    cle ??
    `auto-${empreinte([
      normaliserComparaison(version.code),
      normaliserComparaison(version.langue),
      normaliserComparaison(version.nom),
    ])}`;
  return version;
}

function memeVersion(existante: VersionExistante, version: VersionNormalisee): boolean {
  return (
    existante.code === version.code &&
    existante.nom === version.nom &&
    existante.langue === version.langue &&
    existante.licence === version.licence &&
    existante.partage_annexes === version.partageAnnexes
  );
}

export function registerProjectionImportRoutes(app: FastifyInstance, db: Pool) {
  app.get(
    "/projection/chants",
    { preHandler: [requireAuth(db), requireRole(...ROLES_LECTURE)] },
    async (req, reply) => {
      const query = req.query as Record<string, unknown>;
      const limite = entierQuery(query.limite ?? query.limit, 1000, 1, 5000);
      const offset = entierQuery(query.offset, 0, 0, 1000000);
      if (limite === null || offset === null) {
        return erreurEntree(reply, "limite ou offset invalide.");
      }
      const recherche = texteOuNull(query.q ?? query.recherche);
      const recueil = texteOuNull(query.recueil);
      const langue = texteOuNull(query.langue);
      const valeurs: unknown[] = [req.session.churchId];
      const filtres: string[] = [
        `(c.church_id = $1 OR (c.church_id IN (SELECT id FROM ancetres) AND c.partage_annexes = TRUE))`,
      ];
      if (recherche !== null) {
        valeurs.push(`%${recherche}%`);
        filtres.push(
          `(c.titre ILIKE $${valeurs.length} OR c.paroles ILIKE $${valeurs.length} OR COALESCE(c.auteur, '') ILIKE $${valeurs.length})`,
        );
      }
      if (recueil !== null) {
        valeurs.push(recueil);
        filtres.push(`lower(COALESCE(c.recueil, '')) = lower($${valeurs.length})`);
      }
      if (langue !== null) {
        valeurs.push(langue);
        filtres.push(`lower(COALESCE(c.langue, '')) = lower($${valeurs.length})`);
      }
      try {
        const totalResult = await db.query<{ total: number }>(
          `${CTE_ANCETRES}
           SELECT count(*)::int AS total
             FROM chants_projection c
            WHERE ${filtres.join(" AND ")}`,
          valeurs,
        );
        const { rows: chants } = await db.query(
          `${CTE_ANCETRES}
           SELECT c.id, c.church_id, (c.church_id = $1) AS propre,
                  e.name AS eglise_nom, c.recueil_id, c.recueil, c.titre,
                  c.paroles, c.auteur, c.copyright, c.ccli, c.langue,
                  c.tonalite, c.source, c.partage_annexes, c.cle_client,
                  c.lot_id, c.created_by, c.created_at, c.updated_at
             FROM chants_projection c
             JOIN churches e ON e.id = c.church_id
            WHERE ${filtres.join(" AND ")}
            ORDER BY propre DESC, lower(COALESCE(c.recueil, '')), lower(c.titre), c.created_at
            LIMIT $${valeurs.length + 1} OFFSET $${valeurs.length + 2}`,
          [...valeurs, limite, offset],
        );
        const { rows: recueils } = await db.query(
          `${CTE_ANCETRES}
           SELECT r.id, r.church_id, (r.church_id = $1) AS propre,
                  e.name AS eglise_nom, r.nom, r.description, r.langue,
                  r.source, r.partage_annexes, r.cle_client, r.lot_id,
                  r.created_by, r.created_at, r.updated_at,
                  count(c.id)::int AS chants
             FROM recueils_projection r
             JOIN churches e ON e.id = r.church_id
             LEFT JOIN chants_projection c
               ON c.recueil_id = r.id
              AND (c.church_id = $1 OR (c.church_id IN (SELECT id FROM ancetres) AND c.partage_annexes = TRUE))
            WHERE r.church_id = $1
               OR EXISTS (
                 SELECT 1 FROM chants_projection visible
                  WHERE visible.recueil_id = r.id
                    AND visible.church_id = r.church_id
                    AND visible.church_id IN (SELECT id FROM ancetres)
                    AND visible.partage_annexes = TRUE
               )
            GROUP BY r.id, e.name
            ORDER BY propre DESC, lower(r.nom)`,
          [req.session.churchId],
        );
        return reply.send({
          chants,
          items: chants,
          recueils,
          total: totalResult.rows[0].total,
          limite,
          offset,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/projection/chants/import",
    {
      preHandler: [requireAuth(db), requireRole("admin_eglise")],
      bodyLimit: LIMITE_CORPS_CHANTS,
    },
    async (req, reply) => {
      const parsed = importChantsSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreurEntree(
          reply,
          "Lot de chants invalide.",
          parsed.error.issues.map((i) => i.message),
        );
      }
      const body = parsed.data as Record<string, unknown>;
      const choix = choixDoublons(body);
      const lot = lotId(body);
      if (choix === null) return erreurEntree(reply, "choix_doublons doit valoir garder, remplacer ou copie.");
      if (lot === null) return erreurEntree(reply, "lot_id trop long, 128 caractères maximum.");

      const partageDefaut = booleen(
        parsed.data.partage_annexes ?? parsed.data.partager_annexes,
      );
      const recueilDefaut =
        typeof parsed.data.recueil === "string"
          ? texteOuNull(parsed.data.recueil)
          : texteOuNull(parsed.data.recueil?.nom ?? parsed.data.recueil?.recueil);
      const defauts = {
        recueil: recueilDefaut,
        langue: texteOuNull(parsed.data.langue),
        source: texteOuNull(parsed.data.source),
        partageAnnexes: partageDefaut,
      };
      const bruts: Array<{
        chant: z.infer<typeof chantSchema>;
        defauts: typeof defauts;
      }> = [];
      for (const chant of parsed.data.chants ?? parsed.data.items ?? []) {
        bruts.push({ chant, defauts });
      }
      if (typeof parsed.data.recueil === "object" && parsed.data.recueil !== null) {
        for (const chant of parsed.data.recueil.chants ?? []) {
          bruts.push({ chant, defauts });
        }
      }
      for (const recueil of parsed.data.recueils ?? []) {
        const defautsRecueil = {
          recueil: texteOuNull(recueil.nom ?? recueil.recueil) ?? defauts.recueil,
          langue: texteOuNull(recueil.langue) ?? defauts.langue,
          source: texteOuNull(recueil.source) ?? defauts.source,
          partageAnnexes: booleen(
            recueil.partage_annexes ?? recueil.partager_annexes,
            defauts.partageAnnexes,
          ),
        };
        for (const chant of recueil.chants ?? []) {
          bruts.push({ chant, defauts: defautsRecueil });
        }
      }
      if (bruts.length === 0) return erreurEntree(reply, "Aucun chant à importer.");
      if (bruts.length > MAX_CHANTS) {
        return erreurEntree(reply, `Trop de chants dans un lot, ${MAX_CHANTS} maximum.`);
      }
      const chants: ChantNormalise[] = [];
      for (const brut of bruts) {
        const chant = normaliserChant(brut.chant, brut.defauts);
        if (typeof chant === "string") return erreurEntree(reply, chant);
        chants.push(chant);
      }

      try {
        const rapport = await transaction(db, async (client) => {
          await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
            `${req.session.churchId}:projection:chants`,
          ]);
          const compte = {
            recus: chants.length,
            crees: 0,
            remplaces: 0,
            copies: 0,
            gardes: 0,
            inchanges: 0,
          };
          for (const chant of chants) {
            const parCle = await client.query<ChantExistant>(
              `SELECT id, recueil_id, recueil, titre, paroles, auteur, copyright,
                      ccli, langue, tonalite, source, partage_annexes, cle_client, lot_id
                 FROM chants_projection
                WHERE church_id = $1 AND cle_client = $2
                FOR UPDATE`,
              [req.session.churchId, chant.cleClient],
            );
            let existant: ChantExistant | null = parCle.rows[0] ?? null;
            if (existant === null) {
              const candidats = await client.query<ChantExistant>(
                `SELECT id, recueil_id, recueil, titre, paroles, auteur, copyright,
                        ccli, langue, tonalite, source, partage_annexes, cle_client, lot_id
                   FROM chants_projection
                  WHERE church_id = $1 AND lower(btrim(titre)) = lower(btrim($2))
                  ORDER BY created_at
                  FOR UPDATE`,
                [req.session.churchId, chant.titre],
              );
              existant =
                candidats.rows.find(
                  (candidat) =>
                    normaliserComparaison(candidat.titre) ===
                      normaliserComparaison(chant.titre) &&
                    normaliserComparaison(candidat.recueil) ===
                      normaliserComparaison(chant.recueil) &&
                    normaliserComparaison(candidat.langue) ===
                      normaliserComparaison(chant.langue),
                ) ?? null;
            }
            if (existant === null) {
              await insererChant(
                client,
                req.session.churchId,
                req.session.userId,
                lot,
                chant,
                chant.cleClient,
              );
              compte.crees += 1;
              continue;
            }
            if (memeChant(existant, chant)) {
              compte.inchanges += 1;
              continue;
            }
            if (choix === "garder") {
              compte.gardes += 1;
              continue;
            }
            if (choix === "remplacer") {
              await remplacerChant(
                client,
                req.session.churchId,
                req.session.userId,
                lot,
                existant,
                chant,
                chant.cleClient,
              );
              compte.remplaces += 1;
              continue;
            }
            const cle = cleCopie(chant.cleClient, lot);
            const copieExistante = await client.query<ChantExistant>(
              `SELECT id, recueil_id, recueil, titre, paroles, auteur, copyright,
                      ccli, langue, tonalite, source, partage_annexes, cle_client, lot_id
                 FROM chants_projection
                WHERE church_id = $1 AND cle_client = $2
                FOR UPDATE`,
              [req.session.churchId, cle],
            );
            if (copieExistante.rows.length === 0) {
              await insererChant(
                client,
                req.session.churchId,
                req.session.userId,
                lot,
                chant,
                cle,
              );
              compte.copies += 1;
            } else if (memeChant(copieExistante.rows[0], chant)) {
              compte.inchanges += 1;
            } else {
              await remplacerChant(
                client,
                req.session.churchId,
                req.session.userId,
                lot,
                copieExistante.rows[0],
                chant,
                cle,
              );
              compte.remplaces += 1;
            }
          }
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "projection.chants_importes",
            details: { lot_id: lot, choix_doublons: choix, ...compte },
          });
          return compte;
        });
        return reply.code(201).send({ lot_id: lot, choix_doublons: choix, ...rapport });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/projection/chants/lot/:lot",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const lot = texteOuNull((req.params as { lot: string }).lot);
      if (lot === null || lot.length > 128) return erreurEntree(reply, "lot invalide.");
      try {
        const resultat = await transaction(db, async (client) => {
          await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
            `${req.session.churchId}:projection:chants`,
          ]);
          const chants = await client.query(
            `DELETE FROM chants_projection
              WHERE church_id = $1 AND lot_id = $2
              RETURNING id`,
            [req.session.churchId, lot],
          );
          const recueils = await client.query(
            `DELETE FROM recueils_projection r
              WHERE r.church_id = $1 AND r.lot_id = $2
                AND NOT EXISTS (
                  SELECT 1 FROM chants_projection c WHERE c.recueil_id = r.id
                )
              RETURNING r.id`,
            [req.session.churchId, lot],
          );
          if (chants.rowCount === 0 && recueils.rowCount === 0) return null;
          const compte = {
            chants_supprimes: chants.rowCount ?? 0,
            recueils_supprimes: recueils.rowCount ?? 0,
          };
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "projection.chants_lot_annule",
            details: { lot_id: lot, ...compte },
          });
          return compte;
        });
        if (resultat === null) {
          return reply.code(404).send({ error: "not_found", message: "Lot de chants introuvable dans cette église." });
        }
        return reply.send({ ok: true, lot_id: lot, ...resultat });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/projection/bibles",
    { preHandler: [requireAuth(db), requireRole(...ROLES_LECTURE)] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `${CTE_ANCETRES}
           SELECT v.id, v.church_id, (v.church_id = $1) AS propre,
                  e.name AS eglise_nom, v.code, v.nom, v.langue, v.licence,
                  v.partage_annexes, v.cle_client, v.lot_id, v.created_by,
                  v.created_at, v.updated_at,
                  count(s.id)::int AS versets,
                  count(DISTINCT s.livre)::int AS livres
             FROM versions_bible_importees v
             JOIN churches e ON e.id = v.church_id
             LEFT JOIN versets_bible_importes s ON s.version_id = v.id
            WHERE v.church_id = $1
               OR (v.church_id IN (SELECT id FROM ancetres) AND v.partage_annexes = TRUE)
            GROUP BY v.id, e.name
            ORDER BY propre DESC, lower(v.code), lower(v.nom)`,
          [req.session.churchId],
        );
        return reply.send({ bibles: rows, versions: rows, items: rows, total: rows.length });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/projection/bibles/import",
    {
      preHandler: [requireAuth(db), requireRole("admin_eglise")],
      bodyLimit: LIMITE_CORPS_BIBLE,
    },
    async (req, reply) => {
      const parsed = importBibleSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreurEntree(
          reply,
          "Lot Bible invalide.",
          parsed.error.issues.map((i) => i.message),
        );
      }
      const body = parsed.data as Record<string, unknown>;
      const choix = choixDoublons(body, "remplacer");
      const lot = lotId(body);
      if (choix === null) return erreurEntree(reply, "choix_doublons doit valoir garder, remplacer ou copie.");
      if (lot === null) return erreurEntree(reply, "lot_id trop long, 128 caractères maximum.");
      const versionBrute = parsed.data.version ?? parsed.data.bible ?? parsed.data;
      const version = normaliserVersion(versionBrute, false);
      if (typeof version === "string") return erreurEntree(reply, version);
      const versetsBruts = parsed.data.versets ?? parsed.data.items ?? [];
      if (versetsBruts.length === 0) return erreurEntree(reply, "Aucun verset à importer.");

      const parReference = new Map<string, VersetNormalise>();
      let doublonsPayload = 0;
      for (const brut of versetsBruts) {
        const livre = texteOuNull(brut.livre ?? brut.book);
        const texteBrut = brut.texte ?? brut.text;
        const texte = typeof texteBrut === "string" ? texteBrut.trim() : null;
        if (!livre || livre.length > 100) return erreurEntree(reply, "Livre obligatoire, 100 caractères maximum.");
        if (!texte || texte.length > 10000) {
          return erreurEntree(reply, `Texte de verset obligatoire, 10000 caractères maximum (${livre}).`);
        }
        const chapitre = brut.chapitre ?? brut.chapter;
        const numeroVerset = brut.verset ?? brut.verse;
        if (chapitre === undefined || numeroVerset === undefined) {
          return erreurEntree(reply, `Chapitre et verset obligatoires (${livre}).`);
        }
        const verset: VersetNormalise = {
          livre,
          chapitre,
          verset: numeroVerset,
          texte,
        };
        const cle = `${normaliserComparaison(livre)}|${verset.chapitre}|${verset.verset}`;
        const deja = parReference.get(cle);
        if (deja !== undefined) {
          doublonsPayload += 1;
          if (choix !== "garder") parReference.set(cle, verset);
        } else {
          parReference.set(cle, verset);
        }
      }
      const versets = [...parReference.values()];

      try {
        const rapport = await transaction(db, async (client) => {
          await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
            `${req.session.churchId}:projection:bibles`,
          ]);
          const parCle = await client.query<VersionExistante>(
            `SELECT id, code, nom, langue, licence, partage_annexes, cle_client, lot_id
               FROM versions_bible_importees
              WHERE church_id = $1 AND cle_client = $2
              FOR UPDATE`,
            [req.session.churchId, version.cleClient],
          );
          let existante: VersionExistante | null = parCle.rows[0] ?? null;
          if (existante === null) {
            const candidats = await client.query<VersionExistante>(
              `SELECT id, code, nom, langue, licence, partage_annexes, cle_client, lot_id
                 FROM versions_bible_importees
                WHERE church_id = $1 AND lower(btrim(code)) = lower(btrim($2))
                ORDER BY created_at
                FOR UPDATE`,
              [req.session.churchId, version.code],
            );
            existante =
              candidats.rows.find(
                (candidate) =>
                  normaliserComparaison(candidate.code) ===
                    normaliserComparaison(version.code) &&
                  normaliserComparaison(candidate.langue) ===
                    normaliserComparaison(version.langue),
              ) ?? null;
          }

          let cible: VersionExistante;
          let versionCreee = false;
          let versionRemplacee = false;
          let versionCopiee = false;
          let versionGardee = false;
          if (existante === null) {
            const { rows } = await client.query<VersionExistante>(
              `INSERT INTO versions_bible_importees
                 (church_id, code, nom, langue, licence, partage_annexes,
                  cle_client, lot_id, created_by)
               VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
               RETURNING id, code, nom, langue, licence, partage_annexes, cle_client, lot_id`,
              [
                req.session.churchId,
                version.code,
                version.nom,
                version.langue,
                version.licence,
                version.partageAnnexes,
                version.cleClient,
                lot,
                req.session.userId,
              ],
            );
            cible = rows[0];
            versionCreee = true;
          } else if (
            choix === "copie" &&
            (!memeVersion(existante, version) ||
              (await (async () => {
                const copieDeja = await client.query(
                  `SELECT 1 FROM versions_bible_importees
                    WHERE church_id = $1 AND cle_client = $2`,
                  [req.session.churchId, cleCopie(version.cleClient, lot)],
                );
                if (copieDeja.rows.length > 0) return true;
                const actuels = await client.query<{
                  livre: string;
                  chapitre: number;
                  verset: number;
                  texte: string;
                }>(
                  `SELECT livre, chapitre, verset, texte
                     FROM versets_bible_importes
                    WHERE version_id = $1 AND church_id = $2`,
                  [existante.id, req.session.churchId],
                );
                const parReferenceActuelle = new Map(
                  actuels.rows.map((row) => [
                    `${normaliserComparaison(row.livre)}|${row.chapitre}|${row.verset}`,
                    row,
                  ]),
                );
                return versets.some((verset) => {
                  const actuel = parReferenceActuelle.get(
                    `${normaliserComparaison(verset.livre)}|${verset.chapitre}|${verset.verset}`,
                  );
                  return actuel === undefined || actuel.texte !== verset.texte;
                });
              })()))
          ) {
            const cle = cleCopie(version.cleClient, lot);
            const copie = await client.query<VersionExistante>(
              `SELECT id, code, nom, langue, licence, partage_annexes, cle_client, lot_id
                 FROM versions_bible_importees
                WHERE church_id = $1 AND cle_client = $2
                FOR UPDATE`,
              [req.session.churchId, cle],
            );
            if (copie.rows.length > 0) {
              cible = copie.rows[0];
              if (!memeVersion(cible, version)) {
                const { rows } = await client.query<VersionExistante>(
                  `UPDATE versions_bible_importees SET
                     code = $3, nom = $4, langue = $5, licence = $6,
                     partage_annexes = $7, lot_id = $8, updated_at = now()
                   WHERE id = $1 AND church_id = $2
                   RETURNING id, code, nom, langue, licence, partage_annexes, cle_client, lot_id`,
                  [
                    cible.id,
                    req.session.churchId,
                    version.code,
                    version.nom,
                    version.langue,
                    version.licence,
                    version.partageAnnexes,
                    lot,
                  ],
                );
                cible = rows[0];
                versionRemplacee = true;
              }
            } else {
              const { rows } = await client.query<VersionExistante>(
                `INSERT INTO versions_bible_importees
                   (church_id, code, nom, langue, licence, partage_annexes,
                    cle_client, lot_id, created_by)
                 VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
                 RETURNING id, code, nom, langue, licence, partage_annexes, cle_client, lot_id`,
                [
                  req.session.churchId,
                  version.code,
                  version.nom,
                  version.langue,
                  version.licence,
                  version.partageAnnexes,
                  cle,
                  lot,
                  req.session.userId,
                ],
              );
              cible = rows[0];
              versionCopiee = true;
            }
          } else if (choix === "remplacer" && !memeVersion(existante, version)) {
            const { rows } = await client.query<VersionExistante>(
              `UPDATE versions_bible_importees SET
                 code = $3, nom = $4, langue = $5, licence = $6,
                 partage_annexes = $7, cle_client = $8, lot_id = $9,
                 updated_at = now()
               WHERE id = $1 AND church_id = $2
               RETURNING id, code, nom, langue, licence, partage_annexes, cle_client, lot_id`,
              [
                existante.id,
                req.session.churchId,
                version.code,
                version.nom,
                version.langue,
                version.licence,
                version.partageAnnexes,
                version.cleClient,
                lot,
              ],
            );
            cible = rows[0];
            versionRemplacee = true;
          } else {
            cible = existante;
            versionGardee = !memeVersion(existante, version);
          }

          const existants = await client.query<{
            id: string;
            livre: string;
            chapitre: number;
            verset: number;
            texte: string;
          }>(
            `SELECT id, livre, chapitre, verset, texte
               FROM versets_bible_importes
              WHERE version_id = $1 AND church_id = $2
              FOR UPDATE`,
            [cible.id, req.session.churchId],
          );
          const parVerset = new Map(
            existants.rows.map((row) => [
              `${normaliserComparaison(row.livre)}|${row.chapitre}|${row.verset}`,
              row,
            ]),
          );
          const aInserer: VersetNormalise[] = [];
          const aRemplacer: Array<{ id: string; texte: string }> = [];
          let inchanges = 0;
          let gardes = 0;
          for (const verset of versets) {
            const cle = `${normaliserComparaison(verset.livre)}|${verset.chapitre}|${verset.verset}`;
            const deja = parVerset.get(cle);
            if (deja === undefined) {
              aInserer.push(verset);
            } else if (deja.texte === verset.texte && deja.livre === verset.livre) {
              inchanges += 1;
            } else if (choix === "garder" && !versionCopiee) {
              gardes += 1;
            } else {
              aRemplacer.push({ id: deja.id, texte: verset.texte });
            }
          }
          if (aInserer.length > 0) {
            await client.query(
              `INSERT INTO versets_bible_importes
                 (church_id, version_id, livre, chapitre, verset, texte, lot_id, created_by)
               SELECT $1, $2, livre, chapitre, verset, texte, $7, $8
                 FROM unnest($3::text[], $4::int[], $5::int[], $6::text[])
                   AS v(livre, chapitre, verset, texte)`,
              [
                req.session.churchId,
                cible.id,
                aInserer.map((v) => v.livre),
                aInserer.map((v) => v.chapitre),
                aInserer.map((v) => v.verset),
                aInserer.map((v) => v.texte),
                lot,
                req.session.userId,
              ],
            );
          }
          if (aRemplacer.length > 0) {
            await client.query(
              `UPDATE versets_bible_importes s SET
                 texte = v.texte, lot_id = $3, updated_at = now()
                FROM unnest($1::uuid[], $2::text[]) AS v(id, texte)
               WHERE s.id = v.id AND s.church_id = $4 AND s.version_id = $5`,
              [
                aRemplacer.map((v) => v.id),
                aRemplacer.map((v) => v.texte),
                lot,
                req.session.churchId,
                cible.id,
              ],
            );
          }
          const compte = {
            version_id: cible.id,
            version_creee: versionCreee,
            version_remplacee: versionRemplacee,
            version_copiee: versionCopiee,
            version_gardee: versionGardee,
            recus: versetsBruts.length,
            versets_crees: aInserer.length,
            versets_remplaces: aRemplacer.length,
            versets_gardes: gardes,
            versets_inchanges: inchanges,
            doublons_payload: doublonsPayload,
          };
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "projection.bible_importee",
            details: {
              lot_id: lot,
              choix_doublons: choix,
              code: version.code,
              ...compte,
            },
          });
          return compte;
        });
        return reply.code(201).send({ lot_id: lot, choix_doublons: choix, ...rapport });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/projection/bibles/:id/versets",
    { preHandler: [requireAuth(db), requireRole(...ROLES_LECTURE)] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
        return reply.code(404).send({ error: "not_found", message: "Version biblique introuvable." });
      }
      const query = req.query as Record<string, unknown>;
      const chapitre = entierQuery(query.chapitre ?? query.chapter, 0, 0, 200);
      const limite = entierQuery(query.limite ?? query.limit, 5000, 1, 10000);
      const offset = entierQuery(query.offset, 0, 0, 1000000);
      if (chapitre === null || limite === null || offset === null) {
        return erreurEntree(reply, "chapitre, limite ou offset invalide.");
      }
      const livre = texteOuNull(query.livre ?? query.book);
      try {
        const versions = await db.query(
          `${CTE_ANCETRES}
           SELECT v.id, v.church_id, (v.church_id = $1) AS propre,
                  e.name AS eglise_nom, v.code, v.nom, v.langue, v.licence,
                  v.partage_annexes, v.cle_client, v.lot_id, v.created_by,
                  v.created_at, v.updated_at
             FROM versions_bible_importees v
             JOIN churches e ON e.id = v.church_id
            WHERE v.id = $2
              AND (v.church_id = $1 OR (v.church_id IN (SELECT id FROM ancetres) AND v.partage_annexes = TRUE))`,
          [req.session.churchId, id],
        );
        if (versions.rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Version biblique introuvable." });
        }
        const valeurs: unknown[] = [id];
        const filtres = ["version_id = $1"];
        if (livre !== null) {
          valeurs.push(livre);
          filtres.push(`lower(livre) = lower($${valeurs.length})`);
        }
        if (chapitre > 0) {
          valeurs.push(chapitre);
          filtres.push(`chapitre = $${valeurs.length}`);
        }
        const totalResult = await db.query<{ total: number }>(
          `SELECT count(*)::int AS total FROM versets_bible_importes WHERE ${filtres.join(" AND ")}`,
          valeurs,
        );
        const { rows: versets } = await db.query(
          `SELECT id, version_id, livre, chapitre, verset, texte, lot_id,
                  created_at, updated_at
             FROM versets_bible_importes
            WHERE ${filtres.join(" AND ")}
            ORDER BY livre, chapitre, verset
            LIMIT $${valeurs.length + 1} OFFSET $${valeurs.length + 2}`,
          [...valeurs, limite, offset],
        );
        return reply.send({
          version: versions.rows[0],
          versets,
          items: versets,
          total: totalResult.rows[0].total,
          limite,
          offset,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  const annulerLotBible = async (
    req: { session: { churchId: string; userId: string }; params: unknown },
    reply: FastifyReply,
  ) => {
    const params = req.params as { lot: string; id?: string };
    const lot = texteOuNull(params.lot);
    if (lot === null || lot.length > 128) return erreurEntree(reply, "lot invalide.");
    if (
      params.id !== undefined &&
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(params.id)
    ) {
      return reply.code(404).send({ error: "not_found", message: "Lot Bible introuvable dans cette église." });
    }
    try {
      const resultat = await transaction(db, async (client) => {
        await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
          `${req.session.churchId}:projection:bibles`,
        ]);
        const filtreVersion = params.id === undefined ? "" : " AND id = $3";
        const valeursVersion: unknown[] =
          params.id === undefined
            ? [req.session.churchId, lot]
            : [req.session.churchId, lot, params.id];
        const versions = await client.query<{ id: string }>(
          `SELECT id FROM versions_bible_importees
            WHERE church_id = $1 AND lot_id = $2${filtreVersion}
            FOR UPDATE`,
          valeursVersion,
        );
        const filtreVersets = params.id === undefined ? "" : " AND version_id = $3";
        const versetsAvant = await client.query<{ total: number }>(
          `SELECT count(*)::int AS total
             FROM versets_bible_importes
            WHERE church_id = $1
              AND (lot_id = $2 OR version_id IN (
                SELECT id FROM versions_bible_importees
                 WHERE church_id = $1 AND lot_id = $2${params.id === undefined ? "" : " AND id = $3"}
              ))${filtreVersets}`,
          valeursVersion,
        );
        if (versions.rows.length > 0) {
          await client.query(
            `DELETE FROM versions_bible_importees
              WHERE church_id = $1 AND lot_id = $2${filtreVersion}`,
            valeursVersion,
          );
        }
        const versets = await client.query(
          `DELETE FROM versets_bible_importes
            WHERE church_id = $1 AND lot_id = $2${filtreVersets}
            RETURNING id`,
          valeursVersion,
        );
        if (versions.rows.length === 0 && (versets.rowCount ?? 0) === 0) return null;
        const compte = {
          versions_supprimees: versions.rows.length,
          versets_supprimes: versetsAvant.rows[0].total,
        };
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "projection.bible_lot_annule",
          details: { lot_id: lot, version_id: params.id ?? null, ...compte },
        });
        return compte;
      });
      if (resultat === null) {
        return reply.code(404).send({ error: "not_found", message: "Lot Bible introuvable dans cette église." });
      }
      return reply.send({ ok: true, lot_id: lot, ...resultat });
    } catch (e) {
      return dbError(reply, e);
    }
  };

  app.delete(
    "/projection/bibles/lot/:lot",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    annulerLotBible,
  );
  app.delete(
    "/projection/bibles/:id/lot/:lot",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    annulerLotBible,
  );
}
