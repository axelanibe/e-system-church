import { createHash, createHmac, timingSafeEqual } from "node:crypto";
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
import {
  montantConvertiFige,
  tauxCadDuJour,
  tauxConversionDuJour,
  totalCadFige,
} from "../taux_change_serveur.js";
import { lirePlanAbonnement, prixPlanDuree, type CodePlanAbonnement } from "../grille_abonnement.js";
import {
  appliquerPaiementFacture,
  lireRecuDonateur,
  normaliserCodePromo,
  racineMereAbonnement,
  refusCodePromoAbonnement,
  refusFacturationOrganisation,
  validerCodePromoAbonnement,
} from "./abonnements.js";
import { prochaineReferenceAutomatique } from "../references_automatiques.js";
import {
  annulerPackLieFacture,
  champsPackFacture,
  choixPackGo,
  creerPackLieFacture,
  prixPackAnnuel,
  resoudreLignePack,
  LIGNE_PACK_VIDE,
  type ChoixPackGo,
  type LignePackGo,
} from "../pack_go.js";
import {
  enregistrerCarteVaultPaypal,
  lierCustomerIdPaypal,
  lireCustomerIdPaypal,
} from "./cartes_paiement.js";

/**
 * PayPal, abonnement église mère, e-System Church seulement.
 * Architecture partagée avec CONNEXION PROPHÉTIQUE, données
 * séparées, voir docs/adr-paiement-partage-paypal.md.
 *
 * POST /moi/abonnement/paypal/apercu    admin église mère.
 *   FCFA et CAD figés avant la feuille, avant Payer.
 * POST /moi/abonnement/paypal/commande  admin église mère.
 *   Corps, durée, code promo, enregistrer_carte, carte_id.
 *   Aucun montant client, aucune donnée de carte.
 *   Prix FCFA des réglages Plateforme, taux CAD du jour source
 *   nommée, total CAD figé sur la facture avant la commande.
 * POST /moi/abonnement/paypal/capture   admin église mère.
 *   Capture serveur après approbation PayPal, vérification du
 *   montant contre le total figé, activation une seule fois.
 *   Carte Vault stockée seulement si consentement figé.
 * POST /moi/abonnement/offrir-mere/paypal/apercu
 *   Fidèle mère vers sa propre église, fidèle ou admin
 *   tutelle vers la racine. FCFA et CAD figés avant Payer.
 * POST /moi/abonnement/offrir-mere/paypal/commande
 *   Facture donateur de l'aperçu, CAD réel figé serveur.
 * POST /moi/abonnement/offrir-mere/paypal/capture   donateur seul.
 * POST /enseignements-audio/packs/paypal/apercu, commande, capture.
 *   Prix grille existant seulement, FCFA et CAD figés avant Payer,
 *   capture vérifiée puis pack actif 12 mois.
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

const apercuSchema = z.object({
  duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
  plan_code: z.enum(["mission","base","croissance","grande","reseau","sur_mesure"]).default("base"),
  code_promo: z.string().min(1).max(50).optional(),
  pack_taille_go: z
    .union([z.literal(5), z.literal(10), z.literal(25)])
    .nullable()
    .optional(),
  pack_duree_annees: z
    .union([z.literal(1), z.literal(3), z.literal(10)])
    .nullable()
    .optional(),
});

const commandeSchema = apercuSchema.extend({
  facture_id: z.string().uuid().optional(),
  apercu_token: z.string().min(20).max(4000).optional(),
  enregistrer_carte: z.boolean().optional(),
  carte_id: z.string().uuid().optional(),
});

const offrirApercuSchema = apercuSchema.omit({ code_promo: true });
const offrirCommandeSchema = commandeSchema.omit({ code_promo: true });

const packApercuSchema = z.object({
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

function dureePackAutonome(corps: {
  duree_annees?: number | null;
  pack_duree_annees?: number | null;
}): number | "incoherent" {
  const a = corps.duree_annees ?? null;
  const b = corps.pack_duree_annees ?? null;
  if (a !== null && b !== null && a !== b) return "incoherent";
  return a ?? b ?? 1;
}

const packCommandeSchema = packApercuSchema.extend({
  pack_id: z.string().uuid().optional(),
  enregistrer_carte: z.boolean().optional(),
  carte_id: z.string().uuid().optional(),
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
  plan_code?: string | null;
  statut: string;
  devise: string | null;
  montant_devise: string | number | null;
  prolongation_appliquee: boolean;
  paypal_order_id: string | null;
  donateur_user_id?: string | null;
  donateur_nom?: string | null;
  eglise_donatrice_id?: string | null;
  code_promo?: string | null;
  montant_abonnement_fcfa?: number | string | null;
  montant_pack_fcfa?: number | string | null;
  pack_taille_go?: number | null;
  pack_duree_annees?: number | null;
  pack_prix_annuel?: string | number | null;
  pack_devise?: string | null;
  pack_pays?: string | null;
  taux_change?: string | number | null;
  taux_date?: string | null;
  taux_source?: string | null;
  created_at?: string;
}

interface PackPaypalRow {
  id: string;
  church_id: string;
  taille_go: number;
  statut: string;
  origine: string;
  prix_montant: string | number | null;
  prix_devise: string | null;
  pays: string | null;
  taux_change: string | number | null;
  total_fige_montant: string | number | null;
  total_fige_devise: string | null;
  montant_fcfa: string | number | null;
  montant_cad: string | number | null;
  montant_recu_cad?: string | number | null;
  taux_date?: string | null;
  taux_source?: string | null;
  paypal_order_id: string | null;
  paypal_capture_id?: string | null;
  duree_annees?: number | null;
  date_expiration?: string | null;
  created_at?: string;
}

interface ChoixCartePaypal {
  enregistrerCarte: boolean;
  carteId: string | null;
  vaultId: string | null;
  paypalCustomerId: string | null;
}

interface ResultatCapturePaypal {
  statut: "active" | "deja_active" | "non_conforme" | "introuvable";
  carteId: string | null;
  enregistrementCarte:
    | "enregistree"
    | "en_attente"
    | "non_demandee"
    | "echouee";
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
   * Choix carte figé à la commande. carte_id doit appartenir au
   * payeur et être une carte PayPal Vault. enregistrer_carte et
   * carte_id ensemble, choix incohérent refusé par l'appelant.
   */
  async function resoudreChoixCarte(
    userId: string,
    enregistrerCarte: boolean | undefined,
    carteId: string | undefined,
  ): Promise<ChoixCartePaypal | "incoherent" | "introuvable"> {
    if (enregistrerCarte && carteId) return "incoherent";
    const paypalCustomerId = await lireCustomerIdPaypal(db, userId);
    if (!carteId) {
      return {
        enregistrerCarte: enregistrerCarte === true,
        carteId: null,
        vaultId: null,
        paypalCustomerId,
      };
    }
    const { rows } = await db.query<{ reference_prestataire: string }>(
      `SELECT reference_prestataire FROM cartes_paiement_utilisateur
        WHERE id = $1 AND user_id = $2 AND prestataire = 'paypal'`,
      [carteId, userId],
    );
    if (!rows[0]) return "introuvable";
    return {
      enregistrerCarte: false,
      carteId,
      vaultId: rows[0].reference_prestataire,
      paypalCustomerId,
    };
  }

  function signatureChoix(choix: ChoixCartePaypal): string {
    if (choix.enregistrerCarte) return "vault";
    return choix.carteId ?? "nouvelle";
  }

  async function intentionFacture(factureId: string) {
    const { rows } = await db.query<{
      user_id: string;
      enregistrer_carte: boolean;
      carte_id: string | null;
      paypal_order_id: string | null;
    }>(
      `SELECT user_id, enregistrer_carte, carte_id, paypal_order_id
         FROM intentions_vault_paypal
        WHERE facture_abonnement_id = $1`,
      [factureId],
    );
    return rows[0] ?? null;
  }

  async function intentionPack(packId: string) {
    const { rows } = await db.query<{
      user_id: string;
      enregistrer_carte: boolean;
      carte_id: string | null;
      paypal_order_id: string | null;
    }>(
      `SELECT user_id, enregistrer_carte, carte_id, paypal_order_id
         FROM intentions_vault_paypal
        WHERE pack_espace_id = $1`,
      [packId],
    );
    return rows[0] ?? null;
  }

  function memeChoix(
    intention: {
      user_id: string;
      enregistrer_carte: boolean;
      carte_id: string | null;
    } | null,
    userId: string,
    choix: ChoixCartePaypal,
  ): boolean {
    return Boolean(
      intention &&
        intention.user_id === userId &&
        intention.enregistrer_carte === choix.enregistrerCarte &&
        (intention.carte_id ?? null) === choix.carteId,
    );
  }

  /**
   * Intention Vault puis commande PayPal pour une facture déjà
   * créée, total CAD déjà figé. Échec PayPal, facture annulée.
   */
  async function creerCommandePourFacture(
    config: PaypalConfig,
    facture: { id: string; numero: string },
    userId: string,
    choix: ChoixCartePaypal,
    montantCad: string,
    description: string,
    options: { annulerSiEchec?: boolean; orderExistant?: string | null } = {},
  ) {
    if (options.orderExistant) {
      const intention = await intentionFacture(facture.id);
      if (memeChoix(intention, userId, choix)) {
        return {
          orderId: options.orderExistant,
          statut: "CREATED",
          approveUrl: null,
        };
      }
    }
    await db.query(
      `INSERT INTO intentions_vault_paypal
         (facture_abonnement_id, user_id, enregistrer_carte, carte_id)
       VALUES ($1,$2,$3,$4)
       ON CONFLICT (facture_abonnement_id) DO UPDATE
         SET user_id = EXCLUDED.user_id,
             enregistrer_carte = EXCLUDED.enregistrer_carte,
             carte_id = EXCLUDED.carte_id,
             updated_at = now()`,
      [facture.id, userId, choix.enregistrerCarte, choix.carteId],
    );
    let commande;
    try {
      commande = await creerCommandePaypal(
        config,
        {
          montantCad,
          referenceFacture: facture.id,
          numeroFacture: facture.numero,
          description,
          returnUrl: env.PAYPAL_RETURN_URL?.trim() || null,
          cancelUrl: env.PAYPAL_CANCEL_URL?.trim() || null,
          enregistrerCarte: choix.enregistrerCarte,
          vaultId: choix.vaultId,
          paypalCustomerId: choix.paypalCustomerId,
          requestId: `${facture.id}-${signatureChoix(choix)}`,
        },
        fetchImpl,
      );
    } catch (e) {
      if (options.annulerSiEchec !== false) {
        await db
          .query(
            `UPDATE factures_abonnement SET statut = 'annulee'
              WHERE id = $1 AND statut = 'en_attente'`,
            [facture.id],
          )
          .catch(() => undefined);
        await annulerPackLieFacture(db, facture.id).catch(() => undefined);
      }
      throw e;
    }
    await db.query(
      `UPDATE factures_abonnement SET paypal_order_id = $2 WHERE id = $1`,
      [facture.id, commande.orderId],
    );
    await db.query(
      `UPDATE intentions_vault_paypal
          SET paypal_order_id = $2, updated_at = now()
        WHERE facture_abonnement_id = $1`,
      [facture.id, commande.orderId],
    );
    return commande;
  }

  /**
   * Capture puis activation, chemin commun capture client et
   * webhook. La facture est relue verrouillée après la capture,
   * prolongation une seule fois. Carte Vault stockée dans la
   * même transaction seulement si l'intention figée demande
   * l'enregistrement. Échec de stockage carte, savepoint annulé,
   * activation payée jamais bloquée par la carte.
   */
  async function capturerEtActiver(
    config: PaypalConfig,
    factureId: string,
    orderId: string,
  ): Promise<ResultatCapturePaypal> {
    const { rows: avant } = await db.query<FacturePaypalRow>(
      `SELECT * FROM factures_abonnement WHERE id = $1`,
      [factureId],
    );
    if (!avant[0]) {
      return { statut: "introuvable", carteId: null, enregistrementCarte: "non_demandee" };
    }
    if (avant[0].statut === "annulee") {
      return { statut: "non_conforme", carteId: null, enregistrementCarte: "non_demandee" };
    }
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
        return {
          statut: "introuvable",
          carteId: null,
          enregistrementCarte: "non_demandee",
        };
      }
      const { conforme, montantRecuCad } = captureConforme(facture, capture);
      if (!conforme) {
        await client.query("ROLLBACK");
        return {
          statut: "non_conforme",
          carteId: null,
          enregistrementCarte: "non_demandee",
        };
      }
      const dejaActive = facture.prolongation_appliquee;
      if (!dejaActive) {
        await appliquerPaiementFacture(
          client,
          facture,
          "paypal",
          montantRecuCad,
          capture.captureId,
        );
      }

      let carteId: string | null = null;
      let enregistrementCarte: ResultatCapturePaypal["enregistrementCarte"] =
        "non_demandee";
      const { rows: intentions } = await client.query<{
        user_id: string;
        enregistrer_carte: boolean;
        carte_id: string | null;
      }>(
        `SELECT user_id, enregistrer_carte, carte_id
           FROM intentions_vault_paypal
          WHERE facture_abonnement_id = $1`,
        [facture.id],
      );
      const intention = intentions[0];
      if (intention?.carte_id) carteId = intention.carte_id;
      if (intention?.enregistrer_carte) {
        enregistrementCarte = "en_attente";
        await client.query("SAVEPOINT avant_vault_paypal");
        try {
          const vault = capture.carteVault;
          if (vault?.paypalCustomerId) {
            const lie = await lierCustomerIdPaypal(
              client,
              intention.user_id,
              vault.paypalCustomerId,
            );
            if (!lie) throw new Error("customer_incoherent");
          }
          if (vault?.vaultId && vault.derniersQuatre) {
            const carte = await enregistrerCarteVaultPaypal(
              client,
              intention.user_id,
              vault,
            );
            if (!carte) throw new Error("carte_vault_incomplete");
            carteId = carte.id;
            enregistrementCarte = "enregistree";
          }
          await client.query("RELEASE SAVEPOINT avant_vault_paypal");
        } catch {
          await client
            .query("ROLLBACK TO SAVEPOINT avant_vault_paypal")
            .catch(() => undefined);
          await client
            .query("RELEASE SAVEPOINT avant_vault_paypal")
            .catch(() => undefined);
          enregistrementCarte = "echouee";
        }
      }

      await client.query("COMMIT");
      if (!dejaActive) {
        await auditLog(db, {
          churchId: facture.church_id,
          userId: null,
          action: "abonnement.paypal.confirme",
          details: { facture_id: facture.id, numero: facture.numero },
        }).catch(() => undefined);
      }
      return {
        statut: dejaActive ? "deja_active" : "active",
        carteId,
        enregistrementCarte,
      };
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  async function creerCommandePourPack(
    config: PaypalConfig,
    pack: PackPaypalRow,
    userId: string,
    choix: ChoixCartePaypal,
  ) {
    const montantCad = Number(pack.montant_cad).toFixed(2);
    if (pack.paypal_order_id) {
      const intention = await intentionPack(pack.id);
      if (memeChoix(intention, userId, choix)) {
        return {
          orderId: pack.paypal_order_id,
          statut: "CREATED",
          approveUrl: null,
        };
      }
    }
    await db.query(
      `INSERT INTO intentions_vault_paypal
         (pack_espace_id, user_id, enregistrer_carte, carte_id)
       VALUES ($1,$2,$3,$4)
       ON CONFLICT (pack_espace_id) WHERE pack_espace_id IS NOT NULL
       DO UPDATE
         SET user_id = EXCLUDED.user_id,
             enregistrer_carte = EXCLUDED.enregistrer_carte,
             carte_id = EXCLUDED.carte_id,
             updated_at = now()`,
      [pack.id, userId, choix.enregistrerCarte, choix.carteId],
    );
    const commande = await creerCommandePaypal(
      config,
      {
        montantCad,
        referenceFacture: pack.id,
        numeroFacture: `PACK-${pack.taille_go}GO`,
        description: `Pack espace e-System Church, ${pack.taille_go} Go`,
        returnUrl: env.PAYPAL_RETURN_URL?.trim() || null,
        cancelUrl: env.PAYPAL_CANCEL_URL?.trim() || null,
        enregistrerCarte: choix.enregistrerCarte,
        vaultId: choix.vaultId,
        paypalCustomerId: choix.paypalCustomerId,
        requestId: `${pack.id}-${signatureChoix(choix)}`,
      },
      fetchImpl,
    );
    await db.query(
      `UPDATE enseignements_audio_packs
          SET paypal_order_id = $2
        WHERE id = $1`,
      [pack.id, commande.orderId],
    );
    await db.query(
      `UPDATE intentions_vault_paypal
          SET paypal_order_id = $2, updated_at = now()
        WHERE pack_espace_id = $1`,
      [pack.id, commande.orderId],
    );
    return commande;
  }

  async function capturerEtActiverPack(
    config: PaypalConfig,
    packId: string,
    orderId: string,
  ): Promise<ResultatCapturePaypal> {
    const capture = await capturerCommandePaypal(config, orderId, fetchImpl);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query<PackPaypalRow>(
        `SELECT * FROM enseignements_audio_packs WHERE id = $1 FOR UPDATE`,
        [packId],
      );
      const pack = rows[0];
      if (!pack) {
        await client.query("ROLLBACK");
        return {
          statut: "introuvable",
          carteId: null,
          enregistrementCarte: "non_demandee",
        };
      }
      const { conforme, montantRecuCad } = captureConforme(
        { montant_devise: pack.montant_cad },
        capture,
      );
      if (!conforme) {
        await client.query("ROLLBACK");
        return {
          statut: "non_conforme",
          carteId: null,
          enregistrementCarte: "non_demandee",
        };
      }
      const dejaActif = pack.statut === "actif";
      if (!dejaActif) {
        if (pack.statut !== "en_attente_paiement") {
          await client.query("ROLLBACK");
          return {
            statut: "non_conforme",
            carteId: null,
            enregistrementCarte: "non_demandee",
          };
        }
        await client.query(
          `UPDATE enseignements_audio_packs
              SET statut = 'actif', moyen_paiement = 'paypal',
                  montant_recu_cad = $2, paypal_capture_id = $3,
                  total_fige_montant = montant_cad,
                  total_fige_devise = 'CAD', paye_le = now(),
                  date_debut = CURRENT_DATE,
                  date_expiration = CURRENT_DATE + (COALESCE(duree_annees, 1) * INTERVAL '1 year')
            WHERE id = $1 AND statut = 'en_attente_paiement'`,
          [pack.id, montantRecuCad, capture.captureId],
        );
      }

      let carteId: string | null = null;
      let enregistrementCarte: ResultatCapturePaypal["enregistrementCarte"] =
        "non_demandee";
      const { rows: intentions } = await client.query<{
        user_id: string;
        enregistrer_carte: boolean;
        carte_id: string | null;
      }>(
        `SELECT user_id, enregistrer_carte, carte_id
           FROM intentions_vault_paypal
          WHERE pack_espace_id = $1`,
        [pack.id],
      );
      const intention = intentions[0];
      if (intention?.carte_id) carteId = intention.carte_id;
      if (intention?.enregistrer_carte) {
        enregistrementCarte = "en_attente";
        await client.query("SAVEPOINT avant_vault_paypal_pack");
        try {
          const vault = capture.carteVault;
          if (vault?.paypalCustomerId) {
            const lie = await lierCustomerIdPaypal(
              client,
              intention.user_id,
              vault.paypalCustomerId,
            );
            if (!lie) throw new Error("customer_incoherent");
          }
          if (vault?.vaultId && vault.derniersQuatre) {
            const carte = await enregistrerCarteVaultPaypal(
              client,
              intention.user_id,
              vault,
            );
            if (!carte) throw new Error("carte_vault_incomplete");
            carteId = carte.id;
            enregistrementCarte = "enregistree";
          }
          await client.query("RELEASE SAVEPOINT avant_vault_paypal_pack");
        } catch {
          await client
            .query("ROLLBACK TO SAVEPOINT avant_vault_paypal_pack")
            .catch(() => undefined);
          await client
            .query("RELEASE SAVEPOINT avant_vault_paypal_pack")
            .catch(() => undefined);
          enregistrementCarte = "echouee";
        }
      }

      await client.query("COMMIT");
      if (!dejaActif) {
        await auditLog(db, {
          churchId: pack.church_id,
          userId: null,
          action: "enseignement_audio.pack_paypal_confirme",
          details: { pack_id: pack.id, taille_go: pack.taille_go },
        }).catch(() => undefined);
      }
      return {
        statut: dejaActif ? "deja_active" : "active",
        carteId,
        enregistrementCarte,
      };
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
  }

  interface ApercuFacture {
    facture: FacturePaypalRow;
    montantFcfa: number;
    montantCad: string;
    taux: number;
    tauxDate: string | null;
    tauxSource: string | null;
  }

  /**
   * Facture de commande, jamais d'aperçu. Ligne abonnement
   * après promo, ligne pack ajoutée ensuite, total en
   * montant_fcfa. Pack pending lié créé dans la même
   * transaction, reprise pending seulement à plan, durée,
   * promo et pack identiques.
   */
  async function apercuFacture(params: {
    churchId: string;
    dureeAnnees: number;
    planCode?: CodePlanAbonnement;
    montantFcfa: number;
    montantAbonnementFcfa?: number;
    lignePack?: LignePackGo;
    codePromo: string | null;
    numeroPrefixe: string;
    donateurUserId?: string | null;
    donateurNom?: string | null;
    egliseDonatriceId?: string | null;
    reutiliser?: boolean;
    figes?: { montantCad: string; taux: number; tauxDate: string | null; tauxSource: string | null };
  }): Promise<ApercuFacture | null> {
    params = {
      ...params,
      codePromo: params.codePromo ? normaliserCodePromo(params.codePromo) : null,
    };
    const lignePack = params.lignePack ?? LIGNE_PACK_VIDE;
    const montantAbonnementFcfa =
      params.montantAbonnementFcfa ??
      params.montantFcfa - lignePack.montant_pack_fcfa;
    const { rows: recentes } = params.reutiliser === false
      ? { rows: [] as FacturePaypalRow[] }
      : await db.query<FacturePaypalRow>(
      `SELECT * FROM factures_abonnement
        WHERE church_id = $1 AND duree_annees = $2
          AND montant_fcfa = $3 AND statut = 'en_attente'
          AND devise = 'CAD' AND moyen_paiement = 'paypal'
          AND code_promo IS NOT DISTINCT FROM $4
          AND donateur_user_id IS NOT DISTINCT FROM $5
          AND eglise_donatrice_id IS NOT DISTINCT FROM $6
          AND COALESCE(plan_code, 'base') = $7
          AND pack_taille_go IS NOT DISTINCT FROM $8
          AND pack_duree_annees IS NOT DISTINCT FROM $9
          AND COALESCE(montant_pack_fcfa, 0) = $10
          AND created_at >= now() - INTERVAL '30 minutes'
        ORDER BY created_at DESC LIMIT 1`,
      [
        params.churchId,
        params.dureeAnnees,
        params.montantFcfa,
        params.codePromo,
        params.donateurUserId ?? null,
        params.egliseDonatriceId ?? null,
        params.planCode ?? "base",
        lignePack.pack_taille_go,
        lignePack.pack_duree_annees,
        lignePack.montant_pack_fcfa,
      ],
    );
    const recente = recentes[0];
    if (recente?.montant_devise !== null && recente?.montant_devise !== undefined) {
      await creerPackLieFacture(db, recente.id, params.churchId, lignePack);
      return {
        facture: recente,
        montantFcfa: Number(recente.montant_fcfa),
        montantCad: Number(recente.montant_devise).toFixed(2),
        taux: Number(recente.taux_change ?? 0),
        tauxDate: recente.taux_date ?? null,
        tauxSource: recente.taux_source ?? null,
      };
    }
    const taux = params.figes
      ? { taux: params.figes.taux, dateTaux: params.figes.tauxDate, source: params.figes.tauxSource }
      : await tauxCadDuJour(
          fetchImpl,
          env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
        );
    if (!taux) return null;
    const montantCad = params.figes?.montantCad ?? totalCadFige(params.montantFcfa, taux.taux);
    const numero = await prochaineReferenceAutomatique(
      db, params.churchId, `facture_${params.numeroPrefixe.toLowerCase()}`,
      params.numeroPrefixe, "factures_abonnement", "numero", new Date().getFullYear(), true,
    );
    const client = await db.connect();
    let rows: FacturePaypalRow[];
    try {
      await client.query("BEGIN");
      ({ rows } = await client.query<FacturePaypalRow>(
        `INSERT INTO factures_abonnement
           (church_id, numero, montant_fcfa, duree_annees, plan_code, statut,
            code_promo, devise, montant_devise, taux_change,
            taux_date, taux_source, moyen_paiement,
            donateur_user_id, donateur_nom, eglise_donatrice_id,
            montant_abonnement_fcfa, montant_pack_fcfa,
            pack_taille_go, pack_duree_annees, pack_prix_annuel,
            pack_devise, pack_pays)
         VALUES ($1,$2,$3,$4,$13,'en_attente',$5,'CAD',$6,$7,$8,$9,'paypal',
                 $10,$11,$12,$14,$15,$16,$17,$18,$19,$20)
         RETURNING *`,
        [
          params.churchId,
          numero,
          params.montantFcfa,
          params.dureeAnnees,
          params.codePromo,
          montantCad,
          taux.taux,
          taux.dateTaux,
          taux.source,
          params.donateurUserId ?? null,
          params.donateurNom ?? null,
          params.egliseDonatriceId ?? null,
          params.planCode ?? "base",
          montantAbonnementFcfa,
          lignePack.montant_pack_fcfa,
          lignePack.pack_taille_go,
          lignePack.pack_duree_annees,
          lignePack.pack_prix_annuel,
          lignePack.pack_devise,
          lignePack.pack_pays,
        ],
      ));
      await creerPackLieFacture(client, rows[0].id, params.churchId, lignePack);
      await client.query("COMMIT");
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      throw e;
    } finally {
      client.release();
    }
    return {
      facture: rows[0],
      montantFcfa: params.montantFcfa,
      montantCad,
      taux: taux.taux,
      tauxDate: taux.dateTaux,
      tauxSource: taux.source,
    };
  }

  function reponseApercuFacture(apercu: ApercuFacture) {
    return {
      facture_id: apercu.facture.id,
      numero: apercu.facture.numero,
      duree_annees: apercu.facture.duree_annees,
      plan_code: apercu.facture.plan_code ?? "base",
      ...champsPackFacture(
        apercu.facture as unknown as Record<string, unknown>,
      ),
      montant_fcfa: apercu.montantFcfa,
      devise: "CAD",
      montant_cad: Number(apercu.montantCad),
      taux_change: apercu.taux,
      taux_date: apercu.tauxDate,
      taux_source: apercu.tauxSource,
      statut: apercu.facture.statut,
    };
  }

  /**
   * Choix pack d'une requête, résolu contre la grille mère.
   * Erreur prête à répondre, prix à configurer ou taux absent.
   */
  async function lignePackDepuisChoix(
    mereId: string,
    corps: {
      pack_taille_go?: number | null;
      pack_duree_annees?: number | null;
    },
  ): Promise<
    | { ligne: LignePackGo; choix: ChoixPackGo | null }
    | { statutHttp: number; error: string; message: string }
  > {
    const choix = choixPackGo(corps);
    if (choix === "incoherent") {
      return {
        statutHttp: 400,
        error: "invalid_input",
        message: "Pack incomplet, taille et durée requises ensemble.",
      };
    }
    const resultat = await resoudreLignePack(
      db,
      mereId,
      choix,
      fetchImpl,
      env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
    );
    if ("erreur" in resultat) {
      return resultat.erreur === "prix_a_configurer"
        ? {
            statutHttp: 409,
            error: "prix_a_configurer",
            message: "Prix à configurer par la plateforme.",
          }
        : {
            statutHttp: 503,
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          };
    }
    return { ligne: resultat.ligne, choix };
  }

  function packFactureConforme(
    facture: FacturePaypalRow,
    corps: {
      pack_taille_go?: number | null;
      pack_duree_annees?: number | null;
    },
  ): boolean {
    const choix = choixPackGo(corps);
    if (choix === "incoherent") return false;
    return (
      (facture.pack_taille_go ?? null) === (choix?.taille_go ?? null) &&
      (facture.pack_duree_annees ?? null) === (choix?.duree_annees ?? null)
    );
  }

  // Aperçu signé sans facture ni pack. Payer ouvre la carte
  // avant toute demande en attente. Facture et pack pending
  // naissent à la commande, total de l'aperçu gardé.
  interface ApercuSigne {
    church_id: string;
    donateur_user_id: string | null;
    eglise_donatrice_id: string | null;
    duree_annees: number;
    plan_code: string;
    code_promo: string | null;
    montant_fcfa: number;
    montant_abonnement_fcfa?: number;
    montant_pack_fcfa?: number;
    pack_taille_go?: number | null;
    pack_duree_annees?: number | null;
    pack_prix_annuel?: number | null;
    pack_devise?: string | null;
    pack_pays?: string | null;
    montant_cad: string;
    taux_change: number;
    taux_date: string | null;
    taux_source: string | null;
    exp: number;
  }
  function secretApercu(): string {
    return env.JWT_SECRET?.trim() || env.PAYMENT_SECRETS_KEY?.trim() || "apercu-e-system";
  }
  function signerApercu(payload: ApercuSigne): string {
    const corps = Buffer.from(JSON.stringify(payload)).toString("base64url");
    const signature = createHmac("sha256", secretApercu()).update(corps).digest("base64url");
    return `${corps}.${signature}`;
  }
  function verifierApercu(token: string | undefined): ApercuSigne | null {
    if (!token) return null;
    const [corps, signature] = token.split(".");
    if (!corps || !signature) return null;
    const attendue = createHmac("sha256", secretApercu()).update(corps).digest("base64url");
    const a = Buffer.from(signature);
    const b = Buffer.from(attendue);
    if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
    try {
      const payload = JSON.parse(Buffer.from(corps, "base64url").toString()) as ApercuSigne;
      if (!payload.exp || payload.exp < Date.now()) return null;
      return payload;
    } catch {
      return null;
    }
  }
  async function quoteSigne(params: {
    churchId: string;
    donateurUserId?: string | null;
    egliseDonatriceId?: string | null;
    dureeAnnees: number;
    planCode: string;
    codePromo: string | null;
    montantFcfa: number;
    montantAbonnementFcfa?: number;
    lignePack?: LignePackGo;
  }) {
    const taux = await tauxCadDuJour(
      fetchImpl,
      env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
    );
    if (!taux) return null;
    const lignePack = params.lignePack ?? LIGNE_PACK_VIDE;
    const payload: ApercuSigne = {
      church_id: params.churchId,
      donateur_user_id: params.donateurUserId ?? null,
      eglise_donatrice_id: params.egliseDonatriceId ?? null,
      duree_annees: params.dureeAnnees,
      plan_code: params.planCode,
      code_promo: params.codePromo ? normaliserCodePromo(params.codePromo) : null,
      montant_fcfa: params.montantFcfa,
      montant_abonnement_fcfa:
        params.montantAbonnementFcfa ??
        params.montantFcfa - lignePack.montant_pack_fcfa,
      montant_pack_fcfa: lignePack.montant_pack_fcfa,
      pack_taille_go: lignePack.pack_taille_go,
      pack_duree_annees: lignePack.pack_duree_annees,
      pack_prix_annuel: lignePack.pack_prix_annuel,
      pack_devise: lignePack.pack_devise,
      pack_pays: lignePack.pack_pays,
      montant_cad: totalCadFige(params.montantFcfa, taux.taux),
      taux_change: taux.taux,
      taux_date: taux.dateTaux,
      taux_source: taux.source,
      exp: Date.now() + 30 * 60 * 1000,
    };
    return {
      facture_id: null,
      apercu_token: signerApercu(payload),
      duree_annees: payload.duree_annees,
      plan_code: payload.plan_code,
      montant_abonnement_fcfa: payload.montant_abonnement_fcfa,
      montant_pack_fcfa: payload.montant_pack_fcfa,
      montant_fcfa: payload.montant_fcfa,
      pack_taille_go: payload.pack_taille_go ?? null,
      pack_duree_annees: payload.pack_duree_annees ?? null,
      pack_prix_annuel: payload.pack_prix_annuel ?? null,
      pack_devise: payload.pack_devise ?? null,
      pack_pays: payload.pack_pays ?? null,
      devise: "CAD",
      montant_cad: Number(payload.montant_cad),
      taux_change: payload.taux_change,
      taux_date: payload.taux_date,
      taux_source: payload.taux_source,
      statut: "apercu",
    };
  }
  function figesDepuisToken(
    token: string | undefined,
    attendu: {
      churchId: string;
      donateurUserId: string | null;
      egliseDonatriceId: string | null;
      dureeAnnees: number;
      planCode: string;
      codePromo: string | null;
      packTailleGo?: number | null;
      packDureeAnnees?: number | null;
    },
  ) {
    const payload = verifierApercu(token);
    if (
      !payload ||
      payload.church_id !== attendu.churchId ||
      payload.donateur_user_id !== attendu.donateurUserId ||
      payload.eglise_donatrice_id !== attendu.egliseDonatriceId ||
      payload.duree_annees !== attendu.dureeAnnees ||
      payload.plan_code !== attendu.planCode ||
      (payload.code_promo ? normaliserCodePromo(payload.code_promo) : null) !==
        (attendu.codePromo ? normaliserCodePromo(attendu.codePromo) : null) ||
      (payload.pack_taille_go ?? null) !== (attendu.packTailleGo ?? null) ||
      (payload.pack_duree_annees ?? null) !== (attendu.packDureeAnnees ?? null)
    ) {
      return null;
    }
    return {
      montantFcfa: payload.montant_fcfa,
      montantAbonnementFcfa:
        payload.montant_abonnement_fcfa ??
        payload.montant_fcfa - (payload.montant_pack_fcfa ?? 0),
      lignePack: {
        pack_taille_go: payload.pack_taille_go ?? null,
        pack_duree_annees: payload.pack_duree_annees ?? null,
        pack_prix_annuel: payload.pack_prix_annuel ?? null,
        pack_devise: payload.pack_devise ?? null,
        pack_pays: payload.pack_pays ?? null,
        montant_pack_fcfa: payload.montant_pack_fcfa ?? 0,
      } as LignePackGo,
      figes: {
        montantCad: payload.montant_cad,
        taux: payload.taux_change,
        tauxDate: payload.taux_date,
        tauxSource: payload.taux_source,
      },
    };
  }

  async function prixPackGrille(churchId: string, tailleGo: number) {
    const mere = await racineMereAbonnement(db, churchId);
    if (!mere) return { mere: null, prix: null };
    const prix = await prixPackAnnuel(db, mere.id, tailleGo);
    return { mere, prix };
  }

  async function apercuPack(params: {
    churchId: string;
    tailleGo: number;
    prixMontant: number;
    prixDevise: string;
    pays: string;
    dureeAnnees?: number;
    reutiliser?: boolean;
  }): Promise<PackPaypalRow | null> {
    const { rows: recents } = params.reutiliser === false
      ? { rows: [] as PackPaypalRow[] }
      : await db.query<PackPaypalRow>(
      `SELECT * FROM enseignements_audio_packs
        WHERE church_id = $1 AND taille_go = $2
          AND statut = 'en_attente_paiement' AND origine = 'paiement'
          AND prix_montant = $3 AND prix_devise = $4
          AND COALESCE(duree_annees, 1) = $5
          AND facture_abonnement_id IS NULL
          AND montant_fcfa IS NOT NULL AND montant_cad IS NOT NULL
          AND created_at >= now() - INTERVAL '30 minutes'
        ORDER BY created_at DESC LIMIT 1`,
      [
        params.churchId,
        params.tailleGo,
        params.prixMontant,
        params.prixDevise,
        params.dureeAnnees ?? 1,
      ],
    );
    if (recents[0]) return recents[0];

    const baseUrl = env.TAUX_CHANGE_BASE_URL?.trim() || undefined;
    const devise = params.prixDevise.trim().toUpperCase();
    const estFcfa = devise === "FCFA" || devise === "XOF" || devise === "XAF";
    const tauxCad = await tauxConversionDuJour(
      devise,
      "CAD",
      fetchImpl,
      baseUrl,
    );
    const tauxFcfa = estFcfa
      ? null
      : await tauxConversionDuJour(devise, "XOF", fetchImpl, baseUrl);
    if (!tauxCad || (!estFcfa && !tauxFcfa)) return null;
    // Prix grille annuel, total selon la durée propre du pack.
    const totalDevise = params.prixMontant * (params.dureeAnnees ?? 1);
    const montantCad = montantConvertiFige(totalDevise, tauxCad.taux);
    const montantFcfa = estFcfa
      ? totalDevise.toFixed(2)
      : montantConvertiFige(totalDevise, tauxFcfa!.taux);
    if (Number(montantCad) <= 0 || Number(montantFcfa) <= 0) return null;
    const { rows } = await db.query<PackPaypalRow>(
      `INSERT INTO enseignements_audio_packs
         (church_id, taille_go, statut, origine, prix_montant,
          prix_devise, pays, taux_change, total_fige_montant,
          total_fige_devise, montant_fcfa, montant_cad,
          taux_date, taux_source, moyen_paiement, duree_annees)
       VALUES ($1,$2,'en_attente_paiement','paiement',$3,$4,$5,$6,$7,
               'CAD',$8,$7,$9,$10,'paypal',$11)
       RETURNING *`,
      [
        params.churchId,
        params.tailleGo,
        params.prixMontant,
        params.prixDevise,
        params.pays,
        tauxCad.taux,
        montantCad,
        montantFcfa,
        tauxCad.dateTaux,
        tauxCad.source,
        params.dureeAnnees ?? 1,
      ],
    );
    return rows[0] ?? null;
  }

  function reponseApercuPack(pack: PackPaypalRow) {
    return {
      pack_id: pack.id,
      taille_go: pack.taille_go,
      duree_annees: pack.duree_annees ?? 1,
      pack_duree_annees: pack.duree_annees ?? 1,
      statut: pack.statut,
      prix_montant:
        pack.prix_montant === null ? null : Number(pack.prix_montant),
      prix_devise: pack.prix_devise,
      montant_fcfa:
        pack.montant_fcfa === null ? null : Number(pack.montant_fcfa),
      devise: "CAD",
      montant_cad:
        pack.montant_cad === null ? null : Number(pack.montant_cad),
      taux_change:
        pack.taux_change === null ? null : Number(pack.taux_change),
      taux_date: pack.taux_date ?? null,
      taux_source: pack.taux_source ?? null,
    };
  }

  // -- Configuration, noms et booléens seulement, super_admin.
  app.get(
    "/plateforme/paypal/configuration",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      return reply.send(etatConfigurationPaypal(env));
    },
  );

  // -- Aperçu abonnement, FCFA et CAD figés avant la feuille.
  app.post(
    "/moi/abonnement/paypal/apercu",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = apercuSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Durée invalide.",
        });
      }
      if (!configOuNull()) {
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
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
        const refusOrganisation = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refusOrganisation) {
          return reply.code(409).send(refusOrganisation);
        }
        let montantAbonnementFcfa: number;
        let codePromoApplique: string | null = null;
        if (parsed.data.code_promo) {
          const promo = await validerCodePromoAbonnement(
            db,
            parsed.data.code_promo,
            parsed.data.duree_annees,
            parsed.data.plan_code,
            mere.id,
          );
          if (!promo) {
            return reply.code(404).send(await refusCodePromoAbonnement(
              db, parsed.data.code_promo, parsed.data.plan_code, mere.id));
          }
          // Promo sur l'abonnement seulement, pack ajouté après.
          montantAbonnementFcfa = promo.total_apres;
          codePromoApplique = promo.code;
        } else {
          montantAbonnementFcfa = prixPlanDuree(await lirePlanAbonnement(db, parsed.data.plan_code), parsed.data.duree_annees);
        }
        const resultatPack = await lignePackDepuisChoix(mere.id, parsed.data);
        if (!("ligne" in resultatPack)) {
          return reply.code(resultatPack.statutHttp).send({
            error: resultatPack.error,
            message: resultatPack.message,
          });
        }
        const montantFcfa =
          montantAbonnementFcfa + resultatPack.ligne.montant_pack_fcfa;
        if (montantAbonnementFcfa < 0 || montantFcfa <= 0) {
          return reply.code(400).send({
            error: "montant_invalide",
            message: "Montant invalide.",
          });
        }
        const quote = await quoteSigne({
          churchId: mere.id,
          dureeAnnees: parsed.data.duree_annees,
          planCode: parsed.data.plan_code,
          montantFcfa,
          montantAbonnementFcfa,
          lignePack: resultatPack.ligne,
          codePromo: codePromoApplique ? normaliserCodePromo(codePromoApplique) : null,
        });
        if (!quote) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        return reply.code(201).send(quote);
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
        const refusOrganisation = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refusOrganisation) {
          return reply.code(409).send(refusOrganisation);
        }
        const { duree_annees, code_promo } = parsed.data;
        const choix = await resoudreChoixCarte(
          req.session.userId,
          parsed.data.enregistrer_carte,
          parsed.data.carte_id,
        );
        if (choix === "incoherent") {
          return reply.code(400).send({
            error: "choix_carte_incoherent",
            message: "Choisissez enregistrer ou une carte existante.",
          });
        }
        if (choix === "introuvable") {
          return reply.code(404).send({
            error: "carte_introuvable",
            message: "Carte introuvable pour votre compte.",
          });
        }
        let apercu: ApercuFacture | null;
        if (parsed.data.apercu_token) {
          const signe = figesDepuisToken(parsed.data.apercu_token, {
            churchId: mere.id,
            donateurUserId: null,
            egliseDonatriceId: null,
            dureeAnnees: duree_annees,
            planCode: parsed.data.plan_code,
            codePromo: code_promo ? normaliserCodePromo(code_promo) : null,
            packTailleGo: parsed.data.pack_taille_go ?? null,
            packDureeAnnees: parsed.data.pack_duree_annees ?? null,
          });
          if (!signe) {
            return reply.code(409).send({
              error: "apercu_invalide",
              message: "Total à recalculer. Fermez puis rouvrez le paiement.",
            });
          }
          apercu = await apercuFacture({
            churchId: mere.id,
            dureeAnnees: duree_annees,
            planCode: parsed.data.plan_code,
            montantFcfa: signe.montantFcfa,
            montantAbonnementFcfa: signe.montantAbonnementFcfa,
            lignePack: signe.lignePack,
            codePromo: code_promo ? normaliserCodePromo(code_promo) : null,
            numeroPrefixe: "ABO",
            reutiliser: false,
            figes: signe.figes,
          });
        } else if (parsed.data.facture_id) {
          const { rows } = await db.query<FacturePaypalRow>(
            `SELECT * FROM factures_abonnement
              WHERE id = $1 AND church_id = $2`,
            [parsed.data.facture_id, mere.id],
          );
          const facture = rows[0];
          const promoOk =
            (facture?.code_promo ? normaliserCodePromo(facture.code_promo) : null) ===
            (code_promo ? normaliserCodePromo(code_promo) : null);
          if (
            !facture ||
            facture.duree_annees !== duree_annees ||
            (facture.plan_code ?? "base") !== parsed.data.plan_code ||
            facture.donateur_user_id ||
            facture.statut !== "en_attente" ||
            facture.devise !== "CAD" ||
            facture.montant_devise === null ||
            !promoOk ||
            !packFactureConforme(facture, parsed.data)
          ) {
            return reply.code(409).send({
              error: "apercu_invalide",
              message: "Total à recalculer. Fermez puis rouvrez le paiement.",
            });
          }
          apercu = {
            facture,
            montantFcfa: Number(facture.montant_fcfa),
            montantCad: Number(facture.montant_devise).toFixed(2),
            taux: Number(facture.taux_change ?? 0),
            tauxDate: facture.taux_date ?? null,
            tauxSource: facture.taux_source ?? null,
          };
        } else {
          let montantAbonnementFcfa: number;
          let codePromoApplique: string | null = null;
          if (code_promo) {
            const promo = await validerCodePromoAbonnement(
              db,
              code_promo,
              duree_annees,
              parsed.data.plan_code,
              mere.id,
            );
            if (!promo) {
              return reply.code(404).send(await refusCodePromoAbonnement(
                db, code_promo, parsed.data.plan_code, mere.id));
            }
            montantAbonnementFcfa = promo.total_apres;
            codePromoApplique = promo.code;
          } else {
            montantAbonnementFcfa = prixPlanDuree(await lirePlanAbonnement(db, parsed.data.plan_code), duree_annees);
          }
          const resultatPack = await lignePackDepuisChoix(mere.id, parsed.data);
          if (!("ligne" in resultatPack)) {
            return reply.code(resultatPack.statutHttp).send({
              error: resultatPack.error,
              message: resultatPack.message,
            });
          }
          const montantFcfa =
            montantAbonnementFcfa + resultatPack.ligne.montant_pack_fcfa;
          if (montantAbonnementFcfa < 0 || montantFcfa <= 0) {
            return reply.code(400).send({
              error: "montant_invalide",
              message: "Montant invalide.",
            });
          }
          apercu = await apercuFacture({
            churchId: mere.id,
            dureeAnnees: duree_annees,
            planCode: parsed.data.plan_code,
            montantFcfa,
            montantAbonnementFcfa,
            lignePack: resultatPack.ligne,
            codePromo: codePromoApplique,
            numeroPrefixe: "ABO",
            reutiliser: false,
          });
        }
        if (!apercu) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        const facture = apercu.facture;
        const commande = await creerCommandePourFacture(
          config,
          facture,
          req.session.userId,
          choix,
          apercu.montantCad,
          `Abonnement e-System Church, ${duree_annees} an${duree_annees > 1 ? "s" : ""}`,
          {
            annulerSiEchec: false,
            orderExistant: facture.paypal_order_id,
          },
        );
        return reply.code(201).send({
          ...reponseApercuFacture(apercu),
          order_id: commande.orderId,
          approve_url: commande.approveUrl,
          environnement: config.environnement,
          enregistrer_carte: choix.enregistrerCarte,
          carte_id: choix.carteId,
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
        const resultat = await capturerEtActiver(
          config,
          facture.id,
          parsed.data.order_id,
        );
        if (resultat.statut === "non_conforme") {
          return reply.code(409).send({
            error: "capture_non_conforme",
            message: "Paiement non confirmé, aucun abonnement activé.",
          });
        }
        return reply.send({
          statut: resultat.statut,
          numero: facture.numero,
          carte_id: resultat.carteId,
          enregistrement_carte: resultat.enregistrementCarte,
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

  // -- Offrir l'abonnement, PayPal CAD réel.
  // Fidèle mère, propre église. Fidèle ou admin tutelle,
  // mère racine. Aperçu figé avant la feuille carte, même
  // facture reprise à la commande. Aucun montant client.
  const rolesOffrir = [
    "membre",
    "admin_eglise",
    "tresorier",
    "responsable_culte",
  ] as const;

  async function apercuOffrir(
    churchId: string,
    userId: string,
    dureeAnnees: number,
    planCode: CodePlanAbonnement = "base",
    lignePack: LignePackGo = LIGNE_PACK_VIDE,
  ) {
    const mere = await racineMereAbonnement(db, churchId);
    if (!mere) return { mere: null, apercu: null, montantInvalide: false };
    const montantAbonnementFcfa = prixPlanDuree(await lirePlanAbonnement(db, planCode), dureeAnnees);
    const montantFcfa = montantAbonnementFcfa + lignePack.montant_pack_fcfa;
    if (montantAbonnementFcfa < 0 || montantFcfa <= 0) {
      return { mere, apercu: null, montantInvalide: true };
    }
    const { rows: user } = await db.query<{ full_name: string | null }>(
      `SELECT full_name FROM users WHERE id = $1`,
      [userId],
    );
    const apercu = await apercuFacture({
      churchId: mere.id,
      dureeAnnees,
      planCode,
      montantFcfa,
      montantAbonnementFcfa,
      lignePack,
      codePromo: null,
      numeroPrefixe: "DON",
      donateurUserId: userId,
      donateurNom: user[0]?.full_name ?? null,
      egliseDonatriceId: churchId,
    });
    return { mere, apercu, montantInvalide: false };
  }

  app.post(
    "/moi/abonnement/offrir-mere/paypal/apercu",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
    async (req, reply) => {
      const parsed = offrirApercuSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Durée invalide.",
        });
      }
      if (!configOuNull()) {
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
        });
      }
      try {
        const mere = await racineMereAbonnement(db, req.session.churchId);
        const refusOrganisation = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refusOrganisation) {
          return reply.code(409).send(refusOrganisation);
        }
        const montantAbonnementOffrir = mere
          ? prixPlanDuree(await lirePlanAbonnement(db, parsed.data.plan_code), parsed.data.duree_annees)
          : 0;
        const resultatPack = mere
          ? await lignePackDepuisChoix(mere.id, parsed.data)
          : null;
        if (resultatPack && !("ligne" in resultatPack)) {
          return reply.code(resultatPack.statutHttp).send({
            error: resultatPack.error,
            message: resultatPack.message,
          });
        }
        const lignePack = resultatPack?.ligne ?? LIGNE_PACK_VIDE;
        const montantFcfaOffrir =
          montantAbonnementOffrir + lignePack.montant_pack_fcfa;
        const montantInvalide =
          montantAbonnementOffrir < 0 || montantFcfaOffrir <= 0;
        const apercu = mere && !montantInvalide
          ? await quoteSigne({
              churchId: mere.id,
              donateurUserId: req.session.userId,
              egliseDonatriceId: req.session.churchId,
              dureeAnnees: parsed.data.duree_annees,
              planCode: parsed.data.plan_code,
              montantFcfa: montantFcfaOffrir,
              montantAbonnementFcfa: montantAbonnementOffrir,
              lignePack,
              codePromo: null,
            })
          : null;
        if (!mere) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église cible introuvable.",
          });
        }
        if (montantInvalide) {
          return reply.code(400).send({
            error: "montant_invalide",
            message: "Montant invalide.",
          });
        }
        if (!apercu) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        return reply.code(201).send({
          ...apercu,
          eglise_cible_nom: mere.name,
          eglise_cible_code: mere.code,
          eglise_mere_nom: mere.name,
          eglise_mere_code: mere.code,
          est_annexe: mere.id !== req.session.churchId,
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

  app.post(
    "/moi/abonnement/offrir-mere/paypal/commande",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
    async (req, reply) => {
      const parsed = offrirCommandeSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Durée invalide.",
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
        const mere = await racineMereAbonnement(db, req.session.churchId);
        if (!mere) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église cible introuvable.",
          });
        }
        const refusOrganisation = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refusOrganisation) {
          return reply.code(409).send(refusOrganisation);
        }
        const choix = await resoudreChoixCarte(
          req.session.userId,
          parsed.data.enregistrer_carte,
          parsed.data.carte_id,
        );
        if (choix === "incoherent") {
          return reply.code(400).send({
            error: "choix_carte_incoherent",
            message: "Choisissez enregistrer ou une carte existante.",
          });
        }
        if (choix === "introuvable") {
          return reply.code(404).send({
            error: "carte_introuvable",
            message: "Carte introuvable pour votre compte.",
          });
        }
        let apercu: ApercuFacture | null;
        if (parsed.data.apercu_token) {
          const signe = figesDepuisToken(parsed.data.apercu_token, {
            churchId: mere.id,
            donateurUserId: req.session.userId,
            egliseDonatriceId: req.session.churchId,
            dureeAnnees: parsed.data.duree_annees,
            planCode: parsed.data.plan_code,
            codePromo: null,
            packTailleGo: parsed.data.pack_taille_go ?? null,
            packDureeAnnees: parsed.data.pack_duree_annees ?? null,
          });
          if (!signe) {
            return reply.code(409).send({
              error: "apercu_invalide",
              message: "Total à recalculer. Fermez puis rouvrez le paiement.",
            });
          }
          const { rows: user } = await db.query<{ full_name: string | null }>(
            `SELECT full_name FROM users WHERE id = $1`,
            [req.session.userId],
          );
          apercu = await apercuFacture({
            churchId: mere.id,
            dureeAnnees: parsed.data.duree_annees,
            planCode: parsed.data.plan_code,
            montantFcfa: signe.montantFcfa,
            montantAbonnementFcfa: signe.montantAbonnementFcfa,
            lignePack: signe.lignePack,
            codePromo: null,
            numeroPrefixe: "DON",
            donateurUserId: req.session.userId,
            donateurNom: user[0]?.full_name ?? null,
            egliseDonatriceId: req.session.churchId,
            reutiliser: false,
            figes: signe.figes,
          });
        } else if (parsed.data.facture_id) {
          const { rows } = await db.query<FacturePaypalRow>(
            `SELECT * FROM factures_abonnement
              WHERE id = $1 AND church_id = $2`,
            [parsed.data.facture_id, mere.id],
          );
          const facture = rows[0];
          if (
            !facture ||
            facture.duree_annees !== parsed.data.duree_annees ||
            (facture.plan_code ?? "base") !== parsed.data.plan_code ||
            facture.donateur_user_id !== req.session.userId ||
            facture.eglise_donatrice_id !== req.session.churchId ||
            facture.statut !== "en_attente" ||
            facture.devise !== "CAD" ||
            facture.montant_devise === null ||
            !packFactureConforme(facture, parsed.data)
          ) {
            return reply.code(409).send({
              error: "apercu_invalide",
              message: "Total à recalculer. Fermez puis rouvrez le paiement.",
            });
          }
          apercu = {
            facture,
            montantFcfa: Number(facture.montant_fcfa),
            montantCad: Number(facture.montant_devise).toFixed(2),
            taux: Number(facture.taux_change ?? 0),
            tauxDate: facture.taux_date ?? null,
            tauxSource: facture.taux_source ?? null,
          };
        } else {
          const resultatPack = await lignePackDepuisChoix(mere.id, parsed.data);
          if (!("ligne" in resultatPack)) {
            return reply.code(resultatPack.statutHttp).send({
              error: resultatPack.error,
              message: resultatPack.message,
            });
          }
          const resultat = await apercuOffrir(
            req.session.churchId,
            req.session.userId,
            parsed.data.duree_annees,
            parsed.data.plan_code,
            resultatPack.ligne,
          );
          if (resultat.montantInvalide) {
            return reply.code(400).send({
              error: "montant_invalide",
              message: "Montant invalide.",
            });
          }
          apercu = resultat.apercu;
        }
        if (!apercu) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        const facture = apercu.facture;
        const commande = await creerCommandePourFacture(
          config,
          facture,
          req.session.userId,
          choix,
          apercu.montantCad,
          `Abonnement offert e-System Church, ${parsed.data.duree_annees} an${parsed.data.duree_annees > 1 ? "s" : ""}`,
          {
            annulerSiEchec: false,
            orderExistant: facture.paypal_order_id,
          },
        );
        return reply.code(201).send({
          ...reponseApercuFacture(apercu),
          recu_donateur: await lireRecuDonateur(db, facture.id),
          eglise_cible_nom: mere.name,
          eglise_cible_code: mere.code,
          eglise_mere_nom: mere.name,
          eglise_mere_code: mere.code,
          est_annexe: mere.id !== req.session.churchId,
          order_id: commande.orderId,
          approve_url: commande.approveUrl,
          environnement: config.environnement,
          enregistrer_carte: choix.enregistrerCarte,
          carte_id: choix.carteId,
          activation: "en_attente_paiement_verifie",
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

  // -- Capture offrir, donateur de la facture seulement.
  // Reçu complet relu après capture vérifiée.
  app.post(
    "/moi/abonnement/offrir-mere/paypal/capture",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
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
            WHERE paypal_order_id = $1 AND donateur_user_id = $2`,
          [parsed.data.order_id, req.session.userId],
        );
        const facture = rows[0];
        if (!facture) {
          return reply.code(404).send({
            error: "not_found",
            message: "Commande introuvable pour votre compte donateur.",
          });
        }
        const resultat = await capturerEtActiver(
          config,
          facture.id,
          parsed.data.order_id,
        );
        if (resultat.statut === "non_conforme") {
          return reply.code(409).send({
            error: "capture_non_conforme",
            message: "Paiement non confirmé, aucun abonnement activé.",
          });
        }
        const recu = await lireRecuDonateur(db, facture.id);
        return reply.send({
          statut: resultat.statut,
          numero: facture.numero,
          recu_donateur: recu,
          eglise_cible_nom: recu?.eglise_cible_nom ?? null,
          eglise_mere_nom: recu?.eglise_mere_nom ?? null,
          carte_id: resultat.carteId,
          enregistrement_carte: resultat.enregistrementCarte,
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

  // -- Annuler une demande en attente, jamais un paiement payé.
  const annulerSchema = z.object({ facture_id: z.string().uuid() });
  app.post(
    "/moi/abonnement/paypal/annuler",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = annulerSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Demande invalide." });
      }
      try {
        const { rows } = await db.query(
          `UPDATE factures_abonnement SET statut = 'annulee'
            WHERE id = $1 AND church_id = $2 AND donateur_user_id IS NULL
              AND statut = 'en_attente'
            RETURNING id, numero, statut`,
          [parsed.data.facture_id, req.session.churchId],
        );
        if (!rows[0]) {
          return reply.code(404).send({ error: "not_found", message: "Demande en attente introuvable." });
        }
        await annulerPackLieFacture(db, parsed.data.facture_id);
        return reply.send({ ...rows[0], annulee: true });
      } catch (e) { return dbError(reply, e); }
    },
  );
  app.post(
    "/moi/abonnement/offrir-mere/paypal/annuler",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
    async (req, reply) => {
      const parsed = annulerSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Demande invalide." });
      }
      try {
        const { rows } = await db.query(
          `UPDATE factures_abonnement SET statut = 'annulee'
            WHERE id = $1 AND donateur_user_id = $2 AND statut = 'en_attente'
            RETURNING id, numero, statut`,
          [parsed.data.facture_id, req.session.userId],
        );
        if (!rows[0]) {
          return reply.code(404).send({ error: "not_found", message: "Demande en attente introuvable." });
        }
        await annulerPackLieFacture(db, parsed.data.facture_id);
        return reply.send({ ...rows[0], annulee: true });
      } catch (e) { return dbError(reply, e); }
    },
  );

  // -- Packs espace, même feuille Paiement que l'abonnement.
  // Prix grille plateforme seulement. Sans prix, refus serveur.
  // FCFA et CAD figés à l'aperçu, capture active le pack.
  app.post(
    "/enseignements-audio/packs/paypal/apercu",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = packApercuSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Pack invalide.",
        });
      }
      if (!configOuNull()) {
        return reply.code(503).send({
          error: "paypal_non_configure",
          message: "Paiement indisponible pour le moment.",
        });
      }
      try {
        const { mere, prix } = await prixPackGrille(
          req.session.churchId,
          parsed.data.taille_go,
        );
        if (!mere) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église introuvable.",
          });
        }
        if (mere.id !== req.session.churchId) {
          return reply.code(403).send({
            error: "mere_seulement",
            message: "Seule l'église mère paie un pack d'espace.",
          });
        }
        if (!prix) {
          return reply.code(409).send({
            error: "prix_a_configurer",
            message: "Prix à configurer par la plateforme.",
          });
        }
        const dureePack = dureePackAutonome(parsed.data);
        if (dureePack === "incoherent") {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Durée pack incohérente.",
          });
        }
        const pack = await apercuPack({
          churchId: mere.id,
          tailleGo: parsed.data.taille_go,
          prixMontant: prix.montant,
          prixDevise: prix.devise,
          pays: prix.pays,
          dureeAnnees: dureePack,
        });
        if (!pack) {
          return reply.code(503).send({
            error: "taux_indisponible",
            message: "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        return reply.code(201).send(reponseApercuPack(pack));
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

  app.post(
    "/enseignements-audio/packs/paypal/commande",
    { preHandler: [requireAuth(db), requireRole("admin_eglise")] },
    async (req, reply) => {
      const parsed = packCommandeSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Pack invalide.",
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
            message: "Seule l'église mère paie un pack d'espace.",
          });
        }
        const choix = await resoudreChoixCarte(
          req.session.userId,
          parsed.data.enregistrer_carte,
          parsed.data.carte_id,
        );
        if (choix === "incoherent") {
          return reply.code(400).send({
            error: "choix_carte_incoherent",
            message: "Choisissez enregistrer ou une carte existante.",
          });
        }
        if (choix === "introuvable") {
          return reply.code(404).send({
            error: "carte_introuvable",
            message: "Carte introuvable pour votre compte.",
          });
        }

        const dureePack = dureePackAutonome(parsed.data);
        if (dureePack === "incoherent") {
          return reply.code(400).send({
            error: "invalid_input",
            message: "Durée pack incohérente.",
          });
        }
        let pack: PackPaypalRow | null;
        if (parsed.data.pack_id) {
          const { rows } = await db.query<PackPaypalRow>(
            `SELECT * FROM enseignements_audio_packs
              WHERE id = $1 AND church_id = $2`,
            [parsed.data.pack_id, mere.id],
          );
          pack = rows[0] ?? null;
          if (
            !pack ||
            pack.taille_go !== parsed.data.taille_go ||
            (pack.duree_annees ?? 1) !== dureePack ||
            pack.statut !== "en_attente_paiement" ||
            pack.montant_fcfa === null ||
            pack.montant_cad === null ||
            Number(pack.montant_cad) <= 0
          ) {
            return reply.code(409).send({
              error: "apercu_invalide",
              message: "Total à recalculer. Fermez puis rouvrez le paiement.",
            });
          }
        } else {
          const { prix } = await prixPackGrille(
            req.session.churchId,
            parsed.data.taille_go,
          );
          if (!prix) {
            return reply.code(409).send({
              error: "prix_a_configurer",
              message: "Prix à configurer par la plateforme.",
            });
          }
          pack = await apercuPack({
            churchId: mere.id,
            tailleGo: parsed.data.taille_go,
            prixMontant: prix.montant,
            prixDevise: prix.devise,
            pays: prix.pays,
            dureeAnnees: dureePack,
            reutiliser: false,
          });
          if (!pack) {
            return reply.code(503).send({
              error: "taux_indisponible",
              message: "Taux du jour indisponible, aucun taux inventé.",
            });
          }
        }
        const commande = await creerCommandePourPack(
          config,
          pack,
          req.session.userId,
          choix,
        );
        return reply.code(201).send({
          ...reponseApercuPack(pack),
          order_id: commande.orderId,
          approve_url: commande.approveUrl,
          environnement: config.environnement,
          enregistrer_carte: choix.enregistrerCarte,
          carte_id: choix.carteId,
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

  app.post(
    "/enseignements-audio/packs/paypal/capture",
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
        const { rows } = await db.query<PackPaypalRow>(
          `SELECT * FROM enseignements_audio_packs
            WHERE paypal_order_id = $1 AND church_id = $2`,
          [parsed.data.order_id, req.session.churchId],
        );
        const pack = rows[0];
        if (!pack) {
          return reply.code(404).send({
            error: "not_found",
            message: "Commande introuvable pour votre église.",
          });
        }
        const resultat = await capturerEtActiverPack(
          config,
          pack.id,
          parsed.data.order_id,
        );
        if (resultat.statut === "non_conforme") {
          return reply.code(409).send({
            error: "capture_non_conforme",
            message: "Paiement non confirmé, aucun pack activé.",
          });
        }
        const { rows: apres } = await db.query<PackPaypalRow>(
          `SELECT * FROM enseignements_audio_packs WHERE id = $1`,
          [pack.id],
        );
        return reply.send({
          statut: resultat.statut,
          pack_id: pack.id,
          taille_go: pack.taille_go,
          duree_annees: apres[0]?.duree_annees ?? pack.duree_annees ?? 1,
          date_expiration: apres[0]?.date_expiration ?? null,
          carte_id: resultat.carteId,
          enregistrement_carte: resultat.enregistrementCarte,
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
      // Facture ou pack local seulement. Un événement d'une autre
      // application ne trouve rien ici, aucun mélange de données.
      let facture: FacturePaypalRow | undefined;
      let pack: PackPaypalRow | undefined;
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
      if (!facture && orderId) {
        const { rows } = await db.query<PackPaypalRow>(
          `SELECT * FROM enseignements_audio_packs
            WHERE paypal_order_id = $1`,
          [orderId],
        );
        pack = rows[0];
      }
      if (!facture && !pack && customId) {
        const { rows } = await db.query<PackPaypalRow>(
          `SELECT * FROM enseignements_audio_packs WHERE id::text = $1`,
          [customId],
        );
        pack = rows[0];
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
          facture?.church_id ?? pack?.church_id ?? null,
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

      if ((!facture && !pack) || !orderId) {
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
      // Approbation ou capture complétée, la capture serveur et la
      // vérification du total figé décident, jamais l'événement seul.
      const resultat = facture
        ? await capturerEtActiver(config, facture.id, orderId)
        : await capturerEtActiverPack(config, pack!.id, orderId);
      if (resultat.statut === "non_conforme") {
        await marquer("a_verifier");
        return reply.send({ ok: true, a_verifier: true });
      }
      await marquer("confirme");
      return reply.send({ ok: true, statut: resultat.statut });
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
