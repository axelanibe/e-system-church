import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { LECTURE_SEULE_SQL } from "../lecture_seule.js";
import {
  lireReglages,
  tarifsDepuisReglages,
} from "../reglages_plateforme.js";

/**
 * Tranche P3 — Mon abonnement : abonnement annuel de l'église mère
 * (migration 021), 200 000 FCFA par an, couvrant l'église mère et
 * toutes ses annexes. Durées 1, 3 et 10 ans, avec remise dégressive.
 * Essai gratuit 30 jours, rappels avant l'expiration, puis 30 jours
 * de grâce avant la lecture seule.
 *
 * Aucun moyen de paiement ici : il n'est pas décidé. Les codes promo
 * sont réservés au lancement, avec une date de fin ; la validation
 * seule est exposée, aucune interface admin de création des codes
 * pour l'instant (point ouvert).
 *
 * Une annexe n'a pas son propre abonnement : elle est couverte par
 * celui de son église mère (premier ancêtre).
 */

// Tarifs, essai et grâce : Réglages Plateforme (migration 068),
// lus en base à chaque requête, repli sur les valeurs validées
// par Axel le 12 novembre 2026 si la table ou la ligne manque.

const codePromoSchema = z.object({
  code: z.string().min(1).max(50),
  duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
});

/** Église mère racine d'une église, elle-même si elle est la mère. */
export async function racineMereAbonnement(db: Pool, churchId: string) {
  const { rows } = await db.query(
    `WITH RECURSIVE ancetres AS (
       SELECT id, parent_church_id, name, code FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.parent_church_id, c.name, c.code
         FROM churches c JOIN ancetres a ON c.id = a.parent_church_id
     )
     SELECT id, name, code FROM ancetres
      WHERE parent_church_id IS NULL LIMIT 1`,
    [churchId],
  );
  return rows[0] as { id: string; name: string; code: string } | undefined;
}

export interface PromoValidee {
  code: string;
  type_reduction: string;
  valeur: number;
  total_avant: number;
  total_apres: number;
}

/**
 * Valide un code promo pour une durée, prix lu dans les réglages
 * Plateforme. Null si code inconnu, inactif ou hors dates.
 * Lecture seule, aucune utilisation consommée ici.
 */
export async function validerCodePromoAbonnement(
  db: Pool,
  code: string,
  dureeAnnees: number,
): Promise<PromoValidee | null> {
  const { rows } = await db.query(
    `SELECT code, type_reduction, valeur FROM codes_promo
      WHERE upper(code) = $1 AND actif = true
        AND (date_debut IS NULL OR date_debut <= CURRENT_DATE)
        AND date_fin IS NOT NULL AND date_fin >= CURRENT_DATE
        AND (utilisations_max IS NULL OR utilisations < utilisations_max)`,
    [code.trim().toUpperCase()],
  );
  if (rows.length === 0) return null;
  const promo = rows[0] as {
    code: string;
    type_reduction: string;
    valeur: number;
  };
  const reglages = await lireReglages(db);
  const totalAvant = tarifsDepuisReglages(reglages)[dureeAnnees];
  const totalApres =
    promo.type_reduction === "pourcentage"
      ? Math.round(totalAvant * (1 - Math.min(100, promo.valeur) / 100))
      : Math.max(0, totalAvant - promo.valeur);
  return {
    code: promo.code,
    type_reduction: promo.type_reduction,
    valeur: promo.valeur,
    total_avant: totalAvant,
    total_apres: totalApres,
  };
}

export interface FactureAbonnementVerrouillee {
  id: string;
  church_id: string;
  duree_annees: number;
  montant_fcfa: number;
  prolongation_appliquee: boolean;
}

/**
 * Applique un paiement vérifié sur une facture déjà verrouillée
 * FOR UPDATE dans la transaction de l'appelant. Prolongation une
 * seule fois, idempotente. Même effet pour confirmation Plateforme
 * et capture PayPal vérifiée. Retourne la facture mise à jour.
 */
