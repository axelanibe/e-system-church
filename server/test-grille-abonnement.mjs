import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';

const exec = promisify(execFile);
const { PLANS_ABONNEMENT_DEFAUTS, prixPlanDuree, prixPlanDureeCad, planJson, planRecommande, GRACE_RENOUVELLEMENT_JOURS, statutAbonnementAffiche, PRIX_MILLION_FCFA, PRIX_MILLION_CAD } =
  await import('./dist/grille_abonnement.js');

assert.equal(GRACE_RENOUVELLEMENT_JOURS, 5);
const gratuit = PLANS_ABONNEMENT_DEFAUTS[0];
assert.deepEqual([gratuit.membres_max, gratuit.annexes_max, gratuit.publication_enseignements], [50, 0, false]);
const mission = PLANS_ABONNEMENT_DEFAUTS.find((p) => p.code === 'mission');
assert.deepEqual([mission.membres_max, mission.prix_annuel_fcfa], [500, 60000]);
const base = PLANS_ABONNEMENT_DEFAUTS.find((p) => p.code === 'base');
assert.deepEqual(
  [base.membres_max, base.annexes_max, base.prix_annuel_fcfa, prixPlanDuree(base, 3), prixPlanDuree(base, 10)],
  [5000, 5, 150000, 405000, 1200000],
);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.map(p=>[p.code,p.membres_max,p.prix_annuel_fcfa]),[
 ['gratuit',50,0],['mission',500,60000],['base',5000,150000],
 ['croissance',15000,300000],['grande',50000,600000],
 ['reseau',150000,1200000],['sur_mesure',null,2500000]]);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.slice(1,6).map(p=>planJson(p).prix_mensuel_fcfa),
 [5000,12500,25000,50000,100000]);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.map(p=>p.prix_annuel_cad),
 [0,348,708,1188,2148,4188,7500]);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.slice(1,6).map(p=>planJson(p).prix_mensuel_cad),
 [29,59,99,179,349]);
assert.equal(prixPlanDureeCad(base, 1), 708);
assert.equal(planJson(base).taxes_en_sus_cad, true);
assert.equal(PRIX_MILLION_FCFA, 8000000);
assert.equal(PRIX_MILLION_CAD, 20000);
const surMesure = PLANS_ABONNEMENT_DEFAUTS.find((p) => p.code === 'sur_mesure');
assert.equal(planJson(surMesure).prix_million_fcfa, 8000000);
assert.equal(planJson(surMesure).prix_million_cad, 20000);
assert.equal(planJson(base).engagement_mois,12);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.map(p=>p.stockage_octets),[0,0,1073741824,1073741824,1073741824,1073741824,0]);
assert.deepEqual(PLANS_ABONNEMENT_DEFAUTS.map(p=>p.annexes_max),[0,1,5,15,50,150,null]);
const sql125 = fs.readFileSync(new URL('../db/migrations/125_plafonds_annexes_valides.sql', import.meta.url), 'utf8');
for (const texte of ["WHEN 'gratuit' THEN 0", "WHEN 'mission' THEN 1", "WHEN 'base' THEN 5", "WHEN 'croissance' THEN 15", "WHEN 'grande' THEN 50", "WHEN 'reseau' THEN 150"]) assert.ok(sql125.includes(texte), texte);
assert.ok(!/DELETE|UPDATE churches/.test(sql125));
const sql120 = fs.readFileSync(new URL('../db/migrations/120_grille_abonnement_ajustee.sql', import.meta.url), 'utf8');
assert.ok(sql120.includes("WHEN 'base' THEN 150000"));
assert.ok(!/UPDATE (abonnements|factures)/.test(sql120));
assert.equal(planRecommande(PLANS_ABONNEMENT_DEFAUTS, { membres: 51, annexes: 0, stockage_octets: 0 }).code, 'mission');
assert.equal(planRecommande(PLANS_ABONNEMENT_DEFAUTS, { membres: 5001, annexes: 0, stockage_octets: 0 }).code, 'croissance');
assert.equal(statutAbonnementAffiche('essai','2026-12-07','2030-01-04',30),'actif');
assert.equal(statutAbonnementAffiche('essai','2026-12-07','2027-01-06',30),'essai');
const sql126 = fs.readFileSync(new URL('../db/migrations/126_cad_million_garde_fous_stricts.sql', import.meta.url), 'utf8');
for (const texte of ["WHEN 'mission' THEN 348", "WHEN 'base' THEN 708", "WHEN 'croissance' THEN 1188", "WHEN 'grande' THEN 2148", "WHEN 'reseau' THEN 4188", "WHEN 'sur_mesure' THEN 7500", "('CA', 'CAD', 5, 60", "('CA', 'CAD', 10, 100", "('CA', 'CAD', 25, 200", 'trg_plafond_administrateur']) {
  assert.ok(sql126.includes(texte), texte);
}
const sqlPacks = fs.readFileSync(new URL('../db/migrations/084_prix_packs_espace.sql', import.meta.url), 'utf8');
for (const texte of ["('CI', 'FCFA', 5, 10000", "('CI', 'FCFA', 10, 18000", "('CI', 'FCFA', 25, 40000"]) {
  assert.ok(sqlPacks.includes(texte), texte);
}
const { PRIX_PACKS_ESPACE_DEFAUTS } = await import('./dist/reglages_plateforme.js');
assert.deepEqual(PRIX_PACKS_ESPACE_DEFAUTS.map(p=>p.montant_fcfa),[10000,18000,40000]);
const sql = fs.readFileSync(new URL('../db/migrations/083_grille_abonnement_mission.sql', import.meta.url), 'utf8');
for (const texte of ['trg_plafond_membre', 'trg_plafond_annexe', 'trg_publication_enseignement', 'grace_jours=5', 'enseignements_gratuit_fermes']) {
  assert.ok(sql.includes(texte), texte);
}

