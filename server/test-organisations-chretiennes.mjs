/* Test organisations chrétiennes, base exacte main 30689b4.
 * Base PostgreSQL de test seulement, créée vide.
 * Usage, depuis server :
 * DATABASE_URL=<redacted>
 * Aucune donnée réelle, aucune facturation activée.
 */
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";

const {
  configurationOrganisation,
  forfaitMouvementRecommande,
  tarificationOrganisation,
  FORFAITS_MOUVEMENT_PROPOSITION,
  libelleVotreOrganisation,
} = await import("./dist/organisations.js");
const { lienWhatsappVisite } = await import("./dist/bienvenue_adresse.js");

// Configurations séparées, vocabulaire et gouvernance.
const mouv = configurationOrganisation("mouvement", "racine");
assert.deepEqual(mouv.gouvernance, [
  "Leader",
  "Bureau",
  "Secrétariat",
  "Responsables",
]);
assert.equal(mouv.fonction_fondateur, "Leader");
assert.equal(mouv.fonction_sommet_unique, "Leader");
assert.ok(!configurationOrganisation("mouvement", "satellite").fonctions.includes("Leader"));

const cellule = configurationOrganisation("cellule", "satellite");
assert.equal(cellule.niveau_organisation, "racine");
assert.deepEqual(cellule.gouvernance, ["Président", "Responsables", "Réunions"]);
assert.ok(!cellule.fonctions.includes("Vice-président"));
const association = configurationOrganisation("association", "racine");
assert.deepEqual(association.gouvernance, [
  "Bureau national",
  "Président",
  "Vice-président",
  "Secrétariat",
  "Responsables",
]);
const associationSat = configurationOrganisation("association", "satellite");
assert.ok(associationSat.fonctions.includes("Président"));
assert.ok(!associationSat.fonctions.includes("Vice-président"));
assert.ok(!associationSat.departements.some((d) => d.nom === "Bureau national"));
assert.equal(
  configurationOrganisation(undefined, undefined).type_organisation,
  "eglise",
);

// Proposition prix serveur, facturation désactivée.
assert.deepEqual(
  FORFAITS_MOUVEMENT_PROPOSITION.map((f) => [
    f.membres_min,
    f.membres_max,
    f.prix_annuel_fcfa,
    f.stockage_inclus_octets,
  ]),
  [
    [0, 100, 0, 0],
    [101, 300, 15000, 0],
    [301, 500, 25000, 0],
    [501, 1000, 40000, 0],
    [1001, 2000, 60000, 0],
  ],
);
assert.equal(forfaitMouvementRecommande(100).prix_annuel_fcfa, 0);
assert.equal(forfaitMouvementRecommande(101).prix_annuel_fcfa, 15000);
assert.equal(forfaitMouvementRecommande(2000).prix_annuel_fcfa, 60000);
assert.equal(forfaitMouvementRecommande(2001), null);
const tarifMouv = tarificationOrganisation("mouvement", 250);
assert.equal(tarifMouv.facturation_active, false);
assert.equal(tarifMouv.confirmation_requise, true);
assert.equal(tarifMouv.stockage_inclus_octets, 0);
const tarifCellule = tarificationOrganisation("cellule", 5000);
assert.equal(tarifCellule.gratuit, true);
assert.equal(tarifCellule.membres_max, null);
assert.equal(tarifCellule.stockage_paye_seulement, true);
const tarifAssociation = tarificationOrganisation("association", 5000);
assert.equal(tarifAssociation.facturation_active, false);
assert.deepEqual(tarifAssociation.forfaits, []);
assert.equal(tarifAssociation.forfait_recommande, null);
assert.equal(tarificationOrganisation("eglise", 10), null);

const sql = readFileSync(
  new URL("../db/migrations/117_organisations_chretiennes.sql", import.meta.url),
  "utf8",
);
for (const texte of [
  "type_organisation TEXT NOT NULL DEFAULT 'eglise'",
  "niveau_organisation TEXT NOT NULL DEFAULT 'racine'",
  "'cellule'",
  "'association'",
  "trg_organisation_coherence",
  "trg_fonction_organisation",
  "leader_mouvement_unique",
]) {
  assert.ok(sql.includes(texte), texte);
}
assert.equal(libelleVotreOrganisation("eglise"), "votre église");
assert.equal(libelleVotreOrganisation("mouvement"), "votre mouvement");
assert.equal(libelleVotreOrganisation("cellule"), "votre cellule");
assert.ok(
  decodeURIComponent(
    lienWhatsappVisite("2250700000000", "Alpha", "cellule"),
  ).includes("visiter votre cellule"),
);
console.log("OK statique organisations");