export async function appliquerPaiementFacture(
  client: PoolClient,
  facture: FactureAbonnementVerrouillee,
  moyenPaiement: string,
  montantRecuCad: number | null,
  paypalCaptureId?: string | null,
) {
  if (facture.prolongation_appliquee) {
    return { dejaAppliquee: true, facture: null };
  }
  const { rows: aboRows } = await client.query(
    `INSERT INTO abonnements (church_id, plan, duree_annees, montant_fcfa, statut, date_debut, date_expiration)
     VALUES ($1,'annuel',$2,$3,'actif',CURRENT_DATE,
             CURRENT_DATE + ($2 * INTERVAL '1 year'))
     ON CONFLICT (church_id) DO UPDATE SET
       statut = 'actif',
       duree_annees = EXCLUDED.duree_annees,
       montant_fcfa = EXCLUDED.montant_fcfa,
       date_debut = COALESCE(abonnements.date_debut, CURRENT_DATE),
       date_expiration =
         GREATEST(COALESCE(abonnements.date_expiration, CURRENT_DATE), CURRENT_DATE)
         + ($2 * INTERVAL '1 year'),
       updated_at = now()
     RETURNING date_expiration`,
    [facture.church_id, facture.duree_annees, facture.montant_fcfa],
  );
  const { rows: maj } = await client.query(
    `UPDATE factures_abonnement SET statut = 'payee', payee_at = now(),
            moyen_paiement = $2, montant_recu_cad = $3,
            prolongation_appliquee = true, date_expiration_apres = $4,
            paypal_capture_id = COALESCE($5, paypal_capture_id)
      WHERE id = $1
     RETURNING id, numero, statut, moyen_paiement, montant_recu_cad,
               prolongation_appliquee, date_expiration_apres`,
    [
      facture.id,
      moyenPaiement,
      montantRecuCad,
      aboRows[0].date_expiration,
      paypalCaptureId ?? null,
    ],
  );
  return { dejaAppliquee: false, facture: maj[0] };
}

