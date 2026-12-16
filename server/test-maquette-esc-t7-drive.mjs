// Test d'intégration de la tranche T7 (maquette admin ESC) —
// Synchronisation Google Drive (migration 048).
//
// Périmètre : table `drive_connexions` (migration 048) ; chiffrement
// AES-256-GCM du jeton de rafraîchissement (même mécanisme que les
// clés marchandes) ; construction de l'URL d'autorisation Google
// (paramètres exacts : client_id, redirect_uri, scope `drive.file`,
// access_type offline, prompt consent) ; routes protégées
// (admin_eglise seulement, membre 403) ; statut non connecté ;
// comportement quand GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET sont
// absents (fonction désactivée, message clair, jamais 500).
//
// AUCUN appel réel à Google : les valeurs GOOGLE_CLIENT_ID et
// GOOGLE_CLIENT_SECRET du test sont fausses et ne servent qu'à
// activer la construction de l'URL ; l'envoi sur Drive avec une
// connexion présente appellerait Google et n'est donc pas testé ici
// (à vérifier manuellement avec un vrai compte, voir rapport T7).
//
// Base fraîche, application du schéma puis des migrations avec le vrai
// moteur (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-maquette-esc-t4-qualite-bascule.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-maquette-esc-t7-drive.mjs`
// Variables : PORT (défaut 4126). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

import {
  construireUrlAutorisation,
  signerEtatDrive,
  verifierEtatDrive,
  DRIVE_REDIRECT_URI_PAR_DEFAUT,
  DRIVE_SCOPE,
} from './dist/routes/drive.js';
import { encryptSecret, decryptSecret } from './dist/paiements_crypto.js';

const exec = promisify(execFile);
const JWT_SECRET = 'test-jwt-secret-t7-drive-0123456789abcdef';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
process.env.PAYMENT_SECRETS_KEY = PAYMENT_SECRETS_KEY;
process.env.JWT_SECRET = JWT_SECRET;
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_t7_drive';
const GOOGLE_CLIENT_ID = 'client-id-exemple-t7.apps.googleusercontent.com';
const GOOGLE_CLIENT_SECRET = 'secret-exemple-t7-non-reel';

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

async function demarrerApi(port, databaseUrl, avecGoogle) {
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: {
      ...process.env,
      DATABASE_URL: databaseUrl,
      JWT_SECRET,
      PAYMENT_SECRETS_KEY,
    },
  });
  const env = {
    ...process.env,
    DATABASE_URL: databaseUrl,
    PORT: String(port),
    JWT_SECRET,
    PAYMENT_SECRETS_KEY,
  };
  if (avecGoogle) {
    env.GOOGLE_CLIENT_ID = GOOGLE_CLIENT_ID;
    env.GOOGLE_CLIENT_SECRET = GOOGLE_CLIENT_SECRET;
  } else {
    delete env.GOOGLE_CLIENT_ID;
    delete env.GOOGLE_CLIENT_SECRET;
  }
  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env,
    stdio: 'pipe',
  });
  const base = `http://127.0.0.1:${port}`;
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
  return { api, base, pret };
}

