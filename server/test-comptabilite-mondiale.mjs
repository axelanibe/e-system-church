// Test comptabilité mondiale partie double, migration 108.
// Pur et statique toujours. Intégration réelle si PostgreSQL local
// répond, base fraîche, schéma, migrations, API, rôles, isolation.
// Aucune donnée réelle, églises Exemple seulement.
// Usage depuis server, après npm run build, node test-comptabilite-mondiale.mjs
import assert from "node:assert/strict";
import { spawn, execFile } from "node:child_process";
import { readFileSync } from "node:fs";
import { setTimeout as sleep } from "node:timers/promises";
import { promisify } from "node:util";

const exec = promisify(execFile);
const mig = readFileSync(
  new URL("../db/migrations/108_comptabilite_mondiale.sql", import.meta.url),
  "utf8",
);
for (const attendu of [
  "compta_comptes", "compta_periodes", "compta_ecritures", "compta_lignes",
  "compta_releves", "compta_releve_lignes", "comptabilite_immuable",
  "periode_cloturee", "ecriture_desequilibree", "compta_seed_plan",
  "compta_reprendre_ancien", "sycebnl", "canada_t3010", "france_comptes",
  "status = 'confirme'", "statut = 'payee'",
]) {
  assert.ok(mig.includes(attendu), `migration contient ${attendu}`);
}
assert.ok(!/tva|taxe.*\d+\s*%/i.test(mig), "aucun taux taxe inventé");

const route = readFileSync(
  new URL("./src/routes/comptabilite_mondiale.ts", import.meta.url),
  "utf8",
);
for (const attendu of [
  "WRITE_FINANCES", "LECTURE_FINANCES", "auditLog",
  "/comptabilite-mondiale/journal", "/comptabilite-mondiale/balance",
  "/comptabilite-mondiale/grand-livre", "/comptabilite-mondiale/rapports",
  "/contrepasser", "/reprise-ancien", "/cloturer", "/rapprocher",
]) {
  assert.ok(route.includes(attendu), `route contient ${attendu}`);
}

const pur = await import("./dist/routes/comptabilite_mondiale.js");
assert.equal(
  pur.validerEquilibre([
    { compte_id: "a", debit: 100, credit: 0 },
    { compte_id: "b", debit: 0, credit: 100 },
  ]),
  null,
);
assert.match(
  pur.validerEquilibre([
    { compte_id: "a", debit: 100, credit: 0 },
    { compte_id: "b", debit: 0, credit: 90 },
  ]),
  /déséquilibrée/,
);
assert.match(
  pur.validerEquilibre([{ compte_id: "a", debit: 100, credit: 0 }]),
  /Deux lignes/,
);
const rapports = pur.calculerRapports([
  { compte_id: "1", code: "1010", libelle: "Caisse", nature: "actif", debit: 150, credit: 30 },
  { compte_id: "2", code: "4000", libelle: "Dîmes", nature: "produit", debit: 0, credit: 150 },
  { compte_id: "3", code: "5000", libelle: "Loyer", nature: "charge", debit: 30, credit: 0 },
]);
assert.equal(rapports.bilan.actif, 120);
assert.equal(rapports.resultat.resultat, 120);
assert.equal(rapports.bilan.equilibre, true);
assert.deepEqual(
  pur.soldesProgressifs([
    { debit: 100, credit: 0 },
    { debit: 0, credit: 30 },
  ]).map((l) => l.solde),
  [100, 70],
);
assert.equal(pur.montantRapprochable(100, 100, 0), true);
assert.equal(pur.montantRapprochable(-100, 0, 100), true);
assert.equal(pur.montantRapprochable(100, 0, 100), false);
console.log("comptabilite mondiale, pur et statique OK");

// Intégration, seulement si PostgreSQL local répond.
const { Client } = await import("pg");
const ADMIN = process.env.COMPTA_TEST_ADMIN_URL
  ?? "postgres://postgres:postgres@127.0.0.1:5432/postgres";
