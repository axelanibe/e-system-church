// Test pays de facturation, migration 076 et PATCH
// /identite/pays-facturation : admin mère seulement, confirmation et
// date d'effet obligatoires, devise et modèle déduits serveur,
// annexe refusée et suit sa mère, anciennes factures intactes,
// historique immuable et audit. Base fraîche créée puis vidée par le
// test, schéma et migrations par le vrai moteur, API démarrée.
// Usage : node server/test-pays-facturation.mjs
// Variables : DATABASE_URL, PORT (défaut 4116). PostgreSQL requis.
// Build requis avant lancement, comme test-pays-ip.mjs.

import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { execFile } from "node:child_process";
import { readFileSync } from "node:fs";
import { setTimeout as sleep } from "node:timers/promises";
import { promisify } from "node:util";
import argon2 from "argon2";
import { Client } from "pg";
import {
  dateEffetValide,
  deduirePaysFacturation,
} from "./dist/pays_facturation.js";

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4116);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  "postgres://postgres:postgres@127.0.0.1:5432/e_system_church_test_pays_facturation";
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, "");
const JWT_SECRET = "secret-test-pays-facturation-0123456789abcdef";
const PAYMENT_SECRETS_KEY =
  "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
const MIGRATION_076 = readFileSync(
  new URL("../db/migrations/076_pays_facturation.sql", import.meta.url),
  "utf8",
);

// Déduction serveur, unitaire.
assert.deepEqual(deduirePaysFacturation("ci"), {
  pays_facturation_iso: "CI",
  devise: "FCFA",
  modele_financier: "sycebnl",
});
assert.equal(deduirePaysFacturation("CA")?.devise, "CAD");
assert.equal(deduirePaysFacturation("CA")?.modele_financier, "canada_t3010");
assert.equal(deduirePaysFacturation("FR")?.modele_financier, "france_comptes");
assert.equal(deduirePaysFacturation("GB")?.devise, "GBP");
assert.equal(deduirePaysFacturation("US")?.modele_financier, "etats_unis_eglise");
for (const [iso, modele] of Object.entries({
  BE: "belgique_ipm", DE: "allemagne_kst1_gem", ES: "espagne_modelo_200",
  IT: "italie_redditi_enc", NL: "pays_bas_anbi_eglise",
  MX: "mexique_declaration_annuelle", BR: "bresil_ecf_sped",
  AR: "argentine_ganancias", CL: "chili_formulario_22_1945",
  CO: "colombie_formulario_110", KR: "coree_publication_reglement",
  JP: "japon_personne_morale_religieuse", AU: "australie_acnc_ais",
  NZ: "nouvelle_zelande_annual_return",
})) assert.equal(deduirePaysFacturation(iso)?.modele_financier, modele);
assert.equal(deduirePaysFacturation("ZZ"), null);
assert.equal(deduirePaysFacturation("Canada"), null);
assert.equal(dateEffetValide("2020-01-01"), null);
assert.equal(dateEffetValide("2999-02-30"), null);
assert.equal(dateEffetValide("2999-01-01"), "2999-01-01");

