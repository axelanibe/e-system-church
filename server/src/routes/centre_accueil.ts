import { createHash, randomBytes } from "node:crypto";
import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Centre Accueil culte, maquette validée par Axel le 19 décembre 2026.
 * File unique, validation responsable, nom TV optionnel masqué par
 * défaut, coordonnées accueil seulement, régie nom validé seulement.
 * Nouvelle personne réutilise visiteurs, témoignage peut lier le
 * témoignage existant sans publication automatique du motif privé.
 */

export const ROLES_CENTRE_ACCUEIL = [
  "super_admin",
  "admin_eglise",
  "responsable_culte",
  "accueil_culte",
  "regie_culte",
] as const;
const ROLES_ACCUEIL = ["super_admin", "admin_eglise", "responsable_culte", "accueil_culte"];
const ROLES_RESPONSABLE = ["super_admin", "admin_eglise", "responsable_culte"];
const uuid = z.string().uuid();

export const demandeCentreAccueilSchema = z.object({
  type: z.enum([
    "temoignage",
    "nouvelle_personne",
    "priere",
    "assistance",
    "urgence_discrete",
  ]),
  nom: z.string().trim().min(2).max(120),
  source: z.enum(["main_levee", "qr_television", "accueil"]).default("accueil"),
  motif: z.string().trim().max(500).nullable().optional(),
  texte_tv: z.string().trim().max(160).nullable().optional(),
  afficher_nom_tv: z.boolean().default(false),
  partager_contact: z.boolean().default(false),
  telephone: z.string().trim().max(30).nullable().optional(),
  culte_id: uuid.nullable().optional(),
  temoignage_id: uuid.nullable().optional(),
  client_uuid: z.string().trim().min(8).max(120).nullable().optional(),
});

export const demandePubliqueCentreAccueilSchema = z.object({
  type: z.enum(["temoignage", "nouvelle_personne", "priere", "assistance", "urgence_discrete"]),
  nom: z.string().trim().min(2).max(120),
  motif: z.string().trim().max(500).nullable().optional(),
  partager_contact: z.boolean().default(false),
  telephone: z.string().trim().max(30).nullable().optional(),
  afficher_nom_tv: z.boolean().optional(),
  client_uuid: z.string().trim().min(8).max(120).nullable().optional(),
}).strict();

export const majCentreAccueilSchema = z.object({
  nom: z.string().trim().min(2).max(120).optional(),
  motif: z.string().trim().max(500).nullable().optional(),
  texte_tv: z.string().trim().max(160).nullable().optional(),
  assigne_a: uuid.nullable().optional(),
  statut: z
    .enum(["en_attente", "validee", "en_cours", "terminee", "reportee", "ecartee"])
    .optional(),
  afficher_nom_tv: z.boolean().optional(),
  monter: z.boolean().optional(),
  saluee: z.boolean().optional(),
  message_envoye: z.boolean().optional(),
  appel_fait: z.boolean().optional(),
});

type Demande = Record<string, any>;

const LIBELLES: Record<string, string> = {
  temoignage: "Témoignage",
  nouvelle_personne: "Nouvelle personne",
  priere: "Prière",
  assistance: "Assistance",
  urgence_discrete: "Urgence discrète",
};

function hashJeton(jeton: string): string {
  return createHash("sha256").update(jeton).digest("hex");
}

export function formaterDemandeCentreAccueil(d: Demande, role: string) {
  const base = {
    id: d.id,
    church_id: d.church_id,
    culte_id: d.culte_id,
    type: d.type,
    nom: d.nom,
    source: d.source,
    texte_tv: d.texte_tv ?? null,
    valide_par_nom: d.valide_par_nom ?? null,
    afficher_nom_tv: d.afficher_nom_tv === true,
    statut: d.statut,
    ordre: d.ordre,
    visiteur_id: d.visiteur_id,
    temoignage_id: d.temoignage_id,
    saluee: d.saluee === true,
    message_envoye: d.message_envoye === true,
    appel_fait: d.appel_fait === true,
    created_at: d.created_at,
    updated_at: d.updated_at,
    terminee_le: d.terminee_le,
  };
  if (role === "regie_culte") return base;
  const responsable = {
    ...base,
    motif: d.motif,
    assigne_a: d.assigne_a ?? null,
    assigne_nom: d.assigne_nom ?? null,
    partager_contact: d.partager_contact === true,
  };
  if (role === "responsable_culte") return responsable;
  return {
    ...responsable,
    telephone: d.partager_contact ? d.telephone : null,
  };
}

