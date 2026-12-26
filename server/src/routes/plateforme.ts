import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog, tirerCodeFideleLibre, createAuthToken, generateChurchCode, generateMatricule, seedCatalogues } from "../auth.js";
import { creerEssai } from "../lecture_seule.js";
import { lirePrixPacksCanada, lirePrixPacksEspace, lireReglages } from "../reglages_plateforme.js";
import { lirePlansAbonnement, lireUsageAbonnement, planJson } from "../grille_abonnement.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { inviteLink } from "../mailer.js";
import { champsPackFacture } from "../pack_go.js";
import { CODE_PROMO_SQL_NORMALISE, normaliserCodePromo } from "./abonnements.js";
import {
  CIBLES_EGLISES_PROMO, PLANS_CIBLES_PROMO, ajouterHistoriquePromo,
  historiqueCodePromo, lireCodesPromo, programmerNotificationsPromo,
  serialiserCodePromo, type CibleEglisesPromo, type LigneCodePromo,
} from "../codes_promo.js";

/**
 * Plateforme — super_admin seulement pour la gestion, chiffres ouverts
 * aux aides (tranche symbiose, 10 novembre 2026 ; accès spécial,
 * 13 novembre 2026).
 * GET /plateforme/chiffres — chiffres globaux seulement : nombre d'églises
 *   mères, nombre total de branches, membres actifs au total, contributions
 *   confirmées au total. Aucun détail nominatif, aucune liste de membres,
 *   aucune gestion des membres au jour le jour : la plateforme ne voit que
 *   les chiffres. Le rôle super_admin existe depuis la fondation, mais il
 *   était hors périmètre MVP ; cette route est son premier écran.
 * GET /plateforme/acces — accès Plateforme (super_admin seulement).
 * POST /plateforme/acces — ajouter une personne pour aider (super_admin
 *   seulement) : un aide reçoit ses propres identifiants (invitation si
 *   nouveau compte, sinon son mot de passe existant) et les droits limités
 *   choisis par Axel, révocables.
 * DELETE /plateforme/acces/:userId — révoquer un accès d'aide
 *   (super_admin seulement, jamais soi-même, jamais un super_admin).
 */

/** Droits Plateforme qu'un aide peut recevoir. Le super_admin les a
 *  tous, plus « acces » qui ne se délègue pas. */
export const DROITS_PLATEFORME = [
  "chiffres",
  "facturation",
  "assistance",
] as const;
export type DroitPlateforme = (typeof DROITS_PLATEFORME)[number];

export const LIBELLES_DROITS_PLATEFORME: Record<DroitPlateforme, string> = {
  chiffres: "Voir les chiffres globaux",
  facturation: "Voir la facturation",
  assistance: "Répondre à l'assistance",
};

/** Droits effectifs d'un super_admin : tous. */
export const DROITS_SUPER_ADMIN: string[] = [
  "chiffres",
  "facturation",
  "assistance",
  "acces",
];

/** preHandler : exige le droit Plateforme donné. Le super_admin a tous
 *  les droits ; un aide doit l'avoir dans sa ligne `acces_plateforme`. */
export function exigerDroitPlateforme(db: Pool, droit: DroitPlateforme) {
  return async (req: FastifyRequest, reply: FastifyReply): Promise<void> => {
    if (req.session.role === "super_admin") return;
    const { rows } = await db.query<{ droits: string[] }>(
      `SELECT droits FROM acces_plateforme WHERE user_id = $1`,
      [req.session.userId],
    );
    if (!(rows[0]?.droits ?? []).includes(droit)) {
      reply.code(403).send({
        error: "forbidden",
        message: "Votre accès Plateforme ne comprend pas ce droit.",
      });
    }
  };
}

const accesSchema = z.object({
  email: z.string().email().max(254),
  full_name: z.string().min(2).max(200).optional(),
  droits: z.array(z.enum(DROITS_PLATEFORME)).min(1),
});

export interface ErreurChamp {
  champ: string;
  message: string;
}

/** Réponse 400 précise par champ, jamais un message général seul. */
function reponseErreursChamps(reply: FastifyReply, erreurs: ErreurChamp[]) {
  return reply.code(400).send({
    error: "invalid_input",
    champ: erreurs[0].champ,
    message: erreurs[0].message,
    erreurs: Object.fromEntries(erreurs.map((e) => [e.champ, e.message])),
    details: erreurs,
  });
}

export interface PeriodeChiffres {
  debut: string | null;
  fin: string | null;
  debutIso: string | null;
  /** Borne haute exclue : jour de fin entier inclus si date seule. */
  finExclusiveIso: string | null;
}

function dateReelle(annee: number, mois: number, jour: number): boolean {
  const d = new Date(Date.UTC(annee, mois - 1, jour));
  return d.getUTCFullYear() === annee && d.getUTCMonth() === mois - 1
    && d.getUTCDate() === jour;
}

/**
 * debut et fin ISO optionnels de GET /plateforme/chiffres.
 * Date seule AAAA-MM-JJ ou date-heure ISO. Aucun des deux :
 * période par défaut, les 12 derniers mois comme avant.
 */
export function analyserPeriodeChiffres(
  query: Record<string, unknown>,
): { periode: PeriodeChiffres } | { erreurs: ErreurChamp[] } {
  const erreurs: ErreurChamp[] = [];
  const bornes: Record<"debut" | "fin", { brut: string; instant: number; exclusive: number } | null> = {
    debut: null,
    fin: null,
  };
  for (const champ of ["debut", "fin"] as const) {
    const brut = query[champ];
    if (brut === undefined || brut === "") continue;
    const libelle = champ === "debut" ? "de début" : "de fin";
    if (typeof brut !== "string") {
      erreurs.push({ champ, message: `Date ${libelle} invalide : une seule date ISO attendue.` });
      continue;
    }
    const dateSeule = /^(\d{4})-(\d{2})-(\d{2})$/.exec(brut);
    const dateHeure = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(\.\d{1,3})?)?(Z|[+-]\d{2}:?\d{2})?$/.exec(brut);
    if (dateSeule) {
      const [annee, mois, jour] = dateSeule.slice(1).map(Number);
      if (!dateReelle(annee, mois, jour)) {
        erreurs.push({ champ, message: `Date ${libelle} invalide : ce jour n'existe pas.` });
        continue;
      }
      const instant = Date.UTC(annee, mois - 1, jour);
      bornes[champ] = { brut, instant, exclusive: instant + 24 * 3600 * 1000 };
    } else if (dateHeure) {
      const [annee, mois, jour, heure, minute, seconde] = dateHeure.slice(1, 7).map((v) => Number(v ?? 0));
      if (!dateReelle(annee, mois, jour) || heure > 23 || minute > 59 || seconde > 59) {
        erreurs.push({ champ, message: `Date ${libelle} invalide : ce moment n'existe pas.` });
        continue;
      }
      const instant = Date.parse(dateHeure[8] ? brut : `${brut}Z`);
      if (Number.isNaN(instant)) {
        erreurs.push({ champ, message: `Date ${libelle} invalide : format ISO attendu.` });
        continue;
      }
      // Fin incluse à la précision donnée : seconde ou milliseconde.
      const exclusive = instant + (dateHeure[7] ? 1 : dateHeure[6] ? 1000 : 60 * 1000);
      bornes[champ] = { brut, instant, exclusive };
    } else {
      erreurs.push({
        champ,
        message: `Date ${libelle} invalide : format ISO attendu, par exemple 2026-12-01.`,
      });
    }
  }
  if (erreurs.length === 0 && bornes.debut && bornes.fin
      && bornes.debut.instant >= bornes.fin.exclusive) {
    erreurs.push({
      champ: "fin",
      message: "Date de fin invalide : elle doit être après la date de début.",
    });
  }
  if (erreurs.length > 0) return { erreurs };
  return {
    periode: {
      debut: bornes.debut?.brut ?? null,
      fin: bornes.fin?.brut ?? null,
      debutIso: bornes.debut ? new Date(bornes.debut.instant).toISOString() : null,
      finExclusiveIso: bornes.fin ? new Date(bornes.fin.exclusive).toISOString() : null,
    },
  };
}