let echecs = 0;
function verifier(nom, condition, detail = "") {
  if (condition) console.log(`  OK ${nom}`);
  else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

async function appel(methode, chemin, jeton, corps) {
  const reponse = await fetch(`${BASE}${chemin}`, {
    method: methode,
    headers: {
      "content-type": "application/json",
      ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
    },
    body: corps === undefined ? undefined : JSON.stringify(corps),
  });
  const texte = await reponse.text();
  let json = null;
  try {
    json = JSON.parse(texte);
  } catch {
    json = null;
  }
  return { statut: reponse.status, json, texte };
}

async function main() {
  const nomBase = `"${DB_NAME.replace(/"/g, '""')}"`;
  const admin = new Client({
    connectionString: DATABASE_URL.replace(/\/[^/]*$/, "/postgres"),
  });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${nomBase}`);
  await admin.query(`CREATE DATABASE ${nomBase}`);
  await admin.end();

  await exec("node", ["dist/migrate.js"], {
    cwd: "server",
    env: { ...process.env, DATABASE_URL, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });

  const direct = new Client({ connectionString: DATABASE_URL });
  await direct.connect();

  const eglise = async (code, nom, parent, pays, devise, modele) =>
    (
      await direct.query(
        `INSERT INTO churches (code, code_fidele, name, parent_church_id,
             city, country, pays, status, devise, modele_financier)
         VALUES ($1, $2, $3, $4, 'Ville', 'Côte d’Ivoire', $5, 'active', $6, $7)
         RETURNING id`,
        [code, `${code}-F`, nom, parent, pays, devise, modele],
      )
    ).rows[0].id;
  const mereId = await eglise("ESC-MERE76", "Mère 76", null, "CI", "FCFA", "sycebnl");
  const annexeId = await eglise("ESC-ANNX76", "Annexe 76", mereId, "CA", "CAD", "canada_t3010");

  // Reprise migration 076 sur données existantes, puis idempotence.
  await direct.query(MIGRATION_076);
  await direct.query(MIGRATION_076);
  const reprise = (
    await direct.query(
      `SELECT pays_facturation_iso, pays_facturation_date_effet
         FROM churches WHERE id = $1`,
      [mereId],
    )
  ).rows[0];
  verifier(
    "migration 076 : reprise depuis churches.pays, date effet NULL",
    reprise?.pays_facturation_iso === "CI" &&
      reprise?.pays_facturation_date_effet === null,
    JSON.stringify(reprise),
  );
  const migration = await direct.query(
    `SELECT 1 FROM schema_migrations WHERE name = '076_pays_facturation'`,
  );
  verifier("migration 076 enregistrée", migration.rowCount === 1);

  // Ancienne facture figée, jamais touchée par le changement.
  const factureId = (
    await direct.query(
      `INSERT INTO factures_abonnement
         (church_id, numero, montant_fcfa, duree_annees, statut,
          devise, montant_devise, taux_change)
       VALUES ($1, 'FAC-76-ANCIENNE', 200000, 1, 'payee', 'FCFA', 200000, 1)
       RETURNING id`,
      [mereId],
    )
  ).rows[0].id;

  const hash = await argon2.hash("MotDePasse123!");
  const creerCompte = async (email, churchId, role) => {
    const u = (
      await direct.query(
        `INSERT INTO users (email, password_hash, full_name)
         VALUES ($1, $2, $3) RETURNING id`,
        [email, hash, email],
      )
    ).rows[0].id;
    await direct.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
      [u, churchId, role],
    );
    return u;
  };
  const adminMereId = await creerCompte("admin-mere76@example.com", mereId, "admin_eglise");
  await creerCompte("admin-annexe76@example.com", annexeId, "admin_eglise");
  await creerCompte("tresorier-mere76@example.com", mereId, "tresorier");

  const api = spawn("node", ["dist/index.js"], {
    cwd: "server",
    env: { ...process.env, DATABASE_URL, PORT: String(PORT), JWT_SECRET, PAYMENT_SECRETS_KEY },
    stdio: "pipe",
  });
  try {
    let pret = false;
    for (let i = 0; i < 30 && !pret; i += 1) {
      await sleep(500);
      try {
        pret = (await fetch(`${BASE}/sante`)).ok;
      } catch {
        pret = false;
      }
    }
    verifier("API démarrée (/sante)", pret);
    if (!pret) return;

    const login = async (email) => {
      const r = await appel("POST", "/auth/login", null, {
        email,
        password: "MotDePasse123!",
      });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    };
    const tokMere = await login("admin-mere76@example.com");
    const tokAnnexe = await login("admin-annexe76@example.com");
    const tokTresorier = await login("tresorier-mere76@example.com");

    const demain = new Date(Date.now() + 86400000).toISOString().slice(0, 10);

    const getMere = await appel("GET", "/identite", tokMere);
    verifier(
      "GET identité mère : pays facturation exposé, source propre",
      getMere.statut === 200 &&
        getMere.json?.pays_facturation_iso === "CI" &&
        getMere.json?.pays_facturation_date_effet === null &&
        getMere.json?.devise_facturation === "FCFA" &&
        getMere.json?.modele_financier === "sycebnl" &&
        getMere.json?.pays_facturation_source === "propre",
      getMere.texte.slice(0, 300),
    );
    const getAnnexe = await appel("GET", "/identite", tokAnnexe);
    verifier(
      "GET identité annexe : pays propre, mère non révélée",
      getAnnexe.statut === 200 &&
        getAnnexe.json?.pays_facturation_iso === "CA" &&
        getAnnexe.json?.devise_facturation === "CAD" &&
        getAnnexe.json?.modele_financier === "canada_t3010" &&
        getAnnexe.json?.mere === null &&
        getAnnexe.json?.pays_facturation_source === "propre",
      getAnnexe.texte.slice(0, 300),
    );

    const patchAnnexe = await appel("PATCH", "/identite/pays-facturation", tokAnnexe, {
      pays_facturation_iso: "FR",
      date_effet: demain,
      confirmation: true,
    });
    verifier(
      "PATCH annexe autonome : 200 pays propre",
      patchAnnexe.statut === 200 && patchAnnexe.json?.pays_facturation_iso === "FR",
      patchAnnexe.texte,
    );
    const patchTresorier = await appel("PATCH", "/identite/pays-facturation", tokTresorier, {
      pays_facturation_iso: "CA",
      date_effet: demain,
      confirmation: true,
    });
    verifier("PATCH trésorier : 403 admin seulement", patchTresorier.statut === 403, patchTresorier.texte);
    const sansConfirmation = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "CA",
      date_effet: demain,
    });
    verifier(
      "PATCH sans confirmation : 400",
      sansConfirmation.statut === 400 &&
        sansConfirmation.json?.error === "confirmation_requise",
      sansConfirmation.texte,
    );
    const datePassee = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "CA",
      date_effet: "2020-01-01",
      confirmation: true,
    });
    verifier("PATCH date passée : 400", datePassee.statut === 400, datePassee.texte);
    const paysInconnu = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "ZZ",
      date_effet: demain,
      confirmation: true,
    });
    verifier("PATCH pays non pris en charge : 400", paysInconnu.statut === 400, paysInconnu.texte);
    const deviseClient = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "CA",
      date_effet: demain,
      confirmation: true,
      devise: "USD",
    });
    verifier(
      "PATCH devise envoyée par le client : 400, déduction serveur seule",
      deviseClient.statut === 400,
      deviseClient.texte,
    );

    const patch = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "ca",
      date_effet: demain,
      confirmation: true,
    });
    verifier(
      "PATCH mère CI vers CA : devise CAD et modèle Canada déduits",
      patch.statut === 200 &&
        patch.json?.pays_facturation_iso === "CA" &&
        patch.json?.pays_facturation_date_effet === demain &&
        patch.json?.devise_facturation === "CAD" &&
        patch.json?.devise === "CAD" &&
        patch.json?.modele_financier === "canada_t3010" &&
        typeof patch.json?.historique_id === "string",
      patch.texte.slice(0, 400),
    );
    const getAnnexeApres = await appel("GET", "/identite", tokAnnexe);
    verifier(
      "GET annexe après changement mère : FR propre inchangé",
      getAnnexeApres.json?.pays_facturation_iso === "FR" &&
        getAnnexeApres.json?.devise_facturation === "EUR" &&
        getAnnexeApres.json?.pays_facturation_date_effet === demain &&
        getAnnexeApres.json?.modele_financier === "france_comptes",
      getAnnexeApres.texte.slice(0, 300),
    );

    const mereApres = (
      await direct.query(
        `SELECT pays, country, devise, modele_financier FROM churches WHERE id = $1`,
        [mereId],
      )
    ).rows[0];
    verifier(
      "pays du temple inchangé, devise et modèle mère mis à jour",
      mereApres?.pays === "CI" &&
        mereApres?.country === "Côte d’Ivoire" &&
        mereApres?.devise === "CAD" &&
        mereApres?.modele_financier === "canada_t3010",
      JSON.stringify(mereApres),
    );
    const parametres = (
      await direct.query(
        `SELECT devise FROM eglise_parametres WHERE church_id = $1`,
        [mereId],
      )
    ).rows[0];
    verifier("eglise_parametres.devise synchronisée CAD", parametres?.devise === "CAD");

    const historique = (
      await direct.query(
        `SELECT ancien_pays_facturation_iso, nouveau_pays_facturation_iso,
                ancienne_devise, nouvelle_devise, ancien_modele_financier,
                nouveau_modele_financier, date_effet::text AS date_effet,
                auteur_user_id
           FROM historique_pays_facturation WHERE church_id = $1`,
        [mereId],
      )
    ).rows;
    verifier(
      "historique : une ligne, ancien nouveau, auteur, date effet",
      historique.length === 1 &&
        historique[0].ancien_pays_facturation_iso === "CI" &&
        historique[0].nouveau_pays_facturation_iso === "CA" &&
        historique[0].ancienne_devise === "FCFA" &&
        historique[0].nouvelle_devise === "CAD" &&
        historique[0].ancien_modele_financier === "sycebnl" &&
        historique[0].nouveau_modele_financier === "canada_t3010" &&
        historique[0].date_effet === demain &&
        historique[0].auteur_user_id === adminMereId,
      JSON.stringify(historique),
    );
    const audit = (
      await direct.query(
        `SELECT details FROM audit_logs
          WHERE church_id = $1 AND action = 'identite.pays_facturation.modifie'`,
        [mereId],
      )
    ).rows;
    verifier(
      "audit : une ligne, ancien nouveau et date effet",
      audit.length === 1 &&
        audit[0].details?.ancien_pays_facturation_iso === "CI" &&
        audit[0].details?.nouveau_pays_facturation_iso === "CA" &&
        audit[0].details?.date_effet === demain,
      JSON.stringify(audit),
    );
    const facture = (
      await direct.query(
        `SELECT devise, montant_devise, montant_fcfa, statut
           FROM factures_abonnement WHERE id = $1`,
        [factureId],
      )
    ).rows[0];
    verifier(
      "ancienne facture intacte, devise et montants figés",
      facture?.devise === "FCFA" &&
        Number(facture?.montant_devise) === 200000 &&
        facture?.montant_fcfa === 200000 &&
        facture?.statut === "payee",
      JSON.stringify(facture),
    );

    let majRefusee = false;
    try {
      await direct.query(
        `UPDATE historique_pays_facturation SET nouvelle_devise = 'USD'
          WHERE church_id = $1`,
        [mereId],
      );
    } catch {
      majRefusee = true;
    }
    verifier("historique immuable, UPDATE refusé", majRefusee);

    const memePays = await appel("PATCH", "/identite/pays-facturation", tokMere, {
      pays_facturation_iso: "CA",
      date_effet: demain,
      confirmation: true,
    });
    verifier(
      "PATCH même pays : 400 aucun changement, historique inchangé",
      memePays.statut === 400 &&
        (await direct.query(
          `SELECT count(*)::int AS n FROM historique_pays_facturation WHERE church_id = $1`,
          [mereId],
        )).rows[0].n === 1,
      memePays.texte,
    );
  } finally {
    api.kill();
    await direct.end();
  }

  if (echecs > 0) {
    console.log(`ECHEC pays facturation, ${echecs} vérifications`);
    process.exit(1);
  }
  console.log("OK pays facturation, migration 076, annexe suit mère, factures intactes");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
