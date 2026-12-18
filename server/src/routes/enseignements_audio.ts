import { randomUUID } from "node:crypto";
import { Readable } from "node:stream";
import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { READ_ALL, WRITE_STD, invalidInput } from "../crud.js";
import {
  ESPACE_BASE_OCTETS,
  LIMITE_CORPS_PUBLICATION_AUDIO_OCTETS,
  TAILLES_PACKS_GO,
  alerteEspace80,
  alerteExpirationPack,
  repartitionValide,
  cleStockageEnseignement,
  decoderEnseignementAudio,
  etatPrixPack,
  etatQuotaAudio,
  extensionPourMime,
  partUtiliseePool,
  quotaPoolOctets,
  statutPublicationAudio,
  changementPackExigeNouveauPaiement,
  tientDansPoolEtLimite,
  totalFigePaiement,
  visiblePourRole,
  type MimeEnseignementAudio,
  type StatutEnseignementAudio,
} from "../enseignements_audio.js";
import { bearerToken, dbError, requireAuth, requireRole } from "../middleware.js";
import {
  ErreurStockageAudio,
  stockageAudioDepuisEnv,
  type StockageAudio,
} from "../stockage_audio.js";

/**
 * Lot 9 — Enseignements audio. L'église publie, le membre écoute
 * et télécharge. Fichiers dans Cloudflare R2 privé, métadonnées
 * dans `predications` (migration 065). Le serveur relaie l'écoute
 * après contrôle de l'église, avec les plages HTTP pour avancer
 * dans l'audio. Modération : le responsable de culte dépose en
 * attente, l'admin approuve ou retire. Suppression : admin seul,
 * fichier R2 supprimé d'abord, ligne ensuite. Espace 2 Go en pool
 * mère et annexes, packs 5, 10 et 25 Go portés par la mère, prix
 * par pays et devise depuis la grille plateforme, aucun prix
 * inventé, jauge alerte à 80 pour cent, limite annexe optionnelle
 * posée par la mère. Sans configuration R2, publication et
 * écoute répondent 503, rien n'est simulé.
 */

const uuid = z.string().uuid();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;

const publierSchema = z.object({
  titre: z.string().min(2).max(300),
  orateur: z.string().max(200).optional(),
  date_predication: z.string().regex(dateRe, "Date au format AAAA-MM-JJ."),
  duree_secondes: z.number().int().positive().max(24 * 3600).optional(),
  audio_base64: z.string().min(1),
  visibilite: z.enum(["membres", "public"]).default("membres"),
});

const modererSchema = z.object({
  statut: z.enum(["publie", "retire"]).optional(),
  visibilite: z.enum(["membres", "public"]).optional(),
}).refine((d) => d.statut || d.visibilite, { message: "Action requise." });

const limiteSchema = z.object({
  limite_octets: z.number().int().positive().max(1024**4).nullable(),
  reserve_octets: z.number().int().min(0).max(1024**4).default(0),
}).refine(d=>d.limite_octets===null ? d.reserve_octets===0 : d.reserve_octets<=d.limite_octets);
const demandeEspaceSchema=z.object({demande_octets:z.number().int().positive().max(1024**4)});
const reponseDemandeSchema=z.object({accepter:z.boolean()});

const grillePrixSchema = z.object({
  pays: z.string().regex(/^[A-Z]{2}$/, "Pays au format ISO, deux lettres."),
  devise: z.string().min(2).max(10),
  taille_go: z.union([z.literal(5), z.literal(10), z.literal(25)]),
  montant: z.number().min(0).max(100000000),
});

const commanderPackSchema = z.object({
  taille_go: z.union([z.literal(5), z.literal(10), z.literal(25)]),
  // Pack autonome, durée défaut un an si champ absent.
  duree_annees: z
    .union([z.literal(1), z.literal(3), z.literal(10)])
    .nullable()
    .optional(),
  pack_duree_annees: z
    .union([z.literal(1), z.literal(3), z.literal(10)])
    .nullable()
    .optional(),
});

const confirmerPaiementSchema = z.object({
  duree_mois: z.number().int().positive().max(120).optional(),
  // Prix réel payé, seulement quand la grille du pays est absente.
  // Jamais inventé par le serveur, fourni par la plateforme.
  montant: z.number().min(0).max(100000000).optional(),
  devise: z.string().min(2).max(10).optional(),
  taux_change: z.number().positive().max(1000000).default(1),
  total_devise: z.string().min(2).max(10).optional(),
});

const COLONNES = `id, titre, orateur,
  to_char(date_predication, 'YYYY-MM-DD') AS date_predication,
  duree_secondes, duree_minutes, audio_mime, audio_taille_octets,
  statut, visibilite, created_at,
  CASE WHEN audio_cle_stockage IS NULL THEN false ELSE true END AS a_audio`;

