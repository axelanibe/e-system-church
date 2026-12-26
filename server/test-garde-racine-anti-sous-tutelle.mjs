/* Test local, garde racine anti sous-tutelle lot 1A.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage, depuis server :
 * DATABASE_URL=postgres://.../base_test node test-garde-racine-anti-sous-tutelle.mjs
 * Le script applique le schéma et les migrations sur cette base de test.
 * Il ne touche aucune base distante de production.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3123";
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
async function refusBase(nom, sql, p = []) {
  try {
    await db.query(sql, p);
    check(nom, false, "écriture acceptée");
  } catch (e) {
    check(nom, e.code === "23514", `${e.code} ${e.message}`);
  }
}

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3123",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-garde-racine-32-caracteres",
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
  const texte = await r.text();
  let j = {};
  try {
    j = JSON.parse(texte);
  } catch {}
  return { status: r.status, j, texte };
}

function inscription(nom, ville, email, code) {
  return {
    eglise: { name: nom, city: ville, ...(code ? { code } : {}) },
    admin: { full_name: `Pasteur ${nom}`, email, password: "Test1234!" },
    channel: "mobile", confirmation_13_ans_plus: true,
  };
}

try {
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch(`${BASE}/sante`);
      if (r.ok) break;
    } catch {}
    await sleep(500);
  }

  const mere = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Racine Garde", "Abidjan", "racine-garde@test.ci"),
  );
  check("racine inscrite", mere.status === 201, mere.texte);
  const mereId = mere.j.church.id;
  const mereToken = mere.j.token;
  check("racine sans annexe au départ", mere.j.church.a_des_annexes !== true);
  await q(
    `UPDATE abonnements a SET plan='base',plan_code='base',statut='actif',
       montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,
       annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,
       publication_enseignements=p.publication_enseignements,
       date_expiration=CURRENT_DATE + INTERVAL '1 year'
     FROM plans_abonnement p WHERE p.code='base' AND a.church_id=$1`,
    [mereId],
  );

  const codeMere = await appel("POST", "/codes-tutelle", mereToken, {});
  check("racine génère code ESC-T", codeMere.status === 201, codeMere.texte);

  const tutelle = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Tutelle Garde", "Bingerville", "tutelle-garde@test.ci"),
  );
  check("future tutelle inscrite", tutelle.status === 201, tutelle.texte);
  const tutelleId = tutelle.j.church.id;
  const tutelleToken = tutelle.j.token;
  const demande = await appel("POST", "/rattachements", tutelleToken, {
    code: codeMere.j.code,
  });
  check("demande vers racine créée", demande.status === 201, demande.texte);
  const accept = await appel(
    "POST",
    `/rattachements/${demande.j.id}/accepter`,
    mereToken,
    {},
  );
  check("racine accepte tutelle", accept.status === 200, accept.texte);

  const moiMere = await appel("GET", "/moi/eglise", mereToken);
  check(
    "session racine a_des_annexes vrai",
    moiMere.j.church?.a_des_annexes === true,
    moiMere.texte,
  );
  const directe = await appel("POST", "/eglises", mereToken, {
    name: "Annexe Directe Garde",
    city: "Cocody",
  });
  check(
    "racine crée annexe directe",
    directe.status === 201 && directe.j.parent_church_id === mereId,
    directe.texte,
  );

  const directeTutelle = await appel("POST", "/eglises", tutelleToken, {
    name: "Sous Annexe Interdite",
    city: "Yopougon",
  });
  check(
    "tutelle création directe refusée 403",
    directeTutelle.status === 403 &&
      directeTutelle.j.error === "tutelle_sans_annexe",
    directeTutelle.texte,
  );
  check(
    "aucune sous annexe directe créée",
    (await q(`SELECT id FROM churches WHERE name='Sous Annexe Interdite'`))
      .length === 0,
  );

  const codeTutelle = await appel("POST", "/codes-tutelle", tutelleToken, {});
  check("tutelle génération code refusée", codeTutelle.status === 403, codeTutelle.texte);
  check(
    "aucun code tutelle créé",
    (await q(`SELECT id FROM codes_tutelle WHERE church_id=$1`, [tutelleId]))
      .length === 0,
  );

  // Ancien code ESC-T, créé avant la garde. Trigger suspendu en test seulement.
  await q(`ALTER TABLE codes_tutelle DISABLE TRIGGER trg_a_garde_racine_code_tutelle`);
  await q(
    `INSERT INTO codes_tutelle (church_id, code, status)
     VALUES ($1, 'ESC-T-GARDE1', 'actif')`,
    [tutelleId],
  );
  await q(`ALTER TABLE codes_tutelle ENABLE TRIGGER trg_a_garde_racine_code_tutelle`);

  const autonome = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Autonome Garde", "Bouaké", "autonome-garde@test.ci"),
  );
  check("autonome inscrite", autonome.status === 201, autonome.texte);
  const autonomeId = autonome.j.church.id;
  const autonomeToken = autonome.j.token;

  for (const [nom, body] of [
    ["code permanent tutelle", { code: tutelle.j.church.code }],
    ["ancien code ESC-T tutelle", { code: "ESC-T-GARDE1" }],
    ["identifiant tutelle", { parent_church_id: tutelleId }],
  ]) {
    const r = await appel("POST", "/rattachements/resoudre", autonomeToken, body);
    check(
      `résolution ${nom} refusée neutre`,
      r.status === 400 &&
        r.j.error === "invalid_parent" &&
        !r.texte.includes("Tutelle Garde") &&
        !r.texte.includes(tutelleId),
      r.texte,
    );
  }

  const demandeTutelle = await appel("POST", "/rattachements", autonomeToken, {
    code: tutelle.j.church.code,
  });
  check("demande vers tutelle refusée", demandeTutelle.status === 400, demandeTutelle.texte);
  check(
    "aucune demande vers tutelle créée",
    (
      await q(
        `SELECT id FROM rattachements WHERE church_id=$1 AND parent_church_id=$2`,
        [autonomeId, tutelleId],
      )
    ).length === 0,
  );

  const inscriptionTutelle = await appel(
    "POST",
    "/auth/register",
    null,
    inscription(
      "Inscription Sous Tutelle",
      "Daloa",
      "inscription-sous-tutelle@test.ci",
      tutelle.j.church.code,
    ),
  );
  check(
    "inscription avec code tutelle refusée",
    inscriptionTutelle.status === 400,
    inscriptionTutelle.texte,
  );
  check(
    "aucun compte inscription tutelle créé",
    (
      await q(
        `SELECT id FROM users WHERE email='inscription-sous-tutelle@test.ci'`,
      )
    ).length === 0,
  );

  // Ancienne demande vers une église devenue tutelle.
  await q(`ALTER TABLE rattachements DISABLE TRIGGER trg_a_garde_racine_rattachement`);
  const ancienne = (
    await q(
      `INSERT INTO rattachements (church_id, parent_church_id, status, origine)
       VALUES ($1, $2, 'en_attente', 'code_eglise') RETURNING id`,
      [autonomeId, tutelleId],
    )
  )[0];
  await q(`ALTER TABLE rattachements ENABLE TRIGGER trg_a_garde_racine_rattachement`);
  const acceptAncienne = await appel(
    "POST",
    `/rattachements/${ancienne.id}/accepter`,
    tutelleToken,
    {},
  );
  check(
    "tutelle acceptation ancienne demande refusée",
    acceptAncienne.status === 403 &&
      acceptAncienne.j.error === "tutelle_sans_annexe",
    acceptAncienne.texte,
  );
  const refusAncienne = await appel(
    "POST",
    `/rattachements/${ancienne.id}/refuser`,
    tutelleToken,
    {},
  );
  check("tutelle refus ancienne demande possible", refusAncienne.status === 200, refusAncienne.texte);

  // Racine avec annexes, demande nouvelle et ancienne.
  const autreRacine = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Autre Racine Garde", "San Pedro", "autre-racine@test.ci"),
  );
  const autreRacineId = autreRacine.j.church.id;
  const autreRacineToken = autreRacine.j.token;
  const demandeMere = await appel("POST", "/rattachements", mereToken, {
    code: autreRacine.j.church.code,
  });
  check(
    "racine avec annexes demande tutelle refusée",
    demandeMere.status === 409 &&
      demandeMere.j.error === "eglise_avec_annexes",
    demandeMere.texte,
  );
  await q(`ALTER TABLE rattachements DISABLE TRIGGER trg_a_garde_racine_rattachement`);
  const ancienneMere = (
    await q(
      `INSERT INTO rattachements (church_id, parent_church_id, status, origine)
       VALUES ($1, $2, 'en_attente', 'code_eglise') RETURNING id`,
      [mereId, autreRacineId],
    )
  )[0];
  await q(`ALTER TABLE rattachements ENABLE TRIGGER trg_a_garde_racine_rattachement`);
  const acceptMere = await appel(
    "POST",
    `/rattachements/${ancienneMere.id}/accepter`,
    autreRacineToken,
    {},
  );
  check(
    "acceptation racine avec annexes refusée",
    acceptMere.status === 409 && acceptMere.j.error === "eglise_avec_annexes",
    acceptMere.texte,
  );
  const refusMere = await appel(
    "POST",
    `/rattachements/${ancienneMere.id}/refuser`,
    autreRacineToken,
    {},
  );
  check("refus ancienne demande mère possible", refusMere.status === 200, refusMere.texte);

  // Import annexes, tutelle fermée, racine ouverte.
  const typesTutelle = await appel("GET", "/import-general/types", tutelleToken);
  check(
    "types import tutelle sans annexes",
    typesTutelle.status === 200 &&
      !typesTutelle.j.types.some((t) => t.type === "annexes") &&
      typesTutelle.j.types.some((t) => t.type === "groupes"),
    typesTutelle.texte,
  );
  const modeleTutelle = await appel(
    "GET",
    "/import-general/modeles/annexes",
    tutelleToken,
  );
  check("modèle import annexes tutelle refusé", modeleTutelle.status === 403, modeleTutelle.texte);
  const corpsImport = {
    type: "annexes",
    lignes: [{ nom: "Annexe Import Garde", ville: "Abidjan" }],
  };
  const apercuTutelle = await appel(
    "POST",
    "/import-general/apercu",
    tutelleToken,
    corpsImport,
  );
  check("aperçu import annexes tutelle refusé", apercuTutelle.status === 403, apercuTutelle.texte);
  const confirmerTutelle = await appel(
    "POST",
    "/import-general/confirmer",
    tutelleToken,
    corpsImport,
  );
  check(
    "confirmation import annexes tutelle refusée",
    confirmerTutelle.status === 403,
    confirmerTutelle.texte,
  );

  await q(`ALTER TABLE churches DISABLE TRIGGER trg_a_garde_racine_tutelle`);
  const importeeTutelle = (
    await q(
      `INSERT INTO churches (code, code_fidele, name, city, parent_church_id, status)
       VALUES ('ESC-GARDE1', 'ESC-F-GARDE1', 'Importée Tutelle Garde', 'Abidjan', $1, 'en_attente')
       RETURNING id`,
      [tutelleId],
    )
  )[0];
  await q(`ALTER TABLE churches ENABLE TRIGGER trg_a_garde_racine_tutelle`);
  const validerTutelle = await appel(
    "POST",
    `/import-general/annexes/${importeeTutelle.id}/valider`,
    tutelleToken,
    { decision: "accepter" },
  );
  check(
    "validation import accepter tutelle refusée",
    validerTutelle.status === 403,
    validerTutelle.texte,
  );
  const refuserImportTutelle = await appel(
    "POST",
    `/import-general/annexes/${importeeTutelle.id}/valider`,
    tutelleToken,
    { decision: "refuser" },
  );
  check(
    "validation import refuser tutelle possible",
    refuserImportTutelle.status === 200 &&
      refuserImportTutelle.j.status === "suspendue",
    refuserImportTutelle.texte,
  );

  const apercuMere = await appel("POST", "/import-general/apercu", mereToken, corpsImport);
  check("racine aperçu import annexes fonctionnel", apercuMere.status === 200, apercuMere.texte);
  const confirmerMere = await appel(
    "POST",
    "/import-general/confirmer",
    mereToken,
    corpsImport,
  );
  check(
    "racine confirmation import annexes fonctionnelle",
    confirmerMere.status === 200 || confirmerMere.status === 201,
    confirmerMere.texte,
  );
  const importeeMere = (
    await q(
      `SELECT id, status FROM churches
        WHERE name='Annexe Import Garde' AND parent_church_id=$1`,
      [mereId],
    )
  )[0];
  check("annexe importée racine en attente", importeeMere?.status === "en_attente");
  const validerMere = await appel(
    "POST",
    `/import-general/annexes/${importeeMere.id}/valider`,
    mereToken,
    { decision: "accepter" },
  );
  check(
    "racine validation import fonctionnelle",
    validerMere.status === 200 && validerMere.j.status === "active",
    validerMere.texte,
  );

  // Pare-feu, ancienne demande annexe vers tutelle, acceptation refusée.
  const hash = await argon2.hash("Test1234!");
  const superUser = (
    await q(
      `INSERT INTO users (email, password_hash, full_name)
       VALUES ('super-garde@test.ci', $1, 'Super Garde') RETURNING id`,
      [hash],
    )
  )[0];
  await q(
    `INSERT INTO church_users (user_id, church_id, role)
     VALUES ($1, $2, 'super_admin')`,
    [superUser.id, mereId],
  );
  const loginSuper = await appel("POST", "/auth/login", null, {
    email: "super-garde@test.ci",
    password: "Test1234!",
    plateforme: true,
  });
  check("super admin connecté", loginSuper.status === 200, loginSuper.texte);
  const demandePareFeu = (
    await q(
      `INSERT INTO demandes_pare_feu_ministere
         (type, mere_id, niveau, affiliation, eglise_nom, ville,
          admin_nom, admin_email, mot_de_passe_hash)
       VALUES ('annexe', $1, 'exact', 'annexe', 'Pare Feu Sous Tutelle',
               'Abidjan', 'Pasteur Pare Feu', 'pare-feu-garde@test.ci', $2)
       RETURNING id`,
      [tutelleId, hash],
    )
  )[0];
  const decisionPareFeu = await appel(
    "POST",
    `/plateforme/pare-feu/${demandePareFeu.id}/decision`,
    loginSuper.j.token,
    { decision: "accepter" },
  );
  check(
    "pare-feu annexe vers tutelle refusé",
    decisionPareFeu.status === 409 &&
      decisionPareFeu.j.error === "mere_invalide",
    decisionPareFeu.texte,
  );
  check(
    "pare-feu aucun compte créé",
    (await q(`SELECT id FROM users WHERE email='pare-feu-garde@test.ci'`))
      .length === 0,
  );

  // Autonomie tutelle, autre module intact.
  const membreTutelle = await appel("POST", "/membres", tutelleToken, {
    full_name: "Membre Autonomie Garde",
  });
  check(
    "tutelle crée membre, autonomie intacte",
    membreTutelle.status === 201,
    membreTutelle.texte,
  );

  // Triggers base, écritures nouvelles.
  await refusBase(
    "trigger insert enfant sous tutelle refusé",
    `INSERT INTO churches (code, code_fidele, name, city, parent_church_id, status)
     VALUES ('ESC-GARDE2', 'ESC-F-GARDE2', 'Trigger Sous Tutelle', 'Abidjan', $1, 'active')`,
    [tutelleId],
  );
  await refusBase(
    "trigger mère avec annexes sous racine refusé",
    `UPDATE churches SET parent_church_id=$1 WHERE id=$2`,
    [autreRacineId, mereId],
  );
  await refusBase(
    "trigger rattachement parent tutelle refusé",
    `INSERT INTO rattachements (church_id, parent_church_id, status, origine)
     VALUES ($1, $2, 'en_attente', 'code_eglise')`,
    [autonomeId, tutelleId],
  );
  await refusBase(
    "trigger code tutelle église tutelle refusé",
    `INSERT INTO codes_tutelle (church_id, code, status)
     VALUES ($1, 'ESC-T-GARDE2', 'actif')`,
    [tutelleId],
  );
  const profondeur = await q(
    `SELECT count(*)::int AS n
       FROM churches enfant
       JOIN churches parent ON parent.id=enfant.parent_church_id
      WHERE parent.parent_church_id IS NOT NULL
        AND enfant.status='active'`,
  );
  check("aucune profondeur deux active créée", profondeur[0].n === 0);
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
}
await db.end();
console.log(`\n${ok} OK, ${ko} KO`);
process.exit(ko ? 1 : 0);
