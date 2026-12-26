// Test d'intégration de la tranche T4 (maquette admin ESC) — Qualité
// et bascule (migration 047).
//
// Périmètre : colonne `canal_version` sur `eglise_parametres`
// (stable par défaut, beta en option, autre valeur refusée) ;
// GET /sante renvoie `version` lue de server/package.json (0.1.0) ;
// PATCH /parametres accepte `canal_version` (admin seulement) et
// GET /parametres le renvoie ; la lecture seule ne change rien
// (règle d'or read-heavy : le canal ne bouge que par PATCH explicite).
//
// Base fraîche, application du schéma puis des migrations avec le vrai
// moteur (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-maquette-esc-t3-rapports.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-maquette-esc-t4-qualite-bascule.mjs`
// Variables : PORT (défaut 4124). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const JWT_SECRET = 'test-maquette-esc-t4-qualite-bascule';
const PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_t4_qualite_bascule';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

async function creerBase(nomDb) {
  const admin = new Client({ connectionString: ADMIN });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${nomDb}`);
  await admin.query(`CREATE DATABASE ${nomDb}`);
  await admin.end();
}

async function main() {
  const port = Number(process.env.PORT ?? 4124);
  const base = `http://127.0.0.1:${port}`;
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  await creerBase(NOM_DB);
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });
  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl, PORT: String(port), JWT_SECRET, PAYMENT_SECRETS_KEY },
    stdio: 'pipe',
  });
  let pool = null;
  try {
    let pret = false;
    for (let i = 0; i < 30 && !pret; i += 1) {
      await sleep(500);
      try {
        const r = await fetch(`${base}/sante`);
        pret = r.ok;
      } catch {
        pret = false;
      }
    }
    verifier('API démarrée (/sante)', pret);
    if (!pret) return;

    const poolClient = new Client({ connectionString: databaseUrl });
    await poolClient.connect();
    pool = poolClient;

    async function appel(methode, chemin, jeton, corps) {
      const reponse = await fetch(`${base}${chemin}`, {
        method: methode,
        signal: AbortSignal.timeout(15000),
        headers: {
          'content-type': 'application/json',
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

    async function login(email, motDePasse = 'Test1234!') {
      const r = await appel('POST', '/auth/login', null, { email, password: motDePasse });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    }

    // --- Préparation : église, admin, membre -------------------------
    const mere = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
      eglise: { name: 'Église mère T4', city: 'Abidjan' },
      admin: {
        full_name: 'Admin mère T4',
        email: 'admin-mere-t4@example.com',
        password: 'Test1234!',
      },
    });
    verifier('inscription église mère', mere.statut === 201, mere.texte);
    const jetonAdmin = mere.json?.token;
    const egliseId = mere.json?.church?.id;

    const hash = await argon2.hash('Test1234!');
    const { rows } = await pool.query(
      `INSERT INTO users (email, password_hash, full_name) VALUES ($1, $2, $3) RETURNING id`,
      ['fidele-t4@example.com', hash, 'fidele-t4@example.com'],
    );
    await pool.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
      [rows[0].id, egliseId],
    );
    const jetonFidele = await login('fidele-t4@example.com');

    // --- A. Migration 047 : colonne et défaut -------------------------
    console.log('A. Migration 047 :');
    const colonne = await pool.query(
      `SELECT column_default FROM information_schema.columns
        WHERE table_name = 'eglise_parametres' AND column_name = 'canal_version'`,
    );
    verifier('migration 047 : colonne canal_version présente', colonne.rowCount === 1);
    verifier(
      'migration 047 : défaut stable',
      colonne.rows[0]?.column_default === "'stable'::text",
      colonne.rows[0]?.column_default ?? '',
    );
    const migration = await pool.query(
      `SELECT 1 FROM schema_migrations WHERE name = '047_canal_version'`,
    );
    verifier('migration 047 enregistrée dans schema_migrations', migration.rowCount === 1);
    const mauvaiseValeur = await pool.query(
      `INSERT INTO eglise_parametres (church_id, canal_version)
       VALUES ($1, 'alpha') RETURNING id`,
      [egliseId],
    ).then(
      () => false,
      () => true,
    );
    verifier('contrainte : canal autre que stable/beta refusé en base', mauvaiseValeur);

    // --- B. /sante renvoie la version de l’API -------------------------
    console.log('B. /sante :');
    const sante = await appel('GET', '/sante', null);
    verifier(
      '/sante : version 0.1.0 (package.json)',
      sante.statut === 200 && sante.json?.version === '0.1.0',
      sante.texte,
    );

    // --- C. Canal par les routes de paramètres -------------------------
    console.log('C. Canal de version :');
    const avant = await appel('GET', '/parametres', jetonAdmin);
    verifier(
      'GET /parametres avant PATCH : pas de ligne, canal absent',
      avant.statut === 200 && avant.json?.canal_version === undefined,
      avant.texte,
    );
    const beta = await appel('PATCH', '/parametres', jetonAdmin, { canal_version: 'beta' });
    verifier(
      'PATCH canal_version beta : 200, beta renvoyé',
      beta.statut === 200 && beta.json?.canal_version === 'beta',
      beta.texte,
    );
    const apres = await appel('GET', '/parametres', jetonAdmin);
    verifier(
      'GET /parametres après PATCH : beta lu, lecture seule ne change rien',
      apres.statut === 200 && apres.json?.canal_version === 'beta',
      apres.texte,
    );
    const apresLecture = await appel('GET', '/parametres', jetonAdmin);
    verifier(
      'deuxième lecture : toujours beta',
      apresLecture.statut === 200 && apresLecture.json?.canal_version === 'beta',
      apresLecture.texte,
    );
    const stable = await appel('PATCH', '/parametres', jetonAdmin, { canal_version: 'stable' });
    verifier(
      'PATCH canal_version stable : 200, stable renvoyé',
      stable.statut === 200 && stable.json?.canal_version === 'stable',
      stable.texte,
    );
    const invalide = await appel('PATCH', '/parametres', jetonAdmin, { canal_version: 'alpha' });
    verifier('PATCH canal_version alpha : 400', invalide.statut === 400, invalide.texte);
    const membre = await appel('PATCH', '/parametres', jetonFidele, { canal_version: 'beta' });
    verifier('membre : PATCH refusé (403)', membre.statut === 403, membre.texte);
    const apresMembre = await appel('GET', '/parametres', jetonAdmin);
    verifier(
      'après refus membre : toujours stable',
      apresMembre.statut === 200 && apresMembre.json?.canal_version === 'stable',
      apresMembre.texte,
    );
  } catch (e) {
    echecs += 1;
    console.log(`  ECHEC erreur inattendue : ${e?.stack ?? e}`);
  } finally {
    if (pool) await pool.end().catch(() => undefined);
    api.kill();
    try {
      await once(api, 'exit');
    } catch {
      // Déjà terminé.
    }
  }
  console.log(`\nT4 qualité et bascule : ${echecs === 0 ? 'OK' : `${echecs} échec(s)`}.`);
  process.exit(echecs > 0 ? 1 : 0);
}

await main();
