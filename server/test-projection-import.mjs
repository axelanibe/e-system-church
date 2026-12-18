/* Test local import projection, base PostgreSQL de test seulement.
 * Usage depuis server/ :
 * DATABASE_URL=postgresql://.../e_system_projection_test node test-projection-import.mjs
 * Garde stricte : hôte local et nom de base contenant « test ».
 * Schéma et migrations appliqués, API locale démarrée, base supprimée ensuite.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3127";
if (!DB) throw new Error("DATABASE_URL manquant");
const urlDb = new URL(DB);
const dbName = urlDb.pathname.replace(/^\//, "");
if (
  !["127.0.0.1", "localhost", "::1"].includes(urlDb.hostname) ||
  !dbName.toLowerCase().includes("test")
) {
  throw new Error("Refus : base locale de test exigée, nom contenant test.");
}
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
  if (f.endsWith(".sql")) await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
const hash = await argon2.hash("Test1234!");
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const mere = (
  await q(
    `INSERT INTO churches (code,code_fidele,name,status)
     VALUES ('ESC-TEST-PROJ-M','ESC-F-PROJM','Église Mère Projection','active') RETURNING id`,
  )
)[0].id;
const annexe = (
  await q(
    `INSERT INTO churches (code,code_fidele,name,status,parent_church_id)
     VALUES ('ESC-TEST-PROJ-A','ESC-F-PROJA','Annexe Projection','active',$1) RETURNING id`,
    [mere],
  )
)[0].id;
const autre = (
  await q(
    `INSERT INTO churches (code,code_fidele,name,status)
     VALUES ('ESC-TEST-PROJ-X','ESC-F-PROJX','Autre Église Projection','active') RETURNING id`,
  )
)[0].id;
async function user(email, church, role) {
  const id = (
    await q(
      `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
      [email, hash, email],
    )
  )[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [
    id,
    church,
    role,
  ]);
  return id;
}
await user("admin-mere-proj@test.ci", mere, "admin_eglise");
await user("membre-mere-proj@test.ci", mere, "membre");
await user("admin-annexe-proj@test.ci", annexe, "admin_eglise");
await user("membre-annexe-proj@test.ci", annexe, "membre");
await user("admin-autre-proj@test.ci", autre, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3127",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-projection-32-caracteres-minimum",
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
  const tokMere = await login("admin-mere-proj@test.ci");
  const tokMembreMere = await login("membre-mere-proj@test.ci");
  const tokAnnexe = await login("admin-annexe-proj@test.ci");
  const tokMembreAnnexe = await login("membre-annexe-proj@test.ci");
  const tokAutre = await login("admin-autre-proj@test.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const call = async (method, path, token, body) => {
    const r = await fetch(`${BASE}${path}`, {
      method,
      headers: token ? H(token) : { "Content-Type": "application/json" },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const texte = await r.text();
    let data;
    try {
      data = JSON.parse(texte);
    } catch {
      data = texte;
    }
    return { status: r.status, data };
  };

  console.log("Droits chants :");
  let r = await call("GET", "/projection/chants", null);
  check("sans jeton 401", r.status === 401, String(r.status));
  r = await call("POST", "/projection/chants/import", tokMembreMere, {
    lot_id: "lot-membre",
    chants: [{ cle_client: "x", titre: "Refusé", paroles: "Non" }],
  });
  check("membre écriture 403", r.status === 403, String(r.status));

  const lotMere = {
    lot_id: "lot-mere-1",
    choix_doublons: "garder",
    chants: [
      {
        cle_client: "chant-partage",
        recueil: "Recueil Test",
        titre: "Chant partagé",
        paroles: "Paroles partagées",
        auteur: "Auteur Test",
        copyright: "Copyright Test",
        ccli: "123",
        langue: "fr",
        tonalite: "Sol",
        source: "Fichier test",
        partage_annexes: true,
      },
      {
        cle_client: "chant-prive",
        recueil: "Recueil Test",
        titre: "Chant privé",
        paroles: "Paroles privées",
        langue: "fr",
        partage_annexes: false,
      },
    ],
  };
  r = await call("POST", "/projection/chants/import", tokMere, lotMere);
  check("import mère 201, 2 créés", r.status === 201 && r.data.crees === 2, JSON.stringify(r));
  r = await call("POST", "/projection/chants/import", tokMere, lotMere);
  check(
    "réimport même lot idempotent",
    r.status === 201 && r.data.crees === 0 && r.data.inchanges === 2,
    JSON.stringify(r),
  );

  const auditsAvantLecture = (
    await q(`SELECT count(*)::int AS n FROM audit_logs WHERE church_id = $1`, [annexe])
  )[0].n;
  r = await call("GET", "/projection/chants", tokMembreAnnexe);
  const titresAnnexe = (r.data.chants ?? []).map((c) => c.titre);
  check(
    "annexe lit partagé ancêtre, pas privé",
    r.status === 200 && titresAnnexe.includes("Chant partagé") && !titresAnnexe.includes("Chant privé"),
    JSON.stringify(titresAnnexe),
  );
  check("recueil partagé visible", (r.data.recueils ?? []).some((x) => x.nom === "Recueil Test"));
  const auditsApresLecture = (
    await q(`SELECT count(*)::int AS n FROM audit_logs WHERE church_id = $1`, [annexe])
  )[0].n;
  check("lecture sans écriture audit", auditsAvantLecture === auditsApresLecture);
  r = await call("GET", "/projection/chants", tokAutre);
  check("autre église isolée", r.status === 200 && r.data.total === 0, JSON.stringify(r.data));

  r = await call("POST", "/projection/chants/import", tokAnnexe, {
    lot_id: "lot-annexe-1",
    chants: [
      {
        cle_client: "chant-annexe",
        titre: "Chant annexe",
        paroles: "Paroles annexe",
        langue: "fr",
      },
    ],
  });
  check("import annexe propre", r.status === 201 && r.data.crees === 1, JSON.stringify(r));
  r = await call("GET", "/projection/chants", tokMere);
  check(
    "mère ne lit pas chant annexe",
    !(r.data.chants ?? []).some((c) => c.titre === "Chant annexe"),
  );

  console.log("Doublons chants :");
  const doublon = {
    lot_id: "lot-doublon-garder",
    choix_doublons: "garder",
    chants: [
      {
        cle_client: "autre-cle",
        recueil: "Recueil Test",
        titre: "Chant partagé",
        paroles: "Version gardée non appliquée",
        langue: "fr",
        partage_annexes: true,
      },
    ],
  };
  r = await call("POST", "/projection/chants/import", tokMere, doublon);
  check("doublon garder", r.status === 201 && r.data.gardes === 1, JSON.stringify(r));
  r = await call("POST", "/projection/chants/import", tokMere, {
    ...doublon,
    lot_id: "lot-doublon-remplacer",
    choix_doublons: "remplacer",
    chants: [{ ...doublon.chants[0], paroles: "Version remplacée" }],
  });
  check("doublon remplacer", r.status === 201 && r.data.remplaces === 1, JSON.stringify(r));
  r = await call("POST", "/projection/chants/import", tokMere, {
    ...doublon,
    lot_id: "lot-doublon-copie",
    choix_doublons: "copie",
    chants: [{ ...doublon.chants[0], paroles: "Version copie" }],
  });
  check("doublon copie", r.status === 201 && r.data.copies === 1, JSON.stringify(r));
  r = await call("POST", "/projection/chants/import", tokMere, {
    ...doublon,
    lot_id: "lot-doublon-copie",
    choix_doublons: "copie",
    chants: [{ ...doublon.chants[0], paroles: "Version copie" }],
  });
  check("copie même lot idempotente", r.data.copies === 0 && r.data.inchanges === 1, JSON.stringify(r));

  r = await call("DELETE", "/projection/chants/lot/lot-doublon-copie", tokAnnexe);
  check("annulation lot autre église 404", r.status === 404, String(r.status));
  r = await call("DELETE", "/projection/chants/lot/lot-doublon-copie", tokMere);
  check("annulation lot propre", r.status === 200 && r.data.chants_supprimes === 1, JSON.stringify(r));

  console.log("Bible :");
  const biblePartagee = {
    lot_id: "lot-bible-mere-1",
    choix_doublons: "garder",
    version: {
      cle_client: "bible-test-fr",
      code: "TESTFR",
      nom: "Bible Test Français",
      langue: "fr",
      licence: "Licence test",
      partage_annexes: true,
    },
    versets: [
      { livre: "Genèse", chapitre: 1, verset: 1, texte: "Texte test un" },
      { livre: "Genèse", chapitre: 1, verset: 2, texte: "Texte test deux" },
      { livre: "Genèse", chapitre: 2, verset: 1, texte: "Texte test trois" },
    ],
  };
  r = await call("POST", "/projection/bibles/import", tokMembreMere, biblePartagee);
  check("membre import Bible 403", r.status === 403, String(r.status));
  r = await call("POST", "/projection/bibles/import", tokMere, biblePartagee);
  check(
    "import Bible 201, 3 versets",
    r.status === 201 && r.data.version_creee === true && r.data.versets_crees === 3,
    JSON.stringify(r),
  );
  const versionId = r.data.version_id;
  r = await call("POST", "/projection/bibles/import", tokMere, biblePartagee);
  check(
    "réimport Bible idempotent",
    r.status === 201 && r.data.versets_crees === 0 && r.data.versets_inchanges === 3,
    JSON.stringify(r),
  );
  r = await call("POST", "/projection/bibles/import", tokMere, {
    lot_id: "lot-bible-privee",
    version: {
      cle_client: "bible-privee",
      code: "PRIVEE",
      nom: "Bible Privée Test",
      langue: "fr",
      partage_annexes: false,
    },
    versets: [{ livre: "Genèse", chapitre: 1, verset: 1, texte: "Privé" }],
  });
  const versionPriveeId = r.data.version_id;
  check("import Bible privée", r.status === 201 && r.data.versets_crees === 1, JSON.stringify(r));

  r = await call("GET", "/projection/bibles", tokMembreAnnexe);
  const codesAnnexe = (r.data.bibles ?? []).map((b) => b.code);
  check(
    "annexe lit Bible partagée, pas privée",
    codesAnnexe.includes("TESTFR") && !codesAnnexe.includes("PRIVEE"),
    JSON.stringify(codesAnnexe),
  );
  r = await call(
    "GET",
    `/projection/bibles/${versionId}/versets?livre=${encodeURIComponent("Genèse")}&chapitre=1`,
    tokMembreAnnexe,
  );
  check("versets chapitre filtrés", r.status === 200 && r.data.total === 2, JSON.stringify(r.data));
  r = await call("GET", `/projection/bibles/${versionPriveeId}/versets`, tokMembreAnnexe);
  check("versets privés ancêtre 404", r.status === 404, String(r.status));
  r = await call("GET", `/projection/bibles/${versionId}/versets`, tokAutre);
  check("versets autre église 404", r.status === 404, String(r.status));

  const bibleModifiee = {
    ...biblePartagee,
    lot_id: "lot-bible-garder",
    choix_doublons: "garder",
    versets: [{ livre: "Genèse", chapitre: 1, verset: 1, texte: "Texte modifié" }],
  };
  r = await call("POST", "/projection/bibles/import", tokMere, bibleModifiee);
  check("Bible doublon garder", r.data.versets_gardes === 1, JSON.stringify(r));
  r = await call("POST", "/projection/bibles/import", tokMere, {
    ...bibleModifiee,
    lot_id: "lot-bible-remplacer",
    choix_doublons: "remplacer",
  });
  check("Bible doublon remplacer", r.data.versets_remplaces === 1, JSON.stringify(r));
  r = await call("POST", "/projection/bibles/import", tokMere, {
    ...bibleModifiee,
    lot_id: "lot-bible-copie",
    choix_doublons: "copie",
    versets: [{ livre: "Genèse", chapitre: 1, verset: 1, texte: "Texte copie" }],
  });
  check("Bible doublon copie", r.data.version_copiee === true && r.data.versets_crees === 1, JSON.stringify(r));
  const copieId = r.data.version_id;
  r = await call("POST", "/projection/bibles/import", tokMere, {
    ...bibleModifiee,
    lot_id: "lot-bible-copie",
    choix_doublons: "copie",
    versets: [{ livre: "Genèse", chapitre: 1, verset: 1, texte: "Texte copie" }],
  });
  check(
    "Bible copie même lot idempotente",
    r.data.version_id === copieId && r.data.versets_inchanges === 1,
    JSON.stringify(r),
  );
  r = await call("DELETE", "/projection/bibles/lot/lot-bible-copie", tokAnnexe);
  check("annulation lot Bible autre église 404", r.status === 404, String(r.status));
  r = await call("DELETE", "/projection/bibles/lot/lot-bible-copie", tokMere);
  check(
    "annulation lot Bible propre",
    r.status === 200 && r.data.versions_supprimees === 1 && r.data.versets_supprimes === 1,
    JSON.stringify(r),
  );

  const audits = await q(
    `SELECT action, count(*)::int AS n FROM audit_logs
      WHERE church_id = $1 AND action LIKE 'projection.%'
      GROUP BY action ORDER BY action`,
    [mere],
  );
  check("audit imports et annulations", audits.length >= 4, JSON.stringify(audits));
} finally {
  try {
    process.kill(-server.pid, "SIGKILL");
  } catch {
    try {
      server.kill("SIGKILL");
    } catch {}
  }
  await sleep(1000);
  await db.end();
  const maintenanceUrl = new URL(DB);
  maintenanceUrl.pathname = "/postgres";
  const maintenance = new Client({ connectionString: maintenanceUrl.toString() });
  try {
    await maintenance.connect();
    await maintenance.query(`DROP DATABASE IF EXISTS "${dbName.replaceAll('"', '""')}"`);
    console.log(`Base ${dbName} supprimée.`);
  } catch (e) {
    console.log(`Base ${dbName} non supprimée : ${e.message}`);
  } finally {
    await maintenance.end().catch(() => {});
  }
}

console.log(`\n${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
