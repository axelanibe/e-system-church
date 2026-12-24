import type { FastifyInstance, FastifyReply } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole, type Session } from "../middleware.js";
import {
  creerDemandeTutelle,
  normaliserCodeTutelle,
  notifierAdminsEglise,
  resoudreMereTutelle,
  verifierEgliseAutonomeSansAnnexe,
} from "../tutelle.js";
import { normaliserTypeOrganisation } from "../organisations.js";
import {
  envoyerCourrielsQuota,
  lireQuotaAbonnement,
  reponseQuotaDemandeur,
  reponseQuotaMere,
  verifierQuotaAvantAjout,
} from "../quota_abonnement.js";

/**
 * Tutelle après inscription unique.
 *
 * POST /rattachements
 *   Église autonome seulement. Code permanent de la mère ou code
 *   ESC-T. Une seule demande en attente. Isolation complète avant
 *   acceptation.
 * GET /rattachements
 *   Demandes reçues et émises, comptes du transfert seulement.
 * POST /rattachements/:id/accepter
 *   Même église, mêmes membres, mêmes finances, même historique.
 *   Seul parent_church_id change.
 * POST /rattachements/:id/refuser
 *   Église autonome inchangée. Code de tutelle encore actif.
 * POST /rattachements/:id/annuler
 *   Annulation par l'église demanderesse.
 */

const createSchema = z
  .object({
    code: z.string().min(4).max(20).optional(),
    parent_code: z.string().min(4).max(20).optional(),
    parent_church_id: z.string().uuid().optional(),
    code_tutelle: z.string().min(4).max(20).optional(),
    message: z.string().max(500).optional(),
  })
  .refine(
    (d) => d.code ?? d.parent_code ?? d.parent_church_id ?? d.code_tutelle,
    {
      message: "code, parent_code, parent_church_id ou code_tutelle est requis.",
    },
  );

const decisionSchema = z.object({
  motif: z.string().max(500).optional(),
});

function uuidValide(id: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
    id,
  );
}

async function wouldCreateCycle(
  client: Pool | PoolClient,
  childId: string,
  parentId: string,
): Promise<boolean> {
  if (childId === parentId) return true;
  const { rows } = await client.query(
    `WITH RECURSIVE descendants AS (
       SELECT id FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id FROM churches c JOIN descendants d ON c.parent_church_id = d.id
     )
     SELECT 1 FROM descendants WHERE id = $2`,
    [childId, parentId],
  );
  return (rows.length ?? 0) > 0;
}

/** Même type seulement, église, mouvement ou association. */
async function typeOrganisationDe(
  db: Pool | PoolClient,
  churchId: string,
): Promise<string> {
  const { rows } = await db.query<{ type_organisation: string }>(
    `SELECT type_organisation FROM churches WHERE id = $1`,
    [churchId],
  );
  return normaliserTypeOrganisation(rows[0]?.type_organisation);
}

function reponseTypeDifferent(reply: FastifyReply) {
  return reply.code(409).send({
    error: "type_organisation_different",
    message:
      "Type d'organisation différent de la racine visée. Un satellite garde le type de sa racine, église, mouvement ou association.",
  });
}