const DB = process.env.DATABASE_URL;
if (!DB) {
  console.log("DATABASE_URL manquant, intégration sautée localement");
  process.exit(0);
}

const BASE = "http://127.0.0.1:3147";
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
const q = async (sql2, p = []) => (await db.query(sql2, p)).rows;

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3147",
    DATABASE_URL: DB,
    JWT_SECRET: "test-organisations-secret-0123456789abcdef",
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

function inscription(nom, email, type, code) {
  return {
    eglise: {
      name: nom,
      city: "Abidjan",
      ...(type ? { type_organisation: type } : {}),
      ...(code ? { code } : {}),
    },
    admin: { full_name: `Dirigeant ${nom}`, email, password: "Test1234!" },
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

  // Église défaut, inchangée.
  const eglise = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Église Défaut", "eglise-defaut@test.ci"),
  );
  check("église défaut inscrite", eglise.status === 201, eglise.texte);
  check(
    "église défaut type racine",
    eglise.j.church?.type_organisation === "eglise" &&
      eglise.j.church?.niveau_organisation === "racine",
    eglise.texte,
  );
  const fondateurEglise = await q(
    "SELECT fonction, department FROM members WHERE church_id=$1",
    [eglise.j.church.id],
  );
  check(
    "église fondateur inchangé",
    fondateurEglise[0]?.fonction === "Pasteur Principal" &&
      fondateurEglise[0]?.department === "Conseil de l’église",
  );

  // Mouvement racine, Leader seul, bureau secrétariat responsables.
  const mouvement = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Mouvement Alpha", "mouvement@test.ci", "mouvement"),
  );
  check("mouvement inscrit", mouvement.status === 201, mouvement.texte);
  check(
    "mouvement configuration serveur",
    mouvement.j.church?.configuration_organisation?.gouvernance?.[0] ===
      "Leader",
  );
  const mouvId = mouvement.j.church.id;
  const mouvToken = mouvement.j.token;
  const fondateurMouv = await q(
    "SELECT fonction, department FROM members WHERE church_id=$1",
    [mouvId],
  );
  check(
    "mouvement fondateur Leader Bureau",
    fondateurMouv[0]?.fonction === "Leader" &&
      fondateurMouv[0]?.department === "Bureau",
  );
  const fonctionsMouv = (
    await q("SELECT nom FROM fonctions WHERE church_id=$1 ORDER BY nom", [mouvId])
  ).map((r) => r.nom);
  check(
    "mouvement fonctions séparées",
    fonctionsMouv.includes("Leader") && !fonctionsMouv.includes("Pasteur"),
    fonctionsMouv.join(","),
  );

  // Leader unique, deuxième refusé serveur.
  const secondLeader = await appel("POST", "/membres", mouvToken, {
    full_name: "Second Leader",
    fonction: "Leader",
    department: "Bureau",
  });
  check(
    "Leader seul refusé second",
    secondLeader.status === 409 &&
      secondLeader.j.error === "leader_mouvement_unique",
    secondLeader.texte,
  );

  // Satellite mouvement, même type, code reconnu.
  const satellite = await appel(
    "POST",
    "/auth/register",
    null,
    inscription(
      "Satellite Alpha",
      "satellite@test.ci",
      "mouvement",
      mouvement.j.church.code,
    ),
  );
  check("satellite mouvement inscrit", satellite.status === 201, satellite.texte);
  check(
    "satellite niveau avant acceptation",
    satellite.j.church?.niveau_organisation === "satellite" &&
      satellite.j.rattachement?.status === "en_attente",
    satellite.texte,
  );
  const satId = satellite.j.church.id;
  const satToken = satellite.j.token;
  const fondateurSat = await q(
    "SELECT fonction FROM members WHERE church_id=$1",
    [satId],
  );
  check(
    "satellite mouvement responsable, pas Leader",
    fondateurSat[0]?.fonction === "Responsable",
  );

  // Isolation avant acceptation, racine ne voit pas satellite.
  const arbreAvant = await appel("GET", "/eglises/arbre", mouvToken);
  check(
    "isolation avant acceptation",
    arbreAvant.status === 200 &&
      !(arbreAvant.j.arbre.children ?? []).some((c) => c.id === satId),
    arbreAvant.texte,
  );

  // Acceptation racine, niveau satellite confirmé, racine voit.
  const demandes = await appel("GET", "/rattachements", mouvToken);
  const demandeId = demandes.j.recues?.[0]?.id;
  check("demande satellite reçue", Boolean(demandeId), demandes.texte);
  const accept = await appel(
    "POST",
    `/rattachements/${demandeId}/accepter`,
    mouvToken,
    {},
  );
  check("satellite accepté", accept.status === 200, accept.texte);
  const satRow = await q(
    "SELECT type_organisation, niveau_organisation, parent_church_id FROM churches WHERE id=$1",
    [satId],
  );
  check(
    "satellite type niveau parent",
    satRow[0]?.type_organisation === "mouvement" &&
      satRow[0]?.niveau_organisation === "satellite" &&
      satRow[0]?.parent_church_id === mouvId,
  );
  const arbreApres = await appel("GET", "/eglises/arbre", mouvToken);
  check(
    "racine voit satellite",
    (arbreApres.j.arbre.children ?? []).some(
      (c) => c.id === satId && c.type_organisation === "mouvement",
    ),
    arbreApres.texte,
  );
  const arbreSat = await appel("GET", "/eglises/arbre", satToken);
  check(
    "satellite isolé, aucun regard racine",
    arbreSat.status === 403,
    arbreSat.texte,
  );

  // Inscription membre unique, code satellite reconnu type niveau.
  const membreSat = await appel("POST", "/auth/inscription-par-code", null, {
    nom_prenom: "Membre Satellite",
    email: "membre-satellite@test.ci",
    mot_de_passe: "Test1234!",
    code_eglise: satellite.j.church.code_fidele,
    channel: "mobile", confirmation_13_ans_plus: true,
  });
  check("membre satellite inscrit", membreSat.status === 200 || membreSat.status === 201, membreSat.texte);
  check(
    "code membre type satellite reconnu",
    membreSat.j.church?.type_organisation === "mouvement" &&
      membreSat.j.church?.niveau_organisation === "satellite",
    membreSat.texte,
  );

  // Cross type refusé inscription et rattachement.
  const cross = await appel(
    "POST",
    "/auth/register",
    null,
    inscription(
      "Cellule Croisée",
      "cross@test.ci",
      "cellule",
      mouvement.j.church.code,
    ),
  );
  check(
    "cross type inscription refusée",
    cross.status === 400 && cross.j.error === "type_organisation_different",
    cross.texte,
  );

  // Cellule locale simple, Président responsables réunions.
  const celluleRes = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Cellule Beta", "cellule@test.ci", "cellule"),
  );
  check("cellule inscrite", celluleRes.status === 201, celluleRes.texte);
  const celluleId = celluleRes.j.church.id;
  const celluleToken = celluleRes.j.token;
  const fondateurCellule = await q(
    "SELECT fonction, department FROM members WHERE church_id=$1",
    [celluleId],
  );
  check(
    "cellule Président Bureau",
    fondateurCellule[0]?.fonction === "Président" &&
      fondateurCellule[0]?.department === "Bureau" &&
      celluleRes.j.church.code.startsWith("CEL-") &&
      celluleRes.j.church.code_fidele.startsWith("CEL-"),
  );
  const crossRattach = await appel("POST", "/rattachements", celluleToken, {
    code: mouvement.j.church.code,
  });
  check(
    "cross type rattachement refusé",
    crossRattach.status === 409 &&
      crossRattach.j.error === "type_organisation_different",
    crossRattach.texte,
  );

  const satCelluleRefuse = await appel("POST", "/eglises", celluleToken, {
    name: "Satellite Cellule Refusé",
    city: "Abidjan",
  });
  check("cellule satellite refusé", satCelluleRefuse.status >= 400, satCelluleRefuse.texte);

  // Association Bureau national, satellite président simple.
  const associationRes = await appel(
    "POST",
    "/auth/register",
    null,
    inscription("Association Beta", "association@test.ci", "association"),
  );
  check("association inscrite", associationRes.status === 201, associationRes.texte);
  check(
    "association codes ASS",
    associationRes.j.church.code.startsWith("ASS-") &&
      associationRes.j.church.code_fidele.startsWith("ASS-"),
    associationRes.texte,
  );
  const associationToken = associationRes.j.token;
  const satCellule = await appel("POST", "/eglises", associationToken, {
    name: "Satellite Beta",
    city: "Abidjan",
  });
  check("satellite association créé", satCellule.status === 201, satCellule.texte);
  check(
    "satellite association type hérité",
    satCellule.j.type_organisation === "association" &&
      satCellule.j.niveau_organisation === "satellite",
    satCellule.texte,
  );
  const fonctionsSatCellule = (
    await q("SELECT nom FROM fonctions WHERE church_id=$1", [satCellule.j.id])
  ).map((r) => r.nom);
  check(
    "satellite association président simple",
    fonctionsSatCellule.includes("Président") &&
      !fonctionsSatCellule.includes("Vice-président"),
    fonctionsSatCellule.join(","),
  );
  let viceRefuse = false;
  try {
    await db.query(
      "INSERT INTO members(church_id,matricule,full_name,fonction,status) VALUES($1,'VICE-1','Vice Test','Vice-président','actif')",
      [satCellule.j.id],
    );
  } catch (e) {
    viceRefuse = e.detail === "fonction_organisation_invalide";
  }
  check("vice-président satellite refusé base", viceRefuse);

  // Cellule gratuite, plus de 50 membres, aucun plafond.
  await db.query(
    `INSERT INTO members(church_id,matricule,full_name,status)
     SELECT $1,'CELL-'||g,'Membre Cellule '||g,'actif'
       FROM generate_series(1,60) AS g`,
    [celluleId],
  );
  const aboCellule = await appel("GET", "/moi/abonnement", celluleToken);
  check(
    "cellule abonnement gratuit désactivé",
    aboCellule.status === 200 &&
      aboCellule.j.facturation_active === false &&
      aboCellule.j.organisation?.gratuit === true &&
      aboCellule.j.abonnement?.membres_max === null &&
      aboCellule.j.abonnement?.stockage_octets === 0,
    aboCellule.texte,
  );

  const aboAssociation = await appel("GET", "/moi/abonnement", associationToken);
  check(
    "association facturation désactivée sans prix",
    aboAssociation.status === 200 &&
      aboAssociation.j.facturation_active === false &&
      aboAssociation.j.organisation?.forfaits?.length === 0,
    aboAssociation.texte,
  );

  // Mouvement proposition, facturation désactivée partout.
  const aboMouv = await appel("GET", "/moi/abonnement", mouvToken);
  check(
    "mouvement proposition serveur",
    aboMouv.status === 200 &&
      aboMouv.j.facturation_active === false &&
      aboMouv.j.organisation?.forfaits?.length === 5 &&
      aboMouv.j.organisation?.forfaits?.[1]?.prix_annuel_fcfa === 15000 &&
      aboMouv.j.organisation?.stockage_inclus_octets === 0,
    aboMouv.texte,
  );
  const offrir = await appel("POST", "/moi/abonnement/offrir-mere", mouvToken, {
    duree_annees: 1,
    plan_code: "base",
  });
  check(
    "mouvement offrir refusé facturation désactivée",
    offrir.status === 409 &&
      offrir.j.error === "facturation_organisation_desactivee",
    offrir.texte,
  );
  const promo = await appel("POST", "/moi/abonnement/code-promo", mouvToken, {
    code: "NOEL",
    duree_annees: 1,
    plan_code: "base",
  });
  check(
    "mouvement promo refusée facturation désactivée",
    promo.status === 409 &&
      promo.j.error === "facturation_organisation_desactivee",
    promo.texte,
  );

  // Recherche publique, type satellite visible, aucun code fidèle.
  const recherche = await appel(
    "GET",
    "/public/recherche-eglises?q=Satellite%20Alpha",
    null,
  );
  const temples = recherche.j.ministeres?.flatMap((m) => m.temples ?? []) ?? [];
  check(
    "recherche publique type satellite",
    temples.some(
      (t) =>
        t.type_organisation === "mouvement" &&
        t.niveau_organisation === "satellite",
    ) && !recherche.texte.includes(satellite.j.church.code_fidele),
    recherche.texte,
  );
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end();
}

console.log(`organisations chrétiennes, ${ok} OK, ${ko} KO`);
if (ko > 0) process.exit(1);
