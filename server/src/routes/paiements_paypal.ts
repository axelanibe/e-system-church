import { createHash } from "node:crypto";
import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import {
  capturerCommandePaypal,
  creerCommandePaypal,
  etatConfigurationPaypal,
  lireConfigPaypal,
  testerOauthPaypal,
  verifierSignatureWebhookPaypal,
  PaypalError,
  type CapturePaypal,
  type FetchLike,
  type PaypalConfig,
} from "../paiements_paypal.js";
import { tauxCadDuJour, totalCadFige } from "../taux_change_serveur.js";
import { lireReglages, tarifsDepuisReglages } from "../reglages_plateforme.js";
import {
  appliquerPaiementFacture,
  racineMereAbonnement,
  validerCodePromoAbonnement,
} from "./abonnements.js";

/**
 * PayPal, abonnement église mère, e-System Church seulement.
 * Architecture partagée avec CONNEXION PROPHÉTIQUE, données
 * séparées, voir docs/adr-paiement-partage-paypal.md.
 *
 * POST /moi/abonnement/paypal/commande  admin église mère.
 *   Corps, durée et code promo seulement. Aucun montant client.
 *   Prix FCFA des réglages Plateforme, taux CAD du jour source
 *   nommée, total CAD figé sur la facture avant la commande.
 * POST /moi/abonnement/paypal/capture   admin église mère.
 *   Capture serveur après approbation PayPal, vérification du
 *   montant contre le total figé, activation une seule fois.
 * POST /webhooks/paypal                 public, signature vérifiée
 *   par l'API PayPal. Approbation, capture serveur. Capture
 *   complétée, confirmation. Idempotent par événement.
 * GET  /plateforme/paypal/configuration super_admin.
 *   Noms de variables et booléens seulement, aucune valeur.
 * POST /plateforme/paypal/test-oauth    super_admin.
 *   Diagnostic OAuth forcé, environnement et succès seulement.
 *   Aucun jeton, aucune valeur, aucune commande, aucun paiement.
 *
 * iOS ne voit rien de ceci. Statut seulement côté client.
 * Android et site seulement pour commander et payer.
 */

const commandeSchema = z.object({
  duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
  code_promo: z.string().min(1).max(50).optional(),
});

const captureSchema = z.object({
  order_id: z.string().min(1).max(64),
});

interface FacturePaypalRow {
  id: string;
  church_id: string;
  numero: string;
  montant_fcfa: number;
  duree_annees: number;
  statut: string;
  devise: string | null;
  montant_devise: string | number | null;
  prolongation_appliquee: boolean;
  paypal_order_id: string | null;
}

/** Montant figé en centimes, comparaison exacte sans flottant. */
function centimes(valeur: string | number | null): number | null {
  if (valeur === null) return null;
  const nombre = Number(valeur);
  if (!Number.isFinite(nombre)) return null;
  return Math.round(nombre * 100);
}

/**
 * Vérifie une capture contre le total CAD figé de la facture.
 * Vrai seulement si capture complétée, devise CAD, montant brut
 * égal au centime. Le net reçu est rendu à part, jamais deviné.
 */
export function captureConforme(
  facture: { montant_devise: string | number | null },
  capture: CapturePaypal,
): { conforme: boolean; montantRecuCad: number | null } {
  const attendu = centimes(facture.montant_devise);
  const recu = centimes(capture.montant);
  const conforme =
    capture.captureStatut === "COMPLETED" &&
    capture.devise === "CAD" &&
    attendu !== null &&
    recu !== null &&
    attendu === recu &&
    attendu > 0;
  const net = centimes(capture.montantNet);
  return {
    conforme,
    montantRecuCad: conforme
      ? (net !== null && net > 0 ? net : recu!) / 100
      : null,
  };
}

export interface OptionsRoutesPaypal {
  /** Injection tests seulement. Défaut, fetch global et env réel. */
  fetchImpl?: FetchLike;
  env?: NodeJS.ProcessEnv;
}

