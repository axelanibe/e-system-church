import { createHash, randomUUID } from "node:crypto";
import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { dbError, requireAuth } from "../middleware.js";
import {
  creerSetupTokenCartePaypal,
  echangerSetupTokenPaypal,
  etatConfigurationPaypal,
  genererUserIdTokenPaypal,
  lireConfigPaypal,
  listerCartesVaultPaypal,
  supprimerCarteVaultPaypal,
  PaypalError,
  type CarteVaultPaypal,
  type FetchLike,
  type PaypalConfig,
} from "../paiements_paypal.js";

/**
 * Cartes de paiement, PayPal hébergé Vault seulement.
 * Champs carte PayPal côté client. Numéro et CVC chez PayPal
 * seulement, jamais reçus ni stockés ici.
 *
 * GET    /moi/cartes-paiement              config SDK et cartes.
 * GET    /moi/cartes-paiement/config       même réponse.
 * POST   /moi/cartes-paiement/setup-token  setup token lié user.
 * POST   /moi/cartes-paiement/payment-token échange et stockage.
 * Alias application, /paypal/setup-token et /paypal/enregistrer.
 * POST   /moi/cartes-paiement/synchroniser réconciliation Vault.
 * DELETE /moi/cartes-paiement/:id          suppression Vault.
 *
 * Anciennes cartes Stripe, suppression seulement si une carte
 * existe déjà. Aucune création ni synchronisation Stripe.
 * Sans configuration PayPal, état clair, aucun faux succès.
 */

type DbQuery = Pick<Pool, "query">;

export interface CartePaiementRow {
  id: string;
  prestataire: string;
  reference_prestataire?: string;
  marque: string;
  derniers_quatre: string;
  exp_mois: number | null;
  exp_annee: number | null;
  created_at?: string;
}

const DUREE_SETUP_TOKEN_MS = 30 * 60 * 1000;

const setupTokenSchema = z.object({}).strict();
const paymentTokenSchema = z
  .object({ setup_token: z.string().min(1).max(255) })
  .strict();

export function empreinteSetupToken(setupToken: string): string {
  return createHash("sha256").update(setupToken, "utf8").digest("hex");
}

/** customer.id PayPal lié à l'utilisateur, ou null. */
export async function lireCustomerIdPaypal(
  db: DbQuery,
  userId: string,
): Promise<string | null> {
  const { rows } = await db.query<{ reference_client: string }>(
    `SELECT reference_client FROM clients_paiement_utilisateur
      WHERE user_id = $1 AND prestataire = 'paypal'`,
    [userId],
  );
  return rows[0]?.reference_client ?? null;
}

/**
 * Lie un customer.id PayPal à l'utilisateur. Faux si un autre
 * customer est déjà lié, jamais d'écrasement silencieux.
 * Conflit d'unicité si ce customer appartient à un autre user.
 */
export async function lierCustomerIdPaypal(
  db: DbQuery,
  userId: string,
  paypalCustomerId: string,
): Promise<boolean> {
  const existant = await lireCustomerIdPaypal(db, userId);
  if (existant) return existant === paypalCustomerId;
  await db.query(
    `INSERT INTO clients_paiement_utilisateur
       (user_id, prestataire, reference_client)
     VALUES ($1, 'paypal', $2)
     ON CONFLICT (user_id, prestataire) DO NOTHING`,
    [userId, paypalCustomerId],
  );
  return (await lireCustomerIdPaypal(db, userId)) === paypalCustomerId;
}

export async function listerCartesPaiement(
  db: DbQuery,
  userId: string,
): Promise<CartePaiementRow[]> {
  const { rows } = await db.query<CartePaiementRow>(
    `SELECT id, prestataire, marque, derniers_quatre,
            exp_mois, exp_annee, created_at
       FROM cartes_paiement_utilisateur
      WHERE user_id = $1 ORDER BY created_at DESC`,
    [userId],
  );
  return rows;
}

/**
 * Stocke une carte Vault, marque, quatre derniers chiffres et
 * expiration seulement. Null si vault_id ou quatre derniers
 * chiffres absents, synchronisation à refaire dans ce cas.
 */
