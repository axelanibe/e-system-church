/* Test local import général — base PostgreSQL de test seulement.
 * Usage : DATABASE_URL=postgres://postgres:postgres@127.0.0.1:5432/esc_test_import_general
 *   node test-import-general.mjs
 * Base vide ; schéma + migrations appliqués, API démarrée port 3122.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3122";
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
for (const f of readdirSync("../db/migrations").sort()) {
  if (!f.endsWith(".sql")) continue;
  await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
const hash = await argon2.hash("Test1234!");
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const churchA = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-IG-A','ESC-F-IGA','Église Test IG A','active') RETURNING id`))[0].id;
const churchB = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-IG-B','ESC-F-IGB','Église Test IG B','active') RETURNING id`))[0].id;
async function user(email, church, role) {
  const u = (await q(`INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`, [email, hash, email]))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, church, role]);
  return u;
}
await user("admin-a@ig.ci", churchA, "admin_eglise");
await user("membre-a@ig.ci", churchA, "membre");
await user("admin-b@ig.ci", churchB, "admin_eglise");
const membre = (await q(`INSERT INTO members (church_id,matricule,full_name,status) VALUES ($1,'M-IG-010190-01','Aminata KOUASSI','actif') RETURNING id`, [churchA]))[0].id;
await q(`INSERT INTO departements (church_id,nom) VALUES ($1,'Louange')`, [churchA]);

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3122", DATABASE_URL: DB, JWT_SECRET: "test-secret-import-general-32-caracteres" },
  stdio: "ignore", detached: true,
});
try {
  for (let i = 0; i < 40; i++) { try { const r = await fetch(`${BASE}/sante`); if (r.ok) break; } catch {} await sleep(500); }
  async function login(email) {
    const r = await fetch(`${BASE}/auth/login`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password: "Test1234!" }) });
    const j = await r.json();
    if (!r.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
    return j.token;
  }
  const tok = await login("admin-a@ig.ci");
  const tokMembre = await login("membre-a@ig.ci");
  const tokB = await login("admin-b@ig.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const post = async (path, t, body) => {
    const r = await fetch(`${BASE}${path}`, { method: "POST", headers: H(t), body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const get = async (path, t) => {
    const r = await fetch(`${BASE}${path}`, { headers: { Authorization: `Bearer ${t}` } });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const compte = async (table, church = churchA) =>
    Number((await q(`SELECT count(*)::int AS n FROM ${table} WHERE church_id = $1`, [church]))[0].n);

  console.log("Garde rôle et modèle :");
  let r = await post("/import-general/apercu", tokMembre, { type: "groupes", contenu_csv: "type_groupe;nom\ncellule;X" });
  check("membre refusé 403", r.status === 403, String(r.status));
  r = await get("/import-general/modeles/finances", tok);
  check("modèle finances", r.status === 200, String(r.status));

  console.log("Groupes aperçu sans écriture, puis confirmation :");
  const csvGroupes = [
    "type_groupe;nom;responsable;membres",
    "departement;Louange;;",
    "cellule;Cellule Bethel;Aminata KOUASSI;Aminata KOUASSI|Inconnu Test",
    "tribu;Tribu Juda;;",
    "famille;Famille Kouassi;Aminata KOUASSI;",
    "mauvais;X;;",
  ].join("\n");
  const avantCellules = await compte("cellules");
  r = await post("/import-general/apercu", tok, { type: "groupes", nom_fichier: "groupes.csv", contenu_csv: csvGroupes });
  check("aperçu groupes", r.status === 200 && r.body.valides === 3 && r.body.doublons === 1 && r.body.invalides === 1, JSON.stringify(r.body));
  check("aperçu aucune écriture", (await compte("cellules")) === avantCellules);
  r = await post("/import-general/confirmer", tok, { type: "groupes", nom_fichier: "groupes.csv", contenu_csv: csvGroupes });
  check("confirmation groupes", r.status === 201 && r.body.crees === 3, JSON.stringify(r.body));
  const importGroupes = r.body.import_id;
  check("cellule + tribu + famille créées",
    (await compte("cellules")) === 1 && (await compte("tribus")) === 1 && (await compte("familles")) === 1);
  check("membre rattaché cellule",
    Number((await q(`SELECT count(*)::int AS n FROM membre_cellules WHERE member_id = $1`, [membre]))[0].n) === 1);
  check("isolation église B vide", (await compte("cellules", churchB)) === 0);

  console.log("Finances totaux, doublon référence, solde ouverture :");
  const csvFin = [
    "sens;date;montant;categorie;membre;mode_paiement;reference;motif",
    "solde_ouverture;2026-01-01;100000;;;;;Ouverture caisse",
    "recette;2026-01-05;25000;offrande;Aminata KOUASSI;especes;REF-IG-1;Culte",
    "recette;2026-01-06;25000;offrande;;especes;REF-IG-1;Doublon",
    "depense;2026-01-07;8000;Loyer;;virement;REF-IG-2;Loyer janvier",
    "recette;2026-13-01;1000;don;;especes;;Date fausse",
  ].join("\n");
  r = await post("/import-general/apercu", tok, { type: "finances", contenu_csv: csvFin });
  check("aperçu finances totaux", r.body.valides === 3 && r.body.doublons === 1 && r.body.invalides === 1
    && r.body.totaux.recette === 25000 && r.body.totaux.depense === 8000 && r.body.totaux.solde_ouverture === 100000,
    JSON.stringify(r.body));
  r = await post("/import-general/confirmer", tok, { type: "finances", nom_fichier: "finances.csv", contenu_csv: csvFin });
  check("confirmation finances", r.status === 201 && r.body.crees === 3, JSON.stringify(r.body));
  const importFin = r.body.import_id;
  const solde = Number((await q(
    `SELECT coalesce(sum(CASE WHEN type='entree' THEN montant_fcfa ELSE -montant_fcfa END),0)::int AS s
       FROM caisse_mouvements WHERE church_id = $1`, [churchA]))[0].s);
  check("caisse 100000+25000-8000", solde === 117000, String(solde));

  console.log("Cultes et présences :");
  const csvCultes = [
    "titre;date;heure_debut;heure_fin;lieu;presents",
    "Culte du dimanche;2026-01-04;09:00;11:30;Temple;Aminata KOUASSI",
    "Culte du dimanche;2026-01-04;09:00;11:30;Temple;",
  ].join("\n");
  r = await post("/import-general/confirmer", tok, { type: "cultes", nom_fichier: "cultes.csv", contenu_csv: csvCultes });
  check("culte créé, doublon ignoré", r.status === 201 && r.body.crees === 1 && r.body.ignores === 1, JSON.stringify(r.body));
  check("présence créée", (await compte("presences")) === 1);

  console.log("Annexes validation mère :");
  const csvAnnexes = "nom;ville;responsable\nTemple annexe Yopougon;Abidjan;Pasteur Test";
  r = await post("/import-general/confirmer", tok, { type: "annexes", nom_fichier: "annexes.csv", contenu_csv: csvAnnexes });
  check("annexe créée", r.status === 201 && r.body.crees === 1, JSON.stringify(r.body));
  const importAnnexes = r.body.import_id;
  r = await get("/import-general/annexes/en-attente", tok);
  check("annexe en attente visible mère", r.body.annexes?.length === 1 && r.body.annexes[0].status === "en_attente", JSON.stringify(r.body));
  const annexeId = r.body.annexes[0].id;
  r = await get("/import-general/annexes/en-attente", tokB);
  check("autre église ne voit pas", r.body.annexes?.length === 0);
  check("aucun compte créé pour annexe",
    Number((await q(`SELECT count(*)::int AS n FROM church_users WHERE church_id = $1`, [annexeId]))[0].n) === 0);
  r = await post(`/import-general/annexes/${annexeId}/valider`, tokB, { decision: "accepter" });
  check("validation par non-mère refusée", r.status === 404, String(r.status));
  r = await post(`/import-general/annexes/${annexeId}/valider`, tok, { decision: "accepter" });
  check("mère valide", r.status === 200 && r.body.status === "active", JSON.stringify(r.body));

  console.log("Reçus empreinte, rattacher, créer, ignorer :");
  const empreinte1 = "a".repeat(64);
  r = await post("/import-general/recus/apercu", tok, {
    nom_fichier: "recu1.pdf", empreinte: empreinte1, reference: "REF-IG-1", montant: 25000, date: "2026-01-05",
  });
  check("candidat rattachement trouvé", r.status === 200 && r.body.candidats?.length >= 1 && r.body.doublon_empreinte === false, JSON.stringify(r.body));
  const cible = r.body.candidats[0];
  r = await post("/import-general/recus/confirmer", tok, {
    nom_fichier: "recu1.pdf", empreinte: empreinte1, reference: "REF-IG-1", montant: 25000,
    date: "2026-01-05", action: "rattacher", cible_type: cible.cible_type, cible_id: cible.id,
  });
  check("reçu rattaché", r.status === 201, JSON.stringify(r.body));
  const contributionsAvant = await compte("contributions");
  r = await post("/import-general/recus/confirmer", tok, {
    nom_fichier: "recu1.pdf", empreinte: empreinte1, action: "ignorer",
  });
  check("même empreinte refusée 409", r.status === 409, String(r.status));
  r = await post("/import-general/recus/confirmer", tok, {
    nom_fichier: "recu2.jpg", empreinte: "b".repeat(64), reference: "REF-IG-9", montant: 5000,
    date: "2026-01-08", membre: "Aminata KOUASSI", sens: "recette", categorie: "don", action: "creer",
  });
  check("reçu crée écriture", r.status === 201 && (await compte("contributions")) === contributionsAvant + 1, JSON.stringify(r.body));
  const importRecuCree = r.body.import_id;
  r = await post("/import-general/recus/confirmer", tok, {
    nom_fichier: "recu3.jpg", empreinte: "c".repeat(64), action: "ignorer",
  });
  check("reçu ignoré tracé", r.status === 201, JSON.stringify(r.body));

  console.log("Historique et annulations ciblées :");
  r = await get("/import-general/historique", tok);
  check("historique présent", r.body.imports?.length >= 6, JSON.stringify(r.body.imports?.length));
  r = await post(`/import-general/${importRecuCree}/annuler`, tokB, {});
  check("annulation autre église refusée", r.status === 404, String(r.status));
  r = await post(`/import-general/${importRecuCree}/annuler`, tok, {});
  check("annulation reçu créé", r.status === 200 && (await compte("contributions")) === contributionsAvant, JSON.stringify(r.body));
  r = await post(`/import-general/${importFin}/annuler`, tok, {});
  const soldeApres = Number((await q(
    `SELECT coalesce(sum(CASE WHEN type='entree' THEN montant_fcfa ELSE -montant_fcfa END),0)::int AS s
       FROM caisse_mouvements WHERE church_id = $1`, [churchA]))[0].s);
  check("annulation finances caisse revenue", r.status === 200 && soldeApres === 0, `${r.status} solde=${soldeApres}`);
  r = await post(`/import-general/${importGroupes}/annuler`, tok, {});
  check("annulation groupes, département préexistant gardé",
    r.status === 200 && (await compte("cellules")) === 0 && (await compte("departements")) === 1, JSON.stringify(r.body));
  r = await post(`/import-general/${importAnnexes}/annuler`, tok, {});
  check("annulation annexe validée bloquée sans compte",
    r.status === 200 && Number((await q(`SELECT count(*)::int AS n FROM churches WHERE id = $1`, [annexeId]))[0].n) === 1,
    JSON.stringify(r.body));
  r = await post(`/import-general/${importGroupes}/annuler`, tok, {});
  check("double annulation refusée", r.status === 409, String(r.status));

  console.log(`\nRésultat : ${ok} OK, ${ko} KO`);
  if (ko > 0) process.exitCode = 1;
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end().catch(() => undefined);
}