interface LigneEnseignement {
  id: string;
  titre: string;
  orateur: string | null;
  date_predication: string;
  duree_secondes: number | null;
  duree_minutes: number | null;
  audio_mime: string | null;
  audio_taille_octets: string | number | null;
  statut: StatutEnseignementAudio;
  visibilite: string;
  created_at: string;
  a_audio: boolean;
}

function formater(ligne: LigneEnseignement) {
  return {
    id: ligne.id,
    titre: ligne.titre,
    orateur: ligne.orateur,
    date_predication: ligne.date_predication,
    duree_secondes:
      ligne.duree_secondes ??
      (ligne.duree_minutes ? ligne.duree_minutes * 60 : null),
    audio_mime: ligne.audio_mime,
    audio_taille_octets:
      ligne.audio_taille_octets === null
        ? null
        : Number(ligne.audio_taille_octets),
    statut: ligne.statut,
    visibilite: ligne.visibilite ?? "membres",
    a_audio: ligne.a_audio,
    created_at: ligne.created_at,
  };
}

interface EglisePool {
  id: string;
  name: string;
  parent_church_id: string | null;
  utilise: string;
  limite_octets: string | null;
  reserve_octets: string | null;
}

/**
 * Espace enseignements du pool : base 2 Go partagée entre la mère
 * et ses annexes, packs actifs de la mère en plus. Catalogue des
 * packs avec le prix de la grille pour le pays et la devise de la
 * mère. Grille absente, prix null et état a_configurer, aucun
 * prix inventé. Détail par église seulement pour les gestionnaires.
 */
