/* Test local personnel et paie — base PostgreSQL de test seulement.
 * Usage : DATABASE_URL=<redacted>
 *   node test-personnel-paie.mjs
 * Base vide ; schéma + migrations appliqués, API démarrée port 3131.
 * Aucun taux inventé : net = brut + avantages - retenues déclarées.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3131";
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
const churchA = (await q(`INSERT INTO churches (code,code_fidele,name,status,country) VALUES ('ESC-TEST-PP-A','ESC-F-PPA','Église Test PP A','active','Côte d’Ivoire') RETURNING id`))[0].id;
const churchB = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-PP-B','ESC-F-PPB','Église Test PP B','active') RETURNING id`))[0].id;
async function user(email, church, role, memberId = null) {
  const u = (await q(`INSERT INTO users (email,password_hash,full_name,member_id) VALUES ($1,$2,$3,$4) RETURNING id`, [email, hash, email, memberId]))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, church, role]);
  return u;
}
const membre = (await q(`INSERT INTO members (church_id,matricule,full_name,status,fonction) VALUES ($1,'M-PP-010190-01','Pasteur Exemple','actif','Pasteur') RETURNING id`, [churchA]))[0].id;
const membre2 = (await q(`INSERT INTO members (church_id,matricule,full_name,status) VALUES ($1,'M-PP-020292-02','Membre Exemple','actif') RETURNING id`, [churchA]))[0].id;
await user("admin-a@pp.ci", churchA, "admin_eglise");
await user("tresorier-a@pp.ci", churchA, "tresorier");
await user("pasteur-a@pp.ci", churchA, "membre", membre);
await user("membre-a@pp.ci", churchA, "membre", membre2);
await user("admin-b@pp.ci", churchB, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3131", DATABASE_URL: DB, JWT_SECRET: "test-secret-personnel-paie-32-caracteres" },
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
  const tok = await login("admin-a@pp.ci");
  const tokT = await login("tresorier-a@pp.ci");
  const tokP = await login("pasteur-a@pp.ci");
  const tokM = await login("membre-a@pp.ci");
  const tokB = await login("admin-b@pp.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const req = async (method, path, t, body) => {
    const r = await fetch(`${BASE}${path}`, { method, headers: H(t), body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const post = (path, t, body) => req("POST", path, t, body);
  const get = (path, t) => req("GET", path, t);
  const patch = (path, t, body) => req("PATCH", path, t, body);

  console.log("Accès confidentiel :");
  let r = await get("/personnel", tokM);
  check("membre refusé liste 403", r.status === 403, String(r.status));
  r = await post("/personnel", tokM, { nom: "Interdit" });
  check("membre refusé création 403", r.status === 403, String(r.status));
  r = await get("/personnel/resume", tokT);
  check("trésorier accès résumé", r.status === 200 && r.body.effectif === 0, JSON.stringify(r.body));

  console.log("Personnel et contrat :");
  r = await post("/personnel", tok, {
    nom: "Pasteur Exemple", fonction: "Pasteur principal",
    statut_contrat: "employe", member_id: membre,
    pays: "Côte d’Ivoire", date_entree: "2026-01-01",
  });
  check("personnel créé 201", r.status === 201, JSON.stringify(r.body));
  const personnelId = r.body.id;
  r = await post("/personnel", tok, { nom: "Doublon membre", member_id: membre });
  check("même membre deux fois refusé 409", r.status === 409, String(r.status));
  r = await post("/personnel", tokB, { nom: "Autre église", statut_contrat: "benevole" });
  check("personnel église B créé", r.status === 201, String(r.status));
  r = await get("/personnel", tok);
  check("isolation liste A un seul", r.body.personnel.length === 1, JSON.stringify(r.body.personnel.length));
  r = await get(`/personnel/${personnelId}`, tokB);
  check("isolation détail B 404", r.status === 404, String(r.status));

  r = await post(`/personnel/${personnelId}/contrats`, tok, {
    type_contrat: "cdi", date_debut: "2026-01-01",
    salaire_brut_fcfa: 300000,
    avantages: [{ libelle: "Logement", montant: 50000 }],
    retenues: [{ libelle: "Retenue déclarée", montant: 20000 }],
  });
  check("contrat créé 201", r.status === 201, JSON.stringify(r.body));
  const contratId = r.body.id;
  r = await post(`/personnel/${personnelId}/contrats`, tok, {
    type_contrat: "cdd", date_debut: "2026-02-01", salaire_brut_fcfa: 100000,
  });
  check("second contrat actif refusé 409", r.status === 409, String(r.status));
  r = await patch(`/personnel/contrats/${contratId}`, tok, {
    retenues: [{ libelle: "Trop", montant: 999999 }],
  });
  check("retenues supérieures refusées 400", r.status === 400, String(r.status));

  console.log("Paie génération, validation, paiement Finances :");
  r = await post("/personnel/paies/generer", tokT, { periode: "2026-12" });
  check("paie générée une", r.status === 200 && r.body.creees === 1, JSON.stringify(r.body));
  const paie = r.body.paies[0];
  check("net déclaré 330000", paie.net_a_payer_fcfa === 330000, String(paie.net_a_payer_fcfa));
  r = await post("/personnel/paies/generer", tok, { periode: "2026-12" });
  check("régénération doublon ignoré", r.body.creees === 0 && r.body.ignorees === 1, JSON.stringify(r.body));
  r = await post(`/personnel/paies/${paie.id}/payer`, tok, { mode_paiement: "virement" });
  check("paiement avant validation refusé 409", r.status === 409, String(r.status));
  r = await patch(`/personnel/paies/${paie.id}`, tok, {
    avantages: [{ libelle: "Logement", montant: 60000 }],
  });
  check("correction brouillon net 340000", r.body.net_a_payer_fcfa === 340000, JSON.stringify(r.body));
  r = await post(`/personnel/paies/${paie.id}/valider`, tokT, {});
  check("paie validée trésorier", r.body.statut === "validee", JSON.stringify(r.body));
  r = await patch(`/personnel/paies/${paie.id}`, tok, { salaire_brut_fcfa: 1 });
  check("correction après validation refusée 409", r.status === 409, String(r.status));
  r = await post(`/personnel/paies/${paie.id}/payer`, tokT, {
    mode_paiement: "virement", date_paiement: "2026-12-28",
  });
  check("paie payée bulletin numéroté", r.body.statut === "payee" && /^BUL-2026-\d{4}$/.test(r.body.bulletin_numero), JSON.stringify(r.body));
  const bulletin = r.body.bulletin_numero;
  const dep = await q(`SELECT * FROM depenses WHERE church_id=$1`, [churchA]);
  check("dépense Finances créée payée", dep.length === 1 && dep[0].montant_fcfa === 340000 && dep[0].statut === "payee" && dep[0].reference === bulletin, JSON.stringify(dep));
  const caisse = await q(`SELECT * FROM caisse_mouvements WHERE church_id=$1`, [churchA]);
  check("sortie caisse créée", caisse.length === 1 && caisse[0].type === "sortie" && caisse[0].montant_fcfa === 340000, JSON.stringify(caisse));
  r = await post(`/personnel/paies/${paie.id}/payer`, tok, { mode_paiement: "virement" });
  check("second paiement refusé 409", r.status === 409, String(r.status));
  const dep2 = await q(`SELECT count(*)::int AS n FROM depenses WHERE church_id=$1`, [churchA]);
  check("aucune dépense doublon", dep2[0].n === 1, String(dep2[0].n));

  console.log("Bulletin PDF et accès membre :");
  const pdfRes = await fetch(`${BASE}/personnel/paies/${paie.id}/bulletin.pdf`, { headers: { Authorization: `Bearer ${tok}` } });
  const pdfBuf = Buffer.from(await pdfRes.arrayBuffer());
  check("bulletin PDF admin", pdfRes.status === 200 && pdfBuf.subarray(0, 4).toString() === "%PDF", String(pdfRes.status));
  const pdfPasteur = await fetch(`${BASE}/personnel/paies/${paie.id}/bulletin.pdf`, { headers: { Authorization: `Bearer ${tokP}` } });
  check("bulletin PDF propre pasteur", pdfPasteur.status === 200, String(pdfPasteur.status));
  const pdfMembre = await fetch(`${BASE}/personnel/paies/${paie.id}/bulletin.pdf`, { headers: { Authorization: `Bearer ${tokM}` } });
  check("bulletin autre membre refusé 403", pdfMembre.status === 403, String(pdfMembre.status));
  r = await get("/personnel/mes-bulletins", tokP);
  check("mes bulletins pasteur un", r.body.bulletins.length === 1, JSON.stringify(r.body));
  r = await get("/personnel/mes-bulletins", tokM);
  check("mes bulletins autre membre zéro", r.body.bulletins.length === 0, JSON.stringify(r.body));

  console.log("Résumé et déclarations pays :");
  r = await get("/personnel/resume?periode=2026-12", tok);
  check("résumé masse nette", r.body.effectif === 1 && r.body.masse_nette_fcfa === 340000 && r.body.paies_payees === 1, JSON.stringify(r.body));
  r = await post("/personnel/declarations", tok, {
    periode: "2026-12", type_declaration: "Déclaration mensuelle personnel",
    date_limite: "2027-01-15",
  });
  check("déclaration créée pays église", r.status === 201 && r.body.pays === "Côte d’Ivoire", JSON.stringify(r.body));
  check("totaux déclaration instantané", r.body.totaux.masse_nette_fcfa === 340000 && r.body.totaux.total_retenues_fcfa === 20000, JSON.stringify(r.body.totaux));
  const declarationId = r.body.id;
  r = await post("/personnel/declarations", tok, {
    periode: "2026-12", type_declaration: "Déclaration mensuelle personnel",
  });
  check("déclaration doublon refusée 409", r.status === 409, String(r.status));
  r = await patch(`/personnel/declarations/${declarationId}`, tokT, {
    statut: "deposee", reference: "DEP-EXEMPLE-1",
  });
  check("déclaration déposée date auto", r.body.statut === "deposee" && !!r.body.date_depot, JSON.stringify(r.body));
  r = await get("/personnel/declarations?annee=2026", tokB);
  check("isolation déclarations B zéro", r.body.declarations.length === 0, JSON.stringify(r.body));

  console.log("Bénévole net zéro sans écriture argent :");
  r = await post("/personnel", tok, { nom: "Bénévole Exemple", statut_contrat: "benevole" });
  const benevoleId = r.body.id;
  await post(`/personnel/${benevoleId}/contrats`, tok, {
    type_contrat: "benevolat", date_debut: "2026-01-01", salaire_brut_fcfa: 0,
  });
  r = await post("/personnel/paies/generer", tok, { periode: "2027-01" });
  check("paie bénévole générée", r.body.creees === 2, JSON.stringify(r.body));
  const paieBenevole = r.body.paies.find((p) => p.personnel_id === benevoleId);
  await post(`/personnel/paies/${paieBenevole.id}/valider`, tok, {});
  r = await post(`/personnel/paies/${paieBenevole.id}/payer`, tok, { mode_paiement: "especes" });
  check("bénévole payé net zéro", r.body.statut === "payee" && r.body.net_a_payer_fcfa === 0 && !r.body.depense_id, JSON.stringify(r.body));
  const dep3 = await q(`SELECT count(*)::int AS n FROM depenses WHERE church_id=$1`, [churchA]);
  check("aucune dépense bénévole", dep3[0].n === 1, String(dep3[0].n));
} finally {
  try { process.kill(-server.pid, "SIGKILL"); } catch {}
  await db.end();
}
console.log(`\nPersonnel paie : ${ok} OK, ${ko} KO`);
if (ko > 0) process.exit(1);
