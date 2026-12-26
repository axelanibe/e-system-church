import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { LECTURE_SEULE_SQL, estClientIos } from "../lecture_seule.js";
import { estClientAndroid, planSansPrix } from "../achats_android.js";
import { lireReglages } from "../reglages_plateforme.js";
import { lirePlanAbonnement, lirePlansAbonnement, lireUsageAbonnement,
  planJson, planRecommande, prixPlanDuree, prixPlanDureeCad, statutAbonnementAffiche, type CodePlanAbonnement } from "../grille_abonnement.js";
import {
  LIMITES_GARDE_FOUS,
  lireUsageComptesGardeFous,
  lireUsageJournalier,
  lireUsageMensuel,
  niveauAlerte,
} from "../garde_fous.js";
import type { FetchLike } from "../paiements_paypal.js";
import { tauxCadDuJour, totalCadFige } from "../taux_change_serveur.js";
import { ajouterHistoriquePromo, cycleCodePromo, promoEligible, raisonRefusPromo, type LigneCodePromo, type RefusCodePromo } from "../codes_promo.js";
import {
  activerPackLieFacture,
  cataloguePacksMere,
  champsPackFacture,
  choixPackGo,
  creerPackLieFacture,
  resoudreLignePack,
} from "../pack_go.js";
import { prochaineReferenceAutomatique } from "../references_automatiques.js";
import {
  normaliserTypeOrganisation,
  tarificationOrganisation,
} from "../organisations.js";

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

export const codePlanSchema = z.enum(["gratuit","mission","base","croissance","grande","reseau","sur_mesure"]);

/**
 * Forme canonique d'un code promo : majuscules, sans accents.
 * NOËL, Noël et noel désignent le même code NOEL, à la création,
 * au doublon, à la validation et au paiement.
 */
export function normaliserCodePromo(code: string): string {
  return code
    .trim()
    .replace(/œ/gi, "OE")
    .replace(/æ/gi, "AE")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toUpperCase();
}

/** Même normalisation côté SQL, pour les lignes anciennes accentuées. */
export const CODE_PROMO_SQL_NORMALISE =
  "translate(replace(replace(upper(code), 'Œ', 'OE'), 'Æ', 'AE'), " +
  "'ÀÁÂÃÄÅÈÉÊËÌÍÎÏÒÓÔÕÖÙÚÛÜÝŸÇÑ', 'AAAAAAEEEEIIIIOOOOOUUUUYYCN')";
const codePromoSchema = z.object({
  code: z.string().min(1).max(50),
  duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
  plan_code: codePlanSchema.default("base"),
});

/** Église mère racine d'une église, elle-même si elle est la mère. */
export async function racineMereAbonnement(db: Pool, churchId: string) {
  const { rows } = await db.query(
    `WITH RECURSIVE ancetres AS (
       SELECT id, parent_church_id, name, code,
              type_organisation, niveau_organisation
         FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.parent_church_id, c.name, c.code,
              c.type_organisation, c.niveau_organisation
         FROM churches c JOIN ancetres a ON c.id = a.parent_church_id
     )
     SELECT id, name, code, type_organisation, niveau_organisation
       FROM ancetres
      WHERE parent_church_id IS NULL LIMIT 1`,
    [churchId],
  );
  return rows[0] as
    | {
        id: string;
        name: string;
        code: string;
        type_organisation: string;
        niveau_organisation: string;
      }
    | undefined;
}

/**
 * Facturation mouvement, cellule et association désactivée. Confirmation Axel
 * requise avant activation des montants. Aucune facture, aucun
 * paiement, aucun code promo pour ces types. Stockage payé en pack
 * séparé seulement. Église inchangée, null.
 */
export async function refusFacturationOrganisation(
  db: Pool,
  churchId: string,
): Promise<{ error: string; message: string } | null> {
  const racine = await racineMereAbonnement(db, churchId);
  const type = normaliserTypeOrganisation(racine?.type_organisation);
  if (type === "eglise") return null;
  return {
    error: "facturation_organisation_desactivee",
    message:
      type === "cellule"
        ? "Cellule gratuite. Stockage payé seulement, en pack séparé."
        : type === "association"
          ? "Association, facturation désactivée. Montants à confirmer. Stockage payé seulement, en pack séparé."
          : "Forfaits mouvement en proposition. Facturation désactivée, confirmation requise avant activation des montants.",
  };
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
  planCode: CodePlanAbonnement = "base",
  churchId?: string,
): Promise<PromoValidee | null> {
  const { rows } = await db.query<LigneCodePromo>(
    `SELECT * FROM codes_promo WHERE ${CODE_PROMO_SQL_NORMALISE} = $1`,
    [normaliserCodePromo(code)],
  );
  const promo = rows[0];
  if (!promo || !(await promoEligible(db, promo, planCode, churchId))) return null;
  const plan = await lirePlanAbonnement(db, planCode);
  const totalAvant = prixPlanDuree(plan, dureeAnnees);
  const totalApres =
    promo.type_reduction === "pourcentage"
      ? Math.round(totalAvant * (1 - Math.min(100, promo.valeur) / 100))
      : Math.max(0, totalAvant - promo.valeur);
  return {
    code: normaliserCodePromo(promo.code),
    type_reduction: promo.type_reduction,
    valeur: promo.valeur,
    total_avant: totalAvant,
    total_apres: totalApres,
  };
}

