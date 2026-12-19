/* Test certificats migration 098, base PostgreSQL éphémère CI.
 * Usage : DATABASE_URL=postgres://... node test-certificats.mjs
 * Base vide créée par le lanceur, schéma puis migrations appliqués.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3198";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0;
let ko = 0;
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
async function eglise(code, nom) {
  return (await q(
    `INSERT INTO churches (code,code_fidele,name,city,status)
     VALUES ($1,$2,$3,'Abidjan','active') RETURNING id`,
    [code, `F-${code}`, nom],
  ))[0].id;
}
const e1 = await eglise("ESC-CERT01", "Église Certificat Un");
const e2 = await eglise("ESC-CERT02", "Église Certificat Deux");
async function compte(email, nom, churchId, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, nom],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, churchId, role]);
  return u;
}
await compte("admin1@cert.example.ci", "Admin Un", e1, "admin_eglise");
await compte("admin2@cert.example.ci", "Admin Deux", e2, "admin_eglise");
await compte("fidele@cert.example.ci", "Fidèle", e1, "fidele");
const membre1 = (await q(
  `INSERT INTO members (church_id,matricule,full_name,status)
   VALUES ($1,'M-CERT-1','Membre Un','actif') RETURNING id`, [e1],
))[0].id;
const membre2 = (await q(
  `INSERT INTO members (church_id,matricule,full_name,status)
   VALUES ($1,'M-CERT-2','Membre Deux','actif') RETURNING id`, [e2],
))[0].id;

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3198", DATABASE_URL: DB, JWT_SECRET: "test-secret-certificats-32-caracteres" },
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
      headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: corps === undefined ? undefined : JSON.stringify(corps),
    });
    const texte = await r.text();
    let json = null;
    try { json = JSON.parse(texte); } catch {}
    return { status: r.status, json, texte };
  };
  async function login(email) {
    const r = await appel("POST", "/auth/login", null, { email, password: "Test1234!" });
    if (r.status !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }
  const t1 = await login("admin1@cert.example.ci");
  const t2 = await login("admin2@cert.example.ci");
  const tf = await login("fidele@cert.example.ci");

  let r = await appel("GET", "/certificats/modeles", tf);
  check("fidèle refusé lecture", r.status === 403, r.texte);

  r = await appel("POST", "/certificats/modeles", t1, {
    usage: "bapteme", nom: "Modèle A", template: "royal",
    configuration: { titre: "Certificat" }, par_defaut: true,
  });
  check("premier modèle défaut", r.status === 201, r.texte);
  const modeleA = r.json?.id;
  r = await appel("POST", "/certificats/modeles", t1, {
    usage: "bapteme", nom: "Modèle B", template: "vague",
    configuration: { titre: "Certificat B" }, par_defaut: true,
  });
  check("remplacement défaut POST", r.status === 201, r.texte);
  const modeleB = r.json?.id;
  const defauts = await q(
    `SELECT id FROM certificats_modeles WHERE church_id=$1 AND defaut_usage='bapteme'`, [e1],
  );
  check("un seul défaut, modèle B", defauts.length === 1 && defauts[0].id === modeleB);
  r = await appel("PATCH", `/certificats/modeles/${modeleA}`, t1, { par_defaut: true });
  check("remplacement défaut PATCH", r.status === 200, r.texte);
  r = await appel("PATCH", `/certificats/modeles/${modeleA}`, t2, { nom: "Vol" });
  check("modèle autre église invisible", r.status === 404, r.texte);
  r = await appel("POST", "/certificats/modeles", t1, {
    usage: "bapteme", nom: "Invalide", template: "inconnu", configuration: {},
  });
  check("template inconnu refusé", r.status === 400, r.texte);

  const lot = {
    usage: "bapteme", modele_id: modeleA, configuration: { titre: "Certificat" },
    cle_idempotence: "lot-test-0001",
    beneficiaires: [
      { member_id: membre1, source: "compte" },
      { nom: "Manuel Un", source: "manuel" },
    ],
  };
  r = await appel("POST", "/certificats/generer", t1, lot);
  check("génération lot", r.status === 201 && r.json?.items?.length === 2, r.texte);
  const premier = r.json?.items?.[0];
  const numero1 = premier?.numero;
  const jeton1 = premier?.jeton_verification;
  check("numéro et jeton présents", /^CERT-\d{4}-\d{4}$/.test(numero1 ?? "") && !!jeton1, r.texte);
  const rejeu = await appel("POST", "/certificats/generer", t1, lot);
  check("rejeu idempotent même lot", rejeu.status === 201 && rejeu.json?.lot_id === r.json?.lot_id, rejeu.texte);
  check("aucun doublon registre", (await q(`SELECT id FROM certificats_registre WHERE church_id=$1`, [e1])).length === 2);
  r = await appel("POST", "/certificats/generer", t1, { ...lot, beneficiaires: [{ nom: "Autre", source: "manuel" }] });
  check("même clé autre corps 409", r.status === 409, r.texte);
  r = await appel("POST", "/certificats/generer", t1, {
    usage: "bapteme", template: "royal", configuration: {},
    beneficiaires: [{ member_id: membre2, source: "compte" }],
  });
  check("membre autre église refusé", r.status === 404, r.texte);
  r = await appel("POST", "/certificats/generer", t1, {
    usage: "bapteme", template: "royal", configuration: {}, date_emission: "2026-02-31",
    beneficiaires: [{ nom: "Date Fausse", source: "manuel" }],
  });
  check("date impossible refusée", r.status === 400, r.texte);
  r = await appel("POST", "/certificats/generer", t1, {
    usage: "bapteme", template: "royal", configuration: {},
    beneficiaires: [{ nom: "Double", source: "manuel" }, { nom: "double", source: "manuel" }],
  });
  check("doublon lot refusé", r.status === 400, r.texte);

  r = await appel("POST", "/certificats/generer", t2, {
    usage: "bapteme", template: "royal", configuration: {},
    beneficiaires: [{ member_id: membre2, source: "compte" }],
  });
  check("génération deuxième église", r.status === 201, r.texte);
  check("numéros globaux distincts", r.json?.items?.[0]?.numero !== numero1, r.texte);

  r = await appel("GET", `/certificats/verification/${numero1}`, null);
  check("numéro seul non énumérable", r.status === 404, r.texte);
  r = await appel("GET", `/certificats/verification/${jeton1}`, null);
  check("jeton QR valide", r.status === 200 && r.json?.valide === true && r.json?.numero === numero1, r.texte);

  r = await appel("PATCH", `/certificats/${premier.id}`, t1, { statut: "revoque" });
  check("révocation", r.status === 200, r.texte);
  r = await appel("PATCH", `/certificats/${premier.id}`, t1, { statut: "emis" });
  check("révoqué terminal", r.status === 409, r.texte);
  r = await appel("GET", `/certificats/verification/${jeton1}`, null);
  check("jeton révoqué invalide", r.status === 200 && r.json?.valide === false, r.texte);

  const concurrences = await Promise.all([0, 1, 2, 3].map((i) =>
    appel("POST", "/certificats/generer", t1, {
      usage: "anniversaire", template: "cercles", configuration: {},
      cle_idempotence: `concurrence-${i}`,
      beneficiaires: [{ nom: `Concurrent ${i}`, source: "manuel" }],
    }),
  ));
  const numeros = concurrences.map((x) => x.json?.items?.[0]?.numero);
  check("concurrence numéros uniques",
    concurrences.every((x) => x.status === 201) && new Set(numeros).size === 4,
    JSON.stringify(numeros));
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nCertificats : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
