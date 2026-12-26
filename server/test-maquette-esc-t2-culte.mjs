// Test d'intégration de la tranche T2 (maquette admin ESC) — Culte :
// thème au formulaire et modérateur (migration 045).
//
// Périmètre : colonne 045 `moderateur` sur `cultes` ; POST /cultes
// (thème et modérateur renvoyés, absents : null, modérateur de plus
// de 200 caractères : 400) ; GET /cultes renvoie le modérateur ;
// PATCH /cultes/:id met le modérateur à jour (le schéma de mise à
// jour dérive du schéma de création, partiel). Le Conducteur reste
// le champ qui définit l'orateur : aucun second champ Orateur.
//
// Base fraîche, application du schéma puis des migrations avec le vrai
// moteur (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-maquette-esc-t1-groupes.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-maquette-esc-t2-culte.mjs`
// Variables : PORT (défaut 4122). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';

const exec = promisify(execFile);
const JWT_SECRET = 'test-maquette-esc-t2-culte-jwt-secret-0123456789abcdef';
const PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_t2_culte';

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
  const port = Number(process.env.PORT ?? 4122);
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

    // --- Préparation : église, admin --------------------------------
    const mere = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
      eglise: { name: 'Église mère T2', city: 'Abidjan' },
      admin: {
        full_name: 'Admin mère T2',
        email: 'admin-mere-t2@example.com',
        password: 'Test1234!',
      },
    });
    verifier('inscription église mère', mere.statut === 201, mere.texte);
    const jetonAdmin = mere.json?.token;

    // --- A. Migration 045 : colonne présente ------------------------
    console.log('A. Migration 045 :');
    const colonnes = await pool.query(
      `SELECT column_name FROM information_schema.columns
        WHERE table_name = 'cultes' AND column_name = 'moderateur'`,
    );
    verifier('migration 045 : colonne moderateur présente', colonnes.rowCount === 1, `reçu ${colonnes.rowCount}`);
    const migration = await pool.query(
      `SELECT 1 FROM schema_migrations WHERE name = '045_culte_moderateur'`,
    );
    verifier('migration 045 enregistrée dans schema_migrations', migration.rowCount === 1);

    // --- B. Création : thème et modérateur --------------------------
    console.log('B. Création :');
    const culte = await appel('POST', '/cultes', jetonAdmin, {
      titre: 'Culte du dimanche',
      date_heure: '2026-12-06T09:00:00.000Z',
      lieu: 'Temple principal',
      orateur: 'Pasteur Koffi',
      theme: 'La foi qui déplace les montagnes',
      moderateur: 'Sœur Aya',
    });
    verifier(
      'culte avec thème et modérateur : 201, champs renvoyés',
      culte.statut === 201 &&
        culte.json?.orateur === 'Pasteur Koffi' &&
        culte.json?.theme === 'La foi qui déplace les montagnes' &&
        culte.json?.moderateur === 'Sœur Aya',
      culte.texte,
    );
    const culteId = culte.json?.id;

    const sansOptionnels = await appel('POST', '/cultes', jetonAdmin, {
      titre: 'Culte du mercredi',
      date_heure: '2026-12-09T18:00:00.000Z',
      lieu: 'Temple principal',
      orateur: 'Pasteur Koffi',
    });
    verifier(
      'culte sans thème ni modérateur : 201, champs null',
      sansOptionnels.statut === 201 &&
        sansOptionnels.json?.theme === null &&
        sansOptionnels.json?.moderateur === null,
      sansOptionnels.texte,
    );

    const tropLong = await appel('POST', '/cultes', jetonAdmin, {
      titre: 'Culte du dimanche',
      date_heure: '2026-12-06T09:00:00.000Z',
      lieu: 'Temple principal',
      orateur: 'Pasteur Koffi',
      moderateur: 'M'.repeat(201),
    });
    verifier('modérateur de 201 caractères : 400', tropLong.statut === 400, tropLong.texte);

    // --- C. Lecture et mise à jour -----------------------------------
    console.log('C. Lecture et mise à jour :');
    const liste = await appel('GET', '/cultes', jetonAdmin);
    const relu = (liste.json?.items ?? []).find((c) => c.id === culteId);
    verifier(
      'GET /cultes renvoie le modérateur',
      liste.statut === 200 && relu?.moderateur === 'Sœur Aya',
      liste.texte,
    );
    const maj = await appel('PATCH', `/cultes/${culteId}`, jetonAdmin, {
      moderateur: 'Frère Yao',
    });
    verifier(
      'PATCH modérateur : 200, nouveau nom renvoyé',
      maj.statut === 200 && maj.json?.moderateur === 'Frère Yao',
      maj.texte,
    );
    const apresMaj = await appel('GET', `/cultes/${culteId}`, jetonAdmin);
    verifier(
      'GET /cultes/:id après mise à jour : modérateur à jour',
      apresMaj.statut === 200 && apresMaj.json?.moderateur === 'Frère Yao',
      apresMaj.texte,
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
  console.log(`\nT2 culte : ${echecs === 0 ? 'OK' : `${echecs} échec(s)`}.`);
  process.exit(echecs > 0 ? 1 : 0);
}

await main();