async function notifier(
  client: PoolClient,
  churchId: string,
  demande: Demande,
  roles: string[],
  titre: string,
  message: string,
  evenement: string,
) {
  const { rows } = await client.query<{ user_id: string }>(
    `SELECT user_id FROM church_users
      WHERE church_id = $1 AND role::text = ANY($2::text[])`,
    [churchId, roles],
  );
  for (const r of rows) {
    await client.query(
      `INSERT INTO notifications
         (church_id, user_id, canal, titre, message, statut, type,
          reference_id, cle_dedoublonnage)
       VALUES ($1,$2,'application',$3,$4,'en_attente','centre_accueil',$5,$6)
       ON CONFLICT DO NOTHING`,
      [
        churchId,
        r.user_id,
        titre,
        message,
        demande.id,
        `centre_accueil:${demande.id}:${evenement}`,
      ],
    );
  }
}

export async function creerDemandeCentreAccueil(
  client: PoolClient,
  opts: {
    churchId: string;
    userId: string | null;
    role: string;
    data: z.infer<typeof demandeCentreAccueilSchema>;
  },
): Promise<Demande> {
  const data = { ...opts.data };
  if (["assistance", "urgence_discrete", "priere"].includes(data.type)) {
    data.afficher_nom_tv = false;
    data.texte_tv = null;
  }
  if (!data.partager_contact) data.telephone = null;
  // Verrou de file par église: ordre unique, idempotence concurrente sûre.
  await client.query(`SELECT pg_advisory_xact_lock(hashtext($1))`, [
    `centre_accueil:${opts.churchId}`,
  ]);
  if (data.client_uuid) {
    const { rows } = await client.query(
      `SELECT * FROM centre_accueil_demandes
        WHERE church_id = $1 AND client_uuid = $2`,
      [opts.churchId, data.client_uuid],
    );
    if (rows[0]) return rows[0];
  }
  if (data.culte_id) {
    const { rows } = await client.query(
      `SELECT id FROM cultes WHERE id = $1 AND church_id = $2`,
      [data.culte_id, opts.churchId],
    );
    if (!rows[0]) throw Object.assign(new Error("Culte introuvable."), { code: "23503" });
  }
  if (data.temoignage_id) {
    const { rows } = await client.query(
      `SELECT id FROM temoignages WHERE id = $1 AND church_id = $2`,
      [data.temoignage_id, opts.churchId],
    );
    if (!rows[0]) throw Object.assign(new Error("Témoignage introuvable."), { code: "23503" });
  }
  let visiteurId: string | null = null;
  if (data.type === "nouvelle_personne") {
    const { rows } = await client.query(
      `INSERT INTO visiteurs
         (church_id, nom, telephone, moyen_contact, statut, salue, suivi, culte_id)
       VALUES ($1,$2,$3,'Centre Accueil','nouveau',false,'aucun',$4)
       RETURNING id`,
      [
        opts.churchId,
        data.nom,
        data.partager_contact ? data.telephone || null : null,
        data.culte_id || null,
      ],
    );
    visiteurId = rows[0].id;
  }
  const { rows: ordreRows } = await client.query<{ ordre: number }>(
    `SELECT COALESCE(MAX(ordre), 0) + 1 AS ordre
       FROM centre_accueil_demandes WHERE church_id = $1`,
    [opts.churchId],
  );
  const { rows } = await client.query(
    `INSERT INTO centre_accueil_demandes
       (church_id, culte_id, type, nom, source, motif, texte_tv, afficher_nom_tv,
        partager_contact, telephone, ordre, visiteur_id, temoignage_id,
        client_uuid, cree_par)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15)
     RETURNING *`,
    [
      opts.churchId,
      data.culte_id || null,
      data.type,
      data.nom,
      data.source,
      data.motif || null,
      data.texte_tv || null,
      data.afficher_nom_tv,
      data.partager_contact,
      data.telephone || null,
      ordreRows[0].ordre,
      visiteurId,
      data.temoignage_id || null,
      data.client_uuid || null,
      opts.userId,
    ],
  );
  const demande = rows[0];
  await notifier(
    client,
    opts.churchId,
    demande,
    ROLES_ACCUEIL,
    data.type === "urgence_discrete" ? "Urgence discrète" : "Centre Accueil",
    ["urgence_discrete", "priere", "assistance"].includes(data.type)
      ? `${LIBELLES[data.type]}. En attente de validation.`
      : `${LIBELLES[data.type]}. ${data.nom}. En attente de validation.`,
    "creee",
  );
  await auditLog(client, {
    churchId: opts.churchId,
    userId: opts.userId,
    action: "centre_accueil.demande_creee",
    details: { demande_id: demande.id, type: data.type, source: data.source },
  });
  return demande;
}