/**
 * Raison exacte du refus d'un code saisi, code inconnu ou
 * raison période, plan, église, plafond. Lecture seule.
 */
export async function refusCodePromoAbonnement(
  db: Pool,
  code: string,
  planCode: CodePlanAbonnement = "base",
  churchId?: string,
): Promise<RefusCodePromo> {
  const { rows } = await db.query<LigneCodePromo>(
    `SELECT * FROM codes_promo WHERE ${CODE_PROMO_SQL_NORMALISE} = $1`,
    [normaliserCodePromo(code)],
  );
  const promo = rows[0];
  if (!promo) {
    return { error: "code_inconnu", message: "Code inconnu. Vérifiez l'écriture du code." };
  }
  return (await raisonRefusPromo(db, promo, planCode, churchId)) ??
    { error: "code_invalide", message: "Code promo invalide." };
}

export interface FactureAbonnementVerrouillee {
  id: string;
  church_id: string;
  numero?: string;
  duree_annees: number;
  montant_fcfa: number;
  devise?: string | null;
  montant_devise?: string | number | null;
  taux_change?: string | number | null;
  taux_date?: string | null;
  taux_source?: string | null;
  plan_code?: string | null;
  montant_abonnement_fcfa?: number | string | null;
  montant_pack_fcfa?: number | string | null;
  pack_taille_go?: number | null;
  pack_duree_annees?: number | null;
  pack_prix_annuel?: number | string | null;
  pack_devise?: string | null;
  pack_pays?: string | null;
  code_promo?: string | null;
  donateur_user_id?: string | null;
  donateur_nom?: string | null;
  eglise_donatrice_id?: string | null;
  prolongation_appliquee: boolean;
}

function nombreOuNull(valeur: unknown): number | null {
  if (valeur === null || valeur === undefined || valeur === "") return null;
  const nombre = Number(valeur);
  return Number.isFinite(nombre) ? nombre : null;
}

function montantLisible(montant: number, devise: string): string {
  const fixe = montant.toFixed(devise === "FCFA" ? 0 : 2);
  const [entier, decimales] = fixe.split(".");
  const groupe = entier.replace(/\B(?=(\d{3})+(?!\d))/g, " ");
  return decimales && decimales !== "00"
    ? `${groupe},${decimales} ${devise}`
    : `${groupe} ${devise}`;
}

function dateLisible(valeur: unknown): string | null {
  if (!valeur) return null;
  const texte = valeur instanceof Date ? valeur.toISOString() : String(valeur);
  return texte.slice(0, 10);
}

/**
 * Reçu donateur complet, relu depuis la facture réelle.
 * Cible racine, église donatrice, FCFA, CAD figé, taux,
 * moyen, statut et dates. Aucun montant reconstruit client.
 */
