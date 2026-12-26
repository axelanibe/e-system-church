import type { Pool, PoolClient } from "pg";

export type CodePlanAbonnement =
  | "gratuit" | "mission" | "base" | "croissance" | "grande" | "reseau" | "sur_mesure";

export interface PlanAbonnement {
  code: CodePlanAbonnement;
  nom: string;
  membres_max: number | null;
  annexes_max: number | null;
  stockage_octets: number | null;
  prix_annuel_fcfa: number;
  prix_annuel_cad: number;
  publication_enseignements: boolean;
  ordre: number;
  actif: boolean;
}

// Gratuit Mission 0 Go, Base et plus 1 Go inclus, packs payants ensuite.
export const PLANS_ABONNEMENT_DEFAUTS: PlanAbonnement[] = [
  { code:"gratuit", nom:"Gratuit", membres_max:50, annexes_max:0, stockage_octets:0, prix_annuel_fcfa:0, prix_annuel_cad:0, publication_enseignements:false, ordre:1, actif:true },
  { code:"mission", nom:"Mission", membres_max:500, annexes_max:1, stockage_octets:0, prix_annuel_fcfa:60000, prix_annuel_cad:348, publication_enseignements:true, ordre:2, actif:true },
  { code:"base", nom:"Base", membres_max:5000, annexes_max:5, stockage_octets:1024*1024*1024, prix_annuel_fcfa:150000, prix_annuel_cad:708, publication_enseignements:true, ordre:3, actif:true },
  { code:"croissance", nom:"Croissance", membres_max:15000, annexes_max:15, stockage_octets:1024*1024*1024, prix_annuel_fcfa:300000, prix_annuel_cad:1188, publication_enseignements:true, ordre:4, actif:true },
  { code:"grande", nom:"Grande église", membres_max:50000, annexes_max:50, stockage_octets:1024*1024*1024, prix_annuel_fcfa:600000, prix_annuel_cad:2148, publication_enseignements:true, ordre:5, actif:true },
  { code:"reseau", nom:"Réseau", membres_max:150000, annexes_max:150, stockage_octets:1024*1024*1024, prix_annuel_fcfa:1200000, prix_annuel_cad:4188, publication_enseignements:true, ordre:6, actif:true },
  { code:"sur_mesure", nom:"Sur mesure", membres_max:null, annexes_max:null, stockage_octets:0, prix_annuel_fcfa:2500000, prix_annuel_cad:7500, publication_enseignements:true, ordre:7, actif:true },
];

export const GRACE_RENOUVELLEMENT_JOURS = 5;
// Million, seuil sur mesure validé Axel le 26 décembre 2026.
export const PRIX_MILLION_FCFA = 8_000_000;
export const PRIX_MILLION_CAD = 20_000;
export const TAXES_EN_SUS_CAD = true;

export function prixPlanDuree(plan: PlanAbonnement, dureeAnnees: number): number {
  if (plan.code === "gratuit") return 0;
  const remise = dureeAnnees === 3 ? 0.9 : dureeAnnees === 10 ? 0.8 : 1;
  return Math.round(plan.prix_annuel_fcfa * dureeAnnees * remise);
}

export function prixPlanDureeCad(plan: PlanAbonnement, dureeAnnees: number): number {
  if (plan.code === "gratuit") return 0;
  const remise = dureeAnnees === 3 ? 0.9 : dureeAnnees === 10 ? 0.8 : 1;
  return Math.round(plan.prix_annuel_cad * dureeAnnees * remise);
}

export async function lirePlansAbonnement(db: Pool | PoolClient): Promise<PlanAbonnement[]> {
  const { rows: table } = await db.query<{ existe:boolean }>(
    `SELECT to_regclass('plans_abonnement') IS NOT NULL AS existe`);
  if (!table[0]?.existe) return PLANS_ABONNEMENT_DEFAUTS.map(p=>({...p}));
  const { rows: colonneCad } = await db.query<{ existe:boolean }>(
    `SELECT EXISTS (
       SELECT 1 FROM information_schema.columns
        WHERE table_schema = current_schema()
          AND table_name = 'plans_abonnement'
          AND column_name = 'prix_annuel_cad'
     ) AS existe`);
  const cadSql = colonneCad[0]?.existe ? "prix_annuel_cad" : "NULL::numeric AS prix_annuel_cad";
  const { rows } = await db.query<any>(
    `SELECT code,nom,membres_max,annexes_max,stockage_octets,
            prix_annuel_fcfa,${cadSql},publication_enseignements,ordre,actif
       FROM plans_abonnement WHERE actif=true ORDER BY ordre`);
  if (!rows.length) return PLANS_ABONNEMENT_DEFAUTS.map(p=>({...p}));
  return rows.map((r:any)=>({
    code:r.code, nom:r.nom,
    membres_max:r.membres_max===null?null:Number(r.membres_max),
    annexes_max:r.annexes_max===null?null:Number(r.annexes_max),
    stockage_octets:r.stockage_octets===null?null:Number(r.stockage_octets),
    prix_annuel_fcfa:Number(r.prix_annuel_fcfa),
    prix_annuel_cad:r.prix_annuel_cad===null || r.prix_annuel_cad===undefined
      ? (PLANS_ABONNEMENT_DEFAUTS.find(p=>p.code===r.code)?.prix_annuel_cad ?? 0)
      : Number(r.prix_annuel_cad),
    publication_enseignements:r.publication_enseignements===true,
    ordre:Number(r.ordre), actif:r.actif===true,
  }));
}

