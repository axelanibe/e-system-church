/* Test régie, formation, communication ciblée, migration 096.
 * Base PostgreSQL de test seulement, données fictives.
 * Usage : DATABASE_URL=postgres://... node test-regie-formation-communication.mjs
 * Schéma + migrations appliqués, API démarrée port 3137.
 * Vérifie auth, rôles, isolation église, références, audit.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3137";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0;
let ko = 0;
function check(nom, cond, extra = "") {
  if (cond) {
    ok++;
    console.log(`  OK  ${nom}`);
  } else {
    ko++;
    console.log(`  KO  ${nom} ${extra}`);
  }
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
const churchA = (
  await q(
    `INSERT INTO churches (code,code_fidele,name,status,country)
     VALUES ('ESC-TEST-RF-A','ESC-F-RFA','Église Test RF A','active','Côte d’Ivoire')
     RETURNING id`,
  )
)[0].id;
const churchB = (
  await q(
    `INSERT INTO churches (code,code_fidele,name,status)
     VALUES ('ESC-TEST-RF-B','ESC-F-RFB','Église Test RF B','active')
     RETURNING id`,
  )
)[0].id;
async function user(email, church, role) {
  const u = (
    await q(
      `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
      [email, hash, email],
    )
  )[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [
    u,
    church,
    role,
  ]);
  return u;
}
const membreA = (
  await q(
    `INSERT INTO members (church_id,matricule,full_name,status)
     VALUES ($1,'M-RF-010190-01','Membre Exemple','actif') RETURNING id`,
    [churchA],
  )
)[0].id;
const membreB = (
  await q(
    `INSERT INTO members (church_id,matricule,full_name,status)
     VALUES ($1,'M-RF-020292-02','Membre Autre','actif') RETURNING id`,
    [churchB],
  )
)[0].id;
await user("admin-a@rf.ci", churchA, "admin_eglise");
await user("culte-a@rf.ci", churchA, "responsable_culte");
await user("tresorier-a@rf.ci", churchA, "tresorier");
await user("membre-a@rf.ci", churchA, "membre");
await user("admin-b@rf.ci", churchB, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3137",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-regie-formation-32-caracteres",
  },
  stdio: "ignore",
  detached: true,
});
try {
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch(`${BASE}/sante`);
      if (r.ok) break;
    } catch {}
    await sleep(500);
  }
  async function login(email) {
    const r = await fetch(`${BASE}/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "Test1234!" }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
    return j.token;
  }
  const tok = await login("admin-a@rf.ci");
  const tokCulte = await login("culte-a@rf.ci");
  const tokT = await login("tresorier-a@rf.ci");
  const tokM = await login("membre-a@rf.ci");
  const tokB = await login("admin-b@rf.ci");
  const req = async (method, path, t, body) => {
    const r = await fetch(`${BASE}${path}`, {
      method,
      headers: {
        "Content-Type": "application/json",
        ...(t ? { Authorization: `Bearer ${t}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  const post = (path, t, body) => req("POST", path, t, body);
  const get = (path, t) => req("GET", path, t);
  const patch = (path, t, body) => req("PATCH", path, t, body);
  const del = (path, t) => req("DELETE", path, t);

  console.log("Auth et rôles :");
  let r = await get("/preparations-predication", null);
  check("sans jeton refusé", r.status === 401, String(r.status));
  r = await get("/preparations-predication", tokM);
  check("membre refusé prédication 403", r.status === 403, String(r.status));
  r = await get("/campagnes-communication", tokT);
  check("trésorier lecture campagnes", r.status === 200, String(r.status));
  r = await post("/campagnes-communication", tokT, {
    titre: "Interdite trésorier",
    message: "Test",
  });
  check("trésorier écriture campagne 403", r.status === 403, String(r.status));

  console.log("Prédication et louange :");
  r = await post("/preparations-predication", tokCulte, {
    titre: "Au commencement",
    reference_biblique: "Genèse 1:1",
    versets: "Au commencement, Dieu créa les cieux et la terre.",
    statut: "pret",
  });
  check("préparation créée 201", r.status === 201, JSON.stringify(r.body));
  const predId = r.body.id;
  r = await post("/preparations-predication", tok, {
    titre: "Culte autre église",
    culte_id: membreB,
  });
  check("référence culte invalide 400", r.status === 400, String(r.status));
  r = await get("/preparations-predication", tokB);
  check(
    "isolation prédication église B vide",
    r.status === 200 && r.body.total === 0,
    JSON.stringify(r.body),
  );
  r = await get(`/preparations-predication/${predId}`, tokB);
  check("isolation détail prédication 404", r.status === 404, String(r.status));
  r = await patch(`/preparations-predication/${predId}`, tok, {
    statut: "projete",
  });
  check("préparation projetée", r.body.statut === "projete", JSON.stringify(r.body));

  r = await post("/programmes-louange", tokCulte, {
    titre: "Culte dimanche",
    chants: "Chant exemple | Sol",
    repetition_le: "2026-12-19T17:00:00+00:00",
    statut: "repetition",
  });
  check("programme louange créé 201", r.status === 201, JSON.stringify(r.body));
  const louangeId = r.body.id;
  r = await patch(`/programmes-louange/${louangeId}`, tok, { statut: "pret" });
  check("programme louange prêt", r.body.statut === "pret", JSON.stringify(r.body));

  console.log("Campagne ciblée et certificat :");
  r = await post("/campagnes-communication", tok, {
    titre: "Campagne Noël",
    message: "Veillée dimanche.",
    cible: "membres",
    canal: "application",
    consentement_requis: true,
    programmee_le: "2026-12-20T08:00:00+00:00",
    statut: "programme",
  });
  check("campagne créée 201", r.status === 201, JSON.stringify(r.body));
  check(
    "consentement requis gardé",
    r.body.consentement_requis === true,
    JSON.stringify(r.body),
  );

  r = await post("/certificats-formation", tok, {
    member_id: membreB,
    titre: "Certificat autre église",
  });
  check("certificat membre autre église 400", r.status === 400, String(r.status));
  r = await post("/certificats-formation", tok, {
    member_id: membreA,
    titre: "Certificat baptême",
    reference: "CERT-RF-1",
  });
  check("certificat créé 201", r.status === 201, JSON.stringify(r.body));
  const certId = r.body.id;
  r = await post("/certificats-formation", tok, {
    member_id: membreA,
    titre: "Doublon référence",
    reference: "CERT-RF-1",
  });
  check("référence certificat doublon refusée", r.status >= 400, String(r.status));
  r = await patch(`/certificats-formation/${certId}`, tok, { statut: "archive" });
  check("certificat archivé", r.body.statut === "archive", JSON.stringify(r.body));
  r = await del(`/certificats-formation/${certId}`, tokM);
  check("membre suppression certificat 403", r.status === 403, String(r.status));

  console.log("Audit qui a fait quoi :");
  const audits = await q(
    `SELECT action, user_id FROM audit_logs WHERE church_id=$1
     AND action IN ('preparation_predication.cree','programme_louange.cree',
                    'campagne_communication.cree','certificat_formation.cree')`,
    [churchA],
  );
  check("quatre créations auditées", audits.length === 4, JSON.stringify(audits));
  check(
    "audit avec auteur",
    audits.every((a) => a.user_id),
    JSON.stringify(audits),
  );
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end();
}
console.log(`\nRégie formation communication : ${ok} OK, ${ko} KO.`);
process.exit(ko > 0 ? 1 : 0);
