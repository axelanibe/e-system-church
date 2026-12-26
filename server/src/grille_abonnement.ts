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
  publication_enseignements: boolean;
  ordre: number;
  actif: boolean;
}

const GO = 1024 * 1024 * 1024;
export const PLANS_ABONNEMENT_DEFAUTS: PlanAbonnement[] = [
  { code:"gratuit", nom:"Gratuit", membres_max:50, annexes_max:0, stockage_octets:512*1024*1024, prix_annuel_fcfa:0, publication_enseignements:false, ordre:1, actif:true },
  { code:"mission", nom:"Mission", membres_max:500, annexes_max:2, stockage_octets:2*GO, prix_annuel_fcfa:60000, publication_enseignements:true, ordre:2, actif:true },
  { code:"base", nom:"Base", membres_max:5000, annexes_max:10, stockage_octets:10*GO, prix_annuel_fcfa:150000, publication_enseignements:true, ordre:3, actif:true },
  { code:"croissance", nom:"Croissance", membres_max:15000, annexes_max:25, stockage_octets:25*GO, prix_annuel_fcfa:300000, publication_enseignements:true, ordre:4, actif:true },
  { code:"grande", nom:"Grande église", membres_max:50000, annexes_max:60, stockage_octets:60*GO, prix_annuel_fcfa:600000, publication_enseignements:true, ordre:5, actif:true },
  { code:"reseau", nom:"Réseau", membres_max:150000, annexes_max:150, stockage_octets:150*GO, prix_annuel_fcfa:1200000, publication_enseignements:true, ordre:6, actif:true },
  { code:"sur_mesure", nom:"Sur mesure", membres_max:null, annexes_max:null, stockage_octets:null, prix_annuel_fcfa:2500000, publication_enseignements:true, ordre:7, actif:true },
];

export const GRACE_RENOUVELLEMENT_JOURS = 5;

export function prixPlanDuree(plan: PlanAbonnement, dureeAnnees: number): number {
  if (plan.code === "gratuit") return 0;
  const remise = dureeAnnees === 3 ? 0.9 : dureeAnnees === 10 ? 0.8 : 1;
  return Math.round(plan.prix_annuel_fcfa * dureeAnnees * remise);
}

export async function lirePlansAbonnement(db: Pool | PoolClient): Promise<PlanAbonnement[]> {
  const { rows: table } = await db.query<{ existe:boolean }>(
    `SELECT to_regclass('plans_abonnement') IS NOT NULL AS existe`);
  if (!table[0]?.existe) return PLANS_ABONNEMENT_DEFAUTS.map(p=>({...p}));
  const { rows } = await db.query<any>(
    `SELECT code,nom,membres_max,annexes_max,stockage_octets,
            prix_annuel_fcfa,publication_enseignements,ordre,actif
       FROM plans_abonnement WHERE actif=true ORDER BY ordre`);
  if (!rows.length) return PLANS_ABONNEMENT_DEFAUTS.map(p=>({...p}));
  return rows.map((r:any)=>({
    code:r.code, nom:r.nom,
    membres_max:r.membres_max===null?null:Number(r.membres_max),
    annexes_max:r.annexes_max===null?null:Number(r.annexes_max),
    stockage_octets:r.stockage_octets===null?null:Number(r.stockage_octets),
    prix_annuel_fcfa:Number(r.prix_annuel_fcfa),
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
    (p.annexes_max===null || usage.annexes<=p.annexes_max) &&
    (p.stockage_octets===null || usage.stockage_octets<=p.stockage_octets)
  ) ?? plans[plans.length-1];
}

export function planJson(plan:PlanAbonnement) {
  // Mensuel sans surcharge, engagement annuel clair (Axel, 26 déc. 2026).
  return {...plan, prix_mensuel_fcfa:Math.round(plan.prix_annuel_fcfa/12),
    engagement_mois: plan.code==="gratuit" ? 0 : 12,
    prix_durees_fcfa:{1:prixPlanDuree(plan,1),3:prixPlanDuree(plan,3),10:prixPlanDuree(plan,10)}};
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