export async function enregistrerCarteVaultPaypal(
  db: DbQuery,
  userId: string,
  carte: CarteVaultPaypal,
): Promise<CartePaiementRow | null> {
  if (!carte.vaultId || !carte.derniersQuatre) return null;
  if (carte.paypalCustomerId) {
    const lie = await lierCustomerIdPaypal(
      db,
      userId,
      carte.paypalCustomerId,
    );
    if (!lie) return null;
  }
  const { rows } = await db.query<CartePaiementRow>(
    `INSERT INTO cartes_paiement_utilisateur
       (user_id, prestataire, reference_prestataire, marque,
        derniers_quatre, exp_mois, exp_annee)
     VALUES ($1,'paypal',$2,$3,$4,$5,$6)
     ON CONFLICT (user_id, prestataire, reference_prestataire)
     DO UPDATE SET
       marque = EXCLUDED.marque,
       derniers_quatre = EXCLUDED.derniers_quatre,
       exp_mois = COALESCE(EXCLUDED.exp_mois,
                           cartes_paiement_utilisateur.exp_mois),
       exp_annee = COALESCE(EXCLUDED.exp_annee,
                            cartes_paiement_utilisateur.exp_annee)
     RETURNING id, prestataire, marque, derniers_quatre,
               exp_mois, exp_annee, created_at`,
    [
      userId,
      carte.vaultId,
      carte.marque ?? "carte",
      carte.derniersQuatre,
      carte.expMois,
      carte.expAnnee,
    ],
  );
  return rows[0] ?? null;
}

export interface OptionsRoutesCartesPaiement {
  /** Injection tests seulement. Défaut, fetch global et env réel. */
  fetchImpl?: FetchLike;
  env?: NodeJS.ProcessEnv;
}