export function registerRattachementsRoutes(app: FastifyInstance, db: Pool) {
  // Confirmation identité mère avant envoi. Lecture seule, aucune
  // demande créée, aucun code consommé, identité publique seulement.
  app.post(
    "/rattachements/resoudre",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = createSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Code de tutelle invalide.",
        });
      }
      try {
        const code =
          parsed.data.code_tutelle ??
          parsed.data.code ??
          parsed.data.parent_code;
        const resolution = await resoudreMereTutelle(db, {
          code: code ? normaliserCodeTutelle(code) : null,
          parentChurchId: parsed.data.parent_church_id ?? null,
          verrouiller: false,
        });
        if (!resolution.ok) {
          return reply.code(resolution.status).send({
            error: resolution.error,
            message: resolution.message,
          });
        }
        if (resolution.parent.id === req.session.churchId) {
          return reply.code(400).send({
            error: "invalid_parent",
            message: "Une église ne peut pas passer sous sa propre tutelle.",
          });
        }
        const typeDemandeur = await typeOrganisationDe(db, req.session.churchId);
        if (
          typeDemandeur === "cellule" ||
          normaliserTypeOrganisation(resolution.parent.type_organisation) !== typeDemandeur
        ) {
          return reponseTypeDifferent(reply);
        }
        // Avertissement quota avant demande, message neutre.
        const alerte = await verifierQuotaAvantAjout(db, resolution.parent.id, "annexes") ??
          await verifierQuotaAvantAjout(db, resolution.parent.id, "membres");
        if (alerte) {
          await envoyerCourrielsQuota(alerte);
          return reply.code(409).send(reponseQuotaDemandeur());
        }
        return reply.send({
          nom: resolution.parent.name,
          ville: resolution.parent.city,
          code: resolution.parent.code,
          type_organisation: normaliserTypeOrganisation(
            resolution.parent.type_organisation,
          ),
          niveau_organisation: "racine",
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/rattachements",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = createSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Demande de tutelle invalide.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }

      const client = await db.connect();
      try {
        await client.query("BEGIN");

        const autonome = await verifierEgliseAutonomeSansAnnexe(
          client,
          req.session.churchId,
        );
        if (autonome) {
          await client.query("ROLLBACK");
          return reply.code(autonome.status).send({
            error: autonome.error,
            message: autonome.message,
          });
        }

        const code =
          parsed.data.code_tutelle ??
          parsed.data.code ??
          parsed.data.parent_code;
        const resolution = await resoudreMereTutelle(client, {
          code: code ? normaliserCodeTutelle(code) : null,
          parentChurchId: parsed.data.parent_church_id ?? null,
        });
        if (!resolution.ok) {
          await client.query("ROLLBACK");
          return reply.code(resolution.status).send({
            error: resolution.error,
            message: resolution.message,
          });
        }
        if (resolution.parent.id === req.session.churchId) {
          await client.query("ROLLBACK");
          return reply.code(400).send({
            error: "invalid_parent",
            message: "Une église ne peut pas passer sous sa propre tutelle.",
          });
        }
        const typeDemandeur = await typeOrganisationDe(client, req.session.churchId);
        if (
          typeDemandeur === "cellule" ||
          normaliserTypeOrganisation(resolution.parent.type_organisation) !== typeDemandeur
        ) {
          await client.query("ROLLBACK");
          return reponseTypeDifferent(reply);
        }
        if (
          await wouldCreateCycle(
            client,
            req.session.churchId,
            resolution.parent.id,
          )
        ) {
          await client.query("ROLLBACK");
          return reply.code(400).send({
            error: "cycle",
            message:
              "Tutelle impossible. Cette église est déjà dans votre descendance.",
          });
        }

        const enAttente = await client.query<{
          id: string;
          parent_church_id: string;
        }>(
          `SELECT id, parent_church_id
             FROM rattachements
            WHERE church_id = $1 AND status = 'en_attente'
            FOR UPDATE`,
          [req.session.churchId],
        );
        if (enAttente.rows.length > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "duplicate",
            message:
              "Une demande de tutelle est déjà en attente. Aucun doublon ne sera créé.",
            rattachement_id: enAttente.rows[0].id,
          });
        }
        if (resolution.codeTutelleId) {
          const codeEnAttente = await client.query(
            `SELECT id FROM rattachements
              WHERE code_tutelle_id = $1 AND status = 'en_attente'`,
            [resolution.codeTutelleId],
          );
          if ((codeEnAttente.rowCount ?? 0) > 0) {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "duplicate",
              message: "Ce code est déjà utilisé par une demande en attente.",
            });
          }
        }

        // Quota avant demande : aucune demande inutile si mère
        // pleine. Notification mère commitée, réponse neutre.
        const quotaEnfant = await lireQuotaAbonnement(client, req.session.churchId);
        const alerte = await verifierQuotaAvantAjout(client, resolution.parent.id, "annexes") ??
          await verifierQuotaAvantAjout(
            client,
            resolution.parent.id,
            "membres",
            Math.max(quotaEnfant?.membres ?? 1, 1),
          );
        if (alerte) {
          await client.query("COMMIT");
          await envoyerCourrielsQuota(alerte);
          return reply.code(409).send(reponseQuotaDemandeur());
        }

        const { rows: eglises } = await client.query<{ name: string }>(
          `SELECT name FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        const demande = await creerDemandeTutelle(client, {
          churchId: req.session.churchId,
          churchName: eglises[0]?.name ?? "Une église",
          demandeurUserId: req.session.userId,
          resolution,
          message: parsed.data.message ?? null,
        });
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "rattachement.demande",
          details: {
            rattachement_id: demande.id,
            parent_church_id: resolution.parent.id,
            parent_nom: resolution.parent.name,
            origine: resolution.origine,
            transfert_snapshot: demande.transfert_snapshot,
          },
        });
        await client.query("COMMIT");
        return reply.code(201).send({
          ...demande,
          church_id: req.session.churchId,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.get(
    "/rattachements",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const champs = `
          r.id, r.status, r.origine, r.message, r.decision_motif,
          r.transfert_snapshot, r.created_at, r.decided_at,
          c.id AS eglise_id, c.code AS eglise_code,
          c.name AS eglise_nom, c.city AS eglise_ville,
          c.type_organisation, c.niveau_organisation`;
        const { rows: recues } = await db.query(
          `SELECT ${champs}
             FROM rattachements r
             JOIN churches c ON c.id = r.church_id
            WHERE r.parent_church_id = $1
            ORDER BY r.created_at DESC`,
          [req.session.churchId],
        );
        const { rows: emises } = await db.query(
          `SELECT ${champs}
             FROM rattachements r
             JOIN churches c ON c.id = r.parent_church_id
            WHERE r.church_id = $1
            ORDER BY r.created_at DESC`,
          [req.session.churchId],
        );
        return reply.send({ recues, emises });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  async function decider(
    rattachementId: string,
    session: Session,
    body: unknown,
    reply: FastifyReply,
    accepter: boolean,
  ): Promise<void> {
    if (!uuidValide(rattachementId)) {
      reply.code(400).send({
        error: "invalid_id",
        message: "Demande introuvable.",
      });
      return;
    }
    const parsed = decisionSchema.safeParse(body ?? {});
    if (!parsed.success) {
      reply.code(400).send({
        error: "invalid_input",
        message: "Décision invalide.",
      });
      return;
    }

    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query<{
        id: string;
        church_id: string;
        parent_church_id: string;
        status: string;
        code_tutelle_id: string | null;
        eglise_nom: string;
        mere_nom: string;
        enfant_type: string;
        mere_type: string;
      }>(
        `SELECT r.id, r.church_id, r.parent_church_id, r.status,
                r.code_tutelle_id, enfant.name AS eglise_nom,
                mere.name AS mere_nom,
                enfant.type_organisation AS enfant_type,
                mere.type_organisation AS mere_type
           FROM rattachements r
           JOIN churches enfant ON enfant.id = r.church_id
           JOIN churches mere ON mere.id = r.parent_church_id
          WHERE r.id = $1
          FOR UPDATE OF r`,
        [rattachementId],
      );
      const r = rows[0];
      if (!r) {
        await client.query("ROLLBACK");
        reply.code(404).send({
          error: "not_found",
          message: "Demande introuvable.",
        });
        return;
      }
      if (r.parent_church_id !== session.churchId) {
        await client.query("ROLLBACK");
        reply.code(403).send({
          error: "forbidden",
          message: "Seule l'église mère sollicitée peut décider.",
        });
        return;
      }
      if (r.status !== "en_attente") {
        await client.query("ROLLBACK");
        reply.code(409).send({
          error: "conflict",
          message: "Cette demande a déjà été traitée.",
        });
        return;
      }

      if (accepter) {
        const autonome = await verifierEgliseAutonomeSansAnnexe(
          client,
          r.church_id,
        );
        if (autonome) {
          await client.query("ROLLBACK");
          reply.code(autonome.status).send({
            error: autonome.error,
            message: autonome.message,
          });
          return;
        }
        const { rows: meres } = await client.query<{
          parent_church_id: string | null;
          status: string;
        }>(
          `SELECT parent_church_id, status FROM churches WHERE id = $1 FOR UPDATE`,
          [r.parent_church_id],
        );
        // Garde racine lot 1A revérifiée à l'acceptation, même si la
        // demande précède le rattachement de la mère visée.
        if (
          !meres[0] ||
          meres[0].status !== "active" ||
          meres[0].parent_church_id !== null
        ) {
          await client.query("ROLLBACK");
          reply.code(403).send({
            error: "tutelle_sans_annexe",
            message:
              "Une église sous tutelle ne peut pas accepter d’annexe sous elle.",
          });
          return;
        }
        if (await wouldCreateCycle(client, r.church_id, r.parent_church_id)) {
          await client.query("ROLLBACK");
          reply.code(400).send({
            error: "cycle",
            message:
              "Acceptation impossible. Cela créerait un cycle dans l'arborescence.",
          });
          return;
        }
        if (
          normaliserTypeOrganisation(r.enfant_type) !==
          normaliserTypeOrganisation(r.mere_type)
        ) {
          await client.query("ROLLBACK");
          reply.code(409).send({
            error: "type_organisation_different",
            message:
              "Type d'organisation différent. Un satellite garde le type de sa racine.",
          });
          return;
        }
        // Quota revérifié acceptation, annexes et membres ensemble.
        // Plein, demande gardée en attente, mère avertie.
        const quotaEnfant = await lireQuotaAbonnement(client, r.church_id);
        const alerte = await verifierQuotaAvantAjout(client, r.parent_church_id, "annexes") ??
          await verifierQuotaAvantAjout(
            client,
            r.parent_church_id,
            "membres",
            Math.max(quotaEnfant?.membres ?? 1, 1),
          );
        if (alerte) {
          await client.query("COMMIT");
          await envoyerCourrielsQuota(alerte);
          reply.code(409).send(reponseQuotaMere(alerte));
          return;
        }
        if (r.code_tutelle_id) {
          const used = await client.query(
            `UPDATE codes_tutelle
                SET status = 'utilise', used_by = $2, used_at = now()
              WHERE id = $1 AND status = 'actif'`,
            [r.code_tutelle_id, r.church_id],
          );
          if ((used.rowCount ?? 0) === 0) {
            await client.query("ROLLBACK");
            reply.code(409).send({
              error: "code_tutelle_invalide",
              message:
                "Ce code de tutelle a déjà été utilisé, il n'est plus valide.",
            });
            return;
          }
          await auditLog(client, {
            churchId: session.churchId,
            userId: session.userId,
            action: "codes_tutelle.utilise",
            details: {
              code_tutelle_id: r.code_tutelle_id,
              eglise_id: r.church_id,
            },
          });
        }
        // Transfert sans copie. Même compte, mêmes données.
        await client.query(
          `UPDATE churches
              SET parent_church_id = $2,
                  niveau_organisation = 'satellite',
                  updated_at = now()
            WHERE id = $1 AND parent_church_id IS NULL`,
          [r.church_id, r.parent_church_id],
        );
      }

      if (!accepter) {
        // Demande refusée, organisation autonome, niveau racine repris.
        await client.query(
          `UPDATE churches
              SET niveau_organisation = 'racine', updated_at = now()
            WHERE id = $1 AND parent_church_id IS NULL`,
          [r.church_id],
        );
      }
      const status = accepter ? "acceptee" : "refusee";
      await client.query(
        `UPDATE rattachements
            SET status = $2, decided_by = $3, decided_at = now(),
                decision_motif = $4
          WHERE id = $1`,
        [r.id, status, session.userId, parsed.data.motif?.trim() || null],
      );
      await client.query(
        `UPDATE notifications
            SET statut = 'envoyee', envoyee_at = now()
          WHERE type = 'tutelle.demande' AND reference_id = $1
            AND canal = 'application' AND statut = 'en_attente'`,
        [r.id],
      );
      await notifierAdminsEglise(client, {
        churchId: r.church_id,
        type: accepter ? "tutelle.acceptee" : "tutelle.refusee",
        referenceId: r.id,
        titre: accepter
          ? "Tutelle acceptée"
          : "Demande de tutelle refusée",
        message: accepter
          ? `${r.mere_nom} a accepté votre église sous sa tutelle. Vos membres, finances et historique sont gardés.`
          : `${r.mere_nom} a refusé la demande. Votre église reste autonome, avec toutes ses données.`,
      });
      await auditLog(client, {
        churchId: session.churchId,
        userId: session.userId,
        action: accepter ? "rattachement.accepte" : "rattachement.refuse",
        details: {
          rattachement_id: r.id,
          eglise_id: r.church_id,
          motif: parsed.data.motif?.trim() || null,
        },
      });
      await auditLog(client, {
        churchId: r.church_id,
        userId: session.userId,
        action: accepter ? "tutelle.acceptee" : "tutelle.refusee",
        details: {
          rattachement_id: r.id,
          parent_church_id: r.parent_church_id,
          parent_nom: r.mere_nom,
        },
      });
      await client.query("COMMIT");
      reply.send({
        id: r.id,
        status,
        church_id: r.church_id,
        parent_church_id: r.parent_church_id,
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      dbError(reply, e);
    } finally {
      client.release();
    }
  }

  app.post(
    "/rattachements/:id/accepter",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) =>
      decider(
        (req.params as { id: string }).id,
        req.session,
        req.body,
        reply,
        true,
      ),
  );

  app.post(
    "/rattachements/:id/refuser",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) =>
      decider(
        (req.params as { id: string }).id,
        req.session,
        req.body,
        reply,
        false,
      ),
  );

  app.post(
    "/rattachements/:id/annuler",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const id = (req.params as { id: string }).id;
      if (!uuidValide(id)) {
        return reply.code(400).send({
          error: "invalid_id",
          message: "Demande introuvable.",
        });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query<{
          id: string;
          church_id: string;
          parent_church_id: string;
          status: string;
        }>(
          `SELECT id, church_id, parent_church_id, status
             FROM rattachements WHERE id = $1 FOR UPDATE`,
          [id],
        );
        const r = rows[0];
        if (!r) {
          await client.query("ROLLBACK");
          return reply.code(404).send({
            error: "not_found",
            message: "Demande introuvable.",
          });
        }
        if (r.church_id !== req.session.churchId) {
          await client.query("ROLLBACK");
          return reply.code(403).send({
            error: "forbidden",
            message: "Seule l'église demanderesse peut annuler.",
          });
        }
        if (r.status !== "en_attente") {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "conflict",
            message: "Cette demande a déjà été traitée.",
          });
        }
        await client.query(
          `UPDATE rattachements
              SET status = 'annulee', annulee_at = now()
            WHERE id = $1`,
          [id],
        );
        await client.query(
          `UPDATE churches
              SET niveau_organisation = 'racine', updated_at = now()
            WHERE id = $1 AND parent_church_id IS NULL`,
          [r.church_id],
        );
        await client.query(
          `UPDATE notifications
              SET statut = 'annulee'
            WHERE type = 'tutelle.demande' AND reference_id = $1
              AND canal = 'application' AND statut = 'en_attente'`,
          [id],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "rattachement.annule",
          details: { rattachement_id: id, parent_church_id: r.parent_church_id },
        });
        await client.query("COMMIT");
        return reply.send({ id, status: "annulee" });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );
}