export function registerPaiementsPaypalRoutes(
  app: FastifyInstance,
  db: Pool,
  options: OptionsRoutesPaypal = {},
): void {
  const fetchImpl = options.fetchImpl ?? fetch;
  const env = options.env ?? process.env;

  function configOuNull(): PaypalConfig | null {
    return lireConfigPaypal(env);
  }

  /**
   * Capture puis activation, chemin commun capture client et
   * webhook. La facture est relue verrouillée après la capture,
   * prolongation une seule fois. Retourne le statut du traitement.
   */
  async function capturerEtActiver(
    config: PaypalConfig,
    factureId: string,
    orderId: string,
  ): Promise<"active" | "deja_active" | "non_conforme" | "introuvable"> {
    const capture = await capturerCommandePaypal(config, orderId, fetchImpl);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query<FacturePaypalRow>(
        `SELECT * FROM factures_abonnement WHERE id = $1 FOR UPDATE`,
        [factureId],
      );
      const facture = rows[0];
      if (!facture) {
        await client.query("ROLLBACK");
        return "introuvable";
      }
      if (facture.prolongation_appliquee) {
        await client.query("COMMIT");
        return "deja_active";
      }
      const { conforme, montantRecuCad } = captureConforme(facture, capture);
      if (!conforme) {
        await client.query("ROLLBACK");
        return "non_conforme";
      }
      await appliquerPaiementFacture(
        client,
        facture,
        "paypal",
        montantRecuCad,
        capture.captureId,
      );
      await client.query("COMMIT");
      await auditLog(db, {
        churchId: facture.church_id,
        userId: null,
        action: "abonnement.paypal.confirme",
        details: { facture_id: facture.id, numero: facture.numero },
      }).catch(() => undefined);
      return "active";
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  // -- Configuration, noms et booléens seulement, super_admin.
  app.get(
    "/plateforme/paypal/configuration",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      return reply.send(etatConfigurationPaypal(env));
    },
  );

  // -- Diagnostic OAuth, super_admin, aucun jeton ni paiement.
  app.post(
    "/plateforme/paypal/test-oauth",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      const etat = etatConfigurationPaypal(env);
      const config = configOuNull();
      if (!config) {
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
          environnement: etat.environnement,
          oauth_ok: false,
          webhook_configure: etat.webhook_configure,
          variables_manquantes: Object.entries(etat.variables)
            .filter(
              ([nom, present]) =>
                !present && nom !== "PAYPAL_MODE" && nom !== "PAYPAL_WEBHOOK_ID",
            )
            .map(([nom]) => nom),
        });
      }
      try {
        const resultat = await testerOauthPaypal(config, fetchImpl);
        return reply.send({
          ...resultat,
          webhook_configure: etat.webhook_configure,
        });
      } catch (e) {
        if (e instanceof PaypalError) {
          return reply.code(502).send({
            error: "oauth_refuse",
            message: e.message,
            environnement: config.environnement,
            oauth_ok: false,
            webhook_configure: etat.webhook_configure,
          });
        }
        return reply.code(502).send({
          error: "oauth_refuse",
          message: "Authentification PayPal impossible.",
          environnement: config.environnement,
          oauth_ok: false,
          webhook_configure: etat.webhook_configure,
        });
      }
    },
  );

  // -- Création de commande, total CAD figé côté serveur.
  app.post(
    "/moi/abonnement/paypal/commande",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = commandeSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Durée invalide.",
        });
      }
      const config = configOuNull();
      if (!config) {
        const etat = etatConfigurationPaypal(env);
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
          variables_manquantes: Object.entries(etat.variables)
            .filter(
              ([nom, present]) =>
                !present && nom !== "PAYPAL_MODE" && nom !== "PAYPAL_WEBHOOK_ID",
            )
            .map(([nom]) => nom),
        });
      }
      try {
        const mere = await racineMereAbonnement(db, req.session.churchId);
        if (!mere) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église introuvable.",
          });
        }
        if (mere.id !== req.session.churchId) {
          return reply.code(403).send({
            error: "mere_seulement",
            message: "Seule l'église mère paie son abonnement.",
          });
        }
        const { duree_annees, code_promo } = parsed.data;
        let montantFcfa: number;
        let codePromoApplique: string | null = null;
        if (code_promo) {
          const promo = await validerCodePromoAbonnement(
            db,
            code_promo,
            duree_annees,
          );
          if (!promo) {
            return reply.code(404).send({
              error: "code_invalide",
              message: "Code promo invalide.",
            });
          }
          montantFcfa = promo.total_apres;
          codePromoApplique = promo.code;
        } else {
          const reglages = await lireReglages(db);
          montantFcfa = tarifsDepuisReglages(reglages)[duree_annees];
        }
        if (!montantFcfa || montantFcfa <= 0) {
          return reply.code(400).send({
            error: "montant_invalide",
            message: "Montant invalide.",
          });
        }
        const taux = await tauxCadDuJour(
          fetchImpl,
          env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
        );
        if (!taux) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        const montantCad = totalCadFige(montantFcfa, taux.taux);
        const numero = `ABO-${new Date().getFullYear()}-${Math.random()
          .toString(36)
          .slice(2, 8)
          .toUpperCase()}`;
        const { rows } = await db.query(
          `INSERT INTO factures_abonnement
             (church_id, numero, montant_fcfa, duree_annees, statut,
              code_promo, devise, montant_devise, taux_change,
              taux_date, taux_source, moyen_paiement)
           VALUES ($1,$2,$3,$4,'en_attente',$5,'CAD',$6,$7,$8,$9,'paypal')
           RETURNING id, numero`,
          [
            mere.id,
            numero,
            montantFcfa,
            duree_annees,
            codePromoApplique,
            montantCad,
            taux.taux,
            taux.dateTaux,
            taux.source,
          ],
        );
        const facture = rows[0] as { id: string; numero: string };
        let commande;
        try {
          commande = await creerCommandePaypal(
            config,
            {
              montantCad,
              referenceFacture: facture.id,
              numeroFacture: facture.numero,
              description: `Abonnement e-System Church, ${duree_annees} an${duree_annees > 1 ? "s" : ""}`,
              returnUrl: env.PAYPAL_RETURN_URL?.trim() || null,
              cancelUrl: env.PAYPAL_CANCEL_URL?.trim() || null,
            },
            fetchImpl,
          );
        } catch (e) {
          await db
            .query(
              `UPDATE factures_abonnement SET statut = 'annulee'
                WHERE id = $1 AND statut = 'en_attente'`,
              [facture.id],
            )
            .catch(() => undefined);
          throw e;
        }
        await db.query(
          `UPDATE factures_abonnement SET paypal_order_id = $2 WHERE id = $1`,
          [facture.id, commande.orderId],
        );
        return reply.code(201).send({
          facture_id: facture.id,
          numero: facture.numero,
          duree_annees,
          montant_fcfa: montantFcfa,
          devise: "CAD",
          montant_cad: Number(montantCad),
          taux_change: taux.taux,
          taux_date: taux.dateTaux,
          taux_source: taux.source,
          order_id: commande.orderId,
          approve_url: commande.approveUrl,
          environnement: config.environnement,
        });
      } catch (e) {
        if (e instanceof PaypalError) {
          return reply.code(502).send({
            error: "provider_error",
            message: e.message,
          });
        }
        return dbError(reply, e);
      }
    },
  );

  // -- Capture serveur après approbation, activation vérifiée.
  app.post(
    "/moi/abonnement/paypal/capture",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = captureSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Commande invalide.",
        });
      }
      const config = configOuNull();
      if (!config) {
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
        });
      }
      try {
        const { rows } = await db.query<FacturePaypalRow>(
          `SELECT * FROM factures_abonnement
            WHERE paypal_order_id = $1 AND church_id = $2`,
          [parsed.data.order_id, req.session.churchId],
        );
        const facture = rows[0];
        if (!facture) {
          return reply.code(404).send({
            error: "not_found",
            message: "Commande introuvable pour votre église.",
          });
        }
        if (facture.prolongation_appliquee) {
          return reply.send({ statut: "deja_active", numero: facture.numero });
        }
        const resultat = await capturerEtActiver(
          config,
          facture.id,
          parsed.data.order_id,
        );
        if (resultat === "non_conforme") {
          return reply.code(409).send({
            error: "capture_non_conforme",
            message: "Paiement non confirmé, aucun abonnement activé.",
          });
        }
        return reply.send({
          statut: resultat === "active" ? "active" : resultat,
          numero: facture.numero,
        });
      } catch (e) {
        if (e instanceof PaypalError) {
          return reply.code(502).send({
            error: "provider_error",
            message: e.message,
          });
        }
        return dbError(reply, e);
      }
    },
  );

  // -- Webhook PayPal, public, signature vérifiée par l'API PayPal.
  app.post("/webhooks/paypal", async (req, reply) => {
    const config = configOuNull();
    if (!config || !config.webhookId) {
      return reply.code(503).send({
        error: "paypal_non_configure",
        message: "Webhook indisponible.",
      });
    }
    const evenement = (req.body ?? {}) as {
      id?: string;
      event_type?: string;
      resource?: Record<string, unknown>;
    };
    if (!evenement.id || !evenement.event_type) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Événement inexploitable.",
      });
    }
    const signatureValide = await verifierSignatureWebhookPaypal(
      config,
      {
        authAlgo: req.headers["paypal-auth-algo"],
        certUrl: req.headers["paypal-cert-url"],
        transmissionId: req.headers["paypal-transmission-id"],
        transmissionSig: req.headers["paypal-transmission-sig"],
        transmissionTime: req.headers["paypal-transmission-time"],
      },
      evenement,
      fetchImpl,
    );
    if (!signatureValide) {
      return reply.code(401).send({
        error: "signature_invalide",
        message: "Signature invalide.",
      });
    }

    const ressource = evenement.resource ?? {};
    const supplementaire = (ressource.supplementary_data ?? {}) as {
      related_ids?: { order_id?: string };
    };
    const orderId =
      evenement.event_type === "CHECKOUT.ORDER.APPROVED"
        ? typeof ressource.id === "string"
          ? ressource.id
          : null
        : supplementaire.related_ids?.order_id ?? null;
    const customId =
      typeof ressource.custom_id === "string" ? ressource.custom_id : null;

    try {
      // Facture locale seulement. Un événement d'une autre
      // application ne trouve rien ici, aucun mélange de données.
      let facture: FacturePaypalRow | undefined;
      if (orderId) {
        const { rows } = await db.query<FacturePaypalRow>(
          `SELECT * FROM factures_abonnement WHERE paypal_order_id = $1`,
          [orderId],
        );
        facture = rows[0];
      }
      if (!facture && customId) {
        const { rows } = await db.query<FacturePaypalRow>(
          `SELECT * FROM factures_abonnement WHERE id::text = $1`,
          [customId],
        );
        facture = rows[0];
      }

      const empreinte = createHash("sha256")
        .update(typeof req.rawBody === "string" ? req.rawBody : JSON.stringify(evenement), "utf8")
        .digest("hex");
      const { rows: journal } = await db.query<{ statut: string }>(
        `INSERT INTO evenements_paiement
           (church_id, fournisseur, evenement_id, facture_abonnement_id,
            statut, devise, reference_externe, payload_hash)
         VALUES ($1,'paypal',$2,$3,'recu','CAD',$4,$5)
         ON CONFLICT (fournisseur, evenement_id) DO UPDATE
           SET evenement_id = EXCLUDED.evenement_id
         RETURNING statut`,
        [
          facture?.church_id ?? null,
          evenement.id,
          facture?.id ?? null,
          orderId,
          empreinte,
        ],
      );
      if (journal[0]?.statut === "confirme") {
        return reply.send({ ok: true, deja_traite: true });
      }

      const marquer = async (statut: string) => {
        await db.query(
          `UPDATE evenements_paiement SET statut = $2, traite_at = now()
            WHERE fournisseur = 'paypal' AND evenement_id = $1`,
          [evenement.id, statut],
        );
      };

      if (!facture || !orderId) {
        await marquer("ignore");
        return reply.send({ ok: true, ignore: true });
      }
      if (
        evenement.event_type !== "CHECKOUT.ORDER.APPROVED" &&
        evenement.event_type !== "PAYMENT.CAPTURE.COMPLETED"
      ) {
        await marquer("ignore");
        return reply.send({ ok: true, ignore: true });
      }
      if (facture.prolongation_appliquee) {
        await marquer("confirme");
        return reply.send({ ok: true, deja_traite: true });
      }
      // Approbation ou capture complétée, la capture serveur et la
      // vérification du total figé décident, jamais l'événement seul.
      const resultat = await capturerEtActiver(config, facture.id, orderId);
      if (resultat === "non_conforme") {
        await marquer("a_verifier");
        return reply.send({ ok: true, a_verifier: true });
      }
      await marquer("confirme");
      return reply.send({ ok: true, statut: resultat });
    } catch (e) {
      if (e instanceof PaypalError) {
        // Rejouable, PayPal renverra la notification.
        return reply.code(500).send({
          error: "provider_error",
          message: e.message,
        });
      }
      return dbError(reply, e);
    }
  });
}
