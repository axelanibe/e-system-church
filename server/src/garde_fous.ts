import type { Pool, PoolClient } from "pg";
import type { CodePlanAbonnement } from "./grille_abonnement.js";

/**
 * Garde-fous capacité approuvés par Axel le 26 décembre 2026.
 * Fiches membres et activité réelle séparées.
 * Alertes 80 et 100 pour cent, blocage ajouts seulement.
 * Lecture et culte jamais coupés brutalement.
 */
export interface LimitesGardeFous {
  comptes_actifs_90j: number | null;
  sessions_simultanees: number | null;
  administrateurs: number | null;
  bande_passante_octets_mois: number | null;
  notifications_mois: number | null;
  requetes_api_minute_eglise: number | null;
  imports_jour: number | null;
  exports_jour: number | null;
}

const GO = 1024 * 1024 * 1024;
export const LIMITES_GARDE_FOUS: Record<CodePlanAbonnement, LimitesGardeFous> = {
  gratuit:    { comptes_actifs_90j:50,    sessions_simultanees:10,   administrateurs:2,   bande_passante_octets_mois:5*GO,    notifications_mois:1000,    requetes_api_minute_eglise:60,    imports_jour:2,  exports_jour:5 },
  mission:    { comptes_actifs_90j:300,   sessions_simultanees:50,   administrateurs:5,   bande_passante_octets_mois:20*GO,   notifications_mois:10000,   requetes_api_minute_eglise:300,   imports_jour:5,  exports_jour:20 },
  base:       { comptes_actifs_90j:2000,  sessions_simultanees:250,  administrateurs:15,  bande_passante_octets_mois:100*GO,  notifications_mois:100000,  requetes_api_minute_eglise:1000,  imports_jour:10, exports_jour:50 },
  croissance: { comptes_actifs_90j:6000,  sessions_simultanees:750,  administrateurs:40,  bande_passante_octets_mois:300*GO,  notifications_mois:300000,  requetes_api_minute_eglise:2500,  imports_jour:20, exports_jour:100 },
  grande:     { comptes_actifs_90j:20000, sessions_simultanees:2500, administrateurs:100, bande_passante_octets_mois:1000*GO, notifications_mois:1000000, requetes_api_minute_eglise:7500,  imports_jour:40, exports_jour:200 },
  reseau:     { comptes_actifs_90j:60000, sessions_simultanees:7500, administrateurs:250, bande_passante_octets_mois:3000*GO, notifications_mois:3000000, requetes_api_minute_eglise:20000, imports_jour:80, exports_jour:400 },
  // Sur mesure, limites écrites au devis, jamais illimité réel.
  sur_mesure: { comptes_actifs_90j:null,  sessions_simultanees:null, administrateurs:null, bande_passante_octets_mois:null,   notifications_mois:null,    requetes_api_minute_eglise:null,  imports_jour:null, exports_jour:null },
};

export const REQUETES_API_MINUTE_UTILISATEUR = 120;

export type NiveauAlerte = "ok" | "alerte_80" | "bloque_100";
export function niveauAlerte(usage: number, limite: number | null): NiveauAlerte {
  if (limite === null || limite <= 0) return "ok";
  if (usage >= limite) return "bloque_100";
  if (usage >= limite * 0.8) return "alerte_80";
  return "ok";
}

export interface UsageMensuel {
  notifications: number;
  imports: number;
  exports: number;
  bande_passante_octets: number;
}
export const USAGE_MENSUEL_VIDE: UsageMensuel = {
  notifications: 0, imports: 0, exports: 0, bande_passante_octets: 0,
};

export interface UsageJournalier { imports: number; exports: number; }
export const USAGE_JOURNALIER_VIDE: UsageJournalier = { imports: 0, exports: 0 };

export interface RacinePlanGardeFous {
  racine_id: string;
  plan_code: CodePlanAbonnement;
  type_organisation: string;
  /** Mouvement, cellule et association, grille non validée, alertes sans blocage. */
  organisation_exemptee: boolean;
  limites: LimitesGardeFous;
}

const cacheRacines = new Map<string, { expire: number; valeur: RacinePlanGardeFous }>();
export function viderCacheGardeFous(): void { cacheRacines.clear(); }

/**
 * Racine abonnement et plan, cache court pour chemins chauds.
 * Annexe et tutelle comptent toujours sur la mère racine.
 */