export interface CreationCodePromo {
  code: string;
  type_reduction: "pourcentage" | "montant";
  valeur: number;
  date_debut: string | null;
  date_fin: string;
  debut_at: string | null;
  fin_at: string | null;
  utilisations_max: number | null;
  plans_cibles: string[];
  cible_eglises: CibleEglisesPromo;
  eglises_cibles: string[];
  utilisations_max_par_eglise: number | null;
  repetition_annuelle: boolean;
  notification_active: boolean;
  notification_avant_jours: number;
}

/** Validation création promo, une erreur précise par champ fautif. */
export function validerCreationCodePromo(
  corps: unknown,
): { donnees: CreationCodePromo } | { erreurs: ErreurChamp[] } {
  const d = (corps ?? {}) as Record<string, unknown>;
  const erreurs: ErreurChamp[] = [];

  let code = "";
  if (typeof d.code !== "string" || d.code.trim() === "") {
    erreurs.push({ champ: "code", message: "Code requis, par exemple NOEL." });
  } else {
    code = normaliserCodePromo(d.code);
    if (code.length < 3 || code.length > 40) {
      erreurs.push({
        champ: "code",
        message: "Code invalide : 3 à 40 caractères, accents acceptés (NOËL devient NOEL).",
      });
    } else if (!/^[A-Z0-9-]+$/.test(code)) {
      erreurs.push({
        champ: "code",
        message: "Code invalide : lettres, chiffres et tirets seulement, accents acceptés (NOËL devient NOEL).",
      });
    }
  }

  const typeReduction = d.type_reduction;
  if (typeReduction !== "pourcentage" && typeReduction !== "montant") {
    erreurs.push({
      champ: "type_reduction",
      message: "Type de réduction invalide : pourcentage ou montant.",
    });
  }

  let valeur = 0;
  if (typeof d.valeur !== "number" || !Number.isInteger(d.valeur) || d.valeur <= 0) {
    erreurs.push({
      champ: "valeur",
      message: typeReduction === "montant"
        ? "Valeur invalide : montant entier positif en FCFA."
        : "Valeur invalide : pourcentage entier positif, 100 maximum.",
    });
  } else if (typeReduction === "pourcentage" && d.valeur > 100) {
    erreurs.push({
      champ: "valeur",
      message: "Valeur invalide : pourcentage de 100 maximum.",
    });
  } else {
    valeur = d.valeur;
  }

  let dateFin = "";
  if (typeof d.date_fin !== "string" || d.date_fin.trim() === "") {
    erreurs.push({
      champ: "date_fin",
      message: "Date de fin requise, par exemple 2026-12-31.",
    });
  } else {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(d.date_fin.trim());
    if (!m || !dateReelle(Number(m[1]), Number(m[2]), Number(m[3]))) {
      erreurs.push({
        champ: "date_fin",
        message: "Date de fin invalide : jour réel au format AAAA-MM-JJ.",
      });
    } else if (d.date_fin.trim() < new Date().toISOString().slice(0, 10)) {
      erreurs.push({
        champ: "date_fin",
        message: "Date de fin passée : choisissez aujourd'hui ou plus tard.",
      });
    } else {
      dateFin = d.date_fin.trim();
    }
  }

  let utilisationsMax: number | null = null;
  if (d.utilisations_max !== undefined && d.utilisations_max !== null) {
    if (typeof d.utilisations_max !== "number"
        || !Number.isInteger(d.utilisations_max) || d.utilisations_max <= 0) {
      erreurs.push({
        champ: "utilisations_max",
        message: "Utilisations invalides : nombre entier positif, ou vide pour illimité.",
      });
    } else {
      utilisationsMax = d.utilisations_max;
    }
  }

  const instant = (champ: string, libelle: string): Date | null => {
    const brut = d[champ];
    if (brut === undefined || brut === null || brut === "") return null;
    if (typeof brut !== "string" || Number.isNaN(Date.parse(brut))) {
      erreurs.push({ champ, message: `${libelle} invalide : date et heure ISO attendues.` });
      return null;
    }
    return new Date(brut);
  };
  let debutAt = instant("debut_at", "Date de début");
  let finAt = instant("fin_at", "Date de fin");
  let dateDebut: string | null = null;
  if (typeof d.date_debut === "string" && d.date_debut.trim()) {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(d.date_debut.trim());
    if (!m || !dateReelle(Number(m[1]), Number(m[2]), Number(m[3]))) {
      erreurs.push({ champ: "date_debut", message: "Date de début invalide : jour réel au format AAAA-MM-JJ." });
    } else dateDebut = d.date_debut.trim();
  } else if (d.date_debut !== undefined && d.date_debut !== null && d.date_debut !== "") {
    erreurs.push({ champ: "date_debut", message: "Date de début invalide : jour réel au format AAAA-MM-JJ." });
  }
  if (!debutAt && dateDebut) debutAt = new Date(`${dateDebut}T00:00:00.000Z`);
  if (!finAt && dateFin) finAt = new Date(`${dateFin}T23:59:59.999Z`);
  if (debutAt) dateDebut = debutAt.toISOString().slice(0, 10);
  if (finAt && !dateFin) dateFin = finAt.toISOString().slice(0, 10);
  if (debutAt && finAt && finAt <= debutAt) {
    erreurs.push({ champ: "fin_at", message: "Fin invalide : elle doit être après le début." });
  }
  const repetition = d.repetition_annuelle === true;
  if (d.repetition_annuelle !== undefined && typeof d.repetition_annuelle !== "boolean") {
    erreurs.push({ champ: "repetition_annuelle", message: "Répétition invalide : oui ou non." });
  }
  if (repetition && debutAt && finAt && finAt.getTime() - debutAt.getTime() > 366 * 86400000) {
    erreurs.push({ champ: "fin_at", message: "Période annuelle trop longue : 366 jours maximum." });
  }
  // Une fin passée reste valable en répétition, prochain cycle calculé.
  if (repetition && erreurs.some((e) => e.champ === "date_fin" && e.message.includes("passée"))) {
    for (let i = erreurs.length - 1; i >= 0; i--) {
      if (erreurs[i].champ === "date_fin" && erreurs[i].message.includes("passée")) erreurs.splice(i, 1);
    }
    if (typeof d.date_fin === "string") dateFin = d.date_fin.trim();
    if (!finAt && dateFin) finAt = new Date(`${dateFin}T23:59:59.999Z`);
  }
  let plansCibles: string[] = [];
  if (d.plans_cibles !== undefined && d.plans_cibles !== null) {
    if (!Array.isArray(d.plans_cibles) || d.plans_cibles.some((x) => typeof x !== "string" || !(PLANS_CIBLES_PROMO as readonly string[]).includes(x))) {
      erreurs.push({ champ: "plans_cibles", message: "Plans ciblés invalides : choisissez Mission, Base, Croissance, Grande, Réseau ou Sur mesure." });
    } else plansCibles = [...new Set(d.plans_cibles as string[])];
  }
  let cible: CibleEglisesPromo = "toutes";
  if (d.cible_eglises !== undefined && d.cible_eglises !== null) {
    if (typeof d.cible_eglises !== "string" || !CIBLES_EGLISES_PROMO.includes(d.cible_eglises as CibleEglisesPromo)) {
      erreurs.push({ champ: "cible_eglises", message: "Cible invalide : toutes, nouvelles, essai, abonnées ou choisir." });
    } else cible = d.cible_eglises as CibleEglisesPromo;
  }
  let eglisesCibles: string[] = [];
  if (d.eglises_cibles !== undefined && d.eglises_cibles !== null) {
    const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    if (!Array.isArray(d.eglises_cibles) || d.eglises_cibles.some((x) => typeof x !== "string" || !uuid.test(x))) {
      erreurs.push({ champ: "eglises_cibles", message: "Églises ciblées invalides : choisissez des églises racines." });
    } else eglisesCibles = [...new Set(d.eglises_cibles as string[])];
  }
  if (cible === "choisir" && eglisesCibles.length === 0) {
    erreurs.push({ champ: "eglises_cibles", message: "Choisissez au moins une église." });
  }
  if (cible !== "choisir") eglisesCibles = [];
  let plafondEglise: number | null = null;
  if (d.utilisations_max_par_eglise !== undefined && d.utilisations_max_par_eglise !== null) {
    if (typeof d.utilisations_max_par_eglise !== "number" || !Number.isInteger(d.utilisations_max_par_eglise) || d.utilisations_max_par_eglise <= 0) {
      erreurs.push({ champ: "utilisations_max_par_eglise", message: "Plafond par église invalide : nombre entier positif, ou vide." });
    } else plafondEglise = d.utilisations_max_par_eglise;
  }
  if (plafondEglise !== null && utilisationsMax !== null && plafondEglise > utilisationsMax) {
    erreurs.push({ champ: "utilisations_max_par_eglise", message: "Plafond par église supérieur au plafond total." });
  }
  const notificationActive = d.notification_active === true;
  if (d.notification_active !== undefined && typeof d.notification_active !== "boolean") {
    erreurs.push({ champ: "notification_active", message: "Notification invalide : oui ou non." });
  }
  let notificationAvant = 0;
  if (d.notification_avant_jours !== undefined && d.notification_avant_jours !== null) {
    if (![0,3,7].includes(d.notification_avant_jours as number)) {
      erreurs.push({ champ: "notification_avant_jours", message: "Notification invalide : au début, 3 jours ou 7 jours avant." });
    } else notificationAvant = d.notification_avant_jours as number;
  }
  if (erreurs.length > 0) return { erreurs };
  return {
    donnees: {
      code,
      type_reduction: typeReduction as CreationCodePromo["type_reduction"],
      valeur,
      date_debut: dateDebut,
      date_fin: dateFin,
      debut_at: debutAt?.toISOString() ?? null,
      fin_at: finAt?.toISOString() ?? null,
      utilisations_max: utilisationsMax,
      plans_cibles: plansCibles,
      cible_eglises: cible,
      eglises_cibles: eglisesCibles,
      utilisations_max_par_eglise: plafondEglise,
      repetition_annuelle: repetition,
      notification_active: notificationActive,
      notification_avant_jours: notificationAvant,
    },
  };
}