// Intégration PostgreSQL en CI. Si DATABASE_URL est manquant, la boucle
// server.yml crée la base d'après le nom du script et exporte DATABASE_URL.
// Localement sans base, les assertions statiques ci-dessus restent valides.
if (process.env.DATABASE_URL) {
  const racine = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: {
      ...process.env,
      JWT_SECRET: process.env.JWT_SECRET ?? 'secret-test-grille-abonnement',
      PAYMENT_SECRETS_KEY:
        process.env.PAYMENT_SECRETS_KEY ??
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    },
  });
  const { Client } = await import('pg');
  const db = new Client({ connectionString: process.env.DATABASE_URL });
  await db.connect();
  try {
    const suffixe = Date.now().toString(36).toUpperCase();
    const mere = (
      await db.query(
        `INSERT INTO churches(code,code_fidele,name,status)
         VALUES($1,$2,'Église Gratuit EXEMPLE','active') RETURNING id`,
        [`ESC-G${suffixe}`, `ESC-F-G${suffixe}`],
      )
    ).rows[0].id;
    await db.query(
      `INSERT INTO abonnements(church_id,plan,plan_code,duree_annees,montant_fcfa,statut,
         date_debut,membres_max,annexes_max,stockage_octets,publication_enseignements)
       SELECT $1,'gratuit','gratuit',1,0,'gratuit',CURRENT_DATE,
              membres_max,annexes_max,stockage_octets,publication_enseignements
         FROM plans_abonnement WHERE code='gratuit'`,
      [mere],
    );

    // Plafond membres, 50 acceptés, 51e verrouillé.
    await db.query(
      `INSERT INTO members(church_id,matricule,full_name,status)
       SELECT $1,'GRILLE-'||g,'Membre EXEMPLE '||g,'actif'
         FROM generate_series(1,50) AS g`,
      [mere],
    );
    await assert.rejects(
      db.query(
        `INSERT INTO members(church_id,matricule,full_name,status)
         VALUES($1,'GRILLE-51','Membre EXEMPLE 51','actif')`,
        [mere],
      ),
      (e) => e.detail === 'plafond_abonnement_membres',
    );

    // Plafond annexes, Gratuit vaut 0 annexe.
    await assert.rejects(
      db.query(
        `INSERT INTO churches(code,code_fidele,name,status,parent_church_id)
         VALUES($1,$2,'Annexe EXEMPLE','active',$3)`,
        [`ESC-A${suffixe}`, `ESC-F-A${suffixe}`, mere],
      ),
      (e) => e.detail === 'plafond_abonnement_annexes',
    );

    // Publication enseignements fermée en Gratuit.
    await assert.rejects(
      db.query(
        `INSERT INTO predications(church_id,titre,date_predication,statut)
         VALUES($1,'Enseignement EXEMPLE',CURRENT_DATE,'publie')`,
        [mere],
      ),
      (e) => e.detail === 'enseignements_gratuit_fermes',
    );

    // Passage Mission, annexe et enseignement ouverts, stockage verrouillé.
    await db.query(
      `UPDATE abonnements a SET plan='mission',plan_code='mission',statut='actif',
         montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,
         annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,
         publication_enseignements=p.publication_enseignements,
         date_expiration=CURRENT_DATE + INTERVAL '1 year'
       FROM plans_abonnement p WHERE p.code='mission' AND a.church_id=$1`,
      [mere],
    );
    const annexe = (
      await db.query(
        `INSERT INTO churches(code,code_fidele,name,status,parent_church_id)
         VALUES($1,$2,'Annexe EXEMPLE','active',$3) RETURNING id`,
        [`ESC-A${suffixe}`, `ESC-F-A${suffixe}`, mere],
      )
    ).rows[0].id;
    // Mission, une seule annexe, deuxième refusée.
    await assert.rejects(
      db.query(
        `INSERT INTO churches(code,code_fidele,name,status,parent_church_id)
         VALUES($1,$2,'Annexe 2 EXEMPLE','active',$3)`,
        [`ESC-B${suffixe}`, `ESC-F-B${suffixe}`, mere],
      ),
      (e) => e.detail === 'plafond_abonnement_annexes',
    );
    // Mission 0 Go inclus, enseignement sans audio seulement.
    await db.query(
      `INSERT INTO predications(church_id,titre,date_predication,statut)
       VALUES($1,'Enseignement EXEMPLE',CURRENT_DATE,'publie')`,
      [mere],
    );
    await assert.rejects(
      db.query(
        `INSERT INTO predications(church_id,titre,date_predication,statut,audio_cle_stockage,audio_taille_octets)
         VALUES($1,'Enseignement trop gros EXEMPLE',CURRENT_DATE,'publie','gros.mp3',3000000000)`,
        [mere],
      ),
      (e) => e.detail === 'plafond_abonnement_stockage',
    );

    // Administrateurs distincts mère et annexe, Mission plafond 5.
    const admins = [];
    for (let i = 1; i <= 6; i++) {
      const user = (
        await db.query(
          `INSERT INTO users(email,full_name) VALUES($1,$2) RETURNING id`,
          [`admin-${suffixe.toLowerCase()}-${i}@example.ci`, `Admin EXEMPLE ${i}`],
        )
      ).rows[0].id;
      admins.push(user);
      if (i <= 5) {
        await db.query(
          `INSERT INTO church_users(user_id,church_id,role) VALUES($1,$2,'admin_eglise')`,
          [user, i % 2 ? mere : annexe],
        );
      }
    }
    await assert.rejects(
      db.query(
        `INSERT INTO church_users(user_id,church_id,role) VALUES($1,$2,'admin_eglise')`,
        [admins[5], annexe],
      ),
      (e) => e.detail === 'plafond_garde_fous_administrateurs',
    );
    // Même administrateur déjà compté, annexe supplémentaire gardée.
    await db.query(
      `INSERT INTO church_users(user_id,church_id,role) VALUES($1,$2,'admin_eglise')`,
      [admins[0], annexe],
    );

    const plansCad = await db.query(
      `SELECT code,prix_annuel_cad FROM plans_abonnement ORDER BY ordre`);
    assert.deepEqual(plansCad.rows.map(r=>[r.code,Number(r.prix_annuel_cad)]),
      [['gratuit',0],['mission',348],['base',708],['croissance',1188],
       ['grande',2148],['reseau',4188],['sur_mesure',7500]]);
    const packsCanada = await db.query(`SELECT taille_go,montant FROM enseignements_audio_grille_prix
      WHERE pays='CA' AND devise='CAD' AND actif=true ORDER BY taille_go`);
    assert.deepEqual(packsCanada.rows.map(r=>[Number(r.taille_go),Number(r.montant)]),
      [[5,60],[10,100],[25,200]]);

    const grace = await db.query(`SELECT grace_jours FROM reglages_plateforme WHERE id=1`);
    assert.equal(Number(grace.rows[0].grace_jours), 5);
    const packs = await db.query(`SELECT taille_go,montant FROM enseignements_audio_grille_prix
      WHERE pays='CI' AND devise='FCFA' AND actif=true ORDER BY taille_go`);
    assert.deepEqual(packs.rows.map(r=>[Number(r.taille_go),Number(r.montant)]),
      [[5,10000],[10,18000],[25,40000]]);
    console.log('Tests PostgreSQL grille abonnement réussis.');
  } finally {
    await db.end();
  }
}

const { estClientIos } = await import('./dist/lecture_seule.js');
assert.equal(estClientIos({ 'x-esystem-platform': 'ios' }), true);
assert.equal(estClientIos({ 'x-esystem-platform': 'android' }), false);
assert.equal(estClientIos({ 'x-esystem-platform': 'web' }), false);
assert.equal(estClientIos({}), false);
console.log('Tests grille abonnement réussis.');
