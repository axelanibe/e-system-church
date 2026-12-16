import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth } from "../middleware.js";
import { estParticipantActif, ficheMembre } from "../messagerie_commun.js";
import { diffuserMessageWs } from "../messagerie_ws.js";
import { notifierNouveauMessage } from "../fcm.js";

/**
 * Tranche T-Msg-0 — Messagerie et Signalement : conversations et
 * messages texte (types image et file en T-Msg-5, signalement en
 * T-Msg-4). Isolation applicative par church_id et par participation :
 * une conversation n'est visible que par ses participants actifs, et
 * un utilisateur d'une autre église ne voit rien (404, sans révéler
 * l'existence). Le super administrateur et l'aide Plateforme n'ont
 * aucun accès au contenu des messages (spécification, section 4.3).
 *
 * T-Msg-4 : modifier / supprimer un message (suppression douce
 * seulement, jamais de suppression dure) et contrôle de sourdine à
 * l'envoi (conversation_participants.muted_until, posé par la
 * modération). Les routes de signalement / modération / recours
 * vivent dans ./messagerie_moderation.ts, sur le schéma 034.
 */

/** Texte affiché à la place d'un message supprimé (doucement). */
export const TEXTE_MESSAGE_SUPPRIME = "Message supprimé";

/** Texte affiché à la place d'un message d'un utilisateur bloqué. */
export const TEXTE_MESSAGE_BLOQUE = "Message masqué, utilisateur bloqué";

/**
 * Lot 7 : vrai si un blocage existe entre deux membres, dans un sens
 * ou dans l'autre, dans cette église. Le sens n'est jamais révélé à
 * l'autre partie : les refus restent génériques.
 */
async function blocageEntre(
  db: Pool,
  churchId: string,
  a: string,
  b: string,
): Promise<boolean> {
  const { rows } = await db.query(
    `SELECT 1 FROM blocks
      WHERE church_id = $1
        AND ((blocker_id = $2 AND blocked_id = $3)
          OR (blocker_id = $3 AND blocked_id = $2))`,
    [churchId, a, b],
  );
  return rows.length > 0;
}

const uuid = z.string().uuid();

const ROLES_MESSAGERIE = ["admin_eglise", "tresorier", "responsable_culte", "membre"];

const TYPES_CONVERSATION = [
  "directe",
  "groupe_departement",
  "groupe_eglise",
  "pastorale",
  "moderation",
] as const;

const creerConversationSchema = z.object({
  type: z.enum(TYPES_CONVERSATION),
  title: z.string().max(200).optional(),
  participant_member_ids: z.array(uuid).min(1),
  duree_type: z.enum(["permanent", "temporaire"]).optional().default("permanent"),
  duree_mois: z.number().int().min(1).max(24).optional(),
});

/** Date de fin d'un groupe temporaire : création + [mois] mois. */
function ajouterMois(depart: Date, mois: number): Date {
  const fin = new Date(depart);
  fin.setMonth(fin.getMonth() + mois);
  return fin;
}

/** Filtre de lecture : un groupe expiré est masqué, jamais supprimé ici. */
const FILTRE_NON_EXPIRE = `(c.date_fin IS NULL OR c.date_fin > now())`;

const envoyerMessageSchema = z.object({
  content: z.string().min(1).max(5000),
  type: z.literal("text").optional().default("text"),
});

/**
 * Limite de débit, spécification section 10 : 30 messages par minute
 * et 300 par heure par membre. Limiteur simple en mémoire (une seule
 * instance serveur), sans nouvelle dépendance. Les horodatages de plus
 * d'une heure sont purgés à chaque contrôle, la clé disparaît quand
 * il n'en reste plus.
 */
const LIMITE_MESSAGES_MINUTE = 30;
const LIMITE_MESSAGES_HEURE = 300;
const envoisParMembre = new Map<string, number[]>();

function depasseLimiteDebit(memberId: string): boolean {
  const maintenant = Date.now();
  const envois = (envoisParMembre.get(memberId) ?? []).filter(
    (t) => maintenant - t < 3_600_000,
  );
  if (envois.length === 0) envoisParMembre.delete(memberId);
  else envoisParMembre.set(memberId, envois);
  return (
    envois.filter((t) => maintenant - t < 60_000).length >= LIMITE_MESSAGES_MINUTE ||
    envois.length >= LIMITE_MESSAGES_HEURE
  );
}

