/* Test local, tutelle après inscription unique.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage, depuis server :
 * DATABASE_URL=postgres://.../base_test node test-tutelle-inscription-unique.mjs
 * Le script applique le schéma et les migrations sur cette base de test.
 * Il ne touche aucune base distante de production.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3119";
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

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3119",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-tutelle-32-caracteres-minimum",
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

function inscription(nom, ville, email, code) {
  return {
    eglise: {
      name: nom,
      city: ville,
      ...(code ? { code } : {}),
    },
    admin: {
      full_name: `Pasteur ${nom}`,
      email,
      password: "Test1234!",
    },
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
    inscription("Église Mère Tutelle", "Abidjan", "mere-tutelle@test.ci"),
  );
  check("mère inscrite", mere.status === 201, JSON.stringify(mere.j));
  const mereId = mere.j.church.id;
  const mereToken = mere.j.token;

  const codeCree = await appel("POST", "/codes-tutelle", mereToken, {});
  check("code tutelle créé", codeCree.status === 201, JSON.stringify(codeCree.j));
  const codeTutelle = codeCree.j.code;

  // Annexe qui découvre avant la mère, autonome en essai.
  const annexe = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Église Annexe Essai", "Bingerville", "annexe-essai@test.ci"),
  );
  check("annexe autonome inscrite", annexe.status === 201, JSON.stringify(annexe.j));
  check("annexe isolée à l’inscription", annexe.j.church.parent_church_id === null);
  const annexeId = annexe.j.church.id;
  const annexeToken = annexe.j.token;
  const essai = await q(
    `SELECT statut FROM abonnements WHERE church_id = $1`,
    [annexeId],
  );
  check("Gratuit créé", essai[0]?.statut === "gratuit");

  const doublon = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Doublon Annexe", "Bingerville", "annexe-essai@test.ci"),
  );
  check("doublon compte refusé", doublon.status === 409, `HTTP ${doublon.status}`);
  const nbEglises = await q(
    `SELECT count(*)::int AS n FROM churches WHERE name = 'Doublon Annexe'`,
  );
  check("aucune église doublon créée", nbEglises[0].n === 0);

  // Données réelles avant demande, identifiants gardés après transfert.
  const membre = (
    await q(
      `INSERT INTO members (church_id, matricule, full_name, status)
       VALUES ($1, 'M-TEST-TUTELLE', 'Membre Gardé', 'actif')
       RETURNING id`,
      [annexeId],
    )
  )[0];
  const contribution = (
    await q(
      `INSERT INTO contributions
         (church_id, member_id, type, amount_fcfa, payment_method, status)
       VALUES ($1, $2, 'offrande', 25000, 'especes', 'confirme')
       RETURNING id`,
      [annexeId, membre.id],
    )
  )[0];
  const depense = (
    await q(
      `INSERT INTO depenses (church_id, montant_fcfa, motif, statut)
       VALUES ($1, 5000, 'Dépense gardée', 'payee')
       RETURNING id`,
      [annexeId],
    )
  )[0];
  const mouvement = (
    await q(
      `INSERT INTO caisse_mouvements
         (church_id, type, montant_fcfa, motif, source, canal)
       VALUES ($1, 'entree', 25000, 'Historique gardé', 'manuelle', 'especes')
       RETURNING id`,
      [annexeId],
    )
  )[0];

  await q(
    `UPDATE abonnements a SET plan='base',plan_code='base',statut='actif',
       montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,
       annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,
       publication_enseignements=p.publication_enseignements,
       date_expiration=CURRENT_DATE + INTERVAL '1 year'
     FROM plans_abonnement p WHERE p.code='base' AND a.church_id=$1`,
    [mereId],
  );
  const demande = await appel("POST", "/rattachements", annexeToken, {
    code: codeTutelle.toLowerCase(),
  });
  check("demande tutelle créée", demande.status === 201, JSON.stringify(demande.j));
  check("snapshot membres", demande.j.transfert_snapshot.membres >= 2);
  check("snapshot finances", demande.j.transfert_snapshot.contributions === 1);
  const demandeId = demande.j.id;

  const doublonDemande = await appel("POST", "/rattachements", annexeToken, {
    code: mere.j.church.code,
  });
  check(
    "seconde demande refusée sans doublon",
    doublonDemande.status === 409,
    `HTTP ${doublonDemande.status}`,
  );

  const annexesAvant = await appel("GET", "/annexes", mereToken);
  check(
    "isolation avant acceptation, annexe invisible",
    annexesAvant.status === 200 &&
      !JSON.stringify(annexesAvant.j).includes(annexeId),
    JSON.stringify(annexesAvant.j),
  );
  const detailAvant = await appel(
    "GET",
    `/annexes/${annexeId}`,
    mereToken,
  );
  check(
    "isolation avant acceptation, détail refusé",
    detailAvant.status === 403 || detailAvant.status === 404,
    `HTTP ${detailAvant.status}`,
  );
  const notifs = await q(
    `SELECT count(*)::int AS n FROM notifications
      WHERE church_id = $1 AND type = 'tutelle.demande'
        AND reference_id = $2 AND canal = 'application'`,
    [mereId, demandeId],
  );
  check("notification mère créée", notifs[0].n >= 1);

  const refus = await appel(
    "POST",
    `/rattachements/${demandeId}/refuser`,
    mereToken,
    { motif: "À revoir" },
  );
  check("refus mère", refus.status === 200 && refus.j.status === "refusee");
  const apresRefus = await q(
    `SELECT parent_church_id FROM churches WHERE id = $1`,
    [annexeId],
  );
  check("refus garde autonomie", apresRefus[0].parent_church_id === null);
  const codeApresRefus = await q(
    `SELECT status FROM codes_tutelle WHERE code = $1`,
    [codeTutelle],
  );
  check("refus garde code actif", codeApresRefus[0].status === "actif");

  const demande2 = await appel("POST", "/rattachements", annexeToken, {
    code: codeTutelle,
  });
  check("nouvelle demande après refus", demande2.status === 201, JSON.stringify(demande2.j));
  const accept = await appel(
    "POST",
    `/rattachements/${demande2.j.id}/accepter`,
    mereToken,
    {},
  );
  check("acceptation mère", accept.status === 200 && accept.j.status === "acceptee");
  const apresAccept = await q(
    `SELECT id, parent_church_id FROM churches WHERE id = $1`,
    [annexeId],
  );
  check(
    "transfert même compte sous tutelle",
    apresAccept[0].id === annexeId &&
      apresAccept[0].parent_church_id === mereId,
  );
  const gardes = await q(
    `SELECT
       (SELECT count(*)::int FROM members WHERE id = $1 AND church_id = $4) AS membre,
       (SELECT count(*)::int FROM contributions WHERE id = $2 AND church_id = $4) AS contribution,
       (SELECT count(*)::int FROM depenses WHERE id = $3 AND church_id = $4) AS depense,
       (SELECT count(*)::int FROM caisse_mouvements WHERE id = $5 AND church_id = $4) AS mouvement,
       (SELECT count(*)::int FROM audit_logs WHERE church_id = $4) AS historique`,
    [membre.id, contribution.id, depense.id, annexeId, mouvement.id],
  );
  check(
    "membres finances historique gardés",
    gardes[0].membre === 1 &&
      gardes[0].contribution === 1 &&
      gardes[0].depense === 1 &&
      gardes[0].mouvement === 1 &&
      gardes[0].historique >= 1,
    JSON.stringify(gardes[0]),
  );
  const codeApresAccept = await q(
    `SELECT status, used_by FROM codes_tutelle WHERE code = $1`,
    [codeTutelle],
  );
  check(
    "code consommé une fois",
    codeApresAccept[0].status === "utilise" &&
      codeApresAccept[0].used_by === annexeId,
  );

  const autre = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Autre Église Code", "Yopougon", "autre-code@test.ci", codeTutelle),
  );
  check(
    "code utilisé refusé à l’inscription",
    autre.status === 400,
    `HTTP ${autre.status} ${JSON.stringify(autre.j)}`,
  );

  // Inscription directe avec code de l’autre église.
  const code2 = await appel("POST", "/codes-tutelle", mereToken, {});
  const directe = await appel(
    "POST",
    "/auth/register",
    null,
    inscription(
      "Église Inscription Tutelle",
      "Cocody",
      "inscription-tutelle@test.ci",
      code2.j.code,
    ),
  );
  check(
    "inscription unique avec code tutelle",
    directe.status === 201 &&
      directe.j.church.parent_church_id === null &&
      directe.j.rattachement?.status === "en_attente" &&
      directe.j.rattachement?.parent_church_id === mereId,
    JSON.stringify(directe.j),
  );
  const annexesApres = await appel("GET", "/annexes", mereToken);
  check(
    "annexe acceptée visible, demande directe encore isolée",
    JSON.stringify(annexesApres.j).includes(annexeId) &&
      !JSON.stringify(annexesApres.j).includes(directe.j.church.id),
  );
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
}
await db.end();
console.log(`\n${ok} OK, ${ko} KO`);
process.exit(ko ? 1 : 0);
