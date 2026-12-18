import type { Pool, PoolClient } from "pg";

export type EtatCodePromo = "programme" | "actif" | "pause" | "termine" | "archive";
export type CibleEglisesPromo = "toutes" | "nouvelles" | "essai" | "abonnees" | "choisir";
export const PLANS_CIBLES_PROMO = ["mission", "base", "croissance", "grande", "reseau", "sur_mesure"] as const;
export const CIBLES_EGLISES_PROMO: CibleEglisesPromo[] = ["toutes", "nouvelles", "essai", "abonnees", "choisir"];

export interface LigneCodePromo {
  id: string; code: string; type_reduction: string; valeur: number;
  date_debut: string | Date | null; date_fin: string | Date | null;
  debut_at: string | Date | null; fin_at: string | Date | null;
  actif: boolean; archive_at: string | Date | null;
  plans_cibles: string[] | null; cible_eglises: string | null;
  eglises_cibles: string[] | null; utilisations: number;
  utilisations_max: number | null; utilisations_max_par_eglise: number | null;
  repetition_annuelle: boolean; notification_active: boolean;
  notification_avant_jours: number; created_at: string | Date;
  utilisations_cycle?: number | string | null;
  [cle: string]: unknown;
}

function dateOuNull(v: unknown, finJour = false): Date | null {
  if (!v) return null;
  const texte = v instanceof Date ? v.toISOString() : String(v);
  const d = new Date(texte.length === 10 ? `${texte}T00:00:00.000Z` : texte);
  if (Number.isNaN(d.getTime())) return null;
  if (finJour && texte.length === 10) d.setUTCHours(23, 59, 59, 999);
  return d;
}
function anneeSuivante(d: Date): Date {
  const dernier = new Date(Date.UTC(d.getUTCFullYear() + 1, d.getUTCMonth() + 1, 0)).getUTCDate();
  return new Date(Date.UTC(d.getUTCFullYear() + 1, d.getUTCMonth(), Math.min(d.getUTCDate(), dernier),
    d.getUTCHours(), d.getUTCMinutes(), d.getUTCSeconds(), d.getUTCMilliseconds()));
}
export function cycleCodePromo(ligne: LigneCodePromo, maintenant = new Date()) {
  let debut = dateOuNull(ligne.debut_at) ?? dateOuNull(ligne.date_debut);
  let fin = dateOuNull(ligne.fin_at) ?? dateOuNull(ligne.date_fin, true);
  if (debut && fin && ligne.repetition_annuelle) {
    while (fin.getTime() < maintenant.getTime()) {
      debut = anneeSuivante(debut); fin = anneeSuivante(fin);
    }
  }
  return { debut, fin };
}
export function etatCodePromo(ligne: LigneCodePromo, maintenant = new Date()): EtatCodePromo {
  if (ligne.archive_at) return "archive";
  if (!ligne.actif) return "pause";
  const { debut, fin } = cycleCodePromo(ligne, maintenant);
  if (debut && maintenant < debut) return "programme";
  if (fin && maintenant > fin) return "termine";
  return "actif";
}
export function serialiserCodePromo(ligne: LigneCodePromo, historique: unknown[] = [], maintenant = new Date()) {
  const { debut, fin } = cycleCodePromo(ligne, maintenant);
  const iso = (d: Date | null) => d?.toISOString() ?? null;
  const jour = (d: Date | null) => d?.toISOString().slice(0, 10) ?? null;
  return {
    ...ligne,
    date_debut: jour(dateOuNull(ligne.debut_at) ?? dateOuNull(ligne.date_debut)),
    date_fin: jour(dateOuNull(ligne.fin_at) ?? dateOuNull(ligne.date_fin)),
    debut_at: iso(dateOuNull(ligne.debut_at) ?? dateOuNull(ligne.date_debut)),
    fin_at: iso(dateOuNull(ligne.fin_at) ?? dateOuNull(ligne.date_fin, true)),
    archive_at: iso(dateOuNull(ligne.archive_at)),
    plans_cibles: ligne.plans_cibles ?? [],
    cible_eglises: ligne.cible_eglises ?? "toutes",
    eglises_cibles: ligne.eglises_cibles ?? [],
    utilisations_cycle: Number(ligne.utilisations_cycle ?? ligne.utilisations ?? 0),
    cycle_debut: iso(debut), cycle_fin: iso(fin),
    etat: etatCodePromo(ligne, maintenant), historique,
  };
}
export async function historiqueCodePromo(db: Pool | PoolClient, id: string) {
  const { rows } = await db.query(
    `SELECT action, details, created_at FROM codes_promo_historique
      WHERE code_promo_id=$1 ORDER BY created_at DESC LIMIT 50`, [id]);
  return rows;
}
export async function ajouterHistoriquePromo(db: Pool | PoolClient, id: string, action: string,
  details: string, acteurUserId?: string | null) {
  await db.query(
    `INSERT INTO codes_promo_historique(code_promo_id,action,details,acteur_user_id)
     VALUES($1,$2,$3,$4)`, [id, action, details, acteurUserId ?? null]);
}
export async function lireCodesPromo(db: Pool | PoolClient) {
  const { rows } = await db.query<LigneCodePromo>(
    `SELECT p.*,
       (SELECT count(*)::int FROM codes_promo_utilisations u
         WHERE u.code_promo_id=p.id) AS utilisations_cycle
       FROM codes_promo p ORDER BY p.created_at DESC`);
  // Le compte cycle exact est recalculé après cycle annuel connu.
  const items = [];
  for (const ligne of rows) {
    const { debut, fin } = cycleCodePromo(ligne);
    if (debut && fin) {
      const compte = await db.query<{ total: number }>(
        `SELECT count(*)::int AS total FROM codes_promo_utilisations
          WHERE code_promo_id=$1 AND created_at >= $2 AND created_at <= $3`,
        [ligne.id, debut.toISOString(), fin.toISOString()]);
      ligne.utilisations_cycle = compte.rows[0]?.total ?? 0;
    }
    items.push(serialiserCodePromo(ligne, await historiqueCodePromo(db, ligne.id)));
  }
  return items;
}
export async function egliseCiblePromo(db: Pool | PoolClient, ligne: LigneCodePromo, churchId: string) {
  const cible = ligne.cible_eglises ?? "toutes";
  if (cible === "toutes") return true;
  if (cible === "choisir") return (ligne.eglises_cibles ?? []).includes(churchId);
  const { rows } = await db.query<{ ok: boolean }>(
    `SELECT CASE $2
       WHEN 'nouvelles' THEN c.created_at >= now() - interval '30 days'
       WHEN 'essai' THEN COALESCE(a.statut,'')='essai'
       WHEN 'abonnees' THEN COALESCE(a.statut,'')='actif'
       ELSE false END AS ok
       FROM churches c LEFT JOIN abonnements a ON a.church_id=c.id
      WHERE c.id=$1 AND c.parent_church_id IS NULL`, [churchId, cible]);
  return rows[0]?.ok === true;
}
export async function usagesCyclePromo(db: Pool | PoolClient, ligne: LigneCodePromo, churchId?: string) {
  const { debut, fin } = cycleCodePromo(ligne);
  const params: unknown[] = [ligne.id];
  let filtre = "";
  if (debut && fin) { params.push(debut.toISOString(), fin.toISOString()); filtre += ` AND created_at >= $2 AND created_at <= $3`; }
  const total = await db.query<{ total: number }>(
    `SELECT count(*)::int AS total FROM codes_promo_utilisations WHERE code_promo_id=$1${filtre}`, params);
  let eglise = 0;
  if (churchId) {
    const r = await db.query<{ total: number }>(
      `SELECT count(*)::int AS total FROM codes_promo_utilisations
        WHERE code_promo_id=$1 AND church_id=$${params.length + 1}${filtre}`,
      [...params, churchId]);
    eglise = r.rows[0]?.total ?? 0;
  }
  // Anciennes utilisations sans ligne détaillée restent comptées au total.
  const detaille = total.rows[0]?.total ?? 0;
  return { total: Math.max(detaille, Number(ligne.utilisations ?? 0) && detaille === 0 ? Number(ligne.utilisations) : detaille), eglise };
}
export interface RefusCodePromo { error: string; message: string }
const NOMS_PLANS_PROMO: Record<string, string> = {
  mission: "Mission", base: "Base", croissance: "Croissance",
  grande: "Grande", reseau: "Réseau", sur_mesure: "Sur mesure",
};
function jourLisible(d: Date | null): string {
  if (!d) return "";
  const p = (n: number) => String(n).padStart(2, "0");
  return `${p(d.getUTCDate())}/${p(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;
}
/**
 * Raison exacte du refus, période, plan ciblé, église ciblée
 * ou plafond. Null si le code est utilisable ici maintenant.
 * Aucun message générique, la personne sait quoi corriger.
 */
export async function raisonRefusPromo(db: Pool | PoolClient, ligne: LigneCodePromo,
  planCode: string, churchId?: string): Promise<RefusCodePromo | null> {
  const etat = etatCodePromo(ligne);
  const { debut, fin } = cycleCodePromo(ligne);
  if (etat === "archive") return { error: "code_archive", message: "Ce code est archivé." };
  if (etat === "pause") return { error: "code_en_pause", message: "Ce code est en pause." };
  if (etat === "programme") {
    return { error: "code_programme", message: `Ce code commence le ${jourLisible(debut)}.` };
  }
  if (etat === "termine") {
    return { error: "code_termine", message: `Ce code a pris fin le ${jourLisible(fin)}.` };
  }
  const plans = ligne.plans_cibles ?? [];
  if (plans.length && !plans.includes(planCode)) {
    const noms = plans.map((p) => NOMS_PLANS_PROMO[p] ?? p).join(", ");
    return { error: "code_plan_non_cible", message: `Ce code vise les plans ${noms}. Choisissez un de ces plans.` };
  }
  if (churchId && !(await egliseCiblePromo(db, ligne, churchId))) {
    const cible = ligne.cible_eglises ?? "toutes";
    const message = cible === "nouvelles"
      ? "Ce code vise les nouvelles églises, 30 jours ou moins."
      : cible === "essai"
        ? "Ce code vise les églises en essai."
        : cible === "abonnees"
          ? "Ce code vise les églises abonnées."
          : "Ce code ne vise pas cette église.";
    return { error: "code_eglise_non_ciblee", message };
  }
  const usages = await usagesCyclePromo(db, ligne, churchId);
  if (ligne.utilisations_max !== null && usages.total >= ligne.utilisations_max) {
    return { error: "code_plafond_atteint", message: "Ce code a atteint son nombre d'utilisations." };
  }
  if (churchId && ligne.utilisations_max_par_eglise !== null
      && usages.eglise >= ligne.utilisations_max_par_eglise) {
    return { error: "code_plafond_eglise", message: "Cette église a déjà utilisé ce code." };
  }
  return null;
}
export async function promoEligible(db: Pool | PoolClient, ligne: LigneCodePromo,
  planCode: string, churchId?: string) {
  return (await raisonRefusPromo(db, ligne, planCode, churchId)) === null;
}
export async function programmerNotificationsPromo(db: Pool | PoolClient, ligne: LigneCodePromo) {
  if (!ligne.notification_active || ligne.archive_at || !ligne.actif) return 0;
  const { debut, fin } = cycleCodePromo(ligne);
  if (!debut || !fin || fin < new Date()) return 0;
  const envoyerLe = new Date(debut.getTime() - Number(ligne.notification_avant_jours ?? 0) * 86400000);
  const cible = ligne.cible_eglises ?? "toutes";
  const { rows } = await db.query<{ church_id: string; user_id: string }>(
    `SELECT c.id AS church_id, cu.user_id
       FROM churches c JOIN church_users cu ON cu.church_id=c.id AND cu.role='admin_eglise'
       LEFT JOIN abonnements a ON a.church_id=c.id
      WHERE c.parent_church_id IS NULL
        AND ($1='toutes'
          OR ($1='choisir' AND c.id=ANY($2::uuid[]))
          OR ($1='nouvelles' AND c.created_at >= now() - interval '30 days')
          OR ($1='essai' AND a.statut='essai')
          OR ($1='abonnees' AND a.statut='actif'))`,
    [cible, ligne.eglises_cibles ?? []]);
  let creees = 0;
  for (const r of rows) {
    const cle = `code-promo:${ligne.id}:${debut.toISOString()}`;
    const ins = await db.query(
      `INSERT INTO notifications(church_id,user_id,canal,titre,message,statut,type,reference_id,envoyer_le,cle_dedoublonnage)
       VALUES($1,$2,'application','Code promo',$3,'en_attente','code_promo',$4,$5,$6)
       ON CONFLICT DO NOTHING RETURNING id`,
      [r.church_id, r.user_id,
       `Code ${ligne.code}, réduction ${ligne.type_reduction === "pourcentage" ? `${ligne.valeur} %` : `${ligne.valeur} FCFA`}, du ${debut.toISOString().slice(0,10)} au ${fin.toISOString().slice(0,10)}.`,
       ligne.id, envoyerLe.toISOString(), cle]);
    creees += ins.rowCount ?? 0;
  }
  if (creees) await ajouterHistoriquePromo(db, ligne.id, "notification", `${creees} notification(s) programmée(s).`);
  return creees;
}