async function espacePool(db: Pool, churchId: string, avecDetail: boolean) {
  const { rows: racines } = await db.query<{
    id: string;
    name: string;
    pays: string | null;
    devise: string | null;
  }>(
    `WITH RECURSIVE ancetres AS (
       SELECT id, parent_church_id, name, pays, devise
         FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.parent_church_id, c.name, c.pays, c.devise
         FROM churches c
         JOIN ancetres a ON c.id = a.parent_church_id
     )
     SELECT id, name, pays, devise FROM ancetres
      WHERE parent_church_id IS NULL LIMIT 1`,
    [churchId],
  );
  const mere = racines[0] ?? {
    id: churchId,
    name: "",
    pays: null,
    devise: null,
  };
  const { rows: eglises } = await db.query<EglisePool>(
    `WITH RECURSIVE descendantes AS (
       SELECT id, name, parent_church_id FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.name, c.parent_church_id
         FROM churches c
         JOIN descendantes d ON c.parent_church_id = d.id
     )
     SELECT d.id, d.name, d.parent_church_id,
       COALESCE((SELECT SUM(p.audio_taille_octets) FROM predications p
                  WHERE p.church_id = d.id
                    AND p.audio_cle_stockage IS NOT NULL), 0) AS utilise,
       (SELECT l.limite_octets FROM enseignements_audio_limites l
         WHERE l.church_id = d.id) AS limite_octets,
       (SELECT l.reserve_octets FROM enseignements_audio_limites l
         WHERE l.church_id = d.id) AS reserve_octets
       FROM descendantes d
      ORDER BY d.parent_church_id NULLS FIRST, d.name`,
    [mere.id],
  );
  const { rows: packs } = await db.query<{
    id: string;
    taille_go: number;
    statut: string;
    origine: string;
    prix_montant: string | null;
    prix_devise: string | null;
    duree_annees: number | null;
    taux_change: string | null;
    total_fige_montant: string | null;
    total_fige_devise: string | null;
    date_expiration: string | null;
  }>(
    `SELECT id, taille_go, statut, origine, prix_montant, prix_devise,
       duree_annees, taux_change, total_fige_montant, total_fige_devise,
       to_char(date_expiration, 'YYYY-MM-DD') AS date_expiration
       FROM enseignements_audio_packs
      WHERE church_id = $1
        AND statut IN ('actif', 'en_attente_paiement')
        AND (statut <> 'actif' OR date_expiration IS NULL
             OR date_expiration >= CURRENT_DATE)
      ORDER BY created_at`,
    [mere.id],
  );
  const packsActifs = packs.filter((pack) => pack.statut === "actif");
  const { rows: aboPlan } = await db.query<any>(
    `SELECT COALESCE(a.plan_code,'base') AS plan_code,
            CASE WHEN a.plan_code='gratuit' THEN p.stockage_octets
                 ELSE COALESCE(a.stockage_octets,p.stockage_octets) END AS stockage_octets,
            CASE WHEN a.plan_code='gratuit' THEN false
                 ELSE COALESCE(a.publication_enseignements,p.publication_enseignements) END AS publication_enseignements
       FROM plans_abonnement p
       LEFT JOIN abonnements a ON a.church_id=$1
      WHERE p.code=COALESCE(a.plan_code,'base')`, [mere.id]).catch(()=>({rows:[]}));
  const basePlanOctets = aboPlan[0]?.stockage_octets===null ? Number.MAX_SAFE_INTEGER
    : Number(aboPlan[0]?.stockage_octets ?? 10737418240);
  const publicationAutorisee = aboPlan[0]?.publication_enseignements !== false;
  const grille =
    mere.pays && mere.devise
      ? (
          await db.query<{ taille_go: number; montant: string }>(
            `SELECT taille_go, montant
               FROM enseignements_audio_grille_prix
              WHERE pays = $1 AND devise = $2 AND actif = true`,
            [mere.pays, mere.devise],
          )
        ).rows
      : [];
  const utilisePool = eglises.reduce(
    (somme, e) => somme + Number(e.utilise),
    0,
  );
  const quotaPool = quotaPoolOctets(packsActifs.map((pack) => pack.taille_go), basePlanOctets);
  const etat = etatQuotaAudio(utilisePool, quotaPool);
  const mienne = eglises.find((e) => e.id === churchId);
  const demandes = avecDetail ? (await db.query<any>(
    `SELECT d.id,d.church_id,c.name AS nom,d.demande_octets,d.statut,d.created_at
       FROM enseignements_audio_demandes_espace d JOIN churches c ON c.id=d.church_id
      WHERE d.mere_id=$1 AND ($2::boolean OR d.church_id=$3)
      ORDER BY d.created_at DESC LIMIT 50`,
    [mere.id, mere.id===churchId, churchId])).rows : [];
  return {
    utilise_octets: etat.utiliseOctets,
    quota_octets: etat.quotaOctets,
    restant_octets: etat.restantOctets,
    base_octets: basePlanOctets, plan_code: aboPlan[0]?.plan_code ?? "base", publication_enseignements: publicationAutorisee,
    packs_octets: packsActifs.reduce(
      (somme, pack) => somme + pack.taille_go * 1024 * 1024 * 1024,
      0,
    ),
    part_utilisee: partUtiliseePool(utilisePool, quotaPool),
    alerte_80: alerteEspace80(utilisePool, quotaPool),
    est_mere: mere.id === churchId,
    eglise_mere_id: mere.id,
    eglise_mere_nom: mere.name,
    pays: mere.pays,
    devise: mere.devise,
    utilise_eglise_octets: mienne ? Number(mienne.utilise) : 0,
    limite_eglise_octets:
      mienne?.limite_octets == null ? null : Number(mienne.limite_octets),
    reserve_eglise_octets: Number(mienne?.reserve_octets ?? 0),
    reserve_inutilisee_autres_octets: eglises.filter(e=>e.id!==churchId)
      .reduce((a,e)=>a+Math.max(0,Number(e.reserve_octets??0)-Number(e.utilise)),0),
    alerte_limite_80: mienne?.limite_octets != null &&
      Number(mienne.utilise) >= Number(mienne.limite_octets)*0.8,
    demandes_espace: demandes.map(d=>({id:d.id,church_id:d.church_id,nom:d.nom,
      demande_octets:Number(d.demande_octets),statut:d.statut,created_at:d.created_at})),
    packs_actifs: packsActifs.map((pack) => ({
      id: pack.id,
      taille_go: pack.taille_go,
      duree_annees: pack.duree_annees ?? 1,
      date_expiration: pack.date_expiration,
      alerte_expiration: alerteExpirationPack(pack.date_expiration),
      total_fige_montant:
        pack.total_fige_montant === null
          ? null
          : Number(pack.total_fige_montant),
      total_fige_devise: pack.total_fige_devise,
      taux_change:
        pack.taux_change === null ? null : Number(pack.taux_change),
    })),
    packs_en_attente: packs
      .filter((pack) => pack.statut === "en_attente_paiement")
      .map((pack) => ({
        id: pack.id,
        taille_go: pack.taille_go,
        duree_annees: pack.duree_annees ?? 1,
        origine: pack.origine,
        prix_montant:
          pack.prix_montant === null ? null : Number(pack.prix_montant),
        prix_devise: pack.prix_devise,
      })),
    catalogue_packs: TAILLES_PACKS_GO.map((taille) => {
      const ligne = grille.find((g) => g.taille_go === taille);
      const prix = ligne ? Number(ligne.montant) : null;
      return {
        taille_go: taille,
        prix_montant: prix,
        prix_devise: prix === null ? null : mere.devise,
        pays: mere.pays,
        etat: etatPrixPack(prix),
      };
    }),
    detail_eglises: avecDetail
      ? eglises.filter(e=>mere.id===churchId || e.id===churchId).map((e) => ({
          church_id: e.id, nom: e.name, est_mere: e.id === mere.id,
          utilise_octets: Number(e.utilise),
          limite_octets: e.limite_octets === null ? null : Number(e.limite_octets),
          reserve_octets: Number(e.reserve_octets ?? 0),
          restant_octets: e.limite_octets===null ? null :
            Math.max(0,Number(e.limite_octets)-Number(e.utilise)),
        }))
      : [],
  };
}

