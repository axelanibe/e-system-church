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

type ChampUsage = keyof UsageMensuel;

/** Incrémente un compteur du mois, table absente tolérée avant migration. */
export async function incrementerUsage(
  db: Pool | PoolClient, churchId: string, champ: ChampUsage, quantite = 1,
): Promise<void> {
  try {
    await db.query(
      `INSERT INTO usage_mensuel_eglise(church_id, mois, ${champ})
       VALUES($1, date_trunc('month', CURRENT_DATE)::date, $2)
       ON CONFLICT(church_id, mois)
       DO UPDATE SET ${champ} = usage_mensuel_eglise.${champ} + EXCLUDED.${champ}`,
      [churchId, quantite],
    );
  } catch (e: any) {
    if (e?.code !== "42P01") throw e;
  }
}

export async function lireUsageMensuel(
  db: Pool | PoolClient, churchId: string,
): Promise<UsageMensuel> {
  try {
    const { rows } = await db.query<any>(
      `SELECT notifications, imports, exports, bande_passante_octets
         FROM usage_mensuel_eglise
        WHERE church_id=$1 AND mois=date_trunc('month', CURRENT_DATE)::date`,
      [churchId],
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

import { lireQuotaAbonnement } from "./quota_abonnement.js";

/** Vrai si le compteur du mois a atteint la limite du plan. */
export async function gardeFouBloque(
  db: Pool | PoolClient, churchId: string,
  champ: "notifications" | "imports" | "exports" | "bande_passante_octets",
): Promise<boolean> {
  const quota = await lireQuotaAbonnement(db, churchId);
  if (!quota) return false;
  const limites = LIMITES_GARDE_FOUS[quota.plan_code];
  const limite = champ === "notifications" ? limites.notifications_mois
    : champ === "imports" ? limites.imports_jour
    : champ === "exports" ? limites.exports_jour
    : limites.bande_passante_octets_mois;
  if (limite === null) return false;
  if (champ === "imports" || champ === "exports") {
    try {
      const { rows } = await db.query<any>(
        `SELECT ${champ} AS n FROM usage_journalier_eglise
          WHERE church_id=$1 AND jour=CURRENT_DATE`, [churchId]);
      return Number(rows[0]?.n ?? 0) >= limite;
    } catch (e: any) {
      if (e?.code === "42P01") return false;
      throw e;
    }
  }
  const usage = await lireUsageMensuel(db, churchId);
  return usage[champ] >= limite;
}

/** Incrémente imports ou exports du jour. */
export async function incrementerUsageJour(
  db: Pool | PoolClient, churchId: string, champ: "imports" | "exports",
): Promise<void> {
  try {
    await db.query(
      `INSERT INTO usage_journalier_eglise(church_id, jour, ${champ})
       VALUES($1, CURRENT_DATE, 1)
       ON CONFLICT(church_id, jour)
       DO UPDATE SET ${champ} = usage_journalier_eglise.${champ} + 1`,
      [churchId],
    );
  } catch (e: any) {
    if (e?.code !== "42P01") throw e;
  }
}
