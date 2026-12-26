/* Maquette validée, plateforme, paramètres, cellule, transfert membre.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage depuis server, DATABASE_URL vers la base de test.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3128";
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
const hash = await argon2.hash("Test1234!");

async function eglise(code, nom, parentId = null) {
  return (
    await q(
      `INSERT INTO churches
         (code, code_fidele, name, nom_temple, city, commune, pays, status, parent_church_id)
       VALUES ($1, $2, $3, $3, 'Abidjan', 'Cocody', 'CI', 'active', $4)
       RETURNING id, code`,
      [code, `ESC-F-${code.slice(4)}`, nom, parentId],
    )
  )[0];
}
const egliseA = await eglise("ESC-MVP1", "Temple Maquette A");
const egliseB = await eglise("ESC-MVP2", "Temple Maquette B");
const annexe = await eglise("ESC-MVP3", "Annexe Maquette", egliseA.id);

async function membre(churchId, matricule, nom) {
  return (
    await q(
      `INSERT INTO members (church_id, matricule, full_name, status)
       VALUES ($1, $2, $3, 'actif') RETURNING id, matricule, full_name`,
      [churchId, matricule, nom],
    )
  )[0];
}
const membreA = await membre(egliseA.id, "M-MVP-001", "Membre Maquette A");
const responsableA = await membre(egliseA.id, "M-MVP-002", "Responsable Maquette A");
const membreB = await membre(egliseB.id, "M-MVP-003", "Membre Maquette B");

async function utilisateur(email, nom, churchId, role, memberId = null) {
  const id = (
    await q(
      `INSERT INTO users (email, password_hash, full_name, member_id)
       VALUES ($1, $2, $3, $4) RETURNING id`,
      [email, hash, nom, memberId],
    )
  )[0].id;
  await q(
    `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
    [id, churchId, role],
  );
  return id;
}
await utilisateur("super-mvp@test.ci", "Super Maquette", egliseA.id, "super_admin");
await utilisateur("admin-mvp@test.ci", "Admin Maquette", egliseA.id, "admin_eglise");
await utilisateur("membre-mvp@test.ci", "Membre Maquette A", egliseA.id, "membre", membreA.id);
await utilisateur("autre-mvp@test.ci", "Responsable Maquette A", egliseA.id, "membre", responsableA.id);

await q(
  `INSERT INTO abonnements (church_id, statut, date_expiration)
   VALUES ($1, 'actif', CURRENT_DATE + 12),
          ($2, 'essai', CURRENT_DATE + 40),
          ($3, 'actif', CURRENT_DATE + 5)`,
  [egliseA.id, egliseB.id, annexe.id],
);
await q(
  `INSERT INTO factures_abonnement
     (church_id, numero, montant_fcfa, duree_annees, statut, payee_at, created_at)
   VALUES ($1, 'FAC-MVP-RECENTE', 200000, 1, 'payee', now(), now()),
          ($1, 'FAC-MVP-ANCIENNE', 500000, 1, 'payee', now() - interval '400 days', now() - interval '400 days'),
          ($1, 'FAC-MVP-EMISE', 300000, 1, 'emise', NULL, now())`,
  [egliseA.id],
);
await q(
  `INSERT INTO demandes_support_abonnement (church_id, sujet, message, statut)
   VALUES ($1, 'Question un', 'Message un', 'ouverte'),
          ($1, 'Question deux', 'Message deux', 'ouverte'),
          ($1, 'Question fermee', 'Message ferme', 'fermee')`,
  [egliseA.id],
);

const cellule = (
  await q(
    `INSERT INTO cellules
       (church_id, nom, quartier, responsable_member_id, jour_reunion, heure_reunion)
     VALUES ($1, 'Cellule Maquette', 'Cocody', $2, 'Mardi', '19:00')
     RETURNING id`,
    [egliseA.id, responsableA.id],
  )
)[0];
await q(
  `INSERT INTO membre_cellules (church_id, member_id, cellule_id)
   VALUES ($1, $2, $3)`,
  [egliseA.id, membreA.id, cellule.id],
);
const departement = (
  await q(
    `INSERT INTO departements (church_id, nom, responsable_member_id)
     VALUES ($1, 'Louange Maquette', $2) RETURNING id`,
    [egliseA.id, responsableA.id],
  )
)[0];
const famille = (
  await q(
    `INSERT INTO familles (church_id, nom, chef_famille_id)
     VALUES ($1, 'Famille Maquette', $2) RETURNING id`,
    [egliseA.id, responsableA.id],
  )
)[0];

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3128",
    DATABASE_URL: DB,
    JWT_SECRET: "test-maquette-validee-32-caracteres-minimum",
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
async function connexion(email, plateforme = false) {
  const r = await appel("POST", "/auth/login", null, {
    identifiant: email,
    password: "Test1234!",
    channel: "web", confirmation_13_ans_plus: true,
    plateforme,
  });
  check(`connexion ${email}`, r.status === 200, JSON.stringify(r.j));
  return r.j.token;
}

try {
  let pret = false;
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch(`${BASE}/sante`);
      if (r.ok) {
        pret = true;
        break;
      }
    } catch {}
    await sleep(500);
  }
  check("API prête", pret);

  const superToken = await connexion("super-mvp@test.ci", true);
  const adminToken = await connexion("admin-mvp@test.ci");
  const membreToken = await connexion("membre-mvp@test.ci");
  const autreToken = await connexion("autre-mvp@test.ci");

  const chiffres = await appel("GET", "/plateforme/chiffres", superToken);
  const c = chiffres.j.chiffres ?? {};
  check("chiffres statut", chiffres.status === 200, JSON.stringify(chiffres.j));
  check("églises clientes mères seulement", c.eglises_clientes === 2, JSON.stringify(c));
  check("essais en cours", c.essais_en_cours === 1, JSON.stringify(c));
  check("abonnements actifs", c.abonnements_actifs === 1, JSON.stringify(c));
  check("revenus douze mois payés", Number(c.revenus_12_mois_fcfa) === 200000, JSON.stringify(c));
  check("assistance ouvertes", c.assistance_ouvertes === 2, JSON.stringify(c));
  check("expirations proches mères", c.expirations_proches === 1, JSON.stringify(c));

  const maCellule = await appel("GET", "/moi/cellule", membreToken);
  check(
    "ma cellule membre lié",
    maCellule.status === 200 &&
      maCellule.j.cellule?.nom === "Cellule Maquette" &&
      maCellule.j.responsable_nom === "Responsable Maquette A" &&
      maCellule.j.membres === 1,
    JSON.stringify(maCellule.j),
  );

  const destinationActuelle = await appel("POST", "/moi/transfert", membreToken, {
    eglise_arrivee_code: egliseA.code,
  });
  check("transfert église actuelle refusé", destinationActuelle.status === 400, JSON.stringify(destinationActuelle.j));

  const demande = await appel("POST", "/moi/transfert", membreToken, {
    eglise_arrivee_code: egliseB.code.toLowerCase(),
    motif: "Changement de localité",
  });
  check(
    "transfert membre créé",
    demande.status === 201 && demande.j.transfert?.status === "en_attente",
    JSON.stringify(demande.j),
  );
  const transfertId = demande.j.transfert.id;

  const doublon = await appel("POST", "/moi/transfert", membreToken, {
    eglise_arrivee_code: egliseB.code,
  });
  check("transfert doublon refusé", doublon.status === 409, JSON.stringify(doublon.j));

  const etat = await appel("GET", "/moi/transfert", membreToken);
  check("état transfert visible", etat.j.transfert?.id === transfertId, JSON.stringify(etat.j));

  const annulationAutre = await appel(
    "POST",
    `/moi/transfert/${transfertId}/annuler`,
    autreToken,
    {},
  );
  check("annulation autre membre refusée", annulationAutre.status === 404, JSON.stringify(annulationAutre.j));

  const annulation = await appel(
    "POST",
    `/moi/transfert/${transfertId}/annuler`,
    membreToken,
    {},
  );
  check("annulation propre demande", annulation.status === 200 && annulation.j.status === "annule", JSON.stringify(annulation.j));

  const responsableHors = await appel(
    "PATCH",
    `/departements/${departement.id}`,
    adminToken,
    { responsable_member_id: membreB.id },
  );
  check("responsable hors église refusé", responsableHors.status >= 400, JSON.stringify(responsableHors.j));

  const revoqueDepartement = await appel(
    "PATCH",
    `/departements/${departement.id}`,
    adminToken,
    { responsable_member_id: null },
  );
  check(
    "responsable département révoqué",
    revoqueDepartement.status === 200 && revoqueDepartement.j.responsable_member_id === null,
    JSON.stringify(revoqueDepartement.j),
  );

  const revoqueFamille = await appel(
    "PATCH",
    `/familles/${famille.id}`,
    adminToken,
    { chef_famille_id: null },
  );
  check(
    "chef famille révoqué",
    revoqueFamille.status === 200 && revoqueFamille.j.chef_famille_id === null,
    JSON.stringify(revoqueFamille.j),
  );

  const revoqueCellule = await appel(
    "PATCH",
    `/cellules/${cellule.id}`,
    adminToken,
    { responsable_member_id: null },
  );
  check(
    "responsable cellule révoqué",
    revoqueCellule.status === 200 && revoqueCellule.j.responsable_member_id === null,
    JSON.stringify(revoqueCellule.j),
  );
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end();
}

console.log(`\nMaquette validée serveur : ${ok} OK, ${ko} KO.`);
process.exit(ko > 0 ? 1 : 0);