export function registerCartesPaiementRoutes(
  app: FastifyInstance,
  db: Pool,
  options: OptionsRoutesCartesPaiement = {},
) {
  const auth = requireAuth(db);
  const fetchImpl = options.fetchImpl ?? fetch;
  const env = options.env ?? process.env;

  function configOuNull(): PaypalConfig | null {
    return lireConfigPaypal(env);
  }

  function reponseNonConfigure(reply: FastifyReply) {
    return reply.code(503).send({
      error: "paypal_non_configure",
      message: "Paiement indisponible pour le moment.",
    });
  }

  function reponseErreurPaypal(reply: FastifyReply, e: unknown): boolean {
    if (e instanceof PaypalError) {
      reply.code(502).send({ error: "provider_error", message: e.message });
      return true;
    }
    return false;
  }

  // -- Configuration SDK PayPal et cartes de l'utilisateur.
  // client_id public seulement, aucun secret. user_id_token court,
  // lié au customer.id PayPal connu, pour data-user-id-token.
  const configEtCartes = async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      const config = configOuNull();
      const etat = etatConfigurationPaypal(env);
      const items = await listerCartesPaiement(db, req.session.userId);
      let userIdToken: string | null = null;
      if (config) {
        try {
          const customerId = await lireCustomerIdPaypal(
            db,
            req.session.userId,
          );
          userIdToken = await genererUserIdTokenPaypal(
            config,
            customerId,
            fetchImpl,
          );
        } catch {
          // Le jeton utilisateur aide Vault, il ne bloque pas les
          // champs hébergés. client_id et cartes restent rendus.
          userIdToken = null;
        }
      }
      return reply.send({
        prestataire: "paypal",
        prestataire_configure: config !== null,
        client_id: config?.clientId ?? null,
        environnement: config?.environnement ?? etat.environnement,
        user_id_token: userIdToken,
        user_id_token_disponible: userIdToken !== null,
        items,
      });
    } catch (e) {
      if (reponseErreurPaypal(reply, e)) return reply;
      return dbError(reply, e);
    }
  };
  app.get("/moi/cartes-paiement", { preHandler: [auth] }, configEtCartes);
  app.get(
    "/moi/cartes-paiement/config",
    { preHandler: [auth] },
    configEtCartes,
  );

  // -- Setup token carte hébergée, lié à l'utilisateur.
  // Empreinte SHA-256 et expiration locale 30 minutes en base.
  // Token brut rendu une fois au client, jamais stocké.
  const creerSetupToken = async (req: FastifyRequest, reply: FastifyReply) => {
      const parsed = setupTokenSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Aucune donnée de carte acceptée ici.",
        });
      }
      const config = configOuNull();
      if (!config) return reponseNonConfigure(reply);
      try {
        const customerId = await lireCustomerIdPaypal(
          db,
          req.session.userId,
        );
        const cree = await creerSetupTokenCartePaypal(
          config,
          {
            paypalCustomerId: customerId,
            requestId: `setup-${randomUUID()}`,
            returnUrl: env.PAYPAL_RETURN_URL?.trim() || null,
            cancelUrl: env.PAYPAL_CANCEL_URL?.trim() || null,
          },
          fetchImpl,
        );
        if (
          cree.paypalCustomerId &&
          !(await lierCustomerIdPaypal(
            db,
            req.session.userId,
            cree.paypalCustomerId,
          ))
        ) {
          return reply.code(409).send({
            error: "customer_incoherent",
            message: "Carte non enregistrée. Réessayez.",
          });
        }
        await db.query(
          `UPDATE jetons_configuration_paypal_cartes
              SET statut = 'expire', updated_at = now()
            WHERE user_id = $1 AND statut = 'en_attente'
              AND expire_at <= now()`,
          [req.session.userId],
        );
        const expireAt = new Date(Date.now() + DUREE_SETUP_TOKEN_MS);
        await db.query(
          `INSERT INTO jetons_configuration_paypal_cartes
             (user_id, setup_token_hash, paypal_customer_id, expire_at)
           VALUES ($1,$2,$3,$4)`,
          [
            req.session.userId,
            empreinteSetupToken(cree.setupToken),
            cree.paypalCustomerId ?? customerId,
            expireAt.toISOString(),
          ],
        );
        return reply.code(201).send({
          prestataire: "paypal",
          setup_token: cree.setupToken,
          expires_at: expireAt.toISOString(),
        });
      } catch (e) {
        if (reponseErreurPaypal(reply, e)) return reply;
        return dbError(reply, e);
      }
  };
  app.post("/moi/cartes-paiement/setup-token", { preHandler: [auth] }, creerSetupToken);
  app.post(
    "/moi/cartes-paiement/paypal/setup-token",
    { preHandler: [auth] },
    creerSetupToken,
  );

  // -- Échange setup token approuvé, stockage payment token.
  // Setup token d'un autre utilisateur, expiré ou inconnu, refusé
  // avant tout appel PayPal. Renvoi après succès, même carte.
  const echangerSetupToken = async (
    req: FastifyRequest,
    reply: FastifyReply,
  ) => {
      const parsed = paymentTokenSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Carte non enregistrée. Réessayez.",
        });
      }
      const config = configOuNull();
      if (!config) return reponseNonConfigure(reply);
      const empreinte = empreinteSetupToken(parsed.data.setup_token);
      try {
        const { rows } = await db.query<{
          id: string;
          paypal_customer_id: string | null;
          statut: string;
          expire_at: string;
          carte_id: string | null;
        }>(
          `SELECT id, paypal_customer_id, statut, expire_at, carte_id
             FROM jetons_configuration_paypal_cartes
            WHERE setup_token_hash = $1 AND user_id = $2`,
          [empreinte, req.session.userId],
        );
        const intention = rows[0];
        if (!intention) {
          return reply.code(404).send({
            error: "setup_token_introuvable",
            message: "Carte non enregistrée. Réessayez.",
          });
        }
        if (intention.statut === "consomme" && intention.carte_id) {
          const items = await listerCartesPaiement(db, req.session.userId);
          return reply.send({
            carte: items.find((c) => c.id === intention.carte_id) ?? null,
            items,
            deja_enregistree: true,
          });
        }
        if (
          intention.statut !== "en_attente" ||
          new Date(intention.expire_at).getTime() <= Date.now()
        ) {
          await db.query(
            `UPDATE jetons_configuration_paypal_cartes
                SET statut = 'expire', updated_at = now()
              WHERE id = $1 AND statut = 'en_attente'`,
            [intention.id],
          );
          return reply.code(410).send({
            error: "setup_token_expire",
            message: "Délai dépassé. Recommencez l'enregistrement de la carte.",
          });
        }

        const carteVault = await echangerSetupTokenPaypal(
          config,
          parsed.data.setup_token,
          `vault-${empreinte.slice(0, 40)}`,
          fetchImpl,
        );
        if (
          intention.paypal_customer_id &&
          carteVault.paypalCustomerId &&
          intention.paypal_customer_id !== carteVault.paypalCustomerId
        ) {
          return reply.code(409).send({
            error: "customer_incoherent",
            message: "Carte non enregistrée. Réessayez.",
          });
        }
        if (!carteVault.derniersQuatre) {
          return reply.code(502).send({
            error: "provider_error",
            message: "Carte non enregistrée. Réessayez.",
          });
        }

        const client: PoolClient = await db.connect();
        try {
          await client.query("BEGIN");
          const carte = await enregistrerCarteVaultPaypal(
            client,
            req.session.userId,
            carteVault,
          );
          if (!carte) {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "customer_incoherent",
              message: "Carte non enregistrée. Réessayez.",
            });
          }
          await client.query(
            `UPDATE jetons_configuration_paypal_cartes
                SET statut = 'consomme', consomme_at = now(),
                    carte_id = $2, updated_at = now()
              WHERE id = $1`,
            [intention.id, carte.id],
          );
          await client.query("COMMIT");
          const items = await listerCartesPaiement(db, req.session.userId);
          return reply.code(201).send({ carte, items });
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally {
          client.release();
        }
      } catch (e) {
        if (reponseErreurPaypal(reply, e)) return reply;
        return dbError(reply, e);
      }
  };
  app.post(
    "/moi/cartes-paiement/payment-token",
    { preHandler: [auth] },
    echangerSetupToken,
  );
  app.post(
    "/moi/cartes-paiement/paypal/enregistrer",
    { preHandler: [auth] },
    echangerSetupToken,
  );

  // -- Réconciliation avec le Vault PayPal.
  // Cartes distantes ajoutées ou mises à jour, cartes PayPal
  // locales absentes du Vault retirées. Anciennes Stripe intactes.
  app.post(
    "/moi/cartes-paiement/synchroniser",
    { preHandler: [auth] },
    async (req, reply) => {
      const parsed = setupTokenSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Aucune donnée de carte acceptée ici.",
        });
      }
      const config = configOuNull();
      if (!config) return reponseNonConfigure(reply);
      try {
        const customerId = await lireCustomerIdPaypal(
          db,
          req.session.userId,
        );
        if (!customerId) {
          return reply.send({
            items: await listerCartesPaiement(db, req.session.userId),
            synchronise: false,
          });
        }
        const distantes = await listerCartesVaultPaypal(
          config,
          customerId,
          fetchImpl,
        );
        const client: PoolClient = await db.connect();
        try {
          await client.query("BEGIN");
          const references: string[] = [];
          for (const distante of distantes) {
            if (!distante.vaultId) continue;
            references.push(distante.vaultId);
            if (!distante.derniersQuatre) continue;
            await enregistrerCarteVaultPaypal(client, req.session.userId, {
              ...distante,
              paypalCustomerId: customerId,
            });
          }
          await client.query(
            `DELETE FROM cartes_paiement_utilisateur
              WHERE user_id = $1 AND prestataire = 'paypal'
                AND NOT (reference_prestataire = ANY($2::text[]))`,
            [req.session.userId, references],
          );
          await client.query("COMMIT");
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally {
          client.release();
        }
        return reply.send({
          items: await listerCartesPaiement(db, req.session.userId),
          synchronise: true,
        });
      } catch (e) {
        if (reponseErreurPaypal(reply, e)) return reply;
        return dbError(reply, e);
      }
    },
  );

  // -- Suppression. PayPal Vault d'abord, locale ensuite.
  // Ancienne Stripe existante, détachement Stripe seulement.
  app.delete(
    "/moi/cartes-paiement/:id",
    { preHandler: [auth] },
    async (req, reply) => {
      try {
        const { rows } = await db.query<CartePaiementRow>(
          `SELECT id, prestataire, reference_prestataire, marque,
                  derniers_quatre, exp_mois, exp_annee
             FROM cartes_paiement_utilisateur
            WHERE id = $1 AND user_id = $2`,
          [(req.params as { id: string }).id, req.session.userId],
        );
        const carte = rows[0];
        if (!carte) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Carte introuvable." });
        }
        if (carte.prestataire === "paypal") {
          const config = configOuNull();
          if (!config) return reponseNonConfigure(reply);
          await supprimerCarteVaultPaypal(
            config,
            carte.reference_prestataire!,
            fetchImpl,
          );
        } else if (carte.prestataire === "stripe") {
          const cle = env.STRIPE_SECRET_KEY?.trim();
          if (!cle) {
            return reply.code(501).send({
              error: "prestataire_non_configure",
              message: "Indisponible pour le moment.",
            });
          }
          const reponse = await fetchImpl(
            `https://api.stripe.com/v1/payment_methods/${encodeURIComponent(carte.reference_prestataire!)}/detach`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${cle}`,
                "Content-Type": "application/x-www-form-urlencoded",
              },
              body: "",
              signal: AbortSignal.timeout(15_000),
            },
          );
          const corps = (await reponse.json().catch(() => ({}))) as {
            error?: { message?: string; code?: string };
          };
          const dejaDetachee =
            reponse.status === 404 ||
            corps.error?.code === "resource_missing";
          if (!reponse.ok && !dejaDetachee) {
            return reply.code(502).send({
              error: "provider_error",
              message: "Carte non supprimée. Réessayez.",
            });
          }
        } else {
          return reply.code(409).send({
            error: "prestataire_inconnu",
            message: "Carte non supprimée. Réessayez.",
          });
        }
        await db.query(
          `DELETE FROM cartes_paiement_utilisateur
            WHERE id = $1 AND user_id = $2`,
          [carte.id, req.session.userId],
        );
        return reply.send({ supprimee: true });
      } catch (e) {
        if (reponseErreurPaypal(reply, e)) return reply;
        return dbError(reply, e);
      }
    },
  );
}
