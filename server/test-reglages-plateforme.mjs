// Test sans base des Réglages Plateforme (migration 068) :
// lireReglages avec une fausse base, repli sur les valeurs par
// défaut si la table ou la ligne manque, erreur 42P01 rattrapée,
// autre erreur relancée, aucune écriture en lecture, tarifs par
// durée. Les routes et les droits se vérifient en intégration.
//
// Usage : `npm run build` puis `node test-reglages-plateforme.mjs`
// depuis server/. Aucune base PostgreSQL requise.

let echecs = 0;
function verifier(nom, condition, detail = "") {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

let moduleReglages;
try {
  moduleReglages = await import("./dist/reglages_plateforme.js");
} catch {
  console.log("ECHEC dist/reglages_plateforme.js absent, lancer npm run build");
  process.exit(1);
}
const { lireReglages, tarifsDepuisReglages, REGLAGES_PLATEFORME_DEFAUTS } =
  moduleReglages;

// Fausse base : répond selon le scénario, garde les requêtes reçues.
function fausseBase({ tableExiste = true, ligne = null, erreurLecture = null }) {
  const requetes = [];
  return {
    requetes,
    async query(sql) {
      requetes.push(sql);
      if (sql.includes("to_regclass")) {
        return { rows: [{ existe: tableExiste }] };
      }
      if (erreurLecture) throw erreurLecture;
      return { rows: ligne ? [ligne] : [] };
    },
  };
}

const DEFAUTS = {
  offre_1_an_fcfa: 200000,
  offre_3_ans_fcfa: 540000,
  offre_10_ans_fcfa: 1600000,
  essai_jours: 30,
  grace_jours: 30,
  updated_at: null,
  updated_by: null,
};

verifier(
  "défauts 200000/540000/1600000/30/30",
  JSON.stringify(REGLAGES_PLATEFORME_DEFAUTS) === JSON.stringify(DEFAUTS),
  JSON.stringify(REGLAGES_PLATEFORME_DEFAUTS),
);

// Table absente, migration pas encore appliquée : repli défauts.
{
  const db = fausseBase({ tableExiste: false });
  const reglages = await lireReglages(db);
  verifier(
    "table absente, repli défauts",
    JSON.stringify(reglages) === JSON.stringify(DEFAUTS),
    JSON.stringify(reglages),
  );
  verifier(
    "table absente, une seule requête",
    db.requetes.length === 1,
    `${db.requetes.length} requêtes`,
  );
}

// Table présente, ligne absente : repli défauts.
{
  const db = fausseBase({ ligne: null });
  const reglages = await lireReglages(db);
  verifier(
    "ligne absente, repli défauts",
    JSON.stringify(reglages) === JSON.stringify(DEFAUTS),
    JSON.stringify(reglages),
  );
}

// Ligne présente : valeurs réelles, nombres, aucune écriture.
{
  const ligne = {
    offre_1_an_fcfa: 250000,
    offre_3_ans_fcfa: 675000,
    offre_10_ans_fcfa: 2000000,
    essai_jours: 14,
    grace_jours: 7,
    updated_at: "2026-12-14T00:00:00.000Z",
    updated_by: "00000000-0000-0000-0000-000000000001",
  };
  const db = fausseBase({ ligne });
  const reglages = await lireReglages(db);
  verifier(
    "ligne présente, valeurs réelles",
    JSON.stringify(reglages) === JSON.stringify(ligne),
    JSON.stringify(reglages),
  );
  verifier(
    "lecture seule, requêtes SELECT seulement",
    db.requetes.every((sql) => /^\s*SELECT/i.test(sql)),
    db.requetes.join(" | "),
  );
  const tarifs = tarifsDepuisReglages(reglages);
  verifier(
    "tarifs par durée 1/3/10",
    tarifs[1] === 250000 && tarifs[3] === 675000 && tarifs[10] === 2000000,
    JSON.stringify(tarifs),
  );
}

// Erreur 42P01 à la lecture : repli défauts.
{
  const erreur = new Error("relation absente");
  erreur.code = "42P01";
  const db = fausseBase({ erreurLecture: erreur });
  const reglages = await lireReglages(db);
  verifier(
    "erreur 42P01, repli défauts",
    JSON.stringify(reglages) === JSON.stringify(DEFAUTS),
    JSON.stringify(reglages),
  );
}

// Autre erreur : relancée, aucun repli silencieux.
{
  const erreur = new Error("connexion perdue");
  erreur.code = "08006";
  const db = fausseBase({ erreurLecture: erreur });
  let relancee = false;
  try {
    await lireReglages(db);
  } catch (e) {
    relancee = e === erreur;
  }
  verifier("autre erreur relancée", relancee);
}

if (echecs > 0) {
  console.log(`${echecs} échec(s)`);
  process.exit(1);
}
console.log("Tous les tests réglages Plateforme passent.");