const TRANSITIONS: Record<string, string[]> = {
  en_attente: ["validee", "reportee", "ecartee"],
  validee: ["en_attente", "en_cours", "terminee", "reportee", "ecartee"],
  en_cours: ["en_attente", "terminee", "reportee"],
  reportee: ["validee", "ecartee"],
  terminee: [],
  ecartee: [],
};

export async function majDemandeCentreAccueil(
  client: PoolClient,
  opts: {
    churchId: string;
    userId: string;
    role: string;
    id: string;
    data: z.infer<typeof majCentreAccueilSchema>;
  },
): Promise<Demande | null> {
  const { rows } = await client.query(
    `SELECT * FROM centre_accueil_demandes
      WHERE id = $1 AND church_id = $2 FOR UPDATE`,
    [opts.id, opts.churchId],
  );
  const actuelle = rows[0] as Demande | undefined;
  if (!actuelle) return null;
  const data = opts.data;
  const responsable = ROLES_RESPONSABLE.includes(opts.role);
  if (data.afficher_nom_tv !== undefined && !responsable &&
      !(opts.role === "regie_culte" && data.afficher_nom_tv === false)) {
    throw Object.assign(new Error("Nom TV, responsable seulement. Régie, masquer seulement."), { statutHttp: 403 });
  }
  if (data.afficher_nom_tv === true &&
      !["temoignage", "nouvelle_personne"].includes(actuelle.type)) {
    throw Object.assign(new Error("Ce type ne se projette jamais."), { statutHttp: 400 });
  }
  if (data.afficher_nom_tv === true &&
      !(data.statut === "validee" || ["validee", "en_cours"].includes(actuelle.statut))) {
    throw Object.assign(new Error("Nom TV après validation seulement."), { statutHttp: 409 });
  }
  const modificationContenu =
    data.nom !== undefined || data.motif !== undefined ||
    data.texte_tv !== undefined;
  if ((modificationContenu || data.assigne_a !== undefined) && !responsable) {
    throw Object.assign(new Error("Modification et assignation, responsable seulement."), { statutHttp: 403 });
  }
  if (data.texte_tv && !["temoignage", "nouvelle_personne"].includes(actuelle.type)) {
    throw Object.assign(new Error("Texte TV réservé témoignage et nouvelle personne."), { statutHttp: 400 });
  }
  if (data.assigne_a) {
    const { rows: assigne } = await client.query(
      `SELECT user_id FROM church_users
        WHERE church_id = $1 AND user_id = $2
          AND role::text = ANY($3::text[])`,
      [opts.churchId, data.assigne_a, ROLES_ACCUEIL],
    );
    if (!assigne[0]) {
      throw Object.assign(new Error("Responsable assigné introuvable dans cette église."), { statutHttp: 400 });
    }
  }
  // Toute modification du contenu validé relance la validation.
  const relanceValidation =
    modificationContenu && ["validee", "en_cours"].includes(actuelle.statut) &&
    data.statut === undefined;
  if (relanceValidation) data.statut = "en_attente";
  if (data.monter && !responsable) {
    throw Object.assign(new Error("Ordre file, responsable seulement."), { statutHttp: 403 });
  }
  if ((data.saluee !== undefined || data.message_envoye !== undefined ||
       data.appel_fait !== undefined) &&
      !ROLES_ACCUEIL.includes(opts.role)) {
    throw Object.assign(new Error("Suivi accueil seulement."), { statutHttp: 403 });
  }
  if (data.statut && data.statut !== actuelle.statut) {
    const regiePassage = opts.role === "regie_culte" &&
      ((actuelle.statut === "validee" && ["en_cours", "terminee"].includes(data.statut)) ||
       (actuelle.statut === "en_cours" && data.statut === "terminee"));
    if (!responsable && !regiePassage) {
      throw Object.assign(new Error("Validation responsable requise."), { statutHttp: 403 });
    }
    if (!TRANSITIONS[actuelle.statut]?.includes(data.statut)) {
      throw Object.assign(
        new Error(`Passage ${actuelle.statut} vers ${data.statut} refusé.`),
        { statutHttp: 409 },
      );
    }
  }
  if (data.afficher_nom_tv === true &&
      !["temoignage", "nouvelle_personne"].includes(actuelle.type)) {
    throw Object.assign(new Error("Ce type ne se projette jamais."), { statutHttp: 400 });
  }
  if (data.monter) {
    const { rows: precedentes } = await client.query(
      `SELECT id, ordre FROM centre_accueil_demandes
        WHERE church_id = $1 AND id <> $2
          AND statut IN ('en_attente','validee','en_cours','reportee')
          AND (CASE WHEN type = 'urgence_discrete' THEN 0 ELSE 1 END,
               ordre, created_at) <
              (CASE WHEN $3 = 'urgence_discrete' THEN 0 ELSE 1 END,
               $4, $5)
        ORDER BY CASE WHEN type = 'urgence_discrete' THEN 0 ELSE 1 END DESC,
                 ordre DESC, created_at DESC
        LIMIT 1 FOR UPDATE`,
      [opts.churchId, opts.id, actuelle.type, actuelle.ordre, actuelle.created_at],
    );
    if (precedentes[0]) {
      await client.query(
        `UPDATE centre_accueil_demandes SET ordre = $3, updated_at = now()
          WHERE id = $1 AND church_id = $2`,
        [precedentes[0].id, opts.churchId, actuelle.ordre],
      );
      actuelle.ordre = precedentes[0].ordre;
    }
  }
  const { rows: maj } = await client.query(
    `UPDATE centre_accueil_demandes SET
       statut = COALESCE($3, statut),
       afficher_nom_tv = CASE WHEN $3 = 'en_attente' AND $10 THEN false
                              ELSE COALESCE($4, afficher_nom_tv) END,
       ordre = $5,
       saluee = COALESCE($6, saluee),
       message_envoye = COALESCE($7, message_envoye),
       appel_fait = COALESCE($8, appel_fait),
       valide_par = CASE WHEN $3 = 'validee' THEN $9
                         WHEN $3 = 'en_attente' THEN NULL ELSE valide_par END,
       nom = COALESCE($11, nom),
       motif = CASE WHEN $12 THEN $13 ELSE motif END,
       texte_tv = CASE WHEN $14 THEN $15 ELSE texte_tv END,
       assigne_a = CASE WHEN $16 THEN $17 ELSE assigne_a END,
       terminee_le = CASE WHEN $3 = 'terminee' THEN now() ELSE terminee_le END,
       updated_at = now()
     WHERE id = $1 AND church_id = $2 RETURNING *`,
    [
      opts.id,
      opts.churchId,
      data.statut || null,
      data.afficher_nom_tv ?? null,
      actuelle.ordre,
      data.saluee ?? null,
      data.message_envoye ?? null,
      data.appel_fait ?? null,
      opts.userId,
      relanceValidation,
      data.nom ?? null,
      data.motif !== undefined,
      data.motif ?? null,
      data.texte_tv !== undefined,
      data.texte_tv ?? null,
      data.assigne_a !== undefined,
      data.assigne_a ?? null,
    ],
  );
  const demande = maj[0];
  if (demande.visiteur_id && (data.saluee !== undefined || data.message_envoye || data.appel_fait)) {
    await client.query(
      `UPDATE visiteurs SET salue = $3,
         suivi = CASE WHEN $4 THEN 'appel' WHEN $5 THEN 'message' ELSE suivi END,
         statut = CASE WHEN $3 AND statut = 'nouveau' THEN 'recontacte' ELSE statut END
       WHERE id = $1 AND church_id = $2`,
      [
        demande.visiteur_id,
        opts.churchId,
        demande.saluee,
        demande.appel_fait,
        demande.message_envoye,
      ],
    );
  }
  if (data.statut === "validee") {
    await notifier(
      client,
      opts.churchId,
      demande,
      ["temoignage", "nouvelle_personne"].includes(demande.type)
        ? ["super_admin", "admin_eglise", "responsable_culte", "regie_culte", "accueil_culte"]
        : ROLES_ACCUEIL,
      "Demande validée",
      ["temoignage", "nouvelle_personne"].includes(demande.type)
        ? `${LIBELLES[demande.type]}. ${demande.nom}. Prête pour la régie.`
        : `${LIBELLES[demande.type]}. Prête.`,
      "validee",
    );
  }
  await auditLog(client, {
    churchId: opts.churchId,
    userId: opts.userId,
    action: "centre_accueil.demande_maj",
    details: { demande_id: opts.id, champs: Object.keys(data), statut: demande.statut },
  });
  return demande;
}