export async function lireRacinePlanGardeFous(
  db: Pool | PoolClient, churchId: string, forcer = false,
): Promise<RacinePlanGardeFous | null> {
  const cache = cacheRacines.get(churchId);
  if (!forcer && cache && cache.expire > Date.now()) return cache.valeur;
  const { rows } = await db.query<any>(
    `WITH RECURSIVE ancetres AS (
       SELECT id, parent_church_id, type_organisation
         FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id, c.parent_church_id, c.type_organisation
         FROM churches c JOIN ancetres a ON c.id = a.parent_church_id
     ), racine AS (
       SELECT id, type_organisation FROM ancetres
        WHERE parent_church_id IS NULL LIMIT 1
     )
     SELECT r.id AS racine_id,
            COALESCE(r.type_organisation, 'eglise') AS type_organisation,
            COALESCE(a.plan_code, 'base') AS plan_code
       FROM racine r
       LEFT JOIN abonnements a ON a.church_id = r.id`,
    [churchId],
  );
  if (!rows[0]?.racine_id) return null;
  const planCode = (rows[0].plan_code in LIMITES_GARDE_FOUS
    ? rows[0].plan_code : "base") as CodePlanAbonnement;
  const typeOrganisation = String(rows[0].type_organisation ?? "eglise");
  const valeur: RacinePlanGardeFous = {
    racine_id: rows[0].racine_id,
    plan_code: planCode,
    type_organisation: typeOrganisation,
    organisation_exemptee: typeOrganisation !== "eglise",
    limites: LIMITES_GARDE_FOUS[planCode],
  };
  cacheRacines.set(churchId, { expire: Date.now() + 60_000, valeur });
  if (cacheRacines.size > 20_000) cacheRacines.clear();
  return valeur;
}

async function racineId(db: Pool | PoolClient, churchId: string): Promise<string> {
  return (await lireRacinePlanGardeFous(db, churchId))?.racine_id ?? churchId;
}

type ChampUsage = keyof UsageMensuel;

/** Incrémente un compteur mensuel de la racine, table absente tolérée. */
export async function incrementerUsage(
  db: Pool | PoolClient, churchId: string, champ: ChampUsage, quantite = 1,
): Promise<void> {
  try {
    const racine = await racineId(db, churchId);
    await db.query(
      `INSERT INTO usage_mensuel_eglise(church_id, mois, ${champ})
       VALUES($1, date_trunc('month', CURRENT_DATE)::date, $2)
       ON CONFLICT(church_id, mois)
       DO UPDATE SET ${champ} = usage_mensuel_eglise.${champ} + EXCLUDED.${champ}`,
      [racine, quantite],
    );
  } catch (e: any) {
    if (e?.code !== "42P01") throw e;
  }
}

export async function lireUsageMensuel(
  db: Pool | PoolClient, churchId: string,
): Promise<UsageMensuel> {
  try {
    const racine = await racineId(db, churchId);
    const { rows } = await db.query<any>(
      `SELECT notifications, imports, exports, bande_passante_octets
         FROM usage_mensuel_eglise
        WHERE church_id=$1 AND mois=date_trunc('month', CURRENT_DATE)::date`,
      [racine],
    );
    if (!rows.length) return { ...USAGE_MENSUEL_VIDE };
    return {
      notifications: Number(rows[0].notifications),
      imports: Number(rows[0].imports),
      exports: Number(rows[0].exports),
      bande_passante_octets: Number(rows[0].bande_passante_octets),
    };
  } catch (e: any) {
    if (e?.code === "42P01") return { ...USAGE_MENSUEL_VIDE };
    throw e;
  }
}

export async function lireUsageJournalier(
  db: Pool | PoolClient, churchId: string,
): Promise<UsageJournalier> {
  try {
    const racine = await racineId(db, churchId);
    const { rows } = await db.query<any>(
      `SELECT imports, exports FROM usage_journalier_eglise
        WHERE church_id=$1 AND jour=CURRENT_DATE`,
      [racine],
    );
    if (!rows.length) return { ...USAGE_JOURNALIER_VIDE };
    return { imports: Number(rows[0].imports), exports: Number(rows[0].exports) };
  } catch (e: any) {
    if (e?.code === "42P01") return { ...USAGE_JOURNALIER_VIDE };
    throw e;
  }
}