export function registerAbonnementsRoutes(app: FastifyInstance, db: Pool) {
  // -- Mon abonnement (admin de l'église) : l'abonnement de mon église
  //    mère, ou la couverture par la mère si je suis une annexe. Sans
  //    ligne en base, l'application est vierge : statut Actif, plan
  //    annuel, expiration à compléter, comme dans la projection.
  app.get(
    "/moi/abonnement",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows: racines } = await db.query(
          `WITH RECURSIVE ancetres AS (
             SELECT id, parent_church_id, name FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id, c.parent_church_id, c.name
               FROM churches c
               JOIN ancetres a ON c.id = a.parent_church_id
           )
           SELECT id, name FROM ancetres
            WHERE parent_church_id IS NULL LIMIT 1`,
          [req.session.churchId],
        );
        if (racines.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église introuvable.",
          });
        }
        const mere = racines[0] as { id: string; name: string };
        const estAnnexe = mere.id !== req.session.churchId;
        const reglages = await lireReglages(db);
        const tarifs = tarifsDepuisReglages(reglages);
        const { rows } = await db.query(
          `SELECT plan, duree_annees, montant_fcfa, statut,
                  date_debut, date_expiration,
                  ${LECTURE_SEULE_SQL} AS lecture_seule
             FROM abonnements WHERE church_id = $2`,
          [String(reglages.grace_jours), mere.id],
        );
        const ligne = rows[0] as
          | {
              plan: string;
              duree_annees: number;
              montant_fcfa: number;
              statut: string;
              date_debut: string | null;
              date_expiration: string | null;
              lecture_seule: boolean;
            }
          | undefined;
        return reply.send({
          est_annexe: estAnnexe,
          eglise_mere_nom: mere.name,
          tarifs_fcfa: tarifs,
          abonnement: ligne
            ? {
                plan: ligne.plan,
                duree_annees: ligne.duree_annees,
                montant_fcfa: ligne.montant_fcfa,
                statut: ligne.statut,
                date_debut: ligne.date_debut,
                date_expiration: ligne.date_expiration,
                essai_jours: reglages.essai_jours,
                grace_jours: reglages.grace_jours,
                lecture_seule: ligne.lecture_seule,
              }
            : {
                plan: "annuel",
                duree_annees: 1,
                montant_fcfa: tarifs[1],
                statut: "actif",
                date_debut: null,
                date_expiration: null,
                essai_jours: reglages.essai_jours,
                grace_jours: reglages.grace_jours,
                lecture_seule: false,
              },
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Validation d'un code promo (admin de l'église) : le code seul
  //    est vérifié, avec la durée choisie, sans rien créer ni payer.
  //    La réduction dépend du code. Codes inconnus, inactifs ou hors
  //    dates : refusés.
  app.post(
    "/moi/abonnement/code-promo",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = codePromoSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Code promo ou durée invalide.",
        });
      }
      const { code, duree_annees } = parsed.data;
      try {
        const promo = await validerCodePromoAbonnement(db, code, duree_annees);
        if (!promo) {
          return reply.code(404).send({
            error: "code_invalide",
            message: "Code promo invalide.",
          });
        }
        return reply.send({ valide: true, ...promo });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
  app.get("/moi/abonnement/factures",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, numero, montant_fcfa, devise, montant_devise, taux_change, taux_date, taux_source, moyen_paiement, montant_recu_cad, duree_annees, statut, code_promo, created_at
             FROM factures_abonnement WHERE church_id = $1
            ORDER BY created_at DESC`, [req.session.churchId]);
        return reply.send({ items: rows });
      } catch (e) { return dbError(reply, e); }
    });

  // -- Offrir l'abonnement à son église mère, fidèle annexe.
  //    Devise verrouillée au pays de l'église donatrice, lue
  //    serveur, jamais choisie librement par le client.
  //    Création du reçu donateur en attente seulement.
  //    Activation et prolongation après paiement vérifié,
  //    confirmation Plateforme, aucun faux succès.
  const offreSchema = z.object({
    duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
    montant_devise: z.number().positive().optional(),
    taux_change: z.number().positive().optional(),
    taux_date: z.string().max(80).optional(),
    taux_source: z.string().max(80).optional(),
  });

  const racineMere = (churchId: string) => racineMereAbonnement(db, churchId);

  app.get("/moi/abonnement/offrir-mere",
    { preHandler: [requireAuth(db), requireRole("membre", "admin_eglise", "tresorier", "responsable_culte")] },
    async (req, reply) => {
      try {
        const mere = await racineMere(req.session.churchId);
        if (!mere) return reply.code(404).send({ error: "not_found", message: "Église mère introuvable." });
        const { rows: donatrice } = await db.query(
          `SELECT name, pays, devise FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        const { rows: abo } = await db.query(
          `SELECT statut, date_expiration FROM abonnements WHERE church_id = $1`,
          [mere.id],
        );
        const reglages = await lireReglages(db);
        return reply.send({
          est_annexe: mere.id !== req.session.churchId,
          eglise_mere_nom: mere.name,
          eglise_mere_code: mere.code,
          eglise_donatrice_nom: donatrice[0]?.name ?? null,
          pays: donatrice[0]?.pays ?? null,
          devise: donatrice[0]?.devise ?? "FCFA",
          statut_mere: abo[0]?.statut ?? null,
          date_expiration_mere: abo[0]?.date_expiration ?? null,
          tarifs_fcfa: tarifsDepuisReglages(reglages),
        });
      } catch (e) { return dbError(reply, e); }
    });

  app.post("/moi/abonnement/offrir-mere",
    { preHandler: [requireAuth(db), requireRole("membre", "admin_eglise", "tresorier", "responsable_culte")] },
    async (req, reply) => {
      const parsed = offreSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Durée ou taux invalide." });
      }
      try {
        const mere = await racineMere(req.session.churchId);
        if (!mere) return reply.code(404).send({ error: "not_found", message: "Église mère introuvable." });
        if (mere.id === req.session.churchId) {
          return reply.code(400).send({ error: "pas_annexe", message: "Votre église est déjà l'église mère." });
        }
        const { rows: donatrice } = await db.query(
          `SELECT pays, devise FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        const devise = (donatrice[0]?.devise as string | undefined) ?? "FCFA";
        const reglages = await lireReglages(db);
        const montantFcfa =
          tarifsDepuisReglages(reglages)[parsed.data.duree_annees];
        const estFcfa = devise.toUpperCase() === "FCFA";
        if (!estFcfa) {
          const { montant_devise, taux_change, taux_source } = parsed.data;
          if (!montant_devise || !taux_change || !taux_source) {
            return reply.code(400).send({ error: "taux_absent", message: "Taux du jour indisponible, aucun taux inventé." });
          }
          const attendu = Math.round(montantFcfa * taux_change * 100) / 100;
          if (Math.abs(attendu - montant_devise) > 0.02) {
            return reply.code(400).send({ error: "montant_incoherent", message: "Montant converti incohérent avec le taux figé." });
          }
        }
        const { rows: user } = await db.query(
          `SELECT full_name FROM users WHERE id = $1`,
          [req.session.userId],
        );
        const numero = `DON-${new Date().getFullYear()}-${Math.random().toString(36).slice(2, 8).toUpperCase()}`;
        const { rows } = await db.query(
          `INSERT INTO factures_abonnement
             (church_id, numero, montant_fcfa, duree_annees, statut,
              devise, montant_devise, taux_change, taux_date, taux_source,
              donateur_user_id, donateur_nom, eglise_donatrice_id)
           VALUES ($1,$2,$3,$4,'en_attente',$5,$6,$7,$8,$9,$10,$11,$12)
           RETURNING id, numero, montant_fcfa, devise, montant_devise,
                     taux_change, taux_date, taux_source, duree_annees,
                     statut, donateur_nom, created_at`,
          [mere.id, numero, montantFcfa, parsed.data.duree_annees, devise,
           estFcfa ? montantFcfa : parsed.data.montant_devise,
           estFcfa ? 1 : parsed.data.taux_change,
           parsed.data.taux_date ?? null, parsed.data.taux_source ?? null,
           req.session.userId, user[0]?.full_name ?? null, req.session.churchId],
        );
        return reply.code(201).send({
          recu_donateur: rows[0],
          eglise_mere_nom: mere.name,
          activation: "en_attente_paiement_verifie",
        });
      } catch (e) { return dbError(reply, e); }
    });

  // -- Confirmation paiement vérifié, Plateforme seulement.
  //    Prolongation une seule fois, idempotente. PayPal, montant
  //    réellement reçu en CAD stocké, jamais deviné.
  const confirmationSchema = z.object({
    moyen_paiement: z.string().min(1).max(40),
    montant_recu_cad: z.number().positive().optional(),
  });
  app.post("/plateforme/factures/:id/confirmer-paiement",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const parsed = confirmationSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Moyen de paiement invalide." });
      }
      if (parsed.data.moyen_paiement.toLowerCase().includes("paypal") && !parsed.data.montant_recu_cad) {
        return reply.code(400).send({ error: "recu_cad_absent", message: "Montant reçu CAD requis pour PayPal." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query(
          `SELECT * FROM factures_abonnement WHERE id = $1 FOR UPDATE`,
          [(req.params as { id: string }).id],
        );
        const facture = rows[0];
        if (!facture) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Facture introuvable." });
        }
        const resultat = await appliquerPaiementFacture(
          client,
          facture,
          parsed.data.moyen_paiement,
          parsed.data.montant_recu_cad ?? null,
        );
        if (resultat.dejaAppliquee) {
          await client.query("COMMIT");
          return reply.send({ deja_appliquee: true, facture });
        }
        await client.query("COMMIT");
        return reply.send({ deja_appliquee: false, facture: resultat.facture });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally { client.release(); }
    });

  // -- Annulation église mère, confirmation fin de période.
  //    Accès gardé jusqu'à date_expiration. Grâce 30 jours.
  //    Ensuite lecture seule, données gardées, jamais effacées.
  const annulationSchema = z.object({
    confirmation: z.literal(true),
    motif: z.string().max(500).optional(),
  });
  app.post("/moi/abonnement/annuler",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = annulationSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "confirmation_requise", message: "Confirmation requise." });
      }
      try {
        const mere = await racineMere(req.session.churchId);
        if (!mere || mere.id !== req.session.churchId) {
          return reply.code(403).send({ error: "mere_seulement", message: "Seule l'église mère peut annuler son abonnement." });
        }
        const reglages = await lireReglages(db);
        const { rows } = await db.query(
          `UPDATE abonnements SET statut = 'annule',
                  annulation_demandee_at = now(),
                  annulation_motif = $2, updated_at = now()
            WHERE church_id = $1
           RETURNING statut, date_expiration, annulation_demandee_at`,
          [mere.id, parsed.data.motif ?? null],
        );
        if (!rows[0]) {
          return reply.code(404).send({ error: "not_found", message: "Abonnement introuvable." });
        }
        const fin = rows[0].date_expiration as string | null;
        return reply.send({
          statut: "annule",
          acces_jusqu_au: fin,
          grace_jours: reglages.grace_jours,
          lecture_seule_apres_grace: true,
          donnees_gardees: true,
        });
      } catch (e) { return dbError(reply, e); }
    });

  // -- Support problème abonnement, fil gardé dans l'application.
  //    La réponse Plateforme revient dans le même fil.
  const supportSchema = z.object({
    sujet: z.string().trim().min(3).max(120),
    message: z.string().trim().min(5).max(2000),
  });

  app.get("/moi/abonnement/support",
    { preHandler: [requireAuth(db), requireRole("admin_eglise", "membre", "tresorier", "responsable_culte")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT id, sujet, message, statut, reponse, repondu_at, created_at
             FROM demandes_support_abonnement
            WHERE church_id = $1
            ORDER BY created_at DESC LIMIT 100`,
          [req.session.churchId]);
        return reply.send({ items: rows });
      } catch (e) { return dbError(reply, e); }
    });
  app.post("/moi/abonnement/support",
    { preHandler: [requireAuth(db), requireRole("admin_eglise", "membre", "tresorier", "responsable_culte")] },
    async (req, reply) => {
      const parsed = supportSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Sujet et message requis." });
      }
      try {
        const { rows } = await db.query(
          `INSERT INTO demandes_support_abonnement
             (church_id, user_id, sujet, message)
           VALUES ($1,$2,$3,$4)
           RETURNING id, sujet, statut, created_at`,
          [req.session.churchId, req.session.userId,
           parsed.data.sujet, parsed.data.message],
        );
        return reply.code(201).send({ demande: rows[0] });
      } catch (e) { return dbError(reply, e); }
    });
}