export function registerPlateformeRoutes(app: FastifyInstance, db: Pool) {
  app.get(
    "/plateforme/chiffres",
    {
      preHandler: [
        requireAuth(db),
        requireRole("super_admin", "aide_plateforme"),
        exigerDroitPlateforme(db, "chiffres"),
      ],
    },
    async (req, reply) => {
      const analyse = analyserPeriodeChiffres(
        (req.query ?? {}) as Record<string, unknown>,
      );
      if ("erreurs" in analyse) return reponseErreursChamps(reply, analyse.erreurs);
      const periode = analyse.periode;
      // Sans debut ni fin : 12 derniers mois, comme avant.
      // Sinon bornes données, jour de fin entier inclus.
      const parametresPeriode: string[] = [];
      let conditionPeriode: string;
      if (!periode.debutIso && !periode.finExclusiveIso) {
        conditionPeriode = "coalesce(payee_at, created_at) >= now() - interval '365 days'";
      } else {
        const conditions: string[] = [];
        if (periode.debutIso) {
          parametresPeriode.push(periode.debutIso);
          conditions.push(`coalesce(payee_at, created_at) >= $${parametresPeriode.length}::timestamptz`);
        }
        if (periode.finExclusiveIso) {
          parametresPeriode.push(periode.finExclusiveIso);
          conditions.push(`coalesce(payee_at, created_at) < $${parametresPeriode.length}::timestamptz`);
        }
        conditionPeriode = conditions.join(" AND ");
      }
      try {
        const { rows } = await db.query(
          `SELECT
             (SELECT count(*)::int FROM churches WHERE parent_church_id IS NULL) AS eglises_meres,
             (SELECT count(*)::int FROM churches WHERE parent_church_id IS NOT NULL) AS branches,
             (SELECT count(*)::int FROM churches) AS eglises_total,
             (SELECT count(*)::int FROM members WHERE status = 'actif') AS membres_actifs,
             (SELECT count(*)::int FROM contributions
               WHERE type IN ('dime','offrande','don') AND status = 'confirme') AS nombre_contributions,
             (SELECT coalesce(sum(amount_fcfa), 0)::int FROM contributions
               WHERE type IN ('dime','offrande','don') AND status = 'confirme') AS total_contributions_fcfa,
             (SELECT coalesce(sum(amount_fcfa), 0)::int FROM contributions
               WHERE type = 'depense' AND status = 'confirme') AS depenses_fcfa,
             (SELECT count(*)::int FROM churches
               WHERE parent_church_id IS NULL) AS eglises_clientes,
             (SELECT count(*)::int FROM abonnements ab
                JOIN churches c ON c.id = ab.church_id
               WHERE c.parent_church_id IS NULL
                 AND ab.statut = 'essai'
                 AND (ab.date_expiration IS NULL OR ab.date_expiration >= CURRENT_DATE)) AS essais_en_cours,
             (SELECT count(*)::int FROM abonnements ab
                JOIN churches c ON c.id = ab.church_id
               WHERE c.parent_church_id IS NULL
                 AND ab.statut = 'actif'
                 AND (ab.date_expiration IS NULL OR ab.date_expiration >= CURRENT_DATE)) AS abonnements_actifs,
             (SELECT coalesce(sum(montant_fcfa), 0)::bigint FROM factures_abonnement
               WHERE statut = 'payee'
                 AND coalesce(payee_at, created_at) >= now() - interval '365 days') AS revenus_12_mois_fcfa,
             (SELECT coalesce(sum(montant_fcfa), 0)::bigint FROM factures_abonnement
               WHERE statut = 'payee' AND ${conditionPeriode}) AS revenus_periode_fcfa,
             (SELECT count(*)::int FROM factures_abonnement
               WHERE statut = 'payee' AND ${conditionPeriode}) AS factures_periode,
             (SELECT count(*)::int FROM factures_abonnement
               WHERE statut = 'payee' AND ${conditionPeriode}) AS factures_payees_periode,
             (SELECT count(*)::int FROM factures_abonnement
               WHERE ${conditionPeriode}) AS factures_total_periode,
             (SELECT count(*)::int FROM demandes_support_abonnement
               WHERE statut = 'ouverte') AS assistance_ouvertes,
             (SELECT count(*)::int FROM abonnements ab
                JOIN churches c ON c.id = ab.church_id
               WHERE c.parent_church_id IS NULL
                 AND ab.statut <> 'annule'
                 AND ab.date_expiration IS NOT NULL
                 AND ab.date_expiration <= CURRENT_DATE + 30) AS expirations_proches`,
          parametresPeriode,
        );
        const chiffres = {
          ...rows[0],
          periode_debut: periode.debut,
          periode_fin: periode.fin,
        };

        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "plateforme.chiffres_consultes",
          details: { debut: periode.debut, fin: periode.fin },
        });

        return reply.send({
          chiffres,
          periode: { debut: periode.debut, fin: periode.fin },
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Réglages Plateforme --------------------------------------------------
  // Offres, essai et grâce réels (migration 068). Lecture et écriture
  // super_admin seulement : un aide, même avec tous les droits
  // délégués, ne change pas les prix. PUT remplace les cinq valeurs,
  // bornées comme en base, avec journal d'audit.
  const reglagesSchema = z.object({
    offre_1_an_fcfa: z.number().int().min(1000).max(100000000),
    offre_3_ans_fcfa: z.number().int().min(1000).max(100000000),
    offre_10_ans_fcfa: z.number().int().min(1000).max(100000000),
    essai_jours: z.number().int().min(0).max(365),
    grace_jours: z.literal(5).default(5),
    plans: z.array(z.object({
      code:z.enum(["gratuit","mission","base","croissance","grande","reseau","sur_mesure"]),
      membres_max:z.number().int().min(0).max(10000000).nullable(),
      annexes_max:z.number().int().min(0).max(100000).nullable(),
      stockage_octets:z.number().int().min(0).max(1099511627776).nullable(),
      prix_annuel_fcfa:z.number().int().min(0).max(100000000),
      prix_annuel_cad:z.number().min(0).max(1000000).optional(),
      publication_enseignements:z.boolean(),
    })).optional(),
    packs_prix: z.array(z.object({
      taille_go: z.union([z.literal(5),z.literal(10),z.literal(25)]),
      montant_fcfa: z.number().int().min(0).max(100000000),
    })).length(3).optional(),
    packs_prix_canada: z.array(z.object({
      taille_go: z.union([z.literal(5),z.literal(10),z.literal(25)]),
      montant_cad: z.number().min(0).max(1000000),
    })).length(3).optional(),
  });
  app.get(
    "/plateforme/reglages",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      try {
        const reglages = await lireReglages(db);
        return reply.send({ reglages, plans:(await lirePlansAbonnement(db)).map(planJson), packs_prix:await lirePrixPacksEspace(db), packs_prix_canada:await lirePrixPacksCanada(db) });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
  app.put(
    "/plateforme/reglages",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const parsed = reglagesSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message:
            "Réglages invalides : offres entre 1 000 et 100 000 000 FCFA, essai et grâce entre 0 et 365 jours.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      const d = parsed.data;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const avant = await lireReglages(client);
        const { rows } = await client.query(
          `INSERT INTO reglages_plateforme
             (id, offre_1_an_fcfa, offre_3_ans_fcfa, offre_10_ans_fcfa,
              essai_jours, grace_jours, updated_at, updated_by)
           VALUES (1, $1, $2, $3, $4, $5, now(), $6)
           ON CONFLICT (id) DO UPDATE SET
             offre_1_an_fcfa = EXCLUDED.offre_1_an_fcfa,
             offre_3_ans_fcfa = EXCLUDED.offre_3_ans_fcfa,
             offre_10_ans_fcfa = EXCLUDED.offre_10_ans_fcfa,
             essai_jours = EXCLUDED.essai_jours,
             grace_jours = EXCLUDED.grace_jours,
             updated_at = now(),
             updated_by = EXCLUDED.updated_by
           RETURNING offre_1_an_fcfa, offre_3_ans_fcfa,
                     offre_10_ans_fcfa, essai_jours, grace_jours,
                     updated_at, updated_by`,
          [
            d.offre_1_an_fcfa,
            d.offre_3_ans_fcfa,
            d.offre_10_ans_fcfa,
            d.essai_jours,
            d.grace_jours,
            req.session.userId,
          ],
        );
        for (const pack of d.packs_prix ?? []) {
          await client.query(`INSERT INTO enseignements_audio_grille_prix
            (pays,devise,taille_go,montant,actif,updated_at)
            VALUES ('CI','FCFA',$1,$2,true,now())
            ON CONFLICT (pays,devise,taille_go) DO UPDATE
            SET montant=EXCLUDED.montant,actif=true,updated_at=now()`,
            [pack.taille_go,pack.montant_fcfa]);
        }
        for (const pack of d.packs_prix_canada ?? []) {
          await client.query(`INSERT INTO enseignements_audio_grille_prix
            (pays,devise,taille_go,montant,actif,updated_at)
            VALUES ('CA','CAD',$1,$2,true,now())
            ON CONFLICT (pays,devise,taille_go) DO UPDATE
            SET montant=EXCLUDED.montant,actif=true,updated_at=now()`,
            [pack.taille_go,pack.montant_cad]);
        }
        const { rows: colonneCad } = await client.query<{ existe: boolean }>(
          `SELECT EXISTS (
             SELECT 1 FROM information_schema.columns
              WHERE table_schema = current_schema()
                AND table_name = 'plans_abonnement'
                AND column_name = 'prix_annuel_cad'
           ) AS existe`,
        );
        for (const plan of d.plans ?? []) {
          if (colonneCad[0]?.existe) {
            await client.query(`UPDATE plans_abonnement SET membres_max=$2,annexes_max=$3,
              stockage_octets=$4,prix_annuel_fcfa=$5,publication_enseignements=$6,
              prix_annuel_cad=COALESCE($8,prix_annuel_cad),
              updated_at=now(),updated_by=$7 WHERE code=$1`,
              [plan.code,plan.membres_max,plan.annexes_max,plan.stockage_octets,
               plan.prix_annuel_fcfa,plan.publication_enseignements,req.session.userId,
               plan.prix_annuel_cad ?? null]);
          } else {
            await client.query(`UPDATE plans_abonnement SET membres_max=$2,annexes_max=$3,
              stockage_octets=$4,prix_annuel_fcfa=$5,publication_enseignements=$6,
              updated_at=now(),updated_by=$7 WHERE code=$1`,
              [plan.code,plan.membres_max,plan.annexes_max,plan.stockage_octets,
               plan.prix_annuel_fcfa,plan.publication_enseignements,req.session.userId]);
          }
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "plateforme.reglages_modifies",
          details: { avant, apres: rows[0], packs_prix:d.packs_prix ?? [], packs_prix_canada:d.packs_prix_canada ?? [], plans:d.plans ?? [] },
        });
        await client.query("COMMIT");
        return reply.send({ reglages: rows[0], plans:(await lirePlansAbonnement(client)).map(planJson), packs_prix:await lirePrixPacksEspace(client), packs_prix_canada:await lirePrixPacksCanada(client) });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  // -- Accès Plateforme -----------------------------------------------------
  app.get(
    "/plateforme/acces",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      try {
        const { rows } = await db.query<{
          user_id: string;
          full_name: string;
          email: string;
          role: string;
          droits: string[] | null;
          cree_le: Date | null;
        }>(
          `SELECT u.id AS user_id, u.full_name, u.email, cu.role,
                  ap.droits, ap.cree_le
             FROM church_users cu
             JOIN users u ON u.id = cu.user_id
             LEFT JOIN acces_plateforme ap ON ap.user_id = u.id
            WHERE cu.role IN ('super_admin', 'aide_plateforme')
            ORDER BY u.full_name`,
        );
        const parUtilisateur = new Map<string, (typeof rows)[number]>();
        for (const r of rows) {
          const precedent = parUtilisateur.get(r.user_id);
          if (!precedent || r.role === "super_admin") {
            parUtilisateur.set(r.user_id, r);
          }
        }
        return reply.send({
          acces: [...parUtilisateur.values()].map((r) => ({
            user_id: r.user_id,
            nom: r.full_name,
            email: r.email,
            role: r.role,
            droits:
              r.role === "super_admin" ? DROITS_SUPER_ADMIN : (r.droits ?? []),
            cree_le: r.cree_le,
          })),
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/plateforme/acces",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const parsed = accesSchema.safeParse(req.body);
      if (!parsed.success) {
        return reply.code(400).send({
          error: "invalid_input",
          message: "Données d'accès invalides.",
          details: parsed.error.issues.map((i) => i.message),
        });
      }
      const email = parsed.data.email.toLowerCase();
      const droits = [...new Set(parsed.data.droits)];
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const existant = await client.query<{ id: string; full_name: string }>(
          `SELECT id, full_name FROM users WHERE lower(email) = $1`,
          [email],
        );
        const dejaMembre = (existant.rowCount ?? 0) > 0;
        let userId: string;
        let nom: string;
        if (dejaMembre) {
          userId = existant.rows[0].id;
          nom = existant.rows[0].full_name;
          const acces = await client.query(
            `SELECT 1 FROM church_users
              WHERE user_id = $1 AND role IN ('super_admin', 'aide_plateforme')`,
            [userId],
          );
          if ((acces.rowCount ?? 0) > 0) {
            await client.query("ROLLBACK");
            return reply.code(409).send({
              error: "deja_acces_plateforme",
              message: "Cette personne a déjà un accès Plateforme.",
            });
          }
        } else {
          nom = parsed.data.full_name ?? email.split("@")[0];
          const insere = await client.query<{ id: string }>(
            `INSERT INTO users (email, password_hash, full_name)
             VALUES ($1, NULL, $2) RETURNING id`,
            [email, nom],
          );
          userId = insere.rows[0].id;
        }
        // Ancre de l'accès : l'église active du super_admin si
        // l'utilisateur n'y a pas déjà un rôle (une seule ligne par
        // (utilisateur, église)), sinon la plus ancienne église sans
        // ligne pour lui. L'ancre ne sert qu'à porter le rôle et le
        // jeton : l'aide ne voit jamais le contenu d'une église.
        const ancre = await client.query<{ id: string }>(
          `SELECT c.id FROM churches c
            WHERE NOT EXISTS (
              SELECT 1 FROM church_users cu
              WHERE cu.user_id = $1 AND cu.church_id = c.id
            )
            ORDER BY (c.id = $2) DESC, c.created_at ASC LIMIT 1`,
          [userId, req.session.churchId],
        );
        if ((ancre.rowCount ?? 0) === 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "aucune_eglise_libre",
            message:
              "Cette personne a déjà un rôle dans chaque église : impossible de lui attacher un accès Plateforme.",
          });
        }
        await client.query(
          `INSERT INTO church_users (user_id, church_id, role)
           VALUES ($1, $2, 'aide_plateforme')`,
          [userId, ancre.rows[0].id],
        );
        await client.query(
          `INSERT INTO acces_plateforme (user_id, droits, cree_par)
           VALUES ($1, $2, $3)`,
          [userId, droits, req.session.userId],
        );
        let lienInvitation: string | undefined;
        let expiresAt: Date | undefined;
        if (!dejaMembre) {
          const jeton = await createAuthToken(client, userId, "invitation");
          lienInvitation = inviteLink(jeton.token);
          expiresAt = jeton.expiresAt;
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "plateforme.acces_cree",
          details: {
            invite_id: userId,
            email,
            droits,
            deja_membre: dejaMembre,
          },
        });
        await client.query("COMMIT");
        return reply.code(201).send({
          user: { id: userId, email, full_name: nom },
          deja_membre: dejaMembre,
          ...(lienInvitation
            ? { lien_invitation: lienInvitation, expires_at: expiresAt }
            : {}),
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.delete(
    "/plateforme/acces/:userId",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const userId = (req.params as { userId: string }).userId;
      if (userId === req.session.userId) {
        return reply.code(409).send({
          error: "invalid_input",
          message: "Vous ne pouvez pas révoquer votre propre accès.",
        });
      }
      try {
        const { rows } = await db.query<{ role: string; church_id: string }>(
          `SELECT role, church_id FROM church_users
            WHERE user_id = $1 AND role IN ('super_admin', 'aide_plateforme')`,
          [userId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Cette personne n'a pas d'accès Plateforme.",
          });
        }
        if (rows.some((r) => r.role === "super_admin")) {
          return reply.code(403).send({
            error: "forbidden",
            message:
              "On ne révoque pas l'accès d'un admin de la plateforme par cette route.",
          });
        }
        const egliseIds = [...new Set(rows.map((r) => r.church_id))];
        const client = await db.connect();
        try {
          await client.query("BEGIN");
          await client.query(
            `DELETE FROM refresh_tokens WHERE user_id = $1 AND church_id = ANY($2)`,
            [userId, egliseIds],
          );
          await client.query(
            `DELETE FROM church_users WHERE user_id = $1 AND role = 'aide_plateforme'`,
            [userId],
          );
          await client.query(`DELETE FROM acces_plateforme WHERE user_id = $1`, [
            userId,
          ]);
          await auditLog(client, {
            churchId: req.session.churchId,
            userId: req.session.userId,
            action: "plateforme.acces_revoque",
            details: { invite_id: userId },
          });
          await client.query("COMMIT");
        } catch (e) {
          await client.query("ROLLBACK").catch(() => undefined);
          throw e;
        } finally {
          client.release();
        }
        return reply.send({ ok: true });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  const egliseSchema = z.object({
    nom: z.string().trim().min(2).max(200),
    ville: z.string().trim().min(2).max(120),
    telephone: z.string().trim().min(8).max(30),
    email: z.string().trim().email().max(254),
    pasteur_nom: z.string().trim().min(2).max(200),
  });
  app.get("/plateforme/eglises",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT c.id, c.code, c.code_fidele, c.name AS nom,
                  c.nom_temple, c.temple_reduit, c.city AS ville,
                  c.commune, c.pays, c.country, c.phone AS telephone,
                  c.email, c.status AS statut, c.parent_church_id,
                  c.created_at,
                  (SELECT count(*)::int FROM churches a
                    WHERE a.parent_church_id = c.id) AS annexes,
                  (SELECT count(*)::int FROM members m
                    WHERE m.church_id = c.id AND m.status = 'actif') AS membres_actifs,
                  ab.statut AS abonnement_statut, ab.plan AS abonnement_plan, ab.plan_code AS abonnement_plan_code, ab.membres_max, ab.annexes_max, ab.stockage_octets, ab.publication_enseignements, ab.duree_annees AS abonnement_duree_annees,
                  to_char(ab.date_expiration, 'YYYY-MM-DD') AS date_expiration,
                  CASE WHEN ab.date_expiration IS NULL THEN NULL
                       ELSE ab.date_expiration - CURRENT_DATE END AS jours_restants
             FROM churches c
             LEFT JOIN abonnements ab ON ab.church_id = c.id
            ORDER BY c.parent_church_id NULLS FIRST, c.name
            LIMIT 500`);
        return reply.send({ items: rows });
      } catch (e) { return dbError(reply, e); }
    });
  app.post("/plateforme/eglises",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const parsed = egliseSchema.safeParse(req.body);
      if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Nom, ville, téléphone, Pasteur Principal et courriel obligatoires." });
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        let code = "";
        for (let attempt = 0; attempt < 50; attempt++) {
          code = generateChurchCode();
          const clash = await client.query(
            `SELECT 1 FROM churches WHERE right(code, 4) = $1 OR right(code_fidele, 4) = $1`,
            [code.slice(-4)]);
          if (clash.rowCount === 0) break;
          if (attempt === 49) throw new Error("Impossible de générer un code d'église unique.");
        }
        const { rows } = await client.query(
          `INSERT INTO churches (code, code_fidele, name, city, phone, email, status)
           VALUES ($1,$2,$3,$4,$5,$6,'active')
           RETURNING id, code, code_fidele, name AS nom, city AS ville,
                     phone AS telephone, email, status AS statut, created_at`,
          [code, await tirerCodeFideleLibre((sql, params) => client.query(sql, params)), parsed.data.nom, parsed.data.ville,
           parsed.data.telephone, parsed.data.email.toLowerCase()]);
        await creerEssai(client, rows[0].id);
        await seedCatalogues(client, rows[0].id);
        const emailAdmin = parsed.data.email.toLowerCase();
        const existant = await client.query(
          `SELECT id, password_hash FROM users WHERE lower(email) = $1 FOR UPDATE`,
          [emailAdmin]);
        let adminId = existant.rows[0]?.id as string | undefined;
        let lienInvitation: string | null = null;
        let invitationExpire: Date | null = null;
        if (!adminId) {
          const cree = await client.query(
            `INSERT INTO users (email, password_hash, full_name, phone)
             VALUES ($1,NULL,$2,$3) RETURNING id`,
            [emailAdmin, parsed.data.pasteur_nom, parsed.data.telephone]);
          adminId = cree.rows[0].id;
        }
        await client.query(
          `INSERT INTO church_users (user_id, church_id, role)
           VALUES ($1,$2,'admin_eglise') ON CONFLICT DO NOTHING`,
          [adminId, rows[0].id]);
        const matricule = await generateMatricule(client, parsed.data.pasteur_nom, null, null);
        const membre = await client.query(
          `INSERT INTO members
             (church_id,user_id,matricule,full_name,phone,email,department,fonction,status)
           VALUES ($1,$2,$3,$4,$5,$6,'Conseil de l’église','Pasteur Principal','actif')
           RETURNING id`,
          [rows[0].id, adminId, matricule, parsed.data.pasteur_nom, parsed.data.telephone, emailAdmin]);
        await client.query(
          `INSERT INTO membre_departements (church_id, member_id, departement_id)
           SELECT $1,$2,id FROM departements WHERE church_id=$1 AND nom='Conseil de l’église'
           ON CONFLICT DO NOTHING`,
          [rows[0].id, membre.rows[0].id]);
        if (!existant.rows[0]?.password_hash) {
          const invitation = await createAuthToken(client, adminId!, "invitation");
          lienInvitation = inviteLink(invitation.token);
          invitationExpire = invitation.expiresAt;
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "plateforme.eglise_creee",
          details: { eglise_id: rows[0].id, eglise_nom: rows[0].nom, admin_id: adminId, invitation: lienInvitation != null },
        });
        await client.query("COMMIT");
        return reply.code(201).send({ eglise: rows[0], admin: { id: adminId, email: emailAdmin, nom: parsed.data.pasteur_nom }, lien_invitation: lienInvitation, expires_at: invitationExpire });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally { client.release(); }
    });
  const statutEgliseSchema = z.object({
    statut: z.enum(["active", "suspendue", "en_attente"]).optional(),
    prolonger_jours: z.number().int().min(1).max(3650).optional(),
  }).refine((d) => d.statut || d.prolonger_jours, { message: "Action requise." });
  app.patch("/plateforme/eglises/:id",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const parsed = statutEgliseSchema.safeParse(req.body);
      if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Action invalide." });
      const id = (req.params as { id: string }).id;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const existe = await client.query(`SELECT id FROM churches WHERE id = $1 FOR UPDATE`, [id]);
        if (!existe.rows[0]) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Église introuvable." });
        }
        if (parsed.data.statut) {
          await client.query(`UPDATE churches SET status = $2, updated_at = now() WHERE id = $1`,
            [id, parsed.data.statut]);
        }
        if (parsed.data.prolonger_jours) {
          const reglages = await lireReglages(client);
          await client.query(
            `INSERT INTO abonnements (church_id, plan, plan_code, duree_annees, montant_fcfa, statut,
               date_debut, date_expiration, membres_max, annexes_max, stockage_octets,
               publication_enseignements)
             SELECT $1,'base','base',1,$3,'actif',CURRENT_DATE,CURRENT_DATE + $2::integer,
                    membres_max,annexes_max,stockage_octets,publication_enseignements
               FROM plans_abonnement WHERE code='base'
             ON CONFLICT (church_id) DO UPDATE SET
               plan = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.plan ELSE abonnements.plan END,
               plan_code = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.plan_code ELSE abonnements.plan_code END,
               montant_fcfa = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.montant_fcfa ELSE abonnements.montant_fcfa END,
               membres_max = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.membres_max ELSE abonnements.membres_max END,
               annexes_max = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.annexes_max ELSE abonnements.annexes_max END,
               stockage_octets = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.stockage_octets ELSE abonnements.stockage_octets END,
               publication_enseignements = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN EXCLUDED.publication_enseignements ELSE abonnements.publication_enseignements END,
               statut = CASE WHEN abonnements.statut IN ('gratuit','expire','grace') THEN 'actif' ELSE abonnements.statut END,
               date_expiration = GREATEST(COALESCE(abonnements.date_expiration, CURRENT_DATE), CURRENT_DATE) + $2::integer,
               updated_at = now()`,
            [id, parsed.data.prolonger_jours, reglages.offre_1_an_fcfa]);
        }
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "plateforme.eglise_modifiee",
          details: { eglise_id: id, statut: parsed.data.statut ?? null, prolonger_jours: parsed.data.prolonger_jours ?? null },
        });
        const { rows } = await client.query(
          `SELECT c.id, c.code, c.code_fidele, c.name AS nom, c.city AS ville,
                  c.commune, c.pays, c.country, c.phone AS telephone, c.email,
                  c.status AS statut, c.parent_church_id, c.created_at,
                  ab.statut AS abonnement_statut, ab.plan AS abonnement_plan, ab.plan_code AS abonnement_plan_code, ab.membres_max, ab.annexes_max, ab.stockage_octets, ab.publication_enseignements, ab.duree_annees AS abonnement_duree_annees,
                  to_char(ab.date_expiration, 'YYYY-MM-DD') AS date_expiration,
                  CASE WHEN ab.date_expiration IS NULL THEN NULL
                       ELSE ab.date_expiration - CURRENT_DATE END AS jours_restants
             FROM churches c LEFT JOIN abonnements ab ON ab.church_id = c.id
            WHERE c.id = $1`, [id]);
        await client.query("COMMIT");
        return reply.send({ eglise: rows[0] });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally { client.release(); }
    });

  app.get("/plateforme/support",
    { preHandler: [requireAuth(db), requireRole("super_admin", "aide_plateforme"), exigerDroitPlateforme(db, "assistance")] },
    async (_req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT d.id, d.church_id, c.name AS eglise_nom, c.code AS eglise_code,
                  u.full_name AS demandeur_nom, u.email AS demandeur_email,
                  d.sujet, d.message, d.statut, d.reponse,
                  d.repondu_at, d.created_at
             FROM demandes_support_abonnement d
             JOIN churches c ON c.id = d.church_id
             LEFT JOIN users u ON u.id = d.user_id
            ORDER BY CASE d.statut WHEN 'ouverte' THEN 0 ELSE 1 END,
                     d.created_at DESC
            LIMIT 200`);
        return reply.send({ items: rows });
      } catch (e) { return dbError(reply, e); }
    });
  const reponseSupportSchema = z.object({
    reponse: z.string().trim().min(2).max(4000),
  });
  app.post("/plateforme/support/:id/reponse",
    { preHandler: [requireAuth(db), requireRole("super_admin", "aide_plateforme"), exigerDroitPlateforme(db, "assistance")] },
    async (req, reply) => {
      const parsed = reponseSupportSchema.safeParse(req.body);
      if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Réponse requise." });
      try {
        const { rows } = await db.query(
          `UPDATE demandes_support_abonnement
              SET reponse = $2, repondu_par = $3, repondu_at = now(),
                  statut = 'repondue'
            WHERE id = $1
           RETURNING id, sujet, message, statut, reponse, repondu_at, created_at`,
          [(req.params as { id: string }).id, parsed.data.reponse, req.session.userId]);
        if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Demande introuvable." });
        return reply.send({ demande: rows[0] });
      } catch (e) { return dbError(reply, e); }
    });
  // Création code promo : accents acceptés, code stocké normalisé
  // (NOËL devient NOEL), erreur précise par champ.
  app.get("/plateforme/codes-promo",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (_req, reply) => {
      try {
        const items = await lireCodesPromo(db);
        return reply.send({ items: items.map((r) => ({
          ...r, code: normaliserCodePromo(String(r.code ?? "")),
        })) });
      } catch (e) { return dbError(reply, e); }
    });
  app.post("/plateforme/codes-promo",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const analyse = validerCreationCodePromo(req.body);
      if ("erreurs" in analyse) return reponseErreursChamps(reply, analyse.erreurs);
      const d = analyse.donnees;
      const doublon = () => reply.code(409).send({
        error: "duplicate", champ: "code",
        message: `Ce code promo existe déjà (${d.code}).`,
        erreurs: { code: `Ce code promo existe déjà (${d.code}).` },
        details: [{ champ: "code", message: `Ce code promo existe déjà (${d.code}).` }],
      });
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const existant = await client.query(
          `SELECT 1 FROM codes_promo WHERE ${CODE_PROMO_SQL_NORMALISE} = $1 LIMIT 1`, [d.code]);
        if (existant.rows.length > 0) { await client.query("ROLLBACK"); return doublon(); }
        if (d.cible_eglises === "choisir") {
          const racines = await client.query(
            `SELECT id FROM churches WHERE id=ANY($1::uuid[]) AND parent_church_id IS NULL`,
            [d.eglises_cibles]);
          if (racines.rows.length !== d.eglises_cibles.length) {
            await client.query("ROLLBACK");
            return reponseErreursChamps(reply, [{
              champ: "eglises_cibles",
              message: "Églises ciblées invalides : choisissez des églises racines existantes.",
            }]);
          }
        }
        const { rows } = await client.query<LigneCodePromo>(
          `INSERT INTO codes_promo
             (code,type_reduction,valeur,date_debut,date_fin,debut_at,fin_at,
              utilisations_max,plans_cibles,cible_eglises,eglises_cibles,
              utilisations_max_par_eglise,repetition_annuelle,
              notification_active,notification_avant_jours)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15)
           RETURNING *`,
          [d.code,d.type_reduction,d.valeur,d.date_debut,d.date_fin,d.debut_at,d.fin_at,
           d.utilisations_max,d.plans_cibles,d.cible_eglises,d.eglises_cibles,
           d.utilisations_max_par_eglise,d.repetition_annuelle,
           d.notification_active,d.notification_avant_jours]);
        const ligne = rows[0];
        await ajouterHistoriquePromo(client, ligne.id, "creation", "Code programmé.", req.session.userId);
        await programmerNotificationsPromo(client, ligne);
        await client.query("COMMIT");
        return reply.code(201).send(serialiserCodePromo(
          { ...ligne, code: normaliserCodePromo(String(ligne.code)) },
          await historiqueCodePromo(db, ligne.id)));
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        if ((e as { code?: string })?.code === "23505") return doublon();
        return dbError(reply, e);
      } finally { client.release(); }
    });
  app.post("/plateforme/codes-promo/:id/action",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const { id } = req.params as { id: string };
      const action = (req.body as { action?: string })?.action;
      if (!["pause","reprendre","dupliquer","archiver"].includes(action ?? "")) {
        return reply.code(400).send({ error: "invalid_input", champ: "action",
          message: "Action invalide : pause, reprendre, dupliquer ou archiver." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query<LigneCodePromo>(
          `SELECT * FROM codes_promo WHERE id=$1 FOR UPDATE`, [id]);
        const source = rows[0];
        if (!source) { await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Code introuvable." }); }
        let ligne: LigneCodePromo;
        if (action === "dupliquer") {
          const base = normaliserCodePromo(source.code);
          let code = `${base.slice(0, 34)}-COPIE`;
          for (let n = 2; ; n++) {
            const existe = await client.query(
              `SELECT 1 FROM codes_promo WHERE ${CODE_PROMO_SQL_NORMALISE}=$1`, [code]);
            if (!existe.rows.length) break;
            code = `${base.slice(0, 32)}-COPIE-${n}`;
          }
          const copie = await client.query<LigneCodePromo>(
            `INSERT INTO codes_promo
               (code,type_reduction,valeur,date_debut,date_fin,debut_at,fin_at,actif,
                utilisations,utilisations_max,plans_cibles,cible_eglises,eglises_cibles,
                utilisations_max_par_eglise,repetition_annuelle,notification_active,
                notification_avant_jours)
             VALUES($1,$2,$3,$4,$5,$6,$7,true,0,$8,$9,$10,$11,$12,$13,$14,$15)
             RETURNING *`,
            [code,source.type_reduction,source.valeur,source.date_debut,source.date_fin,
             source.debut_at,source.fin_at,source.utilisations_max,source.plans_cibles ?? [],
             source.cible_eglises ?? "toutes",source.eglises_cibles ?? [],
             source.utilisations_max_par_eglise,source.repetition_annuelle,
             source.notification_active,source.notification_avant_jours]);
          ligne = copie.rows[0];
          await ajouterHistoriquePromo(client, ligne.id, "dupliquer", `Copie de ${base}.`, req.session.userId);
          await programmerNotificationsPromo(client, ligne);
        } else {
          if (action === "reprendre" && source.archive_at) {
            await client.query("ROLLBACK");
            return reply.code(409).send({ error: "archive", message: "Code archivé, reprise impossible." });
          }
          const maj = await client.query<LigneCodePromo>(
            `UPDATE codes_promo SET
               actif=CASE WHEN $2='reprendre' THEN true ELSE false END,
               archive_at=CASE WHEN $2='archiver' THEN now() ELSE archive_at END
             WHERE id=$1 RETURNING *`, [id, action]);
          ligne = maj.rows[0];
          const details = action === "pause" ? "Code mis en pause."
            : action === "reprendre" ? "Code repris." : "Code archivé.";
          await ajouterHistoriquePromo(client, ligne.id, action!, details, req.session.userId);
          if (action === "reprendre") await programmerNotificationsPromo(client, ligne);
        }
        await client.query("COMMIT");
        return reply.send(serialiserCodePromo(
          { ...ligne, code: normaliserCodePromo(String(ligne.code)) },
          await historiqueCodePromo(db, ligne.id)));
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally { client.release(); }
    });
  app.patch("/plateforme/codes-promo/:id",
    { preHandler: [requireAuth(db), requireRole("super_admin")] },
    async (req, reply) => {
      const { id } = req.params as { id: string };
      const actif = (req.body as { actif?: boolean })?.actif;
      if (typeof actif !== "boolean") {
        return reply.code(400).send({ error: "invalid_input", champ: "actif", message: "État actif requis." });
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const avant = await client.query<LigneCodePromo>(
          `SELECT * FROM codes_promo WHERE id=$1 FOR UPDATE`, [id]);
        if (!avant.rows[0]) { await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Code introuvable." }); }
        if (actif && avant.rows[0].archive_at) { await client.query("ROLLBACK");
          return reply.code(409).send({ error: "archive", message: "Code archivé, reprise impossible." }); }
        const { rows } = await client.query<LigneCodePromo>(
          `UPDATE codes_promo SET actif=$2 WHERE id=$1 RETURNING *`, [id, actif]);
        await ajouterHistoriquePromo(client, id, actif ? "reprendre" : "pause",
          actif ? "Code repris." : "Code mis en pause.", req.session.userId);
        if (actif) await programmerNotificationsPromo(client, rows[0]);
        await client.query("COMMIT");
        return reply.send(serialiserCodePromo(rows[0], await historiqueCodePromo(db, id)));
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally { client.release(); }
    });
  app.get("/plateforme/factures",
    { preHandler: [requireAuth(db), requireRole("super_admin", "aide_plateforme"), exigerDroitPlateforme(db, "facturation")] },
    async (_req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT f.id, f.numero, f.montant_fcfa,
                  f.montant_abonnement_fcfa, f.montant_pack_fcfa,
                  f.pack_taille_go, f.pack_duree_annees,
                  f.pack_prix_annuel, f.pack_devise, f.pack_pays,
                  f.devise, f.montant_devise,
                  f.taux_change, f.taux_date, f.taux_source,
                  f.moyen_paiement, f.montant_recu_cad,
                  f.duree_annees, f.statut,
                  f.created_at, c.name AS eglise_nom, c.code AS eglise_code,
                  c.devise AS eglise_devise, c.pays AS eglise_pays
             FROM factures_abonnement f JOIN churches c ON c.id = f.church_id
            ORDER BY f.created_at DESC LIMIT 200`);
        return reply.send({
          items: rows.map((facture: Record<string, unknown>) => ({
            ...facture,
            ...champsPackFacture(facture),
          })),
        });
      } catch (e) { return dbError(reply, e); }
    });
}
