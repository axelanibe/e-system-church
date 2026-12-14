import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { dbError, requireAuth } from "../middleware.js";

/**
 * Carte de crédit enregistrée chez le prestataire sécurisé.
 * Stripe Checkout hébergé, mode setup. Le numéro et le CVC sont
 * saisis chez Stripe seulement. Application et serveur ne les
 * reçoivent jamais, ne les stockent jamais.
 * Serveur garde marque, quatre derniers chiffres, expiration et
 * référence prestataire. Suppression détache chez Stripe.
 * Sans STRIPE_SECRET_KEY, état clair 501, aucun faux succès.
 */
function cleStripe(): string | null {
  const cle = process.env.STRIPE_SECRET_KEY?.trim();
  return cle ? cle : null;
}

async function stripe(
  chemin: string,
  options: { methode?: string; corps?: Record<string, string> } = {},
): Promise<Record<string, any>> {
  const cle = cleStripe();
  if (!cle) throw new Error("stripe_non_configure");
  const reponse = await fetch(`https://api.stripe.com/v1${chemin}`, {
    method: options.methode ?? "GET",
    headers: {
      Authorization: `Bearer ${cle}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: options.corps
      ? new URLSearchParams(options.corps).toString()
      : undefined,
  });
  const data = (await reponse.json()) as Record<string, any>;
  if (!reponse.ok) {
    throw new Error(data?.error?.message ?? "stripe_erreur");
  }
  return data;
}

export function registerCartesPaiementRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);

  async function clientStripe(userId: string): Promise<string> {
    const { rows } = await db.query(
      `SELECT reference_client FROM clients_paiement_utilisateur
        WHERE user_id = $1 AND prestataire = 'stripe'`,
      [userId],
    );
    if (rows[0]) return rows[0].reference_client as string;
    const { rows: user } = await db.query(
      `SELECT email, full_name FROM users WHERE id = $1`,
      [userId],
    );
    const customer = await stripe("/customers", {
      methode: "POST",
      corps: {
        ...(user[0]?.email ? { email: user[0].email } : {}),
        ...(user[0]?.full_name ? { name: user[0].full_name } : {}),
        "metadata[user_id]": userId,
      },
    });
    await db.query(
      `INSERT INTO clients_paiement_utilisateur
         (user_id, prestataire, reference_client)
       VALUES ($1, 'stripe', $2)
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, customer.id],
    );
    return customer.id as string;
  }

  app.get("/moi/cartes-paiement", { preHandler: [auth] }, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT id, prestataire, marque, derniers_quatre,
                exp_mois, exp_annee, created_at
           FROM cartes_paiement_utilisateur
          WHERE user_id = $1 ORDER BY created_at DESC`,
        [req.session.userId],
      );
      return reply.send({
        prestataire_configure: cleStripe() != null,
        items: rows,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Page hébergée Stripe, saisie carte chez le prestataire seul.
  app.post(
    "/moi/cartes-paiement/ajouter",
    { preHandler: [auth] },
    async (req, reply) => {
      if (!cleStripe()) {
        return reply.code(501).send({
          error: "prestataire_non_configure",
          message:
            "Prestataire carte non configuré. Aucune carte ne peut être enregistrée pour le moment.",
        });
      }
      try {
        const customer = await clientStripe(req.session.userId);
        const base =
          process.env.APP_PUBLIC_URL?.trim() ||
          "https://www.connexionprophetique.com";
        const session = await stripe("/checkout/sessions", {
          methode: "POST",
          corps: {
            mode: "setup",
            customer,
            "payment_method_types[0]": "card",
            success_url: `${base}/?carte_enregistree=1`,
            cancel_url: `${base}/?carte_enregistree=0`,
          },
        });
        return reply.send({
          prestataire: "stripe",
          url_prestataire: session.url,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // Après retour de la page Stripe, relire les cartes chez le
  // prestataire. Ne stocker que marque, quatre derniers, expiration.
  app.post(
    "/moi/cartes-paiement/synchroniser",
    { preHandler: [auth] },
    async (req, reply) => {
      if (!cleStripe()) {
        return reply.code(501).send({
          error: "prestataire_non_configure",
          message: "Prestataire carte non configuré.",
        });
      }
      try {
        const customer = await clientStripe(req.session.userId);
        const liste = await stripe(
          `/customers/${customer}/payment_methods?type=card`,
        );
        const cartes = (liste.data ?? []) as Array<Record<string, any>>;
        for (const pm of cartes) {
          const carte = pm.card ?? {};
          if (!/^[0-9]{4}$/.test(String(carte.last4 ?? ""))) continue;
          await db.query(
            `INSERT INTO cartes_paiement_utilisateur
               (user_id, prestataire, reference_prestataire, marque,
                derniers_quatre, exp_mois, exp_annee)
             VALUES ($1,'stripe',$2,$3,$4,$5,$6)
             ON CONFLICT (user_id, reference_prestataire) DO UPDATE SET
               marque = EXCLUDED.marque,
               derniers_quatre = EXCLUDED.derniers_quatre,
               exp_mois = EXCLUDED.exp_mois,
               exp_annee = EXCLUDED.exp_annee`,
            [
              req.session.userId,
              pm.id,
              String(carte.brand ?? "carte"),
              String(carte.last4),
              Number(carte.exp_month),
              Number(carte.exp_year),
            ],
          );
        }
        const { rows } = await db.query(
          `SELECT id, prestataire, marque, derniers_quatre,
                  exp_mois, exp_annee, created_at
             FROM cartes_paiement_utilisateur
            WHERE user_id = $1 ORDER BY created_at DESC`,
          [req.session.userId],
        );
        return reply.send({ items: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.delete(
    "/moi/cartes-paiement/:id",
    { preHandler: [auth] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, reference_prestataire
             FROM cartes_paiement_utilisateur
            WHERE id = $1 AND user_id = $2`,
          [(req.params as { id: string }).id, req.session.userId],
        );
        if (!rows[0]) {
          return reply
            .code(404)
            .send({ error: "not_found", message: "Carte introuvable." });
        }
        if (!cleStripe()) {
          return reply.code(501).send({
            error: "prestataire_non_configure",
            message:
              "Prestataire non configuré, suppression chez le prestataire impossible pour le moment.",
          });
        }
        await stripe(
          `/payment_methods/${rows[0].reference_prestataire}/detach`,
          { methode: "POST", corps: {} },
        );
        await db.query(
          `DELETE FROM cartes_paiement_utilisateur
            WHERE id = $1 AND user_id = $2`,
          [rows[0].id, req.session.userId],
        );
        return reply.send({ supprimee: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