export async function lireRecuDonateur(
  db: Pool | PoolClient,
  factureId: string,
) {
  const { rows } = await db.query(
    `SELECT * FROM factures_abonnement WHERE id = $1`,
    [factureId],
  );
  const facture = rows[0] as Record<string, unknown> | undefined;
  if (!facture) return null;
  const ids = [facture.church_id, facture.eglise_donatrice_id].filter(
    (id): id is string => typeof id === "string" && id.length > 0,
  );
  const { rows: eglises } = ids.length
    ? await db.query(
        `SELECT id, name, code FROM churches WHERE id = ANY($1::uuid[])`,
        [ids],
      )
    : { rows: [] };
  const parId = new Map(
    (eglises as Array<{ id: string; name: string; code: string }>).map(
      (eglise) => [eglise.id, eglise],
    ),
  );
  const cible = parId.get(String(facture.church_id));
  const donatrice = facture.eglise_donatrice_id
    ? parId.get(String(facture.eglise_donatrice_id))
    : undefined;
  const montantDevise = nombreOuNull(facture.montant_devise);
  return {
    ...facture,
    ...champsPackFacture(facture),
    montant_fcfa: nombreOuNull(facture.montant_fcfa),
    montant_devise: montantDevise,
    montant_cad:
      String(facture.devise ?? "").toUpperCase() === "CAD"
        ? montantDevise
        : null,
    taux_change: nombreOuNull(facture.taux_change),
    montant_recu_cad: nombreOuNull(facture.montant_recu_cad),
    eglise_cible_nom: cible?.name ?? null,
    eglise_cible_code: cible?.code ?? null,
    eglise_mere_nom: cible?.name ?? null,
    eglise_mere_code: cible?.code ?? null,
    eglise_donatrice_nom: donatrice?.name ?? null,
    eglise_donatrice_code: donatrice?.code ?? null,
  };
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
  const plan = await lirePlanAbonnement(client, facture.plan_code ?? "base");
  const { rows: aboRows } = await client.query(
    `INSERT INTO abonnements (church_id, plan, plan_code, duree_annees, montant_fcfa, statut, date_debut, date_expiration,
       membres_max, annexes_max, stockage_octets, publication_enseignements)
     VALUES ($1,$4,$4,$2,$3,'actif',CURRENT_DATE,
             CURRENT_DATE + ($2 * INTERVAL '1 year'),$5,$6,$7,$8)
     ON CONFLICT (church_id) DO UPDATE SET
       statut = 'actif', plan=EXCLUDED.plan, plan_code=EXCLUDED.plan_code,
       duree_annees = EXCLUDED.duree_annees,
       montant_fcfa = EXCLUDED.montant_fcfa,
       membres_max=EXCLUDED.membres_max, annexes_max=EXCLUDED.annexes_max,
       stockage_octets=EXCLUDED.stockage_octets,
       publication_enseignements=EXCLUDED.publication_enseignements,
       date_debut = COALESCE(abonnements.date_debut, CURRENT_DATE),
       date_expiration =
         GREATEST(COALESCE(abonnements.date_expiration, CURRENT_DATE), CURRENT_DATE)
         + ($2 * INTERVAL '1 year'),
       updated_at = now()
     RETURNING date_expiration`,
    [facture.church_id, facture.duree_annees,
     champsPackFacture(facture as unknown as Record<string, unknown>).montant_abonnement_fcfa, plan.code,
     plan.membres_max, plan.annexes_max, plan.stockage_octets, plan.publication_enseignements],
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
  // Pack Go de la même facture, activé dans la même
  // transaction, expiration selon sa durée propre.
  await activerPackLieFacture(
    client,
    facture as unknown as Record<string, unknown> & {
      id: string;
      church_id: string;
    },
    moyenPaiement,
    paypalCaptureId ?? null,
  );
  if (facture.code_promo) {
    const promoRows = await client.query<LigneCodePromo>(
      `SELECT * FROM codes_promo WHERE ${CODE_PROMO_SQL_NORMALISE}=$1 FOR UPDATE`,
      [normaliserCodePromo(facture.code_promo)]);
    const promo = promoRows.rows[0];
    if (promo) {
      const { debut } = cycleCodePromo(promo);
      const usage = await client.query(
        `INSERT INTO codes_promo_utilisations
           (code_promo_id,church_id,facture_abonnement_id,cycle_debut)
         VALUES($1,$2,$3,$4) ON CONFLICT(facture_abonnement_id) DO NOTHING
         RETURNING id`,
        [promo.id, facture.church_id, facture.id, debut?.toISOString() ?? null]);
      if (usage.rowCount) {
        await client.query(
          `UPDATE codes_promo SET utilisations=utilisations+1 WHERE id=$1`, [promo.id]);
        await ajouterHistoriquePromo(client, promo.id, "utilisation",
          `Utilisé par l'église ${facture.church_id}.`);
      }
    }
  }
  if (facture.donateur_user_id) {
    // Reçu complet en notification, donateur et admins de
    // l'église cible racine. Savepoint, un échec de
    // notification ne défait jamais un paiement vérifié.
    await client.query("SAVEPOINT avant_notifications_offrir");
    try {
      const ids = [facture.church_id, facture.eglise_donatrice_id].filter(
        (id): id is string => Boolean(id),
      );
      const { rows: eglises } = await client.query<{
        id: string;
        name: string;
      }>(`SELECT id, name FROM churches WHERE id = ANY($1::uuid[])`, [ids]);
      const noms = new Map(eglises.map((eglise) => [eglise.id, eglise.name]));
      const cibleNom = noms.get(facture.church_id) ?? "Église cible";
      const donatriceNom = facture.eglise_donatrice_id
        ? (noms.get(facture.eglise_donatrice_id) ?? "Église donatrice")
        : cibleNom;
      const montantDevise = nombreOuNull(facture.montant_devise);
      const devise = String(facture.devise ?? "CAD").toUpperCase();
      const expiration = dateLisible(aboRows[0].date_expiration);
      const message = [
        `Reçu ${facture.numero ?? maj[0].numero}, payé.`,
        `Pour ${cibleNom}, depuis ${donatriceNom}.`,
        `Donateur, ${facture.donateur_nom ?? "compte donateur"}.`,
        `Durée, ${facture.duree_annees} an${facture.duree_annees > 1 ? "s" : ""}.`,
        ...(facture.pack_taille_go
          ? [`Pack, ${facture.pack_taille_go} Go, ${facture.pack_duree_annees} an${(facture.pack_duree_annees ?? 1) > 1 ? "s" : ""}.`]
          : []),
        `Montant, ${montantLisible(Number(facture.montant_fcfa), "FCFA")}` +
          (montantDevise !== null
            ? ` · ${montantLisible(montantDevise, devise)}.`
            : "."),
        `Moyen, ${moyenPaiement}.`,
        ...(expiration ? [`Expiration, ${expiration}.`] : []),
      ].join(" ");
      await client.query(
        `INSERT INTO notifications
           (church_id, user_id, canal, titre, message, statut, type, reference_id)
         VALUES ($1,$2,'application','Offrir l’abonnement',$3,'en_attente',
                 'offrir_abonnement',$4)
         ON CONFLICT DO NOTHING`,
        [
          facture.eglise_donatrice_id ?? facture.church_id,
          facture.donateur_user_id,
          message,
          facture.id,
        ],
      );
      await client.query(
        `INSERT INTO notifications
           (church_id, user_id, canal, titre, message, statut, type, reference_id)
         SELECT $1, cu.user_id, 'application', 'Offrir l’abonnement', $2,
                'en_attente', 'offrir_abonnement', $3
           FROM church_users cu
          WHERE cu.church_id = $1 AND cu.role = 'admin_eglise'
         ON CONFLICT DO NOTHING`,
        [facture.church_id, message, facture.id],
      );
      await client.query("RELEASE SAVEPOINT avant_notifications_offrir");
    } catch {
      await client
        .query("ROLLBACK TO SAVEPOINT avant_notifications_offrir")
        .catch(() => undefined);
      await client
        .query("RELEASE SAVEPOINT avant_notifications_offrir")
        .catch(() => undefined);
    }
  }
  return { dejaAppliquee: false, facture: maj[0] };
}

export interface OptionsRoutesAbonnements {
  fetchImpl?: FetchLike;
  env?: NodeJS.ProcessEnv;
}

export function registerAbonnementsRoutes(
  app: FastifyInstance,
  db: Pool,
  options: OptionsRoutesAbonnements = {},
) {
  const fetchImpl = options.fetchImpl ?? fetch;
  const env = options.env ?? process.env;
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
             SELECT id, parent_church_id, name,
                    type_organisation, niveau_organisation
               FROM churches WHERE id = $1
             UNION ALL
             SELECT c.id, c.parent_church_id, c.name,
                    c.type_organisation, c.niveau_organisation
               FROM churches c
               JOIN ancetres a ON c.id = a.parent_church_id
           )
           SELECT id, name, type_organisation, niveau_organisation
             FROM ancetres
            WHERE parent_church_id IS NULL LIMIT 1`,
          [req.session.churchId],
        );
        if (racines.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Église introuvable.",
          });
        }
        const mere = racines[0] as {
          id: string;
          name: string;
          type_organisation: string;
          niveau_organisation: string;
        };
        const estAnnexe = mere.id !== req.session.churchId;
        const reglages = await lireReglages(db);
        const plans = await lirePlansAbonnement(db);
        const usage = await lireUsageAbonnement(db, mere.id);
        const recommande = usage ? planRecommande(plans, usage) : plans[2];
        const tarifs: Record<number,number> = {1:prixPlanDuree(recommande,1),3:prixPlanDuree(recommande,3),10:prixPlanDuree(recommande,10)};
        const { rows } = await db.query(
          `SELECT plan, plan_code, membres_max, annexes_max, stockage_octets,
                  publication_enseignements, duree_annees, montant_fcfa, statut,
                  date_debut, date_expiration,
                  ${LECTURE_SEULE_SQL} AS lecture_seule
             FROM abonnements
            WHERE church_id IN ($2, $3)
            ORDER BY CASE
              -- La ligne Gratuit créée à l'inscription d'une annexe ne
              -- masque pas la couverture Base de sa mère. Une ligne
              -- propre payée ou une annulation propre reste prioritaire.
              WHEN church_id = $3 AND (
                annulation_demandee_at IS NOT NULL
                OR COALESCE(plan_code, 'gratuit') <> 'gratuit'
                OR statut NOT IN ('gratuit', 'essai')
              ) THEN 0
              WHEN church_id = $2 THEN 1
              ELSE 2
            END
            LIMIT 1`,
          [String(reglages.grace_jours), mere.id, req.session.churchId],
        );
        const ligne = rows[0] as
          | {
              plan: string; plan_code: string;
              membres_max: number|null; annexes_max: number|null;
              stockage_octets: string|number|null; publication_enseignements: boolean;
              duree_annees: number;
              montant_fcfa: number;
              statut: string;
              date_debut: string | null;
              date_expiration: string | null;
              lecture_seule: boolean;
            }
          | undefined;
        const android = estClientAndroid(req.headers);
        const ios = estClientIos(req.headers);
        const sansPrix = android || ios;
        const planCodeActuel = (ligne?.plan_code ?? recommande.code) as keyof typeof LIMITES_GARDE_FOUS;
        const limitesPlan = LIMITES_GARDE_FOUS[planCodeActuel] ?? LIMITES_GARDE_FOUS.base;
        const organisationExemptee =
          normaliserTypeOrganisation(mere.type_organisation) !== "eglise";
        const limitesGardeFous = organisationExemptee
          ? Object.fromEntries(Object.keys(limitesPlan).map((cle) => [cle, null]))
          : limitesPlan;
        const usageMensuel = await lireUsageMensuel(db, mere.id);
        const usageJournalier = await lireUsageJournalier(db, mere.id);
        const usageComptes = await lireUsageComptesGardeFous(db, mere.id);
        const gardeFous = {
          limites: limitesGardeFous,
          usage_mensuel: usageMensuel,
          usage_journalier: usageJournalier,
          administrateurs: usageComptes.administrateurs,
          comptes_actifs_90j: usageComptes.comptes_actifs_90j,
          sessions_simultanees: usageComptes.sessions_simultanees,
          alertes: {
            notifications: niveauAlerte(usageMensuel.notifications, limitesGardeFous.notifications_mois as number | null),
            bande_passante: niveauAlerte(usageMensuel.bande_passante_octets, limitesGardeFous.bande_passante_octets_mois as number | null),
            administrateurs: niveauAlerte(usageComptes.administrateurs, limitesGardeFous.administrateurs as number | null),
            comptes_actifs_90j: niveauAlerte(usageComptes.comptes_actifs_90j, limitesGardeFous.comptes_actifs_90j as number | null),
            sessions_simultanees: niveauAlerte(usageComptes.sessions_simultanees, limitesGardeFous.sessions_simultanees as number | null),
            imports: niveauAlerte(usageJournalier.imports, limitesGardeFous.imports_jour as number | null),
            exports: niveauAlerte(usageJournalier.exports, limitesGardeFous.exports_jour as number | null),
            membres: niveauAlerte(usage?.membres ?? 0, ligne?.membres_max ?? null),
            annexes: niveauAlerte(usage?.annexes ?? 0, ligne?.annexes_max ?? null),
            stockage: niveauAlerte(usage?.stockage_octets ?? 0,
              ligne?.stockage_octets === null || ligne?.stockage_octets === undefined ? null : Number(ligne.stockage_octets)),
          },
        };
        const tarifsCad: Record<number,number> = {
          1:prixPlanDureeCad(recommande,1),
          3:prixPlanDureeCad(recommande,3),
          10:prixPlanDureeCad(recommande,10),
        };
        const typeOrganisation = normaliserTypeOrganisation(
          mere.type_organisation,
        );
        const tarification = tarificationOrganisation(
          mere.type_organisation,
          usage?.membres ?? 0,
        );
        // Android, aucun prix. Proposition sans montants affichés.
        const tarificationAffichee = tarification
          ? android
            ? {
                ...tarification,
                forfaits: tarification.forfaits.map((f) => {
                  const { prix_annuel_fcfa: _prix, ...reste } = f;
                  return reste;
                }),
              }
            : tarification
          : null;
        return reply.send({
          type_organisation: normaliserTypeOrganisation(
            mere.type_organisation,
          ),
          niveau_organisation: mere.niveau_organisation,
          organisation: tarificationAffichee,
          facturation_active: tarification ? false : true,
          est_annexe: estAnnexe,
          eglise_mere_nom: null,
          // Android et iOS, aucun prix, aucune recommandation achat.
          ...(sansPrix || tarification ? {} : {
            tarifs_fcfa: tarifs,
            tarifs_cad: tarifsCad,
            taxes_en_sus_cad: true,
          }),
          plans: tarification
            ? tarificationAffichee!.forfaits
            : plans.map((plan) =>
                sansPrix ? planSansPrix(planJson(plan)) : planJson(plan),
              ),
          usage,
          garde_fous: gardeFous,
          plan_recommande: sansPrix
            ? null
            : tarification
              ? tarification.forfait_recommande
              : recommande.code,
          abonnement: ligne
            ? {
                plan: ligne.plan, plan_code: ligne.plan_code,
                membres_max: tarification ? null : ligne.membres_max,
                annexes_max: tarification ? null : ligne.annexes_max,
                stockage_octets: tarification ? 0 : ligne.stockage_octets===null?null:Number(ligne.stockage_octets),
                publication_enseignements: tarification ? true : ligne.publication_enseignements,
                duree_annees: ligne.duree_annees,
                ...(sansPrix ? {} : { montant_fcfa: ligne.montant_fcfa }),
                statut: tarification ? "gratuit" : statutAbonnementAffiche(ligne.statut, ligne.date_debut, ligne.date_expiration, reglages.essai_jours),
                date_debut: ligne.date_debut,
                date_expiration: ligne.date_expiration,
                essai_jours: reglages.essai_jours,
                grace_jours: reglages.grace_jours,
                lecture_seule: tarification ? false : estClientIos(req.headers) ? false : ligne.lecture_seule,
              }
            : {
                plan: "base", plan_code: "base",
                membres_max: 5000, annexes_max: 5, stockage_octets: 1073741824,
                publication_enseignements: true,
                duree_annees: 1,
                ...(sansPrix ? {} : { montant_fcfa: 150000 }),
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
      const { code, duree_annees, plan_code } = parsed.data;
      try {
        const refus = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refus) return reply.code(409).send(refus);
        const racine = await racineMereAbonnement(db, req.session.churchId);
        const promo = await validerCodePromoAbonnement(db, code, duree_annees, plan_code, racine?.id ?? req.session.churchId);
        if (!promo) {
          const refus = await refusCodePromoAbonnement(
            db, code, plan_code, racine?.id ?? req.session.churchId);
          return reply.code(404).send(refus);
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
        // Admin mère, factures de sa propre église. Admin
        // tutelle, ses reçus donateur vers la racine aussi.
        // Aucune facture d'une autre église sans don personnel.
        const { rows } = await db.query(
          `SELECT f.id, f.church_id, f.numero, f.montant_fcfa,
                  f.montant_abonnement_fcfa, f.montant_pack_fcfa,
                  f.pack_taille_go, f.pack_duree_annees,
                  f.pack_prix_annuel, f.pack_devise, f.pack_pays, f.devise,
                  f.montant_devise, f.taux_change, f.taux_date, f.taux_source,
                  f.moyen_paiement, f.montant_recu_cad, f.duree_annees,
                  f.statut, f.code_promo, f.donateur_user_id, f.donateur_nom,
                  f.eglise_donatrice_id, f.payee_at, f.date_expiration_apres,
                  f.created_at, cible.name AS eglise_cible_nom,
                  cible.code AS eglise_cible_code,
                  donatrice.name AS eglise_donatrice_nom,
                  donatrice.code AS eglise_donatrice_code
             FROM factures_abonnement f
             LEFT JOIN churches cible ON cible.id = f.church_id
             LEFT JOIN churches donatrice
               ON donatrice.id = f.eglise_donatrice_id
            WHERE f.church_id = $1 OR f.donateur_user_id = $2
            ORDER BY f.created_at DESC`,
          [req.session.churchId, req.session.userId],
        );
        return reply.send({
          items: rows.map((facture: Record<string, unknown>) => ({
            ...facture,
            ...champsPackFacture(facture),
          })),
        });
      } catch (e) { return dbError(reply, e); }
    });

  // -- Offrir l'abonnement. Fidèle mère, sa propre église.
  //    Fidèle ou admin tutelle, la mère racine seulement.
  //    Prix FCFA réglages serveur, CAD taux serveur. Aucun
  //    montant, taux ou devise du client. Historique du
  //    donateur relu ici, reçu complet par facture.
  const offreSchema = z.object({
    duree_annees: z.union([z.literal(1), z.literal(3), z.literal(10)]),
    plan_code: codePlanSchema.default("base"),
    pack_taille_go: z
      .union([z.literal(5), z.literal(10), z.literal(25)])
      .nullable()
      .optional(),
    pack_duree_annees: z
      .union([z.literal(1), z.literal(3), z.literal(10)])
      .nullable()
      .optional(),
  });

  const racineMere = (churchId: string) => racineMereAbonnement(db, churchId);
  const rolesOffrir = [
    "membre",
    "admin_eglise",
    "tresorier",
    "responsable_culte",
  ] as const;

  app.get("/moi/abonnement/offrir-mere",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
    async (req, reply) => {
      try {
        const mere = await racineMere(req.session.churchId);
        if (!mere) return reply.code(404).send({ error: "not_found", message: "Église cible introuvable." });
        const { rows: donatrice } = await db.query(
          `SELECT name, code, pays, devise FROM churches WHERE id = $1`,
          [req.session.churchId],
        );
        const { rows: abo } = await db.query(
          `SELECT statut, plan_code, date_expiration FROM abonnements WHERE church_id = $1`,
          [mere.id],
        );
        const { rows: historique } = await db.query(
          `SELECT f.*, cible.name AS eglise_cible_nom,
                  cible.code AS eglise_cible_code,
                  cible.name AS eglise_mere_nom,
                  cible.code AS eglise_mere_code,
                  donatrice.name AS eglise_donatrice_nom,
                  donatrice.code AS eglise_donatrice_code
             FROM factures_abonnement f
             LEFT JOIN churches cible ON cible.id = f.church_id
             LEFT JOIN churches donatrice
               ON donatrice.id = f.eglise_donatrice_id
            WHERE f.donateur_user_id = $1
            ORDER BY f.created_at DESC
            LIMIT 50`,
          [req.session.userId],
        );
        const plans = await lirePlansAbonnement(db);
        const packs = await cataloguePacksMere(db, mere.id);
        const tarificationOffrir = tarificationOrganisation(
          mere.type_organisation,
          (await lireUsageAbonnement(db, mere.id))?.membres ?? 0,
        );
        const usage = await lireUsageAbonnement(db, mere.id);
        const recommande = usage ? planRecommande(plans.filter(p=>p.code!=="gratuit"), usage) : plans[2];
        const tarifs: Record<number,number> = {1:prixPlanDuree(recommande,1),3:prixPlanDuree(recommande,3),10:prixPlanDuree(recommande,10)};
        const taux = await tauxCadDuJour(
          fetchImpl,
          env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
        );
        const offres = plans.filter(p=>p.code!=="gratuit").flatMap(plan =>
          [1,3,10].map(duree => {
            const montant = prixPlanDuree(plan,duree);
            return { plan_code:plan.code, duree_annees:duree, montant_fcfa:montant,
              montant_cad_grille:prixPlanDureeCad(plan,duree), taxes_en_sus_cad:true,
              devise:"CAD", montant_cad:taux?Number(totalCadFige(montant,taux.taux)):null,
              taux_change:taux?.taux??null,taux_date:taux?.dateTaux??null,taux_source:taux?.source??null };
          }));
        return reply.send({
          est_annexe: mere.id !== req.session.churchId,
          est_mere: mere.id === req.session.churchId,
          eglise_cible_nom: mere.name,
          eglise_cible_code: mere.code,
          eglise_mere_nom: mere.name,
          eglise_mere_code: mere.code,
          eglise_donatrice_nom: donatrice[0]?.name ?? null,
          eglise_donatrice_code: donatrice[0]?.code ?? null,
          pays: donatrice[0]?.pays ?? null,
          devise: "CAD",
          statut_mere: abo[0]?.statut ?? null, plan_actuel: abo[0]?.plan_code ?? 'base',
          date_expiration_mere: abo[0]?.date_expiration ?? null,
          type_organisation: normaliserTypeOrganisation(
            mere.type_organisation,
          ),
          organisation: tarificationOffrir,
          facturation_active: tarificationOffrir ? false : true,
          ...(tarificationOffrir ? {} : { tarifs_fcfa: tarifs }),
          plans: tarificationOffrir
            ? tarificationOffrir.forfaits
            : plans.map(planJson),
          packs,
          catalogue_packs: packs, usage,
          plan_recommande: tarificationOffrir
            ? tarificationOffrir.forfait_recommande
            : recommande.code,
          offres: tarificationOffrir ? [] : offres,
          taux_cad: taux
            ? {
                taux_change: taux.taux,
                taux_date: taux.dateTaux,
                taux_source: taux.source,
              }
            : null,
          historique: historique.map((facture) => ({
            ...facture,
            ...champsPackFacture(facture),
            montant_fcfa: nombreOuNull(facture.montant_fcfa),
            montant_devise: nombreOuNull(facture.montant_devise),
            montant_cad:
              String(facture.devise ?? "").toUpperCase() === "CAD"
                ? nombreOuNull(facture.montant_devise)
                : null,
            taux_change: nombreOuNull(facture.taux_change),
            montant_recu_cad: nombreOuNull(facture.montant_recu_cad),
          })),
        });
      } catch (e) { return dbError(reply, e); }
    });

  app.post("/moi/abonnement/offrir-mere",
    { preHandler: [requireAuth(db), requireRole(...rolesOffrir)] },
    async (req, reply) => {
      const parsed = offreSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({ error: "invalid_input", message: "Durée invalide." });
      }
      try {
        const mere = await racineMere(req.session.churchId);
        if (!mere) return reply.code(404).send({ error: "not_found", message: "Église cible introuvable." });
        const refus = await refusFacturationOrganisation(
          db,
          req.session.churchId,
        );
        if (refus) return reply.code(409).send(refus);
        const plan = await lirePlanAbonnement(db, parsed.data.plan_code);
        const montantAbonnementFcfa = prixPlanDuree(plan, parsed.data.duree_annees);
        if (!montantAbonnementFcfa || montantAbonnementFcfa <= 0) {
          return reply.code(400).send({ error: "montant_invalide", message: "Montant invalide." });
        }
        const choix = choixPackGo(parsed.data);
        if (choix === "incoherent") {
          return reply.code(400).send({ error: "invalid_input", message: "Pack incomplet, taille et durée requises ensemble." });
        }
        const resultatPack = await resoudreLignePack(
          db, mere.id, choix, fetchImpl,
          env.TAUX_CHANGE_BASE_URL?.trim() || undefined,
        );
        if ("erreur" in resultatPack) {
          return reply.code(resultatPack.erreur === "prix_a_configurer" ? 409 : 503).send({
            error: resultatPack.erreur,
            message: resultatPack.erreur === "prix_a_configurer"
              ? "Prix à configurer par la plateforme."
              : "Taux du jour indisponible, aucun taux inventé.",
          });
        }
        const lignePack = resultatPack.ligne;
        const montantFcfa = montantAbonnementFcfa + lignePack.montant_pack_fcfa;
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
        const { rows: user } = await db.query(
          `SELECT full_name FROM users WHERE id = $1`,
          [req.session.userId],
        );
        const numero = await prochaineReferenceAutomatique(db, mere.id, "facture_don", "DON", "factures_abonnement", "numero", new Date().getFullYear(), true);
        // Facture et pack pending lié, même transaction.
        const client = await db.connect();
        let rows;
        try {
          await client.query("BEGIN");
          ({ rows } = await client.query(
            `INSERT INTO factures_abonnement
               (church_id, numero, montant_fcfa, duree_annees, plan_code, statut,
                devise, montant_devise, taux_change, taux_date, taux_source,
                donateur_user_id, donateur_nom, eglise_donatrice_id,
                montant_abonnement_fcfa, montant_pack_fcfa,
                pack_taille_go, pack_duree_annees, pack_prix_annuel,
                pack_devise, pack_pays)
             VALUES ($1,$2,$3,$4,$12,'en_attente','CAD',$5,$6,$7,$8,$9,$10,$11,
                     $13,$14,$15,$16,$17,$18,$19)
             RETURNING id`,
            [mere.id, numero, montantFcfa, parsed.data.duree_annees,
             montantCad, taux.taux, taux.dateTaux, taux.source,
             req.session.userId, user[0]?.full_name ?? null, req.session.churchId, plan.code,
             montantAbonnementFcfa, lignePack.montant_pack_fcfa,
             lignePack.pack_taille_go, lignePack.pack_duree_annees,
             lignePack.pack_prix_annuel, lignePack.pack_devise,
             lignePack.pack_pays],
          ));
          await creerPackLieFacture(client, rows[0].id, mere.id, lignePack);
          await client.query("COMMIT");
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally { client.release(); }
        return reply.code(201).send({
          recu_donateur: await lireRecuDonateur(db, rows[0].id),
          eglise_cible_nom: mere.name,
          eglise_mere_nom: mere.name,
          montant_abonnement_fcfa: montantAbonnementFcfa,
          montant_pack_fcfa: lignePack.montant_pack_fcfa,
          montant_fcfa: montantFcfa,
          pack_taille_go: lignePack.pack_taille_go,
          pack_duree_annees: lignePack.pack_duree_annees,
          pack_prix_annuel: lignePack.pack_prix_annuel,
          pack_devise: lignePack.pack_devise,
          pack_pays: lignePack.pack_pays,
          devise: "CAD",
          montant_cad: Number(montantCad),
          taux_change: taux.taux,
          taux_date: taux.dateTaux,
          taux_source: taux.source,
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

  // -- Annulation propre église, confirmation fin de période.
  //    Mère, indépendante, annexe, tutelle, même parcours.
  //    Accès gardé jusqu'à date_expiration. Grâce 5 jours.
  //    Ensuite lecture seule, données gardées, aucun remboursement.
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
        const reglages = await lireReglages(db);
        const { rows } = await db.query(
          `INSERT INTO abonnements
             (church_id, plan, plan_code, duree_annees, montant_fcfa, statut,
              date_debut, date_expiration, membres_max, annexes_max,
              stockage_octets, publication_enseignements,
              annulation_demandee_at, annulation_motif)
           SELECT $1,
                  COALESCE(a.plan, 'gratuit'),
                  COALESCE(a.plan_code, 'gratuit'),
                  COALESCE(a.duree_annees, 1),
                  COALESCE(a.montant_fcfa, 0),
                  'annule',
                  COALESCE(a.date_debut, CURRENT_DATE),
                  COALESCE(a.date_expiration, CURRENT_DATE),
                  a.membres_max, a.annexes_max,
                  a.stockage_octets,
                  COALESCE(a.publication_enseignements, false),
                  now(), $3
             FROM (SELECT 1) base
             LEFT JOIN abonnements a ON a.church_id = $2
           ON CONFLICT (church_id) DO UPDATE SET
             -- Une annexe possède déjà sa ligne Gratuit d'inscription.
             -- Son annulation propre copie alors plan et échéance de la
             -- couverture mère, sans modifier la ligne de la mère. Une
             -- ligne propre déjà payée garde ses propres valeurs.
             plan = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.plan ELSE abonnements.plan END,
             plan_code = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.plan_code ELSE abonnements.plan_code END,
             duree_annees = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.duree_annees ELSE abonnements.duree_annees END,
             montant_fcfa = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.montant_fcfa ELSE abonnements.montant_fcfa END,
             date_debut = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.date_debut ELSE abonnements.date_debut END,
             membres_max = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.membres_max ELSE abonnements.membres_max END,
             annexes_max = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.annexes_max ELSE abonnements.annexes_max END,
             stockage_octets = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.stockage_octets ELSE abonnements.stockage_octets END,
             publication_enseignements = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.publication_enseignements
               ELSE abonnements.publication_enseignements END,
             statut = 'annule',
             annulation_demandee_at = now(),
             annulation_motif = $3,
             date_expiration = CASE
               WHEN COALESCE(abonnements.plan_code, 'gratuit') = 'gratuit'
                    AND abonnements.annulation_demandee_at IS NULL
               THEN EXCLUDED.date_expiration
               ELSE COALESCE(abonnements.date_expiration, CURRENT_DATE) END,
             updated_at = now()
           RETURNING statut, date_expiration, annulation_demandee_at`,
          [req.session.churchId, mere?.id ?? req.session.churchId, parsed.data.motif ?? null],
        );
        const fin = rows[0].date_expiration as string | null;
        return reply.send({
          statut: "annule",
          acces_jusqu_au: fin,
          grace_jours: reglages.grace_jours,
          lecture_seule_apres_grace: !estClientIos(req.headers),
          donnees_gardees: true,
          remboursement: false,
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
