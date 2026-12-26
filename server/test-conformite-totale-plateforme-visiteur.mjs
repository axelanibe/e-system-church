/* Conformité totale, plateforme, support, visiteur public.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage depuis server, DATABASE_URL vers la base de test.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3127";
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
const colonnes = await q(
  `SELECT table_name, column_name FROM information_schema.columns
    WHERE (table_name = 'activites' AND column_name = 'visibilite')
       OR (table_name = 'predications' AND column_name = 'visibilite')
       OR (table_name = 'demandes_support_abonnement'
           AND column_name IN ('reponse', 'repondu_par', 'repondu_at'))`,
);
check("migration 067 colonnes", colonnes.length === 5, JSON.stringify(colonnes));

const hash = await argon2.hash("Test1234!");
const eglise = (
  await q(
    `INSERT INTO churches (code, code_fidele, name, nom_temple, city, commune, pays, status)
     VALUES ('ESC-TOT1', 'ESC-F-TOT1', 'Ministère Test', 'Temple Test',
             'Abidjan', 'Cocody', 'CI', 'active')
     RETURNING id, code, code_fidele`,
  )
)[0];
async function utilisateur(email, nom, role) {
  const id = (
    await q(
      `INSERT INTO users (email, password_hash, full_name)
       VALUES ($1, $2, $3) RETURNING id`,
      [email, hash, nom],
    )
  )[0].id;
  await q(
    `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
    [id, eglise.id, role],
  );
  return id;
}
await utilisateur("admin-total@test.ci", "Admin Total", "admin_eglise");
await utilisateur("super-total@test.ci", "Super Total", "super_admin");

const activitePublique = (
  await q(
    `INSERT INTO activites
       (church_id, titre, date_heure, lieu, statut, visibilite)
     VALUES ($1, 'Activité publique', now() + interval '2 days',
             'Temple Test', 'publié', 'public')
     RETURNING id`,
    [eglise.id],
  )
)[0];
await q(
  `INSERT INTO activites
     (church_id, titre, date_heure, statut, visibilite)
   VALUES ($1, 'Activité membres', now() + interval '2 days',
           'publié', 'membres'),
          ($1, 'Activité brouillon', now() + interval '2 days',
           'brouillon', 'public')`,
  [eglise.id],
);
const enseignementPublic = (
  await q(
    `INSERT INTO predications
       (church_id, titre, orateur, date_predication, statut, visibilite,
        audio_cle_stockage, audio_mime)
     VALUES ($1, 'Enseignement public', 'Orateur Test', CURRENT_DATE,
             'publie', 'public', 'test/public.mp3', 'audio/mpeg')
     RETURNING id`,
    [eglise.id],
  )
)[0];
const enseignementMembres = (
  await q(
    `INSERT INTO predications
       (church_id, titre, date_predication, statut, visibilite,
        audio_cle_stockage, audio_mime)
     VALUES ($1, 'Enseignement membres', CURRENT_DATE,
             'publie', 'membres', 'test/membres.mp3', 'audio/mpeg')
     RETURNING id`,
    [eglise.id],
  )
)[0];

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3127",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-conformite-totale-32",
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

  const loginAdmin = await appel("POST", "/auth/login", null, {
    identifiant: "admin-total@test.ci",
    password: "Test1234!",
    channel: "web", confirmation_13_ans_plus: true,
  });
  check("connexion admin", loginAdmin.status === 200, JSON.stringify(loginAdmin.j));
  const adminToken = loginAdmin.j.token;
  const loginSuper = await appel("POST", "/auth/login", null, {
    identifiant: "super-total@test.ci",
    password: "Test1234!",
    channel: "web", confirmation_13_ans_plus: true,
    plateforme: true,
  });
  check("connexion super admin", loginSuper.status === 200, JSON.stringify(loginSuper.j));
  const superToken = loginSuper.j.token;

  const liste = await appel("GET", "/plateforme/eglises", superToken);
  check(
    "plateforme liste églises",
    liste.status === 200 && liste.j.items?.some((e) => e.id === eglise.id),
    JSON.stringify(liste.j),
  );
  const listeAdmin = await appel("GET", "/plateforme/eglises", adminToken);
  check("plateforme églises refusée admin église", listeAdmin.status === 403);

  const creee = await appel("POST", "/plateforme/eglises", superToken, {
    nom: "Église Créée Plateforme",
    ville: "Bouaké",
    telephone: "+2250700000000",
    email: "creee@test.ci",
    pasteur_nom: "Pasteur Créé Plateforme",
  });
  check(
    "plateforme crée église en Gratuit",
    creee.status === 201 && creee.j.eglise?.code,
    JSON.stringify(creee.j),
  );
  check(
    "plateforme crée admin et invitation",
    Boolean(creee.j.admin?.id) &&
      creee.j.admin?.email === "creee@test.ci" &&
      Boolean(creee.j.lien_invitation),
    JSON.stringify(creee.j),
  );
  const essai = await q(
    `SELECT statut FROM abonnements WHERE church_id = $1`,
    [creee.j.eglise.id],
  );
  check("Gratuit église créée", essai[0]?.statut === "gratuit");

  const modifiee = await appel(
    "PATCH",
    `/plateforme/eglises/${creee.j.eglise.id}`,
    superToken,
    { statut: "suspendue", prolonger_jours: 365 },
  );
  check(
    "plateforme suspend et prolonge",
    modifiee.status === 200 &&
      modifiee.j.eglise?.statut === "suspendue" &&
      modifiee.j.eglise?.jours_restants >= 364,
    JSON.stringify(modifiee.j),
  );

  const support = await appel("POST", "/moi/abonnement/support", adminToken, {
    sujet: "Question abonnement",
    message: "Question de test support.",
  });
  check("support mère créé", support.status === 201, JSON.stringify(support.j));
  const supportId = support.j.demande.id;
  const supportPlateforme = await appel("GET", "/plateforme/support", superToken);
  check(
    "support visible plateforme",
    supportPlateforme.status === 200 &&
      supportPlateforme.j.items?.some((d) => d.id === supportId),
    JSON.stringify(supportPlateforme.j),
  );
  const reponse = await appel(
    "POST",
    `/plateforme/support/${supportId}/reponse`,
    superToken,
    { reponse: "Réponse plateforme de test." },
  );
  check(
    "réponse plateforme",
    reponse.status === 200 && reponse.j.demande?.statut === "repondue",
    JSON.stringify(reponse.j),
  );
  const fil = await appel("GET", "/moi/abonnement/support", adminToken);
  check(
    "réponse dans fil mère",
    fil.status === 200 &&
      fil.j.items?.some(
        (d) => d.id === supportId && d.reponse === "Réponse plateforme de test.",
      ),
    JSON.stringify(fil.j),
  );

  const visiteur = await appel("GET", `/public/eglises/${eglise.code}`, null);
  const titresActivites = (visiteur.j.activites ?? []).map((a) => a.titre);
  const titresEnseignements = (visiteur.j.enseignements ?? []).map((e) => e.titre);
  check(
    "visiteur activités publiques seulement",
    visiteur.status === 200 &&
      titresActivites.includes("Activité publique") &&
      !titresActivites.includes("Activité membres") &&
      !titresActivites.includes("Activité brouillon"),
    JSON.stringify(visiteur.j),
  );
  check(
    "visiteur enseignements publics seulement",
    titresEnseignements.includes("Enseignement public") &&
      !titresEnseignements.includes("Enseignement membres"),
    JSON.stringify(visiteur.j),
  );
  check(
    "visiteur sans données internes",
    !("membres" in visiteur.j) && !("finances" in visiteur.j),
  );
  check(
    "visiteur sans code fidèle, lot 1",
    !JSON.stringify(visiteur.j).includes("code_fidele") &&
      !JSON.stringify(visiteur.j).includes(eglise.code_fidele),
    JSON.stringify(visiteur.j),
  );
  const visiteurParFidele = await appel(
    "GET",
    `/public/eglises/${eglise.code_fidele}`,
    null,
  );
  check(
    "visiteur par code fidèle refusé, lot 1",
    visiteurParFidele.status === 404,
    JSON.stringify(visiteurParFidele.j),
  );
  const audioMembres = await appel(
    "GET",
    `/public/eglises/${eglise.code}/enseignements/${enseignementMembres.id}/audio`,
    null,
  );
  check("audio membres refusé visiteur", audioMembres.status === 404);
  check("activité publique identifiée", Boolean(activitePublique.id));
  check("enseignement public identifié", Boolean(enseignementPublic.id));
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end();
}

console.log(`\nConformité totale serveur : ${ok} OK, ${ko} KO.`);
process.exit(ko > 0 ? 1 : 0);