export async function lirePlanAbonnement(db: Pool|PoolClient, code?: string|null) {
  const plans = await lirePlansAbonnement(db);
  return plans.find(p=>p.code===code) ?? plans.find(p=>p.code==="base")!;
}

export interface UsageAbonnement {
  racine_id:string; membres:number; annexes:number; stockage_octets:number;
}

export async function lireUsageAbonnement(db:Pool|PoolClient, churchId:string):Promise<UsageAbonnement|null> {
  const {rows}=await db.query<any>(`
    WITH RECURSIVE ancetres AS (
      SELECT id,parent_church_id FROM churches WHERE id=$1
      UNION ALL SELECT c.id,c.parent_church_id FROM churches c JOIN ancetres a ON c.id=a.parent_church_id
    ), racine AS (SELECT id FROM ancetres WHERE parent_church_id IS NULL LIMIT 1),
    descendantes AS (
      SELECT id,parent_church_id FROM churches WHERE id=(SELECT id FROM racine)
      UNION ALL SELECT c.id,c.parent_church_id FROM churches c JOIN descendantes d ON c.parent_church_id=d.id
    )
    SELECT (SELECT id FROM racine) AS racine_id,
      (SELECT count(*) FROM members m WHERE m.church_id IN (SELECT id FROM descendantes)
         AND m.status IN ('actif','nouveau_converti'))::bigint AS membres,
      GREATEST((SELECT count(*) FROM descendantes)-1,0)::bigint AS annexes,
      COALESCE((SELECT sum(p.audio_taille_octets) FROM predications p
        WHERE p.church_id IN (SELECT id FROM descendantes)
          AND p.audio_cle_stockage IS NOT NULL),0)::bigint AS stockage_octets`,[churchId]);
  if(!rows[0]?.racine_id)return null;
  return {racine_id:rows[0].racine_id,membres:Number(rows[0].membres),annexes:Number(rows[0].annexes),stockage_octets:Number(rows[0].stockage_octets)};
}

export function planRecommande(plans:PlanAbonnement[], usage:UsageAbonnement) {
  return plans.find(p =>
    (p.membres_max===null || usage.membres<=p.membres_max) &&
    (p.annexes_max===null || usage.annexes<=p.annexes_max)
  ) ?? plans[plans.length-1];
}

export function planJson(plan:PlanAbonnement) {
  // Mensuel sans surcharge, engagement annuel clair (Axel, 26 déc. 2026).
  return {...plan, prix_mensuel_fcfa:Math.round(plan.prix_annuel_fcfa/12),
    prix_mensuel_cad:Math.round(plan.prix_annuel_cad/12),
    taxes_en_sus_cad:TAXES_EN_SUS_CAD,
    engagement_mois: plan.code==="gratuit" ? 0 : 12,
    prix_durees_fcfa:{1:prixPlanDuree(plan,1),3:prixPlanDuree(plan,3),10:prixPlanDuree(plan,10)},
    prix_durees_cad:{1:prixPlanDureeCad(plan,1),3:prixPlanDureeCad(plan,3),10:prixPlanDureeCad(plan,10)},
    ...(plan.code==="sur_mesure" ? {
      prix_million_fcfa:PRIX_MILLION_FCFA,
      prix_million_cad:PRIX_MILLION_CAD,
    } : {})};
}

export function statutAbonnementAffiche(
  statut: string,
  dateDebut: string | Date | null,
  dateExpiration: string | Date | null,
  essaiJours: number,
): string {
  if (statut !== "essai" || !dateDebut || !dateExpiration) return statut;
  const debut = new Date(dateDebut);
  const expiration = new Date(dateExpiration);
  if (Number.isNaN(debut.getTime()) || Number.isNaN(expiration.getTime())) return statut;
  const finEssai = new Date(Date.UTC(debut.getUTCFullYear(), debut.getUTCMonth(), debut.getUTCDate() + essaiJours));
  const echeance = new Date(Date.UTC(expiration.getUTCFullYear(), expiration.getUTCMonth(), expiration.getUTCDate()));
  return echeance > finEssai ? "actif" : statut;
}