function enregistrerEnvoi(memberId: string): void {
  const envois = envoisParMembre.get(memberId) ?? [];
  envois.push(Date.now());
  envoisParMembre.set(memberId, envois);
}

/**
 * Garde de rôle propre à la messagerie : le super administrateur n'a
 * aucun accès au contenu des messages, l'aide Plateforme n'a que les
 * chiffres. Tous les autres rôles de l'église peuvent utiliser la
 * messagerie. Partagée avec les jetons push (même périmètre).
 */
export async function gardeMessagerie(
  req: FastifyRequest,
  reply: FastifyReply,
): Promise<void> {
  if (req.session.role === "super_admin") {
    reply.code(403).send({
      error: "forbidden",
      message: "Le super administrateur n'a aucun accès au contenu des messages.",
    });
    return;
  }
  if (req.session.role === "aide_plateforme") {
    reply.code(403).send({
      error: "forbidden",
      message: "L'aide Plateforme n'a accès qu'aux chiffres, pas au contenu des messages.",
    });
    return;
  }
  if (!ROLES_MESSAGERIE.includes(req.session.role)) {
    reply.code(403).send({
      error: "forbidden",
      message: `Action non autorisée pour le rôle « ${req.session.role} ».`,
    });
  }
}

export function registerMessagerieRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);

  // -- POST /messagerie/conversations : créer une conversation.
  app.post(
    "/messagerie/conversations",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const parsed = creerConversationSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Corps invalide : type, titre (200 caractères maximum) et au moins un participant.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      const churchId = req.session.churchId;
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(403).send({
            error: "forbidden",
            message:
              "Votre compte n'est pas lié à une fiche membre : impossible de participer à la messagerie.",
          });
        }
        // La fiche membre du créateur doit appartenir à l'église de la session.
        const { rows: createurRows } = await db.query<{ church_id: string }>(
          `SELECT church_id FROM members WHERE id = $1`,
          [memberId],
        );
        if (createurRows.length === 0 || createurRows[0].church_id !== churchId) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Votre fiche membre n'appartient pas à cette église.",
          });
        }
        // Participants uniques, créateur ajouté s'il n'est pas dans la liste.
        const participantIds = [...new Set(parsed.data.participant_member_ids)];
        if (!participantIds.includes(memberId)) participantIds.push(memberId);
        if (parsed.data.type === "directe" && participantIds.length !== 2) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Une conversation directe compte exactement 2 participants.",
          });
        }
        // Durée : seulement pour les groupes. Un groupe temporaire
        // exige sa durée en mois ; la date de fin est calculée par le
        // serveur, jamais fournie par le client.
        const estGroupe =
          parsed.data.type === "groupe_departement" ||
          parsed.data.type === "groupe_eglise";
        if (!estGroupe && parsed.data.duree_type === "temporaire") {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Seul un groupe peut être temporaire.",
          });
        }
        if (parsed.data.duree_type === "temporaire" && parsed.data.duree_mois == null) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Un groupe temporaire exige sa durée en mois.",
          });
        }
        const dateFin =
          parsed.data.duree_type === "temporaire" && parsed.data.duree_mois != null
            ? ajouterMois(new Date(), parsed.data.duree_mois)
            : null;
        // Tous les participants doivent être des membres de l'église.
        const { rows: membresRows } = await db.query<{ id: string }>(
          `SELECT id FROM members WHERE church_id = $1 AND id = ANY($2)`,
          [churchId, participantIds],
        );
        if (membresRows.length !== participantIds.length) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Tous les participants doivent être des membres de votre église.",
          });
        }

        // Lot 7 : pas de conversation directe avec un membre bloqué,
        // dans un sens ou dans l'autre. Refus générique.
        if (parsed.data.type === "directe") {
          const autre = participantIds.find((pid) => pid !== memberId)!;
          if (await blocageEntre(db, churchId, memberId, autre)) {
            return reply.code(403).send({
              error: "forbidden",
              message: "Conversation impossible avec ce membre.",
            });
          }
        }

        const client = await db.connect();
        try {
          await client.query("BEGIN");
          const { rows } = await client.query(
            `INSERT INTO conversations (church_id, type, title, created_by, duree_type, date_fin)
             VALUES ($1, $2, $3, $4, $5, $6)
             RETURNING id, type, title, created_at, duree_type, date_fin`,
            [
              churchId,
              parsed.data.type,
              parsed.data.title ?? null,
              memberId,
              parsed.data.duree_type,
              dateFin?.toISOString() ?? null,
            ],
          );
          const conversation = rows[0];
          for (const pid of participantIds) {
            await client.query(
              `INSERT INTO conversation_participants
                 (conversation_id, church_id, member_id, role)
               VALUES ($1, $2, $3, 'membre')`,
              [conversation.id, churchId, pid],
            );
          }
          await client.query("COMMIT");
          return reply.code(201).send(conversation);
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally {
          client.release();
        }
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- GET /messagerie/conversations : conversations de l'appelant.
  app.get(
    "/messagerie/conversations",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) return reply.send([]);
        const { rows } = await db.query(
          `SELECT c.id, c.type, c.title, c.created_at, c.last_message_at,
                  c.duree_type, c.date_fin,
                  cp.pinned_at, cp.archived_at, cp.notifications_muted
             FROM conversations c
             JOIN conversation_participants cp ON cp.conversation_id = c.id
            WHERE c.church_id = $1 AND cp.member_id = $2 AND cp.is_active = true
              AND ${FILTRE_NON_EXPIRE}
            ORDER BY (cp.archived_at IS NOT NULL) ASC,
                     (cp.pinned_at IS NOT NULL) DESC,
                     c.last_message_at DESC NULLS LAST, c.created_at DESC`,
          [req.session.churchId, memberId],
        );
        return reply.send(rows);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- GET /messagerie/conversations/:id : une conversation.
  app.get(
    "/messagerie/conversations/:id",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        if (!(await estParticipantActif(db, req.session.churchId, id, memberId))) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        const { rows } = await db.query(
          `SELECT c.id, c.type, c.title, c.created_at, c.last_message_at,
                  c.duree_type, c.date_fin,
                  cp.pinned_at, cp.archived_at, cp.notifications_muted
             FROM conversations c
             JOIN conversation_participants cp
               ON cp.conversation_id = c.id AND cp.member_id = $3
            WHERE c.id = $1 AND c.church_id = $2
              AND (c.date_fin IS NULL OR c.date_fin > now())`,
          [id, req.session.churchId, memberId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        // Lot 7 : participants nominatifs et état de blocage, pour
        // l'action Bloquer de l'écran conversation. Seul mon propre
        // blocage est dit, jamais celui de l'autre.
        const { rows: participants } = await db.query(
          `SELECT cp.member_id, m.full_name
             FROM conversation_participants cp
             JOIN members m ON m.id = cp.member_id
            WHERE cp.conversation_id = $1 AND cp.is_active = true
            ORDER BY m.full_name`,
          [id],
        );
        const autre = participants.find(
          (p: { member_id: string }) => p.member_id !== memberId,
        );
        let autreBloque = false;
        if (rows[0].type === "directe" && autre) {
          const { rows: b } = await db.query(
            `SELECT 1 FROM blocks
              WHERE church_id = $1 AND blocker_id = $2 AND blocked_id = $3`,
            [req.session.churchId, memberId, autre.member_id],
          );
          autreBloque = b.length > 0;
        }
        return reply.send({
          ...rows[0],
          participants,
          mon_member_id: memberId,
          autre_bloque: autreBloque,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- POST /messagerie/conversations/:id/messages : envoyer un message texte.
  app.post(
    "/messagerie/conversations/:id/messages",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
      }
      const parsed = envoyerMessageSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Message invalide : contenu de 1 à 5000 caractères, type texte uniquement.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        if (!(await estParticipantActif(db, req.session.churchId, id, memberId))) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        // T-Msg-4 : sourdine / suspension posée par la modération
        // (conversation_participants.muted_until) : l'envoi est refusé
        // tant qu'elle court, sans révéler le motif.
        const { rows: sourdineRows } = await db.query<{ muted_until: string | null }>(
          `SELECT muted_until FROM conversation_participants
            WHERE conversation_id = $1 AND member_id = $2`,
          [id, memberId],
        );
        const muetJusqua = sourdineRows[0]?.muted_until;
        if (muetJusqua != null && new Date(muetJusqua).getTime() > Date.now()) {
          return reply.code(403).send({
            error: "suspendu",
            message:
              "Votre messagerie est suspendue jusqu'au " +
              new Date(muetJusqua).toLocaleString("fr-FR") +
              ".",
          });
        }
        // Lot 7 : en conversation directe, un blocage dans un sens
        // ou dans l'autre refuse l'envoi, sans dire qui a bloqué.
        // En groupe, l'envoi reste possible, les messages sont
        // masqués chez la personne qui a bloqué.
        const { rows: convTypeRows } = await db.query<{ type: string }>(
          `SELECT type FROM conversations WHERE id = $1 AND church_id = $2`,
          [id, req.session.churchId],
        );
        if (convTypeRows[0]?.type === "directe") {
          const { rows: autres } = await db.query<{ member_id: string }>(
            `SELECT member_id FROM conversation_participants
              WHERE conversation_id = $1 AND member_id <> $2 AND is_active = true`,
            [id, memberId],
          );
          for (const autre of autres) {
            if (
              await blocageEntre(
                db,
                req.session.churchId,
                memberId,
                autre.member_id,
              )
            ) {
              return reply.code(403).send({
                error: "forbidden",
                message: "Message non envoyé. Cette conversation est fermée.",
              });
            }
          }
        }
        if (depasseLimiteDebit(memberId)) {
          return reply.code(429).send({
            error: "rate_limited",
            message: "Trop de messages : 30 par minute et 300 par heure maximum.",
          });
        }
        const client = await db.connect();
        try {
          await client.query("BEGIN");
          const { rows } = await client.query(
            `INSERT INTO messages (conversation_id, church_id, sender_id, content, type)
             VALUES ($1, $2, $3, $4, 'text')
             RETURNING id, conversation_id, sender_id, content, type, created_at`,
            [id, req.session.churchId, memberId, parsed.data.content],
          );
          await client.query(
            `UPDATE conversations SET last_message_at = NOW() WHERE id = $1`,
            [id],
          );
          await client.query("COMMIT");
          enregistrerEnvoi(memberId);
          // Diffusion WebSocket (T-Msg-1) : participants connectés de
          // cette conversation, dans cette église seulement.
          diffuserMessageWs(id, req.session.churchId, rows[0]);
          // Notification push FCM aux autres participants : envoi
          // déclenché après le COMMIT, jamais bloquant. Une panne FCM
          // (compte de service absent, jeton invalide) ne doit jamais
          // faire échouer la création du message, déjà validée ici.
          try {
            const { rows: convRows } = await db.query<{ title: string | null }>(
              `SELECT title FROM conversations WHERE id = $1`,
              [id],
            );
            void notifierNouveauMessage(db, {
              churchId: req.session.churchId,
              conversationId: id,
              expediteurMemberId: memberId,
              titre: convRows[0]?.title ?? "Nouveau message",
              contenu: parsed.data.content,
            }).catch(() => undefined);
          } catch {
            // Notification seule : le message est créé, on continue.
          }
          return reply.code(201).send(rows[0]);
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally {
          client.release();
        }
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- GET /messagerie/conversations/:id/messages : messages d'une conversation.
  app.get(
    "/messagerie/conversations/:id/messages",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
      }
      const query = req.query as { limit?: string; offset?: string };
      const limit = Math.min(Math.max(Number.parseInt(query.limit ?? "50", 10) || 50, 1), 100);
      const offset = Math.max(Number.parseInt(query.offset ?? "0", 10) || 0, 0);
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        if (!(await estParticipantActif(db, req.session.churchId, id, memberId))) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        // T-Msg-4 : les messages supprimés (doucement) restent dans
        // la liste, contenu masqué par « Message supprimé », pour que
        // le fil garde sa trace sans montrer le contenu d'origine.
        const { rows } = await db.query(
          `SELECT id, conversation_id, sender_id,
                  CASE
                    WHEN deleted_at IS NOT NULL THEN $5
                    WHEN sender_id IN (
                      SELECT blocked_id FROM blocks
                       WHERE church_id = $2 AND blocker_id = $7
                    ) THEN $6
                    ELSE content
                  END AS content,
                  type, created_at, edited_at, deleted_at
             FROM messages
            WHERE conversation_id = $1 AND church_id = $2
            ORDER BY created_at ASC
            LIMIT $3 OFFSET $4`,
          [
            id,
            req.session.churchId,
            limit,
            offset,
            TEXTE_MESSAGE_SUPPRIME,
            TEXTE_MESSAGE_BLOQUE,
            memberId,
          ],
        );
        return reply.send(rows);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- PATCH /messagerie/conversations/:id/messages/:messageId :
  // modifier un message texte. T-Msg-4 : seul l'auteur, jamais un
  // message supprimé, jamais un autre type que texte. edited_at est
  // renseigné, l'application affiche « (modifié) ».
  app.patch(
    "/messagerie/conversations/:id/messages/:messageId",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      const messageId = (req.params as { messageId: string }).messageId;
      if (!uuid.safeParse(id).success || !uuid.safeParse(messageId).success) {
        return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
      }
      const parsed = z
        .object({ content: z.string().min(1).max(5000) })
        .safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Message invalide : contenu de 1 à 5000 caractères.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        const { rows } = await db.query(
          `SELECT id, conversation_id, sender_id, content, type, created_at, edited_at, deleted_at
             FROM messages WHERE id = $1 AND church_id = $2`,
          [messageId, req.session.churchId],
        );
        if (rows.length === 0 || rows[0].conversation_id !== id) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        const message = rows[0];
        if (!(await estParticipantActif(db, req.session.churchId, id, memberId))) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        if (message.deleted_at != null) {
          return reply.code(409).send({
            error: "conflict",
            message: "Ce message est déjà supprimé.",
          });
        }
        if (message.sender_id !== memberId) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Seul l'auteur peut modifier ce message.",
          });
        }
        if (message.type !== "text") {
          return reply.code(409).send({
            error: "conflict",
            message: "Seul un message texte peut être modifié.",
          });
        }
        const { rows: majRows } = await db.query(
          `UPDATE messages SET content = $1, edited_at = NOW()
            WHERE id = $2
            RETURNING id, conversation_id, sender_id, content, type, created_at, edited_at, deleted_at`,
          [parsed.data.content, messageId],
        );
        diffuserMessageWs(id, req.session.churchId, majRows[0]);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "messagerie.message_modifie",
          details: { conversation_id: id, message_id: messageId },
        }).catch(() => undefined);
        return reply.send(majRows[0]);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- DELETE /messagerie/conversations/:id/messages/:messageId :
  // suppression DOUCE seulement (deleted_at) : le message reste en
  // base, marqué supprimé, affiché « Message supprimé ». Par l'auteur
  // ou par l'administrateur de l'église (modération). Jamais de
  // suppression dure : la preuve d'un signalement déjà fait reste
  // figée dans reports.evidence_snapshot.
  app.delete(
    "/messagerie/conversations/:id/messages/:messageId",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      const messageId = (req.params as { messageId: string }).messageId;
      if (!uuid.safeParse(id).success || !uuid.safeParse(messageId).success) {
        return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        const { rows } = await db.query(
          `SELECT id, conversation_id, sender_id, content, type, created_at, edited_at, deleted_at
             FROM messages WHERE id = $1 AND church_id = $2`,
          [messageId, req.session.churchId],
        );
        if (rows.length === 0 || rows[0].conversation_id !== id) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        const message = rows[0];
        if (!(await estParticipantActif(db, req.session.churchId, id, memberId))) {
          return reply.code(404).send({ error: "not_found", message: "Message introuvable." });
        }
        if (message.deleted_at != null) {
          return reply.code(409).send({
            error: "conflict",
            message: "Ce message est déjà supprimé.",
          });
        }
        const moderation = req.session.role === "admin_eglise";
        if (message.sender_id !== memberId && !moderation) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Seul l'auteur peut supprimer ce message.",
          });
        }
        const { rows: majRows } = await db.query(
          `UPDATE messages SET deleted_at = NOW()
            WHERE id = $1
            RETURNING id, conversation_id, sender_id, content, type, created_at, edited_at, deleted_at`,
          [messageId],
        );
        const masque = { ...majRows[0], content: TEXTE_MESSAGE_SUPPRIME };
        diffuserMessageWs(id, req.session.churchId, masque);
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "messagerie.message_supprime",
          details: {
            conversation_id: id,
            message_id: messageId,
            moderation,
          },
        }).catch(() => undefined);
        return reply.send(masque);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Blocages, lot 7. Bloquer, débloquer, liste des bloqués.
  // Le blocage est personnel, dans l'église de la session. La
  // personne bloquée n'est pas avertie. Le signalement reste
  // disponible, routes de modération inchangées.
  const blocageSchema = z.object({ member_id: uuid });

  app.post(
    "/messagerie/blocages",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const parsed = blocageSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Membre à bloquer invalide.",
        });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Votre compte n'est pas lié à une fiche membre.",
          });
        }
        if (parsed.data.member_id === memberId) {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Vous ne pouvez pas vous bloquer vous-même.",
          });
        }
        const { rows: cible } = await db.query(
          `SELECT id FROM members WHERE id = $1 AND church_id = $2`,
          [parsed.data.member_id, req.session.churchId],
        );
        if (cible.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Membre introuvable dans votre église.",
          });
        }
        await db.query(
          `INSERT INTO blocks (blocker_id, blocked_id, church_id)
           VALUES ($1, $2, $3)
           ON CONFLICT (blocker_id, blocked_id, church_id) DO NOTHING`,
          [memberId, parsed.data.member_id, req.session.churchId],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "messagerie.utilisateur_bloque",
          details: { blocked_member_id: parsed.data.member_id },
        }).catch(() => undefined);
        return reply.code(201).send({ bloque: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/messagerie/blocages/:memberId",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const cibleId = (req.params as { memberId: string }).memberId;
      if (!uuid.safeParse(cibleId).success) {
        return reply
          .code(404)
          .send({ error: "not_found", message: "Blocage introuvable." });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(403).send({
            error: "forbidden",
            message: "Votre compte n'est pas lié à une fiche membre.",
          });
        }
        await db.query(
          `DELETE FROM blocks
            WHERE church_id = $1 AND blocker_id = $2 AND blocked_id = $3`,
          [req.session.churchId, memberId, cibleId],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "messagerie.utilisateur_debloque",
          details: { blocked_member_id: cibleId },
        }).catch(() => undefined);
        return reply.send({ bloque: false });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- PATCH /messagerie/conversations/:id/preferences : épingler,
  //    archiver, silence des notifications — par participant, migration
  //    073. Isolation : église de la session + participant actif, sinon
  //    404 sans révéler l'existence. Le silence ne bloque pas l'envoi
  //    (muted_until de modération reste distinct).
  const preferencesSchema = z
    .object({
      epingler: z.boolean().optional(),
      archiver: z.boolean().optional(),
      silence: z.boolean().optional(),
    })
    .refine(
      (v) =>
        v.epingler !== undefined ||
        v.archiver !== undefined ||
        v.silence !== undefined,
      { message: "Au moins une préférence." },
    );

  app.patch(
    "/messagerie/conversations/:id/preferences",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuid.safeParse(id).success) {
        return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
      }
      const parsed = preferencesSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Préférences invalides : epingler, archiver, silence (booléens).",
        });
      }
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        const { epingler, archiver, silence } = parsed.data;
        const { rows } = await db.query(
          `UPDATE conversation_participants cp
              SET pinned_at = CASE WHEN $4::boolean IS NULL THEN cp.pinned_at
                                   WHEN $4 THEN now() ELSE NULL END,
                  archived_at = CASE WHEN $5::boolean IS NULL THEN cp.archived_at
                                     WHEN $5 THEN now() ELSE NULL END,
                  notifications_muted = COALESCE($6::boolean, cp.notifications_muted)
             FROM conversations c
            WHERE cp.conversation_id = c.id
              AND c.id = $1 AND c.church_id = $2 AND cp.church_id = $2
              AND cp.member_id = $3 AND cp.is_active = true
            RETURNING cp.pinned_at, cp.archived_at, cp.notifications_muted`,
          [
            id,
            req.session.churchId,
            memberId,
            epingler ?? null,
            archiver ?? null,
            silence ?? null,
          ],
        );
        if (rows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Conversation introuvable." });
        }
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "messagerie.preferences",
          details: { conversation_id: id, ...parsed.data },
        });
        return reply.send({ id, ...rows[0] });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.get(
    "/messagerie/blocages",
    { preHandler: [auth, gardeMessagerie] },
    async (req, reply) => {
      try {
        const memberId = await ficheMembre(db, req.session.userId);
        if (!memberId) return reply.send([]);
        const { rows } = await db.query(
          `SELECT b.blocked_id AS member_id, m.full_name, b.created_at
             FROM blocks b
             JOIN members m ON m.id = b.blocked_id
            WHERE b.church_id = $1 AND b.blocker_id = $2
            ORDER BY m.full_name`,
          [req.session.churchId, memberId],
        );
        return reply.send(rows);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