const NOM_DB = "e_system_church_test_compta_mondiale";
const admin = new Client({ connectionString: ADMIN, connectionTimeoutMillis: 1500 });
try {
  await admin.connect();
} catch {
  console.log("PostgreSQL absent, intégration sautée, limite dite.");
  process.exit(0);
}
await admin.query(`DROP DATABASE IF EXISTS ${NOM_DB}`);
await admin.query(`CREATE DATABASE ${NOM_DB}`);
await admin.end();

const port = Number(process.env.PORT ?? 4118);
const base = `http://127.0.0.1:${port}`;
const databaseUrl = ADMIN.replace(/\/postgres$/, `/${NOM_DB}`);
const JWT_SECRET = "secret-test-comptabilite-mondiale";
await exec("node", ["dist/migrate.js"], {
  cwd: new URL(".", import.meta.url).pathname,
  env: { ...process.env, DATABASE_URL: databaseUrl },
});
const api = spawn("node", ["dist/index.js"], {
  cwd: new URL(".", import.meta.url).pathname,
  env: { ...process.env, DATABASE_URL: databaseUrl, PORT: String(port), JWT_SECRET },
  stdio: "pipe",
});
let echecs = 0;
const verifier = (nom, condition, detail = "") => {
  console.log(`  ${condition ? "OK" : "ECHEC"} ${nom} ${condition ? "" : detail}`);
  if (!condition) echecs += 1;
};
try {
  let pret = false;
  for (let i = 0; i < 40 && !pret; i += 1) {
    await sleep(500);
    try { pret = (await fetch(`${base}/sante`)).ok; } catch { pret = false; }
  }
  verifier("API démarrée", pret);
  const db = new Client({ connectionString: databaseUrl });
  await db.connect();
  const argon2 = (await import("argon2")).default;
  const hash = await argon2.hash("MotDePasseTest123!");
  async function egliseExemple(code, modele, pays, devise) {
    const { rows } = await db.query(
      `INSERT INTO churches (code, code_fidele, name, country, pays, modele_financier, devise, status)
       VALUES ($1,$2,$3,$4,$5,$6,$7,'active') RETURNING id`,
      [code, `${code}-F`, `Église Exemple ${code}`, pays, pays, modele, devise],
    );
    return rows[0].id;
  }
  async function utilisateur(email, churchId, role) {
    const { rows } = await db.query(
      `INSERT INTO users (email, password_hash, full_name) VALUES ($1,$2,$3) RETURNING id`,
      [email, hash, "Exemple Test"],
    );
    await db.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1,$2,$3)`,
      [rows[0].id, churchId, role],
    );
    const r = await fetch(`${base}/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "MotDePasseTest123!" }),
    });
    const corps = await r.json();
    return corps.token ?? corps.access_token ?? corps.jwt;
  }
  const egliseA = await egliseExemple("ESC-CM-A", "sycebnl", "CI", "FCFA");
  const egliseB = await egliseExemple("ESC-CM-B", "canada_t3010", "CA", "CAD");
  const tokenTresorier = await utilisateur("tresorier-exemple@test.local", egliseA, "tresorier");
  const tokenMembre = await utilisateur("membre-exemple@test.local", egliseA, "membre");
  const tokenB = await utilisateur("admin-b-exemple@test.local", egliseB, "admin_eglise");
  verifier("jetons obtenus", Boolean(tokenTresorier && tokenMembre && tokenB));
  const appel = async (methode, chemin, token, corps) => {
    const r = await fetch(`${base}${chemin}`, {
      method: methode,
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: corps === undefined ? undefined : JSON.stringify(corps),
    });
    return { statut: r.status, corps: await r.json().catch(() => ({})) };
  };
  verifier("sans jeton refusé", (await appel("GET", "/comptabilite-mondiale/etat", null)).statut === 401);
  verifier("membre refusé lecture", (await appel("GET", "/comptabilite-mondiale/etat", tokenMembre)).statut === 403);

  const plan = await appel("POST", "/comptabilite-mondiale/plan", tokenTresorier, {});
  verifier("plan SYCEBNL installé", plan.statut === 200 && plan.corps.comptes >= 20, JSON.stringify(plan));
  const comptes = (await appel("GET", "/comptabilite-mondiale/comptes", tokenTresorier)).corps.items;
  const parRole = Object.fromEntries(comptes.map((c) => [c.role, c]));
  verifier("comptes caisse et dîmes présents", Boolean(parRole.caisse && parRole.dime));

  // Anciennes données confirmées seulement, reprise idempotente.
  await db.query(
    `INSERT INTO contributions (church_id, type, amount_fcfa, payment_method, status, date_contribution)
     VALUES ($1,'dime',50000,'especes','confirme','2026-11-02'),
            ($1,'offrande',99999,'especes','en_attente','2026-11-02')`,
    [egliseA],
  );
  await db.query(
    `INSERT INTO depenses (church_id, montant_fcfa, motif, statut, date_depense, mode_paiement)
     VALUES ($1,20000,'Loyer Exemple','payee','2026-11-03','virement'),
            ($1,7777,'Soumise Exemple','soumise','2026-11-03','virement')`,
    [egliseA],
  );
  const reprise1 = await appel("POST", "/comptabilite-mondiale/reprise-ancien", tokenTresorier, {});
  verifier("reprise une contribution une dépense",
    reprise1.corps.contributions_reprises === 1 && reprise1.corps.depenses_reprises === 1,
    JSON.stringify(reprise1));
  const reprise2 = await appel("POST", "/comptabilite-mondiale/reprise-ancien", tokenTresorier, {});
  verifier("reprise idempotente zéro doublon",
    reprise2.corps.contributions_reprises === 0 && reprise2.corps.depenses_reprises === 0,
    JSON.stringify(reprise2));

  const desequilibree = await appel("POST", "/comptabilite-mondiale/ecritures", tokenTresorier, {
    date_ecriture: "2026-12-01", libelle: "Déséquilibrée Exemple",
    lignes: [
      { compte_id: parRole.banque.id, debit: 1000, credit: 0 },
      { compte_id: parRole.don.id, debit: 0, credit: 900 },
    ],
  });
  verifier("déséquilibrée refusée", desequilibree.statut === 400);
  const ecriture = await appel("POST", "/comptabilite-mondiale/ecritures", tokenTresorier, {
    date_ecriture: "2026-12-01", libelle: "Don Exemple décembre",
    lignes: [
      { compte_id: parRole.banque.id, debit: 10000, credit: 0 },
      { compte_id: parRole.don.id, debit: 0, credit: 10000 },
    ],
  });
  verifier("écriture équilibrée créée", ecriture.statut === 201, JSON.stringify(ecriture));

  const journalB = await appel("GET", "/comptabilite-mondiale/journal", tokenB);
  verifier("isolation église B journal vide", journalB.corps.items.length === 0);
  const balance = await appel("GET", "/comptabilite-mondiale/balance?annee=2026", tokenTresorier);
  verifier("balance équilibrée", balance.corps.total_debit === balance.corps.total_credit,
    JSON.stringify(balance.corps));
  const rapportsApi = await appel("GET", "/comptabilite-mondiale/rapports?annee=2026", tokenTresorier);
  verifier("bilan équilibré", rapportsApi.corps.bilan.equilibre === true, JSON.stringify(rapportsApi.corps.bilan));
  verifier("résultat 40000", rapportsApi.corps.resultat.resultat === 40000,
    JSON.stringify(rapportsApi.corps.resultat));
  const grandLivre = await appel(
    "GET", `/comptabilite-mondiale/grand-livre?compte_id=${parRole.banque.id}&annee=2026`, tokenTresorier);
  verifier("grand livre banque solde moins 10000",
    grandLivre.corps.items.at(-1)?.solde === -10000, JSON.stringify(grandLivre.corps.items));

  // Rapprochement relevé ligne par ligne.
  const releve = await appel("POST", "/comptabilite-mondiale/releves", tokenTresorier, {
    compte_id: parRole.banque.id, libelle: "Relevé Exemple décembre",
    date_debut: "2026-12-01", date_fin: "2026-12-31",
    solde_initial: -20000, solde_final: -10000,
    lignes: [{ date_ligne: "2026-12-01", libelle: "Don Exemple", montant: 10000 }],
  });
  verifier("relevé créé", releve.statut === 201, JSON.stringify(releve));
  const detail = await appel("GET", `/comptabilite-mondiale/releves/${releve.corps.id}`, tokenTresorier);
  const suggestion = detail.corps.items[0]?.suggestions[0];
  verifier("suggestion rapprochement trouvée", Boolean(suggestion), JSON.stringify(detail.corps));
  const rapproche = await appel(
    "POST", `/comptabilite-mondiale/releve-lignes/${detail.corps.items[0].id}/rapprocher`,
    tokenTresorier, { ligne_id: suggestion.ligne_id });
  verifier("ligne rapprochée", rapproche.corps.statut === "rapprochee", JSON.stringify(rapproche));
  const doublon = await appel(
    "POST", `/comptabilite-mondiale/releve-lignes/${detail.corps.items[0].id}/rapprocher`,
    tokenTresorier, { ligne_id: suggestion.ligne_id });
  verifier("doublon rapprochement refusé", doublon.statut === 409);

  // Contrepassation, puis doublon refusé.
  const contre = await appel(
    "POST", `/comptabilite-mondiale/ecritures/${ecriture.corps.id}/contrepasser`,
    tokenTresorier, { date_ecriture: "2026-12-02" });
  verifier("contrepassation créée", contre.statut === 201, JSON.stringify(contre));
  const contre2 = await appel(
    "POST", `/comptabilite-mondiale/ecritures/${ecriture.corps.id}/contrepasser`,
    tokenTresorier, { date_ecriture: "2026-12-03" });
  verifier("deuxième contrepassation refusée", contre2.statut === 409);

  // Immuabilité directe en base.
  let immuable = false;
  try {
    await db.query(`UPDATE compta_ecritures SET libelle = 'Modifié' WHERE id = $1`, [ecriture.corps.id]);
  } catch { immuable = true; }
  verifier("écriture immuable en base", immuable);

  // Clôture novembre, écriture novembre ensuite refusée.
  const periodes = (await appel("GET", "/comptabilite-mondiale/periodes", tokenTresorier)).corps.items;
  const novembre = periodes.find((p) => p.annee === 2026 && p.mois === 11);
  const cloture = await appel(
    "POST", `/comptabilite-mondiale/periodes/${novembre.id}/cloturer`,
    tokenTresorier, { confirmation: true });
  verifier("période novembre clôturée", cloture.corps.statut === "cloturee", JSON.stringify(cloture));
  const tardive = await appel("POST", "/comptabilite-mondiale/ecritures", tokenTresorier, {
    date_ecriture: "2026-11-15", libelle: "Tardive Exemple",
    lignes: [
      { compte_id: parRole.caisse.id, debit: 100, credit: 0 },
      { compte_id: parRole.don.id, debit: 0, credit: 100 },
    ],
  });
  verifier("écriture période clôturée refusée 409", tardive.statut === 409, JSON.stringify(tardive));

  const { rows: audits } = await db.query(
    `SELECT count(*)::int AS n FROM audit_logs
      WHERE church_id = $1 AND action LIKE 'comptabilite.%'`, [egliseA]);
  verifier("audit comptabilité présent", audits[0].n >= 6, JSON.stringify(audits));
  await db.end();
} finally {
  api.kill("SIGTERM");
  const admin2 = new Client({ connectionString: ADMIN });
  await admin2.connect();
  await admin2.query(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  await admin2.end();
}
if (echecs > 0) {
  console.error(`test-comptabilite-mondiale, ${echecs} échec(s)`);
  process.exit(1);
}
console.log("test-comptabilite-mondiale : OK");