async function main() {
  const port = Number(process.env.PORT ?? 4126);
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  await creerBase(NOM_DB);

  const pool = new Client({ connectionString: databaseUrl });
  await pool.connect();

  async function appel(base, methode, chemin, jeton, corps, entetes = {}) {
    const reponse = await fetch(`${base}${chemin}`, {
      method: methode,
      signal: AbortSignal.timeout(15000),
      headers: {
        'content-type': 'application/json',
        ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
        ...entetes,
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

  async function login(base, email, motDePasse = 'Test1234!') {
    const r = await appel(base, 'POST', '/auth/login', null, {
      email,
      password: motDePasse,
    });
    if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }

  // --- A. Migration 048 et chiffrement (sans API) --------------------
  console.log('A. Migration 048 et chiffrement du jeton :');
  {
    const { api, base, pret } = await demarrerApi(port, databaseUrl, false);
    try {
      verifier('API démarrée (/sante)', pret);
      if (!pret) return;
      const table = await pool.query(
        `SELECT 1 FROM information_schema.tables WHERE table_name = 'drive_connexions'`,
      );
      verifier('migration 048 : table présente', table.rowCount === 1);
      const migration = await pool.query(
        `SELECT 1 FROM schema_migrations WHERE name = '048_drive_connexions'`,
      );
      verifier(
        'migration 048 enregistrée dans schema_migrations',
        migration.rowCount === 1,
      );
      const colonnes = await pool.query(
        `SELECT column_name FROM information_schema.columns
          WHERE table_name = 'drive_connexions'`,
      );
      const noms = colonnes.rows.map((r) => r.column_name);
      for (const attendue of [
        'church_id',
        'jeton_chiffre',
        'jeton_iv',
        'jeton_tag',
        'email_compte',
        'dossier_id',
        'connecte_at',
        'derniere_synchro_at',
      ]) {
        verifier(`migration 048 : colonne ${attendue}`, noms.includes(attendue));
      }
    } finally {
      api.kill();
      await once(api, 'exit').catch(() => {});
    }
  }

  // Chiffrement du jeton : aller-retour, et deux chiffres différents
  // (IV aléatoire) pour la même valeur claire.
  const jetonClair = 'jeton-rafraichissement-exemple-t7';
  const chiffre1 = encryptSecret(jetonClair);
  const chiffre2 = encryptSecret(jetonClair);
  verifier(
    'chiffrement : déchiffrement aller-retour',
    decryptSecret(chiffre1) === jetonClair,
  );
  verifier(
    'chiffrement : IV aléatoire (deux chiffres différents)',
    chiffre1.valeur_chiffree !== chiffre2.valeur_chiffree,
  );

  // --- B. Construction de l'URL d'autorisation (sans Google) ---------
  console.log('B. URL d’autorisation Google :');
  const etatExemple = signerEtatDrive('00000000-0000-4000-8000-000000000001');
  verifier(
    'état signé : vérification aller-retour',
    verifierEtatDrive(etatExemple) ===
      '00000000-0000-4000-8000-000000000001',
  );
  verifier('état forgé refusé', verifierEtatDrive('etat-forge') === null);
  const url = construireUrlAutorisation(
    GOOGLE_CLIENT_ID,
    DRIVE_REDIRECT_URI_PAR_DEFAUT,
    etatExemple,
  );
  const u = new URL(url);
  verifier('URL : hôte Google', u.origin === 'https://accounts.google.com');
  verifier(
    'URL : chemin OAuth',
    u.pathname === '/o/oauth2/v2/auth',
  );
  verifier(
    'URL : client_id exact',
    u.searchParams.get('client_id') === GOOGLE_CLIENT_ID,
  );
  verifier(
    'URL : redirect_uri exact',
    u.searchParams.get('redirect_uri') === DRIVE_REDIRECT_URI_PAR_DEFAUT,
  );
  verifier(
    'URL : response_type code',
    u.searchParams.get('response_type') === 'code',
  );
  verifier(
    'URL : portée drive.file seulement',
    u.searchParams.get('scope') === DRIVE_SCOPE,
  );
  verifier(
    'URL : access_type offline',
    u.searchParams.get('access_type') === 'offline',
  );
  verifier(
    'URL : prompt consent',
    u.searchParams.get('prompt') === 'consent',
  );
  verifier('URL : état présent', u.searchParams.get('state') === etatExemple);

  // --- C. Sans variables Google : fonction désactivée -----------------
  console.log('C. Variables Google absentes :');
  {
    const { api, base, pret } = await demarrerApi(port, databaseUrl, false);
    try {
      verifier('API démarrée (/sante)', pret);
      if (!pret) return;
      const mere = await appel(base, 'POST', '/auth/register', null, {
        eglise: { name: 'Église mère T7', city: 'Abidjan' },
        admin: {
          full_name: 'Admin mère T7',
          email: 'admin-mere-t7@example.com',
          password: 'Test1234!',
        },
      });
      verifier('inscription église mère', mere.statut === 201, mere.texte);
      const jetonAdmin = mere.json?.token;
      const egliseId = mere.json?.church?.id;

      const sansJeton = await appel(base, 'GET', '/drive/statut', null);
      verifier('statut sans jeton : 401', sansJeton.statut === 401);

      const statut = await appel(base, 'GET', '/drive/statut', jetonAdmin);
      verifier(
        'statut non configuré : 200, configure false',
        statut.statut === 200 &&
          statut.json?.configure === false &&
          statut.json?.connecte === false,
        statut.texte,
      );
      verifier(
        'statut non configuré : message court Indisponible',
        statut.json?.message === 'Indisponible pour le moment.' &&
          !statut.texte.includes('GOOGLE_CLIENT_ID') &&
          !statut.texte.includes('GOOGLE_CLIENT_SECRET'),
        statut.texte,
      );
      const autoriser = await appel(
        base,
        'GET',
        '/drive/oauth/authorize',
        jetonAdmin,
      );
      verifier(
        'autoriser sans configuration : 503, pas 500',
        autoriser.statut === 503 &&
          autoriser.json?.error === 'drive_non_configure' &&
          autoriser.json?.message === 'Indisponible pour le moment.',
        autoriser.texte,
      );
      const envoyer = await appel(
        base,
        'POST',
        '/drive/sauvegardes/00000000-0000-4000-8000-000000000001/envoyer',
        jetonAdmin,
      );
      verifier(
        'envoyer sans configuration : 503, pas 500',
        envoyer.statut === 503 &&
          envoyer.json?.error === 'drive_non_configure' &&
          envoyer.json?.message === 'Indisponible pour le moment.',
        envoyer.texte,
      );
      const retour = await appel(
        base,
        'GET',
        '/drive/oauth/callback?code=EXEMPLE&state=forge',
        null,
      );
      verifier(
        'retour Google invalide : 400, page lisible',
        retour.statut === 400 && retour.texte.includes('Google'),
        retour.texte.slice(0, 120),
      );

      // --- D. Avec variables Google (fausses) : routes et RBAC --------
      // Redémarrage avec les variables : l'API relit l'environnement.
      api.kill();
      await once(api, 'exit').catch(() => {});
      const demarre2 = await demarrerApi(port, databaseUrl, true);
      const base2 = demarre2.base;
      verifier('API redémarrée avec variables Google', demarre2.pret);
      if (!demarre2.pret) return;
      try {
        const jetonAdmin2 = await login(base2, 'admin-mere-t7@example.com');
        const statut2 = await appel(base2, 'GET', '/drive/statut', jetonAdmin2);
        verifier(
          'statut configuré, non connecté',
          statut2.statut === 200 &&
            statut2.json?.configure === true &&
            statut2.json?.connecte === false,
          statut2.texte,
        );
        const lignes = await pool.query(
          `SELECT count(*)::text AS n FROM drive_connexions WHERE church_id = $1`,
          [egliseId],
        );
        verifier(
          'lecture du statut : aucune écriture en base (read-heavy)',
          lignes.rows[0].n === '0',
        );

        const autoriser2 = await appel(
          base2,
          'GET',
          '/drive/oauth/authorize',
          jetonAdmin2,
        );
        verifier(
          'autoriser configuré : 200 avec authorize_url',
          autoriser2.statut === 200 &&
            typeof autoriser2.json?.authorize_url === 'string',
          autoriser2.texte,
        );
        const u2 = new URL(autoriser2.json?.authorize_url ?? 'http://x/');
        verifier(
          'autoriser : redirect_uri de production',
          u2.searchParams.get('redirect_uri') ===
            DRIVE_REDIRECT_URI_PAR_DEFAUT,
          autoriser2.json?.authorize_url ?? '',
        );
        verifier(
          'autoriser : état signé vérifiable, église retrouvée',
          verifierEtatDrive(u2.searchParams.get('state') ?? '') === egliseId,
        );

        // Membre : toutes les routes Drive refusées (403).
        const hash = await argon2.hash('Test1234!');
        const { rows: users } = await pool.query(
          `INSERT INTO users (email, password_hash, full_name) VALUES ($1, $2, $3) RETURNING id`,
          ['fidele-t7@example.com', hash, 'Fidèle T7'],
        );
        await pool.query(
          `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
          [users[0].id, egliseId],
        );
        const jetonFidele = await login(base2, 'fidele-t7@example.com');
        for (const [methode, chemin] of [
          ['GET', '/drive/statut'],
          ['GET', '/drive/oauth/authorize'],
          [
            'POST',
            '/drive/sauvegardes/00000000-0000-4000-8000-000000000001/envoyer',
          ],
          ['DELETE', '/drive/connexion'],
        ]) {
          const r = await appel(base2, methode, chemin, jetonFidele);
          verifier(`membre ${methode} ${chemin} : 403`, r.statut === 403, r.texte);
        }

        // Envoi manuel sans connexion : 409 clair, pas d'appel Google.
        const svg = await appel(base2, 'POST', '/sauvegardes', jetonAdmin2);
        verifier('sauvegarde créée', svg.statut === 201, svg.texte);
        const envoyer2 = await appel(
          base2,
          'POST',
          `/drive/sauvegardes/${svg.json?.id}/envoyer`,
          jetonAdmin2,
        );
        verifier(
          'envoyer sans connexion : 409 drive_non_connecte',
          envoyer2.statut === 409 &&
            envoyer2.json?.error === 'drive_non_connecte',
          envoyer2.texte,
        );
        const deconnecter = await appel(
          base2,
          'DELETE',
          '/drive/connexion',
          jetonAdmin2,
        );
        verifier(
          'déconnecter sans connexion : 404',
          deconnecter.statut === 404,
          deconnecter.texte,
        );
      } finally {
        demarre2.api.kill();
        await once(demarre2.api, 'exit').catch(() => {});
      }
    } finally {
      // L'API de la phase C a déjà été arrêtée avant la phase D.
    }
  }

  await pool.end();
  console.log(echecs === 0 ? 'TOUS LES TESTS T7 REUSSIS' : `${echecs} ECHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