/** Compteur API minute en mémoire instance, écritures seulement. */
const compteursApi = new Map<string, number[]>();
export function verifierDebitApi(
  cle: string, limite: number | null, maintenant = Date.now(),
): boolean {
  if (limite === null) return true;
  const recentes = (compteursApi.get(cle) ?? []).filter((t) => maintenant - t < 60_000);
  if (recentes.length >= limite) {
    compteursApi.set(cle, recentes);
    return false;
  }
  recentes.push(maintenant);
  compteursApi.set(cle, recentes);
  if (compteursApi.size > 20_000) {
    for (const [k, v] of compteursApi) {
      if (v.every((t) => maintenant - t >= 60_000)) compteursApi.delete(k);
    }
  }
  return true;
}

/**
 * Blocage ajouts lourds seulement. Notifications, imports et
 * exports s'arrêtent aussi au plafond bande passante.
 * Lecture, texte et culte gardés.
 */
export async function gardeFouBloque(
  db: Pool | PoolClient, churchId: string,
  champ: "notifications" | "imports" | "exports" | "bande_passante_octets",
): Promise<boolean> {
  const racine = await lireRacinePlanGardeFous(db, churchId);
  if (!racine || racine.organisation_exemptee) return false;
  const limites = racine.limites;
  const mensuel = await lireUsageMensuel(db, racine.racine_id);
  if (
    limites.bande_passante_octets_mois !== null &&
    mensuel.bande_passante_octets >= limites.bande_passante_octets_mois
  ) return true;
  if (champ === "bande_passante_octets") return false;
  if (champ === "notifications") {
    return limites.notifications_mois !== null &&
      mensuel.notifications >= limites.notifications_mois;
  }
  const limite = champ === "imports" ? limites.imports_jour : limites.exports_jour;
  if (limite === null) return false;
  const journalier = await lireUsageJournalier(db, racine.racine_id);
  return journalier[champ] >= limite;
}

/** Incrémente imports ou exports du jour sur la racine. */
export async function incrementerUsageJour(
  db: Pool | PoolClient, churchId: string, champ: "imports" | "exports",
): Promise<void> {
  try {
    const racine = await racineId(db, churchId);
    await db.query(
      `INSERT INTO usage_journalier_eglise(church_id, jour, ${champ})
       VALUES($1, CURRENT_DATE, 1)
       ON CONFLICT(church_id, jour)
       DO UPDATE SET ${champ} = usage_journalier_eglise.${champ} + 1`,
      [racine],
    );
  } catch (e: any) {
    if (e?.code !== "42P01") throw e;
  }
}

export interface UsageComptesGardeFous {
  administrateurs: number;
  comptes_actifs_90j: number;
  sessions_simultanees: number;
  utilisateur_actif_90j: boolean;
  utilisateur_session_recente: boolean;
}

/**
 * Administrateurs distincts racine et descendants.
 * Actif 90 jours, jeton refresh créé ou utilisé dans la période.
 * Session simultanée, utilisateur distinct avec jeton courant
 * créé pendant la durée JWT, 30 minutes web, 2 heures mobile.
 * Approximation honnête, aucun suivi permanent ajouté.
 */
export async function lireUsageComptesGardeFous(
  db: Pool | PoolClient, churchId: string, userId?: string,
): Promise<UsageComptesGardeFous> {
  const racine = await racineId(db, churchId);
  const { rows } = await db.query<any>(
    `WITH RECURSIVE descendantes AS (
       SELECT id FROM churches WHERE id = $1
       UNION ALL
       SELECT c.id FROM churches c JOIN descendantes d ON c.parent_church_id = d.id
     )
     SELECT
       (SELECT count(DISTINCT cu.user_id) FROM church_users cu
         WHERE cu.church_id IN (SELECT id FROM descendantes)
           AND cu.role = 'admin_eglise')::bigint AS administrateurs,
       (SELECT count(DISTINCT rt.user_id) FROM refresh_tokens rt
         WHERE rt.church_id IN (SELECT id FROM descendantes)
           AND (rt.created_at >= now() - interval '90 days'
             OR rt.used_at >= now() - interval '90 days'))::bigint AS comptes_actifs_90j,
       (SELECT count(DISTINCT rt.user_id) FROM refresh_tokens rt
         WHERE rt.church_id IN (SELECT id FROM descendantes)
           AND rt.used_at IS NULL AND rt.expires_at > now()
           AND rt.created_at >= now() - CASE WHEN rt.channel = 'web'
             THEN interval '30 minutes' ELSE interval '2 hours' END)::bigint AS sessions_simultanees,
       EXISTS (SELECT 1 FROM refresh_tokens rt
         WHERE rt.church_id IN (SELECT id FROM descendantes)
           AND rt.user_id = $2
           AND (rt.created_at >= now() - interval '90 days'
             OR rt.used_at >= now() - interval '90 days')) AS utilisateur_actif_90j,
       EXISTS (SELECT 1 FROM refresh_tokens rt
         WHERE rt.church_id IN (SELECT id FROM descendantes)
           AND rt.user_id = $2
           AND rt.used_at IS NULL AND rt.expires_at > now()
           AND rt.created_at >= now() - CASE WHEN rt.channel = 'web'
             THEN interval '30 minutes' ELSE interval '2 hours' END) AS utilisateur_session_recente`,
    [racine, userId ?? null],
  );
  return {
    administrateurs: Number(rows[0]?.administrateurs ?? 0),
    comptes_actifs_90j: Number(rows[0]?.comptes_actifs_90j ?? 0),
    sessions_simultanees: Number(rows[0]?.sessions_simultanees ?? 0),
    utilisateur_actif_90j: rows[0]?.utilisateur_actif_90j === true,
    utilisateur_session_recente: rows[0]?.utilisateur_session_recente === true,
  };
}

