/* Test quota avant demande, notification mère, anti-répétition.
 * Usage : DATABASE_URL=postgres://.../test_quota_avertissement
 *   node test-quota-avertissement.mjs
 * Base vide, schema puis migrations, API locale port 3198.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3198";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0, ko = 0;
function check(nom, cond, extra = "") {
  if (cond) { ok++; console.log(`  OK  ${nom}`); }
  else { ko++; console.log(`  KO  ${nom} ${extra}`); }
}

const db = new Client({ connectionString: DB });
await db.connect();
await db.query(readFileSync("../db/schema.sql", "utf8"));
for (const f of readdirSync("../db/migrations").filter((f) => f.endsWith(".sql")).sort()) {
  await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const hash = await argon2.hash("Test1234!");

const mere = (await q(
  `INSERT INTO churches (code,code_fidele,name,nom_ministere,city,country,email,status,affiliation_declaree)
   VALUES ('ESC-QA0001','ESC-F-QA0001','Ministère Quota','Ministère Quota','Abidjan','Côte d’Ivoire','mere@quota.example.ci','active','independante')
   RETURNING id`))[0].id;
const annexe = (await q(
  `INSERT INTO churches (code,code_fidele,name,city,parent_church_id,status)
   VALUES ('ESC-QA0002','ESC-F-QA0002','Quota Annexe','Abidjan',$1,'active') RETURNING id`,
  [mere]))[0].id;
const autonome = (await q(
  `INSERT INTO churches (code,code_fidele,name,city,status)
   VALUES ('ESC-QA0003','ESC-F-QA0003','Église Autonome Quota','Bouaké','active') RETURNING id`))[0].id;

async function compte(email, nom, egliseId, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, nom]))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, egliseId, role]);
  return u;
}
const adminMere = await compte("admin@quota.example.ci", "Admin Quota", mere, "admin_eglise");
await compte("super@quota.example.ci", "Super Quota", mere, "super_admin");
await compte("autonome@quota.example.ci", "Admin Autonome", autonome, "admin_eglise");
await q(
  `INSERT INTO members (church_id,user_id,matricule,full_name,status)
   VALUES ($1,$2,'M-QA-0001','Admin Quota','actif'),
          ($3,NULL,'M-QA-0002','Membre Annexe','actif')`,
  [mere, adminMere, annexe]);
// Quota ensemble plein : 1 annexe sur 1, 2 membres sur 2.
await q(
  `INSERT INTO abonnements
     (church_id,plan,plan_code,duree_annees,montant_fcfa,statut,date_debut,
      date_expiration,membres_max,annexes_max,stockage_octets,publication_enseignements)
   VALUES ($1,'mission','mission',1,60000,'actif',CURRENT_DATE,
           CURRENT_DATE + INTERVAL '1 year',2,1,2147483648,true)`,
  [mere]);
// Demande pare-feu déjà en attente, décision Plateforme à revérifier.
const demandePf = (await q(
  `INSERT INTO demandes_pare_feu_ministere
     (type,mere_id,niveau,signaux,affiliation,eglise_nom,nom_ministere,ville,
      admin_nom,admin_email,mot_de_passe_hash)
   VALUES ('annexe',$1,'exact','["nom_exact"]'::jsonb,'annexe',
           'Ministère Quota','Ministère Quota','Daloa',
           'Pasteur Demande','demande-pf@quota.example.ci',$2)
   RETURNING id`,
  [mere, hash]))[0].id;

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3198", DATABASE_URL: DB, JWT_SECRET: "test-secret-quota-32-caracteres-minimum" },
  stdio: "ignore",
  detached: true,
});
try {
  for (let i = 0; i < 40; i++) {
    try { const r = await fetch(`${BASE}/sante`); if (r.ok) break; } catch {}
    await sleep(500);
  }
  const appel = async (methode, chemin, token, corps) => {
    const r = await fetch(`${BASE}${chemin}`, {
      method: methode,
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: corps === undefined ? undefined : JSON.stringify(corps),
    });
    const texte = await r.text();
    let json = null;
    try { json = JSON.parse(texte); } catch {}
    return { status: r.status, json, texte };
  };
  async function login(email, plateforme = false) {
    const r = await appel("POST", "/auth/login", null, {
      email, password: "Test1234!", ...(plateforme ? { plateforme: true } : {}),
    });
    if (r.status !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }
  const tokMere = await login("admin@quota.example.ci");
  const tokSuper = await login("super@quota.example.ci", true);
  const tokAutonome = await login("autonome@quota.example.ci");
  const neutre = (r) =>
    r.status === 409 && r.json?.error === "demande_indisponible" &&
    !("quota" in (r.json ?? {})) &&
    !r.texte.includes("1 sur 1") && !r.texte.includes("Mission");
  const notifs = async (type) => q(
    `SELECT titre,message,cle_dedoublonnage FROM notifications
      WHERE church_id=$1 AND type='quota_abonnement'
        AND cle_dedoublonnage LIKE $2`,
    [mere, `quota_abonnement:${type}:%`]);

  console.log("Contrôle public avant inscription annexe :");
  let r = await appel("POST", "/auth/quota-annexe/verifier", null, { mere_id: mere });
  check("409 neutre, aucune donnée mère", neutre(r), r.texte);
  let n = await notifs("annexes");
  check("notification mère quota actuel maximum niveau supérieur",
    n.length === 1 && n[0].message.includes("1 sur 1") &&
    n[0].message.includes("niveau supérieur") &&
    n[0].message.includes("annexes ou des membres"),
    JSON.stringify(n));
  r = await appel("POST", "/auth/quota-annexe/verifier", null, { mere_id: mere });
  check("anti-répétition notification", neutre(r) && (await notifs("annexes")).length === 1);

  console.log("Inscription code tutelle quota plein :");
  r = await appel("POST", "/auth/register", null, {
    eglise: { name: "Nouvelle Annexe Quota", city: "Daloa", code_tutelle: "ESC-QA0001", affiliation: "annexe" },
    admin: { full_name: "Pasteur Nouveau", email: "nouveau@quota.example.ci", password: "Test1234!" },
    channel: "web", confirmation_13_ans_plus: true,
  });
  check("409 neutre", neutre(r), r.texte);
  check("aucun compte, église, demande",
    (await q(`SELECT id FROM users WHERE email='nouveau@quota.example.ci'`)).length === 0 &&
    (await q(`SELECT id FROM churches WHERE name='Nouvelle Annexe Quota'`)).length === 0 &&
    (await q(`SELECT id FROM rattachements WHERE parent_church_id=$1`, [mere])).length === 0);

  console.log("Demande pare-feu annexe quota plein :");
  r = await appel("POST", "/auth/pare-feu/demandes", null, {
    type: "annexe", mere_id: mere,
    eglise: { name: "Ministère Quota", nom_ministere: "Ministère Quota", city: "Daloa", affiliation: "annexe" },
    admin: { full_name: "Pasteur Parefeu", email: "parefeu@quota.example.ci", password: "Test1234!" },
    channel: "web", confirmation_13_ans_plus: true,
  });
  check("409 neutre, aucune demande nouvelle",
    neutre(r) &&
    (await q(`SELECT id FROM demandes_pare_feu_ministere WHERE admin_email='parefeu@quota.example.ci'`)).length === 0,
    r.texte);

  console.log("Tutelle église autonome quota plein :");
  r = await appel("POST", "/rattachements/resoudre", tokAutonome, { code: "ESC-QA0001" });
  check("résolution avertissement neutre", neutre(r), r.texte);
  r = await appel("POST", "/rattachements", tokAutonome, { code: "ESC-QA0001" });
  check("demande refusée neutre, rien créé",
    neutre(r) &&
    (await q(`SELECT id FROM rattachements WHERE church_id=$1`, [autonome])).length === 0,
    r.texte);

  console.log("Création directe et membre par mère :");
  r = await appel("POST", "/eglises", tokMere, { name: "Annexe Directe", city: "Abidjan" });
  check("409 quota visible bouton Abonnement",
    r.status === 409 && r.json?.quota?.annexes === 1 &&
    r.json?.quota?.annexes_max === 1 && r.json?.action === "abonnement" &&
    r.json?.action_libelle === "Abonnement",
    r.texte);
  r = await appel("POST", "/membres", tokMere, { full_name: "Membre Refusé", status: "actif" });
  check("409 quota membres visible",
    r.status === 409 && r.json?.quota?.membres === 2 &&
    r.json?.quota?.membres_max === 2 && r.json?.action === "abonnement",
    r.texte);
  check("notification membres une seule",
    (await notifs("membres")).length === 1);
  r = await appel("POST", "/membres", tokMere, { full_name: "Membre Refusé Deux", status: "actif" });
  check("anti-répétition membres", r.status === 409 && (await notifs("membres")).length === 1);
  r = await appel("GET", "/moi/notifications", tokMere);
  check("notifications application mère quota",
    r.status === 200 &&
    r.json?.notifications?.filter((x) => x.type === "quota_abonnement").length === 2,
    r.texte);

  console.log("Imports aperçu et confirmation :");
  const csvAnnexes = "nom;ville\nAnnexe Importée;Abidjan";
  r = await appel("POST", "/import-general/apercu", tokMere, {
    type: "annexes", contenu_csv: csvAnnexes, nom_fichier: "annexes.csv",
  });
  check("aperçu annexes quota plein message bouton",
    r.status === 200 && r.json?.quota_annexes?.plein === true &&
    r.json?.quota_annexes?.annexes === 1 &&
    r.json?.quota_annexes?.action === "abonnement",
    r.texte);
  r = await appel("POST", "/import-general/confirmer", tokMere, {
    type: "annexes", contenu_csv: csvAnnexes, nom_fichier: "annexes.csv",
  });
  check("confirmation annexes refusée, rien créé",
    r.status === 409 &&
    (await q(`SELECT id FROM churches WHERE name='Annexe Importée'`)).length === 0,
    r.texte);
  const csvMembres = "nom;prenom\nRefuse;Import";
  r = await appel("POST", "/import/apercu", tokMere, {
    contenu_csv: csvMembres, nom_fichier: "membres.csv",
  });
  check("aperçu membres quota plein",
    r.status === 200 && r.json?.quota_membres?.plein === true &&
    r.json?.quota_membres?.membres === 2,
    r.texte);
  r = await appel("POST", "/import/confirmer", tokMere, {
    contenu_csv: csvMembres, nom_fichier: "membres.csv",
  });
  check("confirmation membres refusée, rien créé",
    r.status === 409 &&
    (await q(`SELECT id FROM members WHERE full_name LIKE '%Refuse%'`)).length === 0,
    r.texte);

  console.log("Plateforme compteur et décision :");
  r = await appel("GET", `/plateforme/pare-feu/${demandePf}`, tokSuper);
  check("compteur annexes maximum plein",
    r.status === 200 && r.json?.demande?.compteur?.annexes === 1 &&
    r.json?.demande?.compteur?.annexes_max === 1 &&
    r.json?.demande?.compteur?.quota_annexes_plein === true,
    r.texte);
  r = await appel("POST", `/plateforme/pare-feu/${demandePf}/decision`, tokSuper, { decision: "accepter" });
  check("acceptation refusée quota, demande en attente",
    r.status === 409 && r.json?.quota?.annexes_max === 1 &&
    (await q(`SELECT statut FROM demandes_pare_feu_ministere WHERE id=$1`, [demandePf]))[0].statut === "en_attente" &&
    (await q(`SELECT id FROM users WHERE email='demande-pf@quota.example.ci'`)).length === 0,
    r.texte);
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nQuota avertissement : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