function erreurStockage(reply: FastifyReply, e: unknown): boolean {
  if (e instanceof ErreurStockageAudio) {
    reply
      .code(e.statut)
      .send({ error: "stockage_audio", message: e.message });
    return true;
  }
  return false;
}

/** Jeton en requête accepté pour l'écoute et le téléchargement,
 * le lecteur audio ne pose pas d'en-tête Authorization. Même
 * motif que les médias de témoignages. */
function authOuJetonRequete(db: Pool) {
  const auth = requireAuth(db);
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    if (!bearerToken(req)) {
      const jeton = (req.query as { token?: string }).token;
      if (typeof jeton === "string" && jeton.length > 0) {
        req.headers.authorization = `Bearer ${jeton}`;
      }
    }
    await auth(req, reply);
  };
}

export function registerEnseignementsAudioRoutes(
  app: FastifyInstance,
  db: Pool,
  stockage: StockageAudio = stockageAudioDepuisEnv(),
) {
  const auth = requireAuth(db);

  // -- Liste : membres, publiés seulement. Admin et responsable
  //    voient aussi la file en attente et les retirés. Quota joint.
  app.get(
    "/enseignements-audio",
    { preHandler: [auth, requireRole(...READ_ALL)] },
    async (req, reply) => {
      try {
        const role = req.session.role;
        const voitTout =
          role === "admin_eglise" || role === "responsable_culte";
        const { rows } = await db.query<LigneEnseignement>(
          `SELECT ${COLONNES} FROM predications
            WHERE church_id = $1 AND audio_cle_stockage IS NOT NULL
              ${voitTout ? "" : "AND statut = 'publie'"}
            ORDER BY date_predication DESC, created_at DESC
            LIMIT 200`,
          [req.session.churchId],
        );
        return reply.send({
          items: rows
            .filter((ligne) => visiblePourRole(ligne.statut, role))
            .map(formater),
          quota: await espacePool(db, req.session.churchId, voitTout),
          stockage_disponible: stockage.disponible,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Publication : admin et responsable de culte. Dépôt R2
  //    d'abord, ligne ensuite. Échec d'insertion, objet retiré.
  app.post(
    "/enseignements-audio",
    {
      preHandler: [auth, requireRole(...WRITE_STD)],
      bodyLimit: LIMITE_CORPS_PUBLICATION_AUDIO_OCTETS,
    },
    async (req, reply) => {
      try {
        if (!stockage.disponible) {
          return reply.code(503).send({
            error: "stockage_audio",
            message:
              "Le stockage audio R2 n'est pas encore configuré sur le " +
              "serveur. La publication audio est fermée pour le moment.",
          });
        }
        const parsed = publierSchema.safeParse(req.body);
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const decode = decoderEnseignementAudio(parsed.data.audio_base64);
        if ("erreur" in decode) {
          return reply
            .code(400)
            .send({ error: "invalid_input", message: decode.erreur });
        }
        const espace = await espacePool(db, req.session.churchId, false);
        if (!espace.publication_enseignements) {
          return reply.code(403).send({error:"enseignements_gratuit_fermes",
            message:"Publication des enseignements fermée en Gratuit. Choisissez Mission ou plus."});
        }
        if (
          !tientDansPoolEtLimite({
            utilisePoolOctets: espace.utilise_octets,
            quotaPoolOctets: espace.quota_octets,
            utiliseEgliseOctets: espace.utilise_eglise_octets,
            limiteEgliseOctets: espace.limite_eglise_octets,
            tailleFichierOctets: decode.octets.length,
            reserveInutiliseeAutresOctets: espace.reserve_inutilisee_autres_octets,
          })
        ) {
          const limiteAtteinte =
            espace.limite_eglise_octets !== null &&
            espace.utilise_eglise_octets + decode.octets.length >
              espace.limite_eglise_octets;
          return reply.code(409).send({
            error: "quota_audio",
            message: limiteAtteinte
              ? "Limite d'espace de cette église atteinte. " +
                "L'admin de l'église mère peut relever la limite."
              : "Espace enseignements du pool atteint. " +
                "Supprimez un enseignement ou ajoutez un pack d'espace.",
          });
        }
        const id = randomUUID();
        const cle = cleStockageEnseignement(
          req.session.churchId,
          id,
          decode.mime,
        );
        await stockage.deposer(cle, decode.octets, decode.mime);
        const statut = statutPublicationAudio(req.session.role);
        try {
          const { rows } = await db.query<LigneEnseignement>(
            `INSERT INTO predications
               (id, church_id, titre, orateur, date_predication,
                duree_secondes, audio_cle_stockage, audio_mime,
                audio_taille_octets, statut, publie_par, visibilite)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
             RETURNING ${COLONNES}`,
            [
              id,
              req.session.churchId,
              parsed.data.titre.trim(),
              parsed.data.orateur?.trim() || null,
              parsed.data.date_predication,
              parsed.data.duree_secondes ?? null,
              cle,
              decode.mime,
              decode.octets.length,
              statut,
              req.session.userId,
              parsed.data.visibilite,
            ],
          );
          await auditLog(db, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "enseignement_audio.publie",
            details: { id, statut, taille_octets: decode.octets.length },
          });
          return reply.code(201).send(formater(rows[0]));
        } catch (e) {
          // La ligne n'existe pas, l'objet ne doit pas rester orphelin.
          await stockage.supprimer(cle).catch(() => undefined);
          throw e;
        }
      } catch (e) {
        if (erreurStockage(reply, e)) return reply;
        return dbError(reply, e);
      }
    },
  );

  // -- Écoute et téléchargement relayés depuis R2, plages gardées.
  app.get(
    "/enseignements-audio/:id/audio",
    { preHandler: [authOuJetonRequete(db), requireRole(...READ_ALL)] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        if (!uuid.safeParse(id).success) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Enseignement introuvable." });
        }
        const { rows } = await db.query<{
          titre: string;
          statut: StatutEnseignementAudio;
          audio_cle_stockage: string | null;
          audio_mime: string | null;
        }>(
          `SELECT titre, statut, audio_cle_stockage, audio_mime
             FROM predications WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        const ligne = rows[0];
        if (
          !ligne ||
          !ligne.audio_cle_stockage ||
          !visiblePourRole(ligne.statut, req.session.role)
        ) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Enseignement introuvable." });
        }
        const plage =
          typeof req.headers.range === "string"
            ? req.headers.range
            : undefined;
        const reponse = await stockage.lire(ligne.audio_cle_stockage, plage);
        if (reponse.statut !== 200 && reponse.statut !== 206) {
          return reply.code(502).send({
            error: "stockage_audio",
            message: "Le fichier audio est indisponible pour le moment.",
          });
        }
        const telecharger =
          (req.query as { telecharger?: string }).telecharger === "1";
        reply.code(reponse.statut);
        reply.header(
          "content-type",
          ligne.audio_mime ?? reponse.enTetes["content-type"] ?? "audio/mpeg",
        );
        for (const nom of ["content-length", "content-range", "accept-ranges"]) {
          if (reponse.enTetes[nom]) reply.header(nom, reponse.enTetes[nom]);
        }
        if (!reponse.enTetes["accept-ranges"]) {
          reply.header("accept-ranges", "bytes");
        }
        if (telecharger) {
          const mime = (ligne.audio_mime ?? "audio/mpeg") as MimeEnseignementAudio;
          const nomFichier =
            ligne.titre
              .normalize("NFD")
              .replace(/[\u0300-\u036f]/g, "")
              .replace(/[^a-zA-Z0-9]+/g, "-")
              .replace(/^-+|-+$/g, "")
              .slice(0, 80) || "enseignement";
          reply.header(
            "content-disposition",
            `attachment; filename="${nomFichier}.${extensionPourMime(mime)}"`,
          );
        }
        if (!reponse.corps) return reply.send();
        return reply.send(
          Readable.fromWeb(
            reponse.corps as Parameters<typeof Readable.fromWeb>[0],
          ),
        );
      } catch (e) {
        if (erreurStockage(reply, e)) return reply;
        return dbError(reply, e);
      }
    },
  );

  // -- Modération : admin seul, approuver ou retirer.
  app.patch(
    "/enseignements-audio/:id/moderation",
    { preHandler: [auth, requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const parsed = modererSchema.safeParse(req.body);
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const { rows } = await db.query<LigneEnseignement>(
          `UPDATE predications
              SET statut = COALESCE($3, statut),
                  visibilite = COALESCE($4, visibilite)
            WHERE id = $1 AND church_id = $2
              AND audio_cle_stockage IS NOT NULL
            RETURNING ${COLONNES}`,
          [
            (req.params as { id: string }).id,
            req.session.churchId,
            parsed.data.statut ?? null,
            parsed.data.visibilite ?? null,
          ],
        );
        if (rows.length === 0) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Enseignement introuvable." });
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "enseignement_audio.moderation",
          details: { id: rows[0].id, statut: parsed.data.statut ?? null, visibilite: parsed.data.visibilite ?? null },
        });
        return reply.send(formater(rows[0]));
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Suppression : admin seul. Fichier R2 d'abord, ligne ensuite.
  //    Échec R2, la ligne reste et l'erreur est dite.
  app.delete(
    "/enseignements-audio/:id",
    { preHandler: [auth, requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const id = (req.params as { id: string }).id;
        const { rows } = await db.query<{ audio_cle_stockage: string | null }>(
          `SELECT audio_cle_stockage FROM predications
            WHERE id = $1 AND church_id = $2
              AND audio_cle_stockage IS NOT NULL`,
          [id, req.session.churchId],
        );
        if (rows.length === 0 || !rows[0].audio_cle_stockage) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Enseignement introuvable." });
        }
        await stockage.supprimer(rows[0].audio_cle_stockage);
        await db.query(
          `DELETE FROM predications WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "enseignement_audio.supprime",
          details: { id },
        });
        return reply.send({ ok: true });
      } catch (e) {
        if (erreurStockage(reply, e)) return reply;
        return dbError(reply, e);
      }
    },
  );

  // -- Limite annexe optionnelle : admin de la mère seul, pour
  //    une annexe de son pool ou pour la mère elle-même. Null
  //    retire la limite. Une annexe ne relève jamais sa limite.
  app.patch(
    "/enseignements-audio/limites/:churchId",
    { preHandler: [auth, requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const parsed = limiteSchema.safeParse(req.body);
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const cible = (req.params as { churchId: string }).churchId;
        if (!uuid.safeParse(cible).success) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Église introuvable." });
        }
        const espace = await espacePool(db, req.session.churchId, true);
        if (!espace.est_mere) {
          return reply.code(403).send({
            error: "forbidden",
            message:
              "Seul l'admin de l'église mère pose les limites des annexes.",
          });
        }
        if (!espace.detail_eglises.some((e) => e.church_id === cible)) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Église hors du pool." });
        }
        const limites=espace.detail_eglises.map(e=>e.church_id===cible?parsed.data.limite_octets:e.limite_octets);
        const reserves=espace.detail_eglises.map(e=>e.church_id===cible?parsed.data.reserve_octets:e.reserve_octets);
        if(!repartitionValide({quotaOctets:espace.quota_octets,limitesOctets:limites,reservesOctets:reserves})){
          return reply.code(409).send({error:"quota_audio",message:"Somme des limites et réserves supérieure au stockage partagé."});
        }
        if (parsed.data.limite_octets === null) {
          await db.query(
            `DELETE FROM enseignements_audio_limites WHERE church_id = $1`,
            [cible],
          );
        } else {
          await db.query(
            `INSERT INTO enseignements_audio_limites (church_id, limite_octets, reserve_octets)
             VALUES ($1, $2, $3)
             ON CONFLICT (church_id) DO UPDATE
               SET limite_octets=EXCLUDED.limite_octets,
                   reserve_octets=EXCLUDED.reserve_octets, updated_at=now()`,
            [cible, parsed.data.limite_octets, parsed.data.reserve_octets],
          );
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "enseignement_audio.limite",
          details: { church_id: cible, limite_octets: parsed.data.limite_octets },
        });
        return reply.send(await espacePool(db, req.session.churchId, true));
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post("/enseignements-audio/demandes-espace",
    {preHandler:[auth,requireRole("admin_eglise")]}, async(req,reply)=>{
      try{
        const parsed=demandeEspaceSchema.safeParse(req.body);
        if(!parsed.success)return invalidInput(reply,parsed.error);
        const espace=await espacePool(db,req.session.churchId,true);
        if(espace.est_mere)return reply.code(403).send({error:"forbidden",message:"L'église mère augmente le stockage partagé."});
        const {rows}=await db.query(
         `INSERT INTO enseignements_audio_demandes_espace
          (church_id,mere_id,demande_octets,demande_par) VALUES($1,$2,$3,$4)
          RETURNING id,church_id,demande_octets,statut,created_at`,
         [req.session.churchId,espace.eglise_mere_id,parsed.data.demande_octets,req.session.userId]);
        return reply.code(201).send({...rows[0],demande_octets:Number(rows[0].demande_octets)});
      }catch(e){return dbError(reply,e);}
    });
  app.patch("/enseignements-audio/demandes-espace/:id",
    {preHandler:[auth,requireRole("admin_eglise")]}, async(req,reply)=>{
      try{
        const parsed=reponseDemandeSchema.safeParse(req.body);
        if(!parsed.success)return invalidInput(reply,parsed.error);
        const id=(req.params as {id:string}).id;
        const espace=await espacePool(db,req.session.churchId,true);
        if(!espace.est_mere)return reply.code(403).send({error:"forbidden",message:"Seule l'église mère répond aux demandes."});
        const demande=espace.demandes_espace.find(d=>d.id===id&&d.statut==="en_attente");
        if(!demande)return reply.code(404).send({error:"not_found",message:"Demande introuvable."});
        if(parsed.data.accepter){
          const detail=espace.detail_eglises.find(e=>e.church_id===demande.church_id)!;
          const nouvelle=Math.max(detail.limite_octets??0,detail.utilise_octets+demande.demande_octets);
          const limites=espace.detail_eglises.map(e=>e.church_id===demande.church_id?nouvelle:e.limite_octets);
          const reserves=espace.detail_eglises.map(e=>e.church_id===demande.church_id?nouvelle:e.reserve_octets);
          if(!repartitionValide({quotaOctets:espace.quota_octets,limitesOctets:limites,reservesOctets:reserves}))
            return reply.code(409).send({error:"quota_audio",message:"Stockage partagé insuffisant pour cette demande."});
          await db.query(`INSERT INTO enseignements_audio_limites(church_id,limite_octets,reserve_octets)
            VALUES($1,$2,$2) ON CONFLICT(church_id) DO UPDATE SET limite_octets=EXCLUDED.limite_octets,reserve_octets=EXCLUDED.reserve_octets,updated_at=now()`,
            [demande.church_id,nouvelle]);
        }
        await db.query(`UPDATE enseignements_audio_demandes_espace SET statut=$2,repondu_par=$3,updated_at=now() WHERE id=$1`,
          [id,parsed.data.accepter?"acceptee":"refusee",req.session.userId]);
        return reply.send(await espacePool(db,req.session.churchId,true));
      }catch(e){return dbError(reply,e);}
    });

  // -- Grille de prix des packs : plateforme seule. Aucun prix
  //    semé, la grille naît vide, état a_configurer partout.
  app.patch(
    "/enseignements-audio/grille-prix",
    { preHandler: [auth, requireRole("super_admin")] },
    async (req, reply) => {
      try {
        const parsed = grillePrixSchema.safeParse(req.body);
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const { rows } = await db.query(
          `INSERT INTO enseignements_audio_grille_prix
             (pays, devise, taille_go, montant)
           VALUES ($1, $2, $3, $4)
           ON CONFLICT (pays, devise, taille_go) DO UPDATE
             SET montant = EXCLUDED.montant, actif = true, updated_at = now()
           RETURNING pays, devise, taille_go, montant`,
          [
            parsed.data.pays,
            parsed.data.devise,
            parsed.data.taille_go,
            parsed.data.montant,
          ],
        );
        return reply.send({
          pays: rows[0].pays,
          devise: rows[0].devise,
          taille_go: rows[0].taille_go,
          montant: Number(rows[0].montant),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Commande d'un pack : admin de la mère, au moment du
  //    paiement. Le choix crée une commande en attente. Le total
  //    n'est pas figé ici, il se fige à la confirmation du
  //    paiement, au prix et au taux de ce moment là.
  app.post(
    "/enseignements-audio/packs/commande",
    { preHandler: [auth, requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const parsed = commanderPackSchema.safeParse(req.body);
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const espace = await espacePool(db, req.session.churchId, false);
        if (!espace.publication_enseignements) {
          return reply.code(403).send({error:"enseignements_gratuit_fermes",
            message:"Publication des enseignements fermée en Gratuit. Choisissez Mission ou plus."});
        }
        if (!espace.est_mere) {
          return reply.code(403).send({
            error: "forbidden",
            message:
              "Seul l'admin de l'église mère commande un pack pour le pool.",
          });
        }
        const catalogue = espace.catalogue_packs.find(
          (pack) => pack.taille_go === parsed.data.taille_go,
        );
        if (
          !catalogue ||
          catalogue.etat !== "configure" ||
          catalogue.prix_montant === null ||
          catalogue.prix_montant <= 0 ||
          !catalogue.prix_devise
        ) {
          return reply.code(409).send({
            error: "prix_a_configurer",
            message: "Prix à configurer par la plateforme.",
          });
        }
        const dureePack =
          parsed.data.duree_annees ?? parsed.data.pack_duree_annees ?? 1;
        if (
          parsed.data.duree_annees != null &&
          parsed.data.pack_duree_annees != null &&
          parsed.data.duree_annees !== parsed.data.pack_duree_annees
        ) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Durée pack incohérente.",
          });
        }
        const { rows } = await db.query(
          `INSERT INTO enseignements_audio_packs
             (church_id, taille_go, statut, origine, prix_montant,
              prix_devise, pays, duree_annees)
           VALUES ($1, $2, 'en_attente_paiement', 'paiement', $3, $4, $5, $6)
           RETURNING id, church_id, taille_go, statut, origine,
             prix_montant, prix_devise, duree_annees`,
          [
            req.session.churchId,
            parsed.data.taille_go,
            catalogue?.prix_montant ?? null,
            catalogue?.prix_devise ?? null,
            espace.pays,
            dureePack,
          ],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "enseignement_audio.pack_commande",
          details: { taille_go: parsed.data.taille_go, pack_id: rows[0].id },
        });
        return reply.code(201).send({
          ...rows[0],
          prix_montant:
            rows[0].prix_montant === null
              ? null
              : Number(rows[0].prix_montant),
          etat_prix: catalogue?.etat ?? "a_configurer",
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Confirmation du paiement : plateforme seule. C'est le
  //    moment où le total se fige, prix de la grille du pays et
  //    de la devise de la mère, taux du paiement, total calculé
  //    et copié sur le pack. Ensuite rien ne bouge, même si la
  //    grille change. Grille absente, la plateforme fournit le
  //    montant réel payé, sinon refus honnête.
  app.post(
    "/enseignements-audio/packs/:id/confirmer-paiement",
    { preHandler: [auth, requireRole("super_admin")] },
    async (req, reply) => {
      try {
        const parsed = confirmerPaiementSchema.safeParse(req.body ?? {});
        if (!parsed.success) return invalidInput(reply, parsed.error);
        const id = (req.params as { id: string }).id;
        const { rows: commandes } = await db.query<{
          id: string;
          church_id: string;
          taille_go: number;
          statut: string;
          duree_annees: number | null;
        }>(
          `SELECT id, church_id, taille_go, statut, duree_annees
             FROM enseignements_audio_packs WHERE id = $1`,
          [id],
        );
        const commande = commandes[0];
        if (!commande) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Commande introuvable." });
        }
        if (commande.statut !== "en_attente_paiement") {
          return reply.code(409).send({
            error: "conflit",
            message:
              "Ce pack est déjà payé ou annulé. " +
              "Tout changement exige un nouveau paiement.",
          });
        }
        const espace = await espacePool(db, commande.church_id, false);
        const catalogue = espace.catalogue_packs.find(
          (pack) => pack.taille_go === commande.taille_go,
        );
        // Prix grille annuel fois durée du pack, sauf montant
        // réel payé fourni par la plateforme.
        const montant =
          parsed.data.montant ??
          (catalogue?.prix_montant == null
            ? null
            : catalogue.prix_montant * (commande.duree_annees ?? 1));
        const devise = parsed.data.devise ?? catalogue?.prix_devise ?? null;
        if (montant === null || devise === null) {
          return reply.code(409).send({
            error: "prix_a_configurer",
            message:
              "Prix à configurer par la plateforme pour ce pays. " +
              "Le paiement ne peut pas être confirmé sans prix réel.",
          });
        }
        const total = totalFigePaiement(montant, parsed.data.taux_change);
        const totalDevise = parsed.data.total_devise ?? devise;
        const { rows } = await db.query(
          `UPDATE enseignements_audio_packs
              SET statut = 'actif', prix_montant = $2, prix_devise = $3,
                  pays = $4, taux_change = $5, total_fige_montant = $6,
                  total_fige_devise = $7, paye_le = now(),
                  date_debut = CURRENT_DATE,
                  date_expiration =
                    CURRENT_DATE + ($8 || ' months')::interval
            WHERE id = $1 AND statut = 'en_attente_paiement'
            RETURNING id, church_id, taille_go, statut, duree_annees,
              prix_montant,
              prix_devise, taux_change, total_fige_montant,
              total_fige_devise,
              to_char(date_expiration, 'YYYY-MM-DD') AS date_expiration`,
          [
            id,
            montant,
            devise,
            espace.pays,
            parsed.data.taux_change,
            total,
            totalDevise,
            String(
              parsed.data.duree_mois ?? (commande.duree_annees ?? 1) * 12,
            ),
          ],
        );
        await auditLog(db, {
          churchId: commande.church_id,
          userId: req.session.userId,
          action: "enseignement_audio.pack_paye",
          details: {
            pack_id: id,
            taille_go: commande.taille_go,
            total_fige_montant: total,
            total_fige_devise: totalDevise,
          },
        });
        return reply.send({
          ...rows[0],
          prix_montant: Number(rows[0].prix_montant),
          taux_change: Number(rows[0].taux_change),
          total_fige_montant: Number(rows[0].total_fige_montant),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Annulation d'une commande en attente, admin de la mère.
  //    Un pack payé ne s'annule pas ici.
  app.post(
    "/enseignements-audio/packs/:id/annuler",
    { preHandler: [auth, requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `UPDATE enseignements_audio_packs SET statut = 'annule'
            WHERE id = $1 AND church_id = $2
              AND statut = 'en_attente_paiement'
            RETURNING id, taille_go, statut`,
          [(req.params as { id: string }).id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(409).send({
            error: "conflit",
            message:
              "Commande introuvable, déjà payée ou déjà annulée. " +
              "Un pack payé ne change pas sans nouveau paiement.",
          });
        }
        return reply.send(rows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Aucun changement de pack après le choix. Taille, prix et
  //    total sont figés. Nouveau choix, nouveau paiement.
  app.patch(
    "/enseignements-audio/packs/:id",
    { preHandler: [auth, requireRole("admin_eglise", "super_admin")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query<{ statut: string }>(
          `SELECT statut FROM enseignements_audio_packs WHERE id = $1`,
          [(req.params as { id: string }).id],
        );
        if (rows.length === 0) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Pack introuvable." });
        }
        if (changementPackExigeNouveauPaiement(rows[0].statut)) {
          return reply.code(409).send({
            error: "nouveau_paiement_requis",
            message:
              "Le total est figé au paiement. " +
              "Changer de pack exige un nouveau paiement.",
          });
        }
        return reply.code(409).send({
          error: "nouveau_paiement_requis",
          message: "Ce pack ne se modifie pas. Nouvelle commande requise.",
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
