/* Recherche publique église et temple, inscription par eglise_id.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage depuis server, DATABASE_URL vers la base de test.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3129";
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
  if (f.endsWith(".sql")) {
    await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
  }
}
const q = async (sql, p = []) => (await db.query(sql, p)).rows;

const racine = (
  await q(
    `INSERT INTO churches (code, code_fidele, name, nom_temple, city, commune, pays, logo_url, status)
     VALUES ('ESC-RECH1', 'ESC-F-RECH1', 'Ministère Ébenezer', 'Temple Béthel',
             'Abidjan', 'Cocody', 'CI', 'https://exemple.test/logo.png', 'active')
     RETURNING id`,
  )
)[0];
const annexe = (
  await q(
    `INSERT INTO churches (code, code_fidele, name, nom_temple, city, pays, parent_church_id, status)
     VALUES ('ESC-RECH2', 'ESC-F-RECH2', 'Ministère Ébenezer Annexe', 'Temple Grâce',
             'Bouaké', 'CI', $1, 'active')
     RETURNING id`,
    [racine.id],
  )
)[0];
await q(
  `INSERT INTO churches (code, code_fidele, name, nom_temple, city, pays, parent_church_id, status)
   VALUES ('ESC-RECH3', 'ESC-F-RECH3', 'Ministère Ébenezer Caché', 'Temple Caché',
           'Abidjan', 'CI', $1, 'suspendue')`,
  [racine.id],
);
await q(
  `INSERT INTO churches (code, code_fidele, name, nom_temple, city, pays, status)
   VALUES ('ESC-RECH4', 'ESC-F-RECH4', 'Ministère Suspendu', 'Temple Suspendu',
           'Abidjan', 'CI', 'suspendue')`,
);
await q(
  `INSERT INTO codes_tutelle (church_id, code, status)
   VALUES ($1, 'ESC-T-RECH01', 'actif'), ($1, 'ESC-T-RECH02', 'annule')`,
  [racine.id],
);
// Vingt-cinq ministères pour la limite de vingt.
for (let i = 1; i <= 25; i++) {
  const suffixe = String(i).padStart(2, "0");
  await q(
    `INSERT INTO churches (code, code_fidele, name, city, pays, status)
     VALUES ($1, $2, $3, 'Abidjan', 'CI', 'active')`,
    [`ESC-LIM${suffixe}`, `ESC-F-LIM${suffixe}`, `Ministère Limite ${suffixe}`],
  );
}
const hash = await argon2.hash("Test1234!");
const admin = (
  await q(
    `INSERT INTO users (email, password_hash, full_name)
     VALUES ('admin-recherche@test.ci', $1, 'Admin Recherche') RETURNING id`,
    [hash],
  )
)[0];
await q(
  `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'admin_eglise')`,
  [admin.id, annexe.id],
);

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3129",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-recherche-32-caracteres-minimum",
  },
  stdio: "ignore",
  detached: true,
});

async function appel(methode, chemin, token, body) {
  const r = await fetch(`${BASE}${chemin}`, {
    method: methode,
    headers: {
      "Content-Type": "application/json",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const j = await r.json().catch(() => ({}));
  return { status: r.status, j };
}
const recherche = (texte) =>
  appel("GET", `/public/recherche-eglises?q=${encodeURIComponent(texte)}`);

try {
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch(`${BASE}/sante`);
      if (r.ok) break;
    } catch {}
    await sleep(500);
  }

  const court = await recherche("é");
  check("q trop court refusé", court.status === 400, JSON.stringify(court.j));
  const absent = await appel("GET", "/public/recherche-eglises");
  check("q absent refusé", absent.status === 400, JSON.stringify(absent.j));

  const parMinistere = await recherche("ebenezer");
  const ministere = parMinistere.j.ministeres?.[0];
  check(
    "nom ministère sans accents",
    parMinistere.status === 200 && ministere?.id === racine.id,
    JSON.stringify(parMinistere.j),
  );
  check(
    "ministère nom et logo",
    ministere?.nom === "Ministère Ébenezer" &&
      ministere?.logo_url === "https://exemple.test/logo.png",
    JSON.stringify(ministere),
  );
  check(
    "temples racine et enfant actifs seulement",
    ministere?.temples?.length === 2 &&
      ministere.temples[0].id === racine.id &&
      ministere.temples[0].nom === "Temple Béthel" &&
      ministere.temples[0].ville === "Cocody" &&
      ministere.temples[1].id === annexe.id &&
      ministere.temples[1].ville === "Bouaké" &&
      ministere.temples[1].pays === "CI" &&
      ministere.temples[1].code === "ESC-RECH2",
    JSON.stringify(ministere?.temples),
  );
  check(
    "code fidèle jamais exposé",
    !JSON.stringify(parMinistere.j).includes("ESC-F-") &&
      !JSON.stringify(parMinistere.j).includes("code_fidele"),
    JSON.stringify(parMinistere.j),
  );
  check(
    "code tutelle absent hors correspondance exacte",
    ministere && !("code_tutelle" in ministere),
    JSON.stringify(ministere),
  );

  const parTemple = await recherche("grace");
  check(
    "nom temple annexe remonte au ministère racine",
    parTemple.j.ministeres?.length === 1 &&
      parTemple.j.ministeres[0].id === racine.id &&
      parTemple.j.ministeres[0].temples.length === 2,
    JSON.stringify(parTemple.j),
  );
  const parVille = await recherche("bouake");
  check(
    "ville sans accents",
    parVille.j.ministeres?.[0]?.id === racine.id,
    JSON.stringify(parVille.j),
  );
  const parCode = await recherche("esc-rech2");
  check(
    "code église",
    parCode.j.ministeres?.[0]?.id === racine.id,
    JSON.stringify(parCode.j),
  );
  const parCodeFidele = await recherche("ESC-F-RECH2");
  check(
    "code fidèle cherchable, jamais exposé",
    parCodeFidele.j.ministeres?.[0]?.id === racine.id &&
      !JSON.stringify(parCodeFidele.j).includes("ESC-F-"),
    JSON.stringify(parCodeFidele.j),
  );
  const parTutelleExact = await recherche("esc-t-rech01");
  check(
    "code tutelle actif exact renvoyé",
    parTutelleExact.j.ministeres?.[0]?.id === racine.id &&
      parTutelleExact.j.ministeres[0].code_tutelle === "ESC-T-RECH01",
    JSON.stringify(parTutelleExact.j),
  );
  const parTutellePartiel = await recherche("ESC-T-RECH0");
  check(
    "code tutelle partiel oracle fermé, aucun résultat",
    parTutellePartiel.j.ministeres?.length === 0,
    JSON.stringify(parTutellePartiel.j),
  );
  const parTutelleAnnule = await recherche("ESC-T-RECH02");
  check(
    "code tutelle annulé ignoré",
    parTutelleAnnule.j.ministeres?.length === 0,
    JSON.stringify(parTutelleAnnule.j),
  );
  const suspendu = await recherche("Ministère Suspendu");
  check(
    "église suspendue exclue",
    suspendu.j.ministeres?.length === 0,
    JSON.stringify(suspendu.j),
  );
  const limite = await recherche("Ministère Limite");
  check(
    "limite vingt ministères",
    limite.j.ministeres?.length === 20,
    JSON.stringify(limite.j.ministeres?.length),
  );

  const inscription = await appel("POST", "/auth/inscription-par-code", null, {
    nom_prenom: "Membre Recherche",
    email: "membre-recherche@test.ci",
    mot_de_passe: "Test1234!",
    eglise_id: annexe.id,
    channel: "mobile", confirmation_13_ans_plus: true,
  });
  check(
    "inscription automatique par eglise_id",
    inscription.status === 201 &&
      inscription.j.lie === true &&
      inscription.j.church?.id === annexe.id &&
      Boolean(inscription.j.matricule),
    JSON.stringify(inscription.j),
  );
  const membre = (
    await q(`SELECT id, status FROM members WHERE church_id = $1`, [annexe.id])
  )[0];
  check("fiche membre active créée", membre?.status === "actif", JSON.stringify(membre));
  const notifications = await q(
    `SELECT titre, message, type, reference_id FROM notifications
      WHERE church_id = $1 AND user_id = $2`,
    [annexe.id, admin.id],
  );
  check(
    "notification Nouveau membre à l'église",
    notifications.length === 1 &&
      notifications[0].titre === "Nouveau membre" &&
      notifications[0].type === "membre.nouveau" &&
      notifications[0].reference_id === membre.id,
    JSON.stringify(notifications),
  );
  const audit = await q(
    `SELECT details FROM audit_logs
      WHERE church_id = $1 AND action = 'fidele.inscrit_par_code'`,
    [annexe.id],
  );
  check(
    "audit inscription source eglise_id",
    audit.length === 1 && audit[0].details?.source === "eglise_id",
    JSON.stringify(audit),
  );

  const inconnue = await appel("POST", "/auth/inscription-par-code", null, {
    nom_prenom: "Membre Inconnu",
    email: "membre-inconnu@test.ci",
    mot_de_passe: "Test1234!",
    eglise_id: "00000000-0000-4000-8000-000000000001",
    channel: "mobile", confirmation_13_ans_plus: true,
  });
  check(
    "eglise_id inconnu refusé",
    inconnue.status === 404 && inconnue.j.error === "invalid_code",
    JSON.stringify(inconnue.j),
  );
  const sansSource = await appel("POST", "/auth/inscription-par-code", null, {
    nom_prenom: "Membre Sans Source",
    email: "membre-sans-source@test.ci",
    mot_de_passe: "Test1234!",
    channel: "mobile", confirmation_13_ans_plus: true,
  });
  check(
    "ni code ni eglise_id refusé",
    sansSource.status === 400 && sansSource.j.error === "invalid_input",
    JSON.stringify(sansSource.j),
  );

  const connexionAdmin = await appel("POST", "/auth/login", null, {
    identifiant: "admin-recherche@test.ci",
    password: "Test1234!",
    channel: "mobile", confirmation_13_ans_plus: true,
  });
  check(
    "admin connecté",
    connexionAdmin.status === 200 && Boolean(connexionAdmin.j.token),
    JSON.stringify(connexionAdmin.j),
  );
  const retrait = await appel(
    "DELETE",
    `/membres/${membre.id}`,
    connexionAdmin.j.token,
  );
  const restants = await q(`SELECT id FROM members WHERE id = $1`, [membre.id]);
  check(
    "retrait du membre par l'église gardé",
    retrait.status === 200 && restants.length === 0,
    JSON.stringify(retrait.j),
  );
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end().catch(() => undefined);
}

console.log(`\nRecherche églises : ${ok} OK, ${ko} KO.`);
process.exit(ko > 0 ? 1 : 0);
