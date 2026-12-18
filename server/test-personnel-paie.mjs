/* Test local personnel et paie — base PostgreSQL de test seulement.
 * Usage : DATABASE_URL=postgres://... node test-personnel-paie.mjs
 * Base vide ; schéma + migrations appliqués, API démarrée port 3123.
 * Vérifie accès salaires, aucun taux inventé, écriture Finances
 * unique, caisse unique, isolation église, congés, déclarations.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3123";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0, ko = 0;
function check(nom, cond, extra = "") {
  if (cond) { ok++; console.log(`  OK  ${nom}`); }
  else { ko++; console.log(`  KO  ${nom} ${extra}`); }
}

const db = new Client({ connectionString: DB });
await db.connect();
await db.query(readFileSync("../db/schema.sql", "utf8"));
for (const f of readdirSync("../db/migrations").sort()) {
  if (!f.endsWith(".sql")) continue;
  await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
// Migration 090 rejouée : idempotente.
await db.query(readFileSync("../db/migrations/090_personnel_paie.sql", "utf8"));
check("migration 090 idempotente", true);

const hash = await argon2.hash("Test1234!");
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const churchA = (await q(
  `INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-PP-A','ESC-F-PPA','Église Test PP A','active') RETURNING id`,
))[0].id;
const churchB = (await q(
  `INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-TEST-PP-B','ESC-F-PPB','Église Test PP B','active') RETURNING id`,
))[0].id;
async function user(email, church, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, email],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, church, role]);
  return u;
}
await user("admin-a@pp.ci", churchA, "admin_eglise");
await user("tresorier-a@pp.ci", churchA, "tresorier");
await user("super-a@pp.ci", churchA, "super_admin");
await user("culte-a@pp.ci", churchA, "responsable_culte");
await user("membre-a@pp.ci", churchA, "membre");
await user("admin-b@pp.ci", churchB, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3123", DATABASE_URL: DB, JWT_SECRET: "test-secret-personnel-paie-32-caracteres" },
  stdio: "ignore", detached: true,
});
try {
  for (let i = 0; i < 40; i++) {
    try { const r = await fetch(`${BASE}/sante`); if (r.ok) break; } catch {}
    await sleep(500);
  }
  async function login(email, extra = {}) {
    const r = await fetch(`${BASE}/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "Test1234!", ...extra }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
    return j.token;
  }
  const tokAdmin = await login("admin-a@pp.ci");
  const tokTresorier = await login("tresorier-a@pp.ci");
  const tokSuper = await login("super-a@pp.ci", { plateforme: true, church_id: churchA });
  const tokCulte = await login("culte-a@pp.ci");
  const tokMembre = await login("membre-a@pp.ci");
  const tokB = await login("admin-b@pp.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const call = async (method, path, t, body) => {
    const r = await fetch(`${BASE}${path}`, {
      method, headers: H(t), body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: r.status, json: await r.json().catch(() => ({})) };
  };

  // Accès salaires : admin, super_admin, tresorier seulement.
  for (const [nom, tok, attendu] of [
    ["admin", tokAdmin, 200], ["tresorier", tokTresorier, 200],
    ["super_admin", tokSuper, 200], ["responsable_culte", tokCulte, 403],
    ["membre", tokMembre, 403],
  ]) {
    const r = await call("GET", "/personnel-paie/personnel", tok);
    check(`accès personnel ${nom} ${attendu}`, r.status === attendu, `reçu ${r.status}`);
  }
  const accesCulte = await call("GET", "/personnel-paie/acces", tokCulte);
  check("accès refusé responsable culte", accesCulte.status === 403);

  // Création des quatre types, montants saisis.
  const pasteur = await call("POST", "/personnel-paie/personnel", tokAdmin, {
    nom: "Pasteur Test", type: "pasteur", fonction: "Pasteur principal",
    contrat_type: "Contrat pastoral", contrat_statut: "signe",
    contrat_debut: "2025-01-01", mode_paiement: "virement",
    base_fcfa: 650000, avantages_fcfa: 150000, retenues_fcfa: 45000,
    avantages: ["Logement", "Transport"], conges_restants: 18,
    documents: [{ titre: "Contrat signé", statut: "Reçu", recu: true }],
  });
  check("pasteur créé", pasteur.status === 201, JSON.stringify(pasteur.json));
  check("net pasteur calculé des saisies", pasteur.json.personne?.net_fcfa === 755000);
  const secretaire = await call("POST", "/personnel-paie/personnel", tokTresorier, {
    nom: "Secrétaire Test", type: "employe", fonction: "Secrétaire",
    mode_paiement: "wave", base_fcfa: 250000, avantages_fcfa: 25000,
    retenues_fcfa: 18000, conges_restants: 12,
  });
  check("employée créée par trésorier", secretaire.status === 201);
  const benevoleSalaire = await call("POST", "/personnel-paie/personnel", tokAdmin, {
    nom: "Bénévole Test", type: "benevole", fonction: "Accueil", base_fcfa: 50000,
  });
  check("bénévole avec salaire refusé", benevoleSalaire.status === 400);
  const benevole = await call("POST", "/personnel-paie/personnel", tokAdmin, {
    nom: "Bénévole Test", type: "benevole", fonction: "Accueil",
    mode_paiement: "especes", avantages_fcfa: 20000,
  });
  check("bénévole frais seuls", benevole.status === 201 && benevole.json.personne.net_fcfa === 20000);
  const retenuesTrop = await call("POST", "/personnel-paie/personnel", tokAdmin, {
    nom: "Trop Test", type: "employe", base_fcfa: 100000, retenues_fcfa: 150000,
  });
  check("retenues supérieures au brut refusées", retenuesTrop.status === 400);

  // Isolation église.
  const ficheB = await call("GET", `/personnel-paie/personnel/${pasteur.json.personne.id}`, tokB);
  check("fiche autre église invisible", ficheB.status === 404);
  const listeB = await call("GET", "/personnel-paie/personnel", tokB);
  check("liste autre église vide", listeB.json.personnel?.length === 0);

  // Congés : demande, validation admin, solde déduit. Trésorier ne décide pas.
  const conge = await call("POST", `/personnel-paie/personnel/${secretaire.json.personne.id}/conges`, tokTresorier, {
    debut: "2027-01-04", fin: "2027-01-08", motif: "Repos",
  });
  check("congé demandé", conge.status === 201, JSON.stringify(conge.json));
  const decisionTresorier = await call("PATCH", `/personnel-paie/conges/${conge.json.conge.id}`, tokTresorier, { statut: "valide" });
  check("décision congé trésorier refusée", decisionTresorier.status === 403);
  const decisionAdmin = await call("PATCH", `/personnel-paie/conges/${conge.json.conge.id}`, tokAdmin, { statut: "valide" });
  check("congé validé admin", decisionAdmin.status === 200);
  const ficheSec = await call("GET", `/personnel-paie/personnel/${secretaire.json.personne.id}`, tokAdmin);
  check("solde congés déduit de 5 jours", ficheSec.json.personne.conges_restants === 7,
    `reçu ${ficheSec.json.personne.conges_restants}`);
  const congeBenevole = await call("POST", `/personnel-paie/personnel/${benevole.json.personne.id}/conges`, tokAdmin, {
    debut: "2027-02-01", fin: "2027-02-02",
  });
  check("congé bénévole non applicable", congeBenevole.status === 400);

  // Paie du mois : préparation, ajustement, validation.
  const paie = await call("POST", "/personnel-paie/paies", tokTresorier, { annee: 2026, mois: 12 });
  check("paie préparée", paie.status === 200 && paie.json.paie.lignes.length === 3,
    JSON.stringify(paie.json).slice(0, 300));
  const paieId = paie.json.paie.id;
  check("totaux paie", paie.json.paie.totaux.cout_total_fcfa === 1095000 &&
    paie.json.paie.totaux.net_total_fcfa === 1032000 &&
    paie.json.paie.totaux.retenues_fcfa === 63000,
    JSON.stringify(paie.json.paie.totaux));
  const paieBis = await call("POST", "/personnel-paie/paies", tokTresorier, { annee: 2026, mois: 12 });
  check("préparation idempotente même paie", paieBis.json.paie.id === paieId &&
    paieBis.json.paie.lignes.length === 3);
  const ligneSec = paie.json.paie.lignes.find((l) => l.nom === "Secrétaire Test");
  const ajustement = await call("PATCH", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}`, tokTresorier, {
    retenues_fcfa: 20000,
  });
  check("ligne ajustée par trésorier", ajustement.status === 200 &&
    ajustement.json.ligne.net_fcfa === 255000, JSON.stringify(ajustement));
  const payerAvant = await call("POST", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}/payer`, tokTresorier, { paye: true });
  check("paiement avant validation refusé", payerAvant.status === 409);
  const validerTresorier = await call("POST", `/personnel-paie/paies/${paieId}/valider`, tokTresorier, {});
  check("validation trésorier refusée", validerTresorier.status === 403);
  const validee = await call("POST", `/personnel-paie/paies/${paieId}/valider`, tokAdmin, { date_paie: "2026-12-31" });
  check("paie validée admin", validee.status === 200 && validee.json.paie.statut === "validee",
    JSON.stringify(validee.json).slice(0, 300));
  check("écriture Finances unique créée", !!validee.json.paie.ecriture_finances &&
    validee.json.paie.ecriture_finances.montant_fcfa === 1095000 &&
    validee.json.paie.ecriture_finances.reference === "PAIE-2026-12" &&
    validee.json.paie.ecriture_finances.poste === "Personnel et paie");
  const depenses = await q(`SELECT count(*)::int AS n FROM depenses WHERE church_id = $1`, [churchA]);
  check("une seule dépense en base", depenses[0].n === 1, `reçu ${depenses[0].n}`);
  const revalider = await call("POST", `/personnel-paie/paies/${paieId}/valider`, tokAdmin, {});
  check("revalidation refusée", revalider.status === 409);
  const ajusterValidee = await call("PATCH", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}`, tokAdmin, { base_fcfa: 1 });
  check("lignes figées après validation", ajusterValidee.status === 409);

  // Bulletin.
  const bulletin = await call("GET", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}/bulletin`, tokTresorier);
  check("bulletin généré", bulletin.status === 200 && bulletin.json.texte.includes("255 000 FCFA"),
    bulletin.json.texte);
  const bulletinMembre = await call("GET", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}/bulletin`, tokMembre);
  check("bulletin refusé membre", bulletinMembre.status === 403);

  // Paiements : caisse écrite une seule fois au dernier paiement.
  for (const ligne of validee.json.paie.lignes) {
    const r = await call("POST", `/personnel-paie/paies/${paieId}/lignes/${ligne.id}/payer`, tokTresorier, { paye: true });
    check(`ligne payée ${ligne.nom}`, r.status === 200);
  }
  const finale = await call("GET", `/personnel-paie/paies/${paieId}`, tokAdmin);
  check("écriture payée après tout paiement", finale.json.paie.ecriture_finances.statut === "payee");
  const caisse = await q(
    `SELECT count(*)::int AS n, coalesce(sum(montant_fcfa),0)::int AS total
       FROM caisse_mouvements WHERE church_id = $1 AND source = 'depense'`, [churchA]);
  check("caisse écrite une seule fois", caisse[0].n === 1 && caisse[0].total === 1095000,
    JSON.stringify(caisse[0]));
  const rouvrir = await call("POST", `/personnel-paie/paies/${paieId}/lignes/${ligneSec.id}/payer`, tokAdmin, { paye: false });
  check("réouverture après caisse refusée", rouvrir.status === 409);

  // Déclarations et règles du pays, aucun taux prérempli.
  const regles0 = await call("GET", "/personnel-paie/regles", tokAdmin);
  check("règles sans taux ni organisme inventés",
    regles0.json.regles.organisme_social === "" && regles0.json.regles.impot_libelle === "");
  const regles = await call("PUT", "/personnel-paie/regles", tokAdmin, {
    pays: "Côte d’Ivoire", devise: "FCFA",
    organisme_social: "Organisme saisi par l’église",
    impot_libelle: "Impôt saisi par l’église",
    comptable_email: "comptable@exemple.ci", notes: "",
  });
  check("règles du pays enregistrées", regles.status === 200);
  const decl = await call("POST", "/personnel-paie/declarations", tokTresorier, {
    type: "cotisations", titre: "Cotisations décembre", periode: "décembre 2026",
    echeance: "2027-01-15", organisme: "Organisme saisi par l’église",
  });
  check("déclaration créée à faire", decl.status === 201 && decl.json.declaration.statut === "a_faire");
  const declFaite = await call("PATCH", `/personnel-paie/declarations/${decl.json.declaration.id}`, tokTresorier, { statut: "fait" });
  check("déclaration marquée faite", declFaite.status === 200 && !!declFaite.json.declaration.fait_le);
  const rapport = await call("GET", "/personnel-paie/rapport-annuel?annee=2026", tokAdmin);
  check("rapport annuel totaux validés", rapport.json.rapport.totaux.net_fcfa === 1030000,
    JSON.stringify(rapport.json.rapport.totaux));
  const comptable = await call("POST", "/personnel-paie/comptable/envoyer", tokAdmin, { annee: 2026 });
  check("dossier comptable prêt sans envoi forcé",
    comptable.status === 200 && comptable.json.dossier.includes("Aucun taux calculé"));

  // Accès et historique.
  const acces = await call("GET", "/personnel-paie/acces", tokAdmin);
  check("accès liste trois rôles autorisés", acces.json.roles_autorises.length === 3 &&
    acces.json.personnes.length === 3, JSON.stringify(acces.json.personnes));
  check("historique consultations gardé", acces.json.historique.length > 5);
  const resume = await call("GET", "/personnel-paie/resume", tokTresorier);
  check("résumé chiffres", resume.json.personnes === 3 && resume.json.net_mensuel_fcfa === 1032000,
    JSON.stringify(resume.json));
} finally {
  try { process.kill(-server.pid); } catch {}
  await db.end();
}
console.log(`\nPersonnel paie : ${ok} OK, ${ko} KO`);
process.exit(ko ? 1 : 0);