export type RaisonBlocageSession = "comptes_actifs_90j" | "sessions_simultanees";
export interface ControleNouvelleSession {
  bloque: boolean;
  raison: RaisonBlocageSession | null;
  racine: RacinePlanGardeFous | null;
  usage: UsageComptesGardeFous | null;
}

const ROLES_CULTE_GARDES = new Set([
  "super_admin", "aide_plateforme", "admin_eglise", "tresorier",
  "responsable_culte", "accueil_culte", "regie_culte",
]);

/**
 * Nouvelle activation seulement. Compte déjà actif, session déjà
 * récente et rôles culte gardés. Sessions existantes jamais coupées.
 */
export async function verifierNouvelleSessionGardeFous(
  db: Pool | PoolClient, churchId: string, userId: string, role: string,
): Promise<ControleNouvelleSession> {
  const racine = await lireRacinePlanGardeFous(db, churchId, true);
  if (!racine || racine.organisation_exemptee || ROLES_CULTE_GARDES.has(role)) {
    return { bloque: false, raison: null, racine, usage: null };
  }
  const usage = await lireUsageComptesGardeFous(db, racine.racine_id, userId);
  const limiteActifs = racine.limites.comptes_actifs_90j;
  if (!usage.utilisateur_actif_90j && limiteActifs !== null &&
      usage.comptes_actifs_90j >= limiteActifs) {
    return { bloque: true, raison: "comptes_actifs_90j", racine, usage };
  }
  const limiteSessions = racine.limites.sessions_simultanees;
  if (!usage.utilisateur_session_recente && limiteSessions !== null &&
      usage.sessions_simultanees >= limiteSessions) {
    return { bloque: true, raison: "sessions_simultanees", racine, usage };
  }
  return { bloque: false, raison: null, racine, usage };
}

/** Verrou transactionnel racine, course dimanche limitée. */
export async function verrouillerRacineGardeFous(
  client: PoolClient, racineId: string,
): Promise<void> {
  await client.query(
    `SELECT pg_advisory_xact_lock(hashtext($1))`,
    [`garde-fous:${racineId}`],
  );
}

/** Écriture lourde, média ou gros corps, texte ordinaire gardé. */
export function estEcritureLourde(
  methode: string, url: string, contentLength: unknown,
): boolean {
  if (methode === "GET" || methode === "HEAD" || methode === "OPTIONS") return false;
  const octets = Number(contentLength ?? 0);
  if (Number.isFinite(octets) && octets >= 256 * 1024) return true;
  const chemin = url.split("?")[0].toLowerCase();
  return /(import|upload|morceaux|contenu-binaire|\/photo|\/logo|media)/.test(chemin);
}

/** Présences, accueil et envoi culte exemptés du plafond API église. */
export function estEcritureCulteEssentielle(url: string): boolean {
  const chemin = url.split("?")[0];
  return chemin === "/presences/pointer" ||
    chemin === "/presences/visiteur" ||
    chemin.startsWith("/centre-accueil/demandes") ||
    chemin.startsWith("/projection-tablette/demandes");
}