const demandesPubliques = new Map<string, number[]>();

export function registerCentreAccueilRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);
  const garde = requireRole(...ROLES_CENTRE_ACCUEIL);

  app.get("/centre-accueil", { preHandler: [auth, garde] }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT d.*, ua.full_name AS assigne_nom,
                uv.full_name AS valide_par_nom
           FROM centre_accueil_demandes d
           LEFT JOIN users ua ON ua.id = d.assigne_a
           LEFT JOIN users uv ON uv.id = d.valide_par
          WHERE d.church_id = $1
            AND (d.statut IN ('en_attente','validee','en_cours','reportee')
                 OR d.created_at >= CURRENT_DATE - INTERVAL '1 day')
            AND ($2::text <> 'regie_culte' OR
                 (d.statut IN ('validee','en_cours') AND
                  d.type IN ('temoignage','nouvelle_personne')))
          ORDER BY CASE WHEN d.type = 'urgence_discrete'
                         AND d.statut IN ('en_attente','validee','en_cours')
                        THEN 0 ELSE 1 END,
                   d.ordre ASC, d.created_at ASC
          LIMIT 300`,
        [req.session.churchId, req.session.role],
      );
      const demandes = rows.map((d) =>
        formaterDemandeCentreAccueil(d, req.session.role),
      );
      const resume = {
        en_attente: demandes.filter((d) => d.statut === "en_attente").length,
        validees: demandes.filter((d) => ["validee", "en_cours"].includes(d.statut)).length,
        nouvelles_a_saluer: demandes.filter(
          (d) => d.type === "nouvelle_personne" && !d.saluee && d.statut !== "ecartee",
        ).length,
        urgences: demandes.filter(
          (d) => d.type === "urgence_discrete" &&
            ["en_attente", "validee", "en_cours"].includes(d.statut),
        ).length,
        terminees: demandes.filter((d) => d.statut === "terminee").length,
        temoignages_termines: demandes.filter(
          (d) => d.type === "temoignage" && d.statut === "terminee",
        ).length,
        nouvelles_saluees: demandes.filter(
          (d) => d.type === "nouvelle_personne" && d.saluee,
        ).length,
        nouvelles_total: demandes.filter((d) => d.type === "nouvelle_personne").length,
      };
      return reply.send({ demandes, resume, role: req.session.role });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post(
    "/centre-accueil/demandes",
    { preHandler: [auth, requireRole(...ROLES_ACCUEIL)] },
    async (req, reply) => {
      const parsed = demandeCentreAccueilSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Demande invalide." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const demande = await creerDemandeCentreAccueil(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          role: req.session.role,
          data: parsed.data,
        });
        await client.query("COMMIT");
        return reply.code(201).send(
          formaterDemandeCentreAccueil(demande, req.session.role),
        );
      } catch (e) {
        await client.query("ROLLBACK");
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.patch(
    "/centre-accueil/demandes/:id",
    { preHandler: [auth, garde] },
    async (req, reply) => {
      const parsed = majCentreAccueilSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Mise à jour invalide." });
      }
      if (!uuid.safeParse((req.params as { id: string }).id).success) {
        return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const demande = await majDemandeCentreAccueil(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          role: req.session.role,
          id: (req.params as { id: string }).id,
          data: parsed.data,
        });
        if (!demande) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
        }
        await client.query("COMMIT");
        return reply.send(formaterDemandeCentreAccueil(demande, req.session.role));
      } catch (e: any) {
        await client.query("ROLLBACK");
        if (e?.statutHttp) {
          return reply.code(e.statutHttp).send({ error: "centre_accueil", message: e.message });
        }
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/centre-accueil/session-qr",
    { preHandler: [auth, requireRole(...ROLES_ACCUEIL)] },
    async (req, reply) => {
      const parsed = z.object({ culte_id: uuid.nullable().optional() }).safeParse(req.body ?? {});
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Culte invalide." });
      }
      const jeton = randomBytes(32).toString("base64url");
      const expire = new Date(Date.now() + 6 * 3_600_000);
      try {
        if (parsed.data.culte_id) {
          const { rows } = await db.query(
            `SELECT id FROM cultes WHERE id = $1 AND church_id = $2`,
            [parsed.data.culte_id, req.session.churchId],
          );
          if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Culte introuvable." });
        }
        const clientQr = await db.connect();
        try {
          await clientQr.query("BEGIN");
          await clientQr.query(`SELECT pg_advisory_xact_lock(hashtext($1))`, [
            `centre_accueil_qr:${req.session.churchId}`,
          ]);
          await clientQr.query(
            `UPDATE centre_accueil_sessions_qr SET actif = false
              WHERE church_id = $1 AND actif`,
            [req.session.churchId],
          );
          await clientQr.query(
            `INSERT INTO centre_accueil_sessions_qr
               (church_id, culte_id, jeton_hash, expire_le, cree_par)
             VALUES ($1,$2,$3,$4,$5)`,
            [req.session.churchId, parsed.data.culte_id || null, hashJeton(jeton), expire, req.session.userId],
          );
          await clientQr.query("COMMIT");
        } catch (e) {
          await clientQr.query("ROLLBACK");
          throw e;
        } finally {
          clientQr.release();
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "centre_accueil.session_qr",
          details: { culte_id: parsed.data.culte_id || null },
        });
        return reply.code(201).send({
          jeton,
          chemin: `/app/?accueil=${encodeURIComponent(jeton)}`,
          expire_le: expire.toISOString(),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/centre-accueil/session-qr/revoquer",
    { preHandler: [auth, requireRole(...ROLES_ACCUEIL)] },
    async (req, reply) => {
      await db.query(
        `UPDATE centre_accueil_sessions_qr SET actif = false
          WHERE church_id = $1 AND actif`,
        [req.session.churchId],
      );
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "centre_accueil.session_qr_revoquee",
        details: {},
      });
      return reply.send({ ok: true });
    },
  );

  async function sessionQr(jeton: string) {
    const { rows } = await db.query(
      `SELECT s.*, c.name AS eglise_nom
         FROM centre_accueil_sessions_qr s
         JOIN churches c ON c.id = s.church_id
        WHERE s.jeton_hash = $1 AND s.actif AND s.expire_le > now()`,
      [hashJeton(jeton)],
    );
    return rows[0] as Demande | undefined;
  }

  app.get("/public/centre-accueil/:jeton", async (req, reply) => {
    const session = await sessionQr((req.params as { jeton: string }).jeton);
    if (!session) return reply.code(404).send({ error: "not_found", message: "Code expiré." });
    return reply.send({ eglise: session.eglise_nom, expire_le: session.expire_le });
  });

  app.post("/public/centre-accueil/:jeton/demandes", async (req, reply) => {
    const jeton = (req.params as { jeton: string }).jeton;
    const session = await sessionQr(jeton);
    if (!session) return reply.code(404).send({ error: "not_found", message: "Code expiré." });
    const parsedPublic = demandePubliqueCentreAccueilSchema.safeParse(req.body);
    const parsed = parsedPublic.success
      ? demandeCentreAccueilSchema.safeParse({
          ...parsedPublic.data,
          source: "qr_television",
          culte_id: session.culte_id,
          afficher_nom_tv: false,
          client_uuid: parsedPublic.data.client_uuid ?? null,
        })
      : parsedPublic;
    if (!parsed.success) {
      return reply.code(400).send({ error: "invalid_input", message: "Demande invalide." });
    }
    const cle = `${hashJeton(jeton)}:${req.ip}`;
    const maintenant = Date.now();
    const envois = (demandesPubliques.get(cle) ?? []).filter(
      (t) => maintenant - t < 3_600_000,
    );
    if (envois.length >= 20) {
      return reply.code(429).send({ error: "rate_limited", message: "Trop de demandes." });
    }
    envois.push(maintenant);
    demandesPubliques.set(cle, envois);
    if (demandesPubliques.size > 5000) {
      for (const [k, v] of demandesPubliques) {
        if (!v.some((t) => maintenant - t < 3_600_000)) demandesPubliques.delete(k);
      }
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const demande = await creerDemandeCentreAccueil(client, {
        churchId: session.church_id,
        userId: null,
        role: "public",
        data: parsed.data,
      });
      await client.query("COMMIT");
      return reply.code(201).send({
        id: demande.id,
        statut: demande.statut,
        message: "Demande reçue. L’accueil va vous accompagner.",
      });
    } catch (e) {
      await client.query("ROLLBACK");
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });
}
