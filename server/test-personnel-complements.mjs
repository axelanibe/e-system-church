/* Test local personnel compléments, base PostgreSQL de test seulement.
 * Usage : DATABASE_URL=postgres://... node test-personnel-complements.mjs
 * Base vide, schéma et migrations appliqués, API port 3132.
 * Accès nommé, congés, documents, règles pays, rapport annuel.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3132";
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
const churchA = (await q(`INSERT INTO churches (code,code_fidele,name,status,country) VALUES ('ESC-TEST-PC-A','ESC-F-PCA','Église Test PC A','active','Côte d’Ivoire') RETURNING id`))[0].id;
const churchB = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-PC-B','ESC-F-PCB','Église Test PC B','active') RETURNING id`))[0].id;
async function user(email, church, role) {
  const u = (await q(`INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`, [email, hash, email]))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, church, role]);
  return u;
}
const adminId = await user("admin-a@pc.ci", churchA, "admin_eglise");
const tresorierId = await user("tresorier-a@pc.ci", churchA, "tresorier");
const nommeId = await user("nomme-a@pc.ci", churchA, "membre");
await user("membre-a@pc.ci", churchA, "membre");
await user("admin-b@pc.ci", churchB, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3132", DATABASE_URL: DB, JWT_SECRET: "test-secret-personnel-complements-32c" },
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
  const tok = await login("admin-a@pc.ci");
  const tokT = await login("tresorier-a@pc.ci");
  const tokN = await login("nomme-a@pc.ci");
  const tokM = await login("membre-a@pc.ci");
  const tokB = await login("admin-b@pc.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const req = async (method, path, t, body) => {
    const r = await fetch(`${BASE}${path}`, { method, headers: H(t), body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const post = (path, t, body) => req("POST", path, t, body);
  const get = (path, t) => req("GET", path, t);
  const patch = (path, t, body) => req("PATCH", path, t, body);

  console.log("Personnel et paie de base :");
  let r = await post("/personnel", tok, { nom: "Pasteur Exemple", fonction: "Pasteur", statut_contrat: "employe", date_entree: "2026-01-01" });
  check("personnel créé 201", r.status === 201, JSON.stringify(r.body));
  const personnelId = r.body.id;
  r = await post(`/personnel/${personnelId}/contrats`, tok, {
    type_contrat: "cdi", date_debut: "2026-01-01", salaire_brut_fcfa: 300000,
    avantages: [{ libelle: "Logement", montant: 50000 }],
    retenues: [{ libelle: "Retenue déclarée", montant: 20000 }],
  });
  check("contrat créé 201", r.status === 201, String(r.status));
  r = await post("/personnel/paies/generer", tok, { periode: "2026-12" });
  const paieId = r.body.paies[0].id;
  await post(`/personnel/paies/${paieId}/valider`, tok, {});
  r = await post(`/personnel/paies/${paieId}/payer`, tok, { mode_paiement: "virement" });
  check("paie payée net 330000", r.status === 200 && r.body.net_a_payer_fcfa === 330000, JSON.stringify(r.body));

  console.log("Accès nommé lecture :");
  r = await get("/personnel", tokN);
  check("sans accès refusé 403", r.status === 403, String(r.status));
  r = await post("/personnel/acces", tokT, { user_id: nommeId, niveau: "lecture" });
  check("trésorier ne nomme pas 403", r.status === 403, String(r.status));
  r = await post("/personnel/acces", tok, { user_id: tresorierId, niveau: "lecture" });
  check("rôle déjà gestion refusé 409", r.status === 409, String(r.status));
  r = await post("/personnel/acces", tokB, { user_id: nommeId, niveau: "lecture" });
  check("personne autre église refusée 400", r.status === 400, String(r.status));
  r = await post("/personnel/acces", tok, { user_id: nommeId, niveau: "lecture", motif: "Secrétariat" });
  check("accès lecture attribué 201", r.status === 201 && r.body.niveau === "lecture", JSON.stringify(r.body));
  r = await get("/personnel/acces", tokN);
  check("mon niveau lecture", r.body.mon_niveau === "lecture" && r.body.acces.length === 0, JSON.stringify(r.body));
  r = await get("/personnel", tokN);
  check("lecture liste personnel", r.status === 200 && r.body.personnel.length === 1, String(r.status));
  r = await post("/personnel", tokN, { nom: "Interdit" });
  check("lecture création refusée 403", r.status === 403, String(r.status));
  r = await get("/personnel/documents", tokN);
  check("lecture documents refusés 403", r.status === 403, String(r.status));
  r = await get("/personnel/rapport-annuel?annee=2026", tokN);
  check("lecture rapport totaux réels", r.status === 200 && r.body.masse_nette_payee_fcfa === 330000 && r.body.paies_payees === 1, JSON.stringify(r.body));

  console.log("Accès nommé gestion et historique :");
  r = await post("/personnel/acces", tok, { user_id: nommeId, niveau: "gestion" });
  check("accès gestion attribué 201", r.status === 201 && r.body.niveau === "gestion", String(r.status));
  const accesGestionId = r.body.id;
  r = await get("/personnel/acces", tok);
  check("historique deux lignes", r.body.acces.length === 2, JSON.stringify(r.body.acces.length));
  check("ancien accès révoqué gardé", r.body.acces.some((a) => a.niveau === "lecture" && a.statut === "revoque"), "");
  check("candidats même église", r.body.candidats.some((c) => c.user_id === nommeId), "");

  console.log("Congés chevauchement :");
  r = await post("/personnel/conges", tokN, { personnel_id: personnelId, libelle: "Congé annuel", date_debut: "2026-08-03", date_fin: "2026-08-07" });
  check("congé créé par gestion nommée", r.status === 201 && r.body.jours === 5, JSON.stringify(r.body));
  const congeId = r.body.id;
  r = await post("/personnel/conges", tok, { personnel_id: personnelId, libelle: "Autre", date_debut: "2026-08-07", date_fin: "2026-08-10" });
  check("chevauchement création refusé 409", r.status === 409, String(r.status));
  r = await post("/personnel/conges", tok, { personnel_id: personnelId, libelle: "Inversé", date_debut: "2026-09-10", date_fin: "2026-09-01" });
  check("dates inversées refusées 400", r.status === 400, String(r.status));
  r = await patch(`/personnel/conges/${congeId}/statut`, tokN, { statut: "approuve" });
  check("congé approuvé", r.status === 200 && r.body.statut === "approuve", String(r.status));
  r = await patch(`/personnel/conges/${congeId}/statut`, tok, { statut: "approuve" });
  check("double approbation refusée 409", r.status === 409, String(r.status));
  r = await get("/personnel/conges?annee=2026", tokB);
  check("isolation congés église B vide", r.status === 200 && r.body.conges.length === 0, JSON.stringify(r.body));
  r = await get("/personnel/conges?annee=2026", tokM);
  check("membre sans accès congés 403", r.status === 403, String(r.status));

  console.log("Documents archivage :");
  r = await post("/personnel/documents", tokN, { personnel_id: personnelId, titre: "Contrat signé", categorie: "Contrat", reference: "DOC-001" });
  check("document créé gestion", r.status === 201 && r.body.archive === false, JSON.stringify(r.body));
  const documentId = r.body.id;
  r = await patch(`/personnel/documents/${documentId}/archivage`, tok, { archive: true });
  check("document archivé", r.status === 200 && r.body.archive === true, String(r.status));
  r = await get("/personnel/documents?archives=0", tok);
  check("actifs sans archivé", r.body.documents.length === 0, JSON.stringify(r.body));
  r = await get("/personnel/documents?archives=1", tok);
  check("archivés un document", r.body.documents.length === 1, JSON.stringify(r.body));
  r = await get("/personnel/documents", tokB);
  check("isolation documents église B vide", r.body.documents.length === 0, "");

  console.log("Règles pays déclarées :");
  r = await post("/personnel/regles-pays", tokT, {
    pays: "Côte d’Ivoire", titre: "Règle interne déclarée",
    description: "Texte déclaré par l’église, sans loi ajoutée.",
    reference_declaree: "Note interne 2026",
  });
  check("règle déclarée 201", r.status === 201 && r.body.actif === true, JSON.stringify(r.body));
  const regleId = r.body.id;
  check("aucun taux ni organisme", !("taux" in r.body) && !("organisme" in r.body), "");
  r = await patch(`/personnel/regles-pays/${regleId}`, tok, { actif: false });
  check("règle désactivée", r.status === 200 && r.body.actif === false, String(r.status));
  r = await get("/personnel/regles-pays", tokB);
  check("isolation règles église B vide", r.body.regles.length === 0, "");

  console.log("Rapport annuel et lecture sans écriture :");
  const auditAvant = (await q(`SELECT count(*)::int AS n FROM audit_logs WHERE church_id = $1`, [churchA]))[0].n;
  r = await get("/personnel/rapport-annuel?annee=2026", tok);
  check("rapport effectif et congés", r.body.effectif_actif === 1 && r.body.conges_approuves === 1 && r.body.jours_conges_approuves === 5, JSON.stringify(r.body));
  check("rapport documents", r.body.documents_archives === 1 && r.body.documents_actifs === 0, "");
  check("rapport mois décembre", r.body.mois.length === 1 && r.body.mois[0].periode === "2026-12", JSON.stringify(r.body.mois));
  const pdfRes = await fetch(`${BASE}/personnel/rapport-annuel.pdf?annee=2026`, { headers: H(tok) });
  const pdf = Buffer.from(await pdfRes.arrayBuffer());
  check("rapport PDF servi", pdfRes.status === 200 && pdf.subarray(0, 4).toString() === "%PDF", String(pdfRes.status));
  const auditApres = (await q(`SELECT count(*)::int AS n FROM audit_logs WHERE church_id = $1`, [churchA]))[0].n;
  check("lecture rapport sans écriture audit", auditApres === auditAvant, `${auditAvant} vers ${auditApres}`);

  console.log("Révocation :");
  r = await patch(`/personnel/acces/${accesGestionId}/revoquer`, tok, {});
  check("accès révoqué", r.status === 200 && r.body.statut === "revoque", String(r.status));
  r = await get("/personnel", tokN);
  check("révocation immédiate 403", r.status === 403, String(r.status));
  r = await patch(`/personnel/acces/${accesGestionId}/revoquer`, tok, {});
  check("double révocation refusée 409", r.status === 409, String(r.status));
  r = await get("/personnel/acces", tok);
  check("historique final gardé", r.body.acces.length === 2 && r.body.acces.every((a) => a.statut === "revoque"), "");
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nPersonnel compléments : ${ok} OK, ${ko} KO`);
process.exit(ko === 0 ? 0 : 1);
