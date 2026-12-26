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
import { createServer } from 'node:http';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

import {
  construireUrlAutorisation,
  signerEtatDrive,
  verifierEtatDrive,
  verifierEtatDriveCible,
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


// Faux Google local. Aucun appel externe, aucun identifiant réel.
const fauxGoogle = {
  fichiers: new Map(),
  dossiers: new Map(),
  revocations: [],
  compteur: 0,
  echouerProchainEnvoi: false,
  expirerMere: false,
  serveur: null,
  base: '',
};

function compteDepuisJeton(entete = '') {
  return entete.replace('Bearer access-', '');
}

async function demarrerFauxGoogle(port) {
  fauxGoogle.serveur = createServer(async (req, res) => {
    const url = new URL(req.url, 'http://127.0.0.1');
    const morceaux = [];
    for await (const morceau of req) morceaux.push(morceau);
    const corps = Buffer.concat(morceaux);
    const json = (statut, valeur) => {
      res.writeHead(statut, { 'content-type': 'application/json' });
      res.end(JSON.stringify(valeur));
    };

    if (req.method === 'POST' && url.pathname === '/token') {
      const params = new URLSearchParams(corps.toString('utf8'));
      if (params.get('grant_type') === 'authorization_code') {
        const compte = (params.get('code') ?? '').replace('code-', '');
        return json(200, {
          access_token: `access-${compte}`,
          refresh_token: `refresh-${compte}`,
          expires_in: 3600,
        });
      }
      const compte = (params.get('refresh_token') ?? '').replace('refresh-', '');
      if (compte === 'mere' && fauxGoogle.expirerMere) {
        return json(400, { error: 'invalid_grant' });
      }
      return json(200, { access_token: `access-${compte}`, expires_in: 3600 });
    }
    if (req.method === 'POST' && url.pathname === '/revoke') {
      const params = new URLSearchParams(corps.toString('utf8'));
      fauxGoogle.revocations.push(params.get('token'));
      return json(200, {});
    }
    if (req.method === 'GET' && url.pathname === '/drive/v3/about') {
      const compte = compteDepuisJeton(req.headers.authorization);
      return json(200, { user: { emailAddress: `${compte}@exemple.com` } });
    }
    if (req.method === 'GET' && url.pathname === '/drive/v3/files') {
      const compte = compteDepuisJeton(req.headers.authorization);
      const q = url.searchParams.get('q') ?? '';
      if (q.includes('application/vnd.google-apps.folder')) {
        const dossier = fauxGoogle.dossiers.get(compte);
        return json(200, { files: dossier ? [{ id: dossier, name: 'e-System Church' }] : [] });
      }
      const dossier = q.match(/'([^']+)' in parents/)?.[1];
      const files = [...fauxGoogle.fichiers.values()]
        .filter((f) => f.parents.includes(dossier))
        .map((f) => ({
          id: f.id,
          name: f.name,
          size: String(f.content.length),
          createdTime: f.createdTime,
          modifiedTime: f.createdTime,
          appProperties: f.appProperties,
        }));
      return json(200, { files });
    }
    if (req.method === 'POST' && url.pathname === '/drive/v3/files') {
      const compte = compteDepuisJeton(req.headers.authorization);
      const dossier = `dossier-${compte}`;
      fauxGoogle.dossiers.set(compte, dossier);
      return json(200, { id: dossier, name: 'e-System Church' });
    }
    if (req.method === 'POST' && url.pathname === '/upload/drive/v3/files') {
      if (fauxGoogle.echouerProchainEnvoi) {
        fauxGoogle.echouerProchainEnvoi = false;
        return json(500, { error: 'backendError' });
      }
      const texte = corps.toString('utf8');
      const metaBrute = texte.match(/\r\n\r\n(\{.*?\})\r\n--/s)?.[1] ?? '{}';
      const meta = JSON.parse(metaBrute);
      const debut = texte.indexOf('\r\n\r\n', texte.indexOf(metaBrute)) + 4;
      const fin = texte.lastIndexOf('\r\n--');
      const contenu = Buffer.from(texte.slice(debut, fin), 'utf8');
      fauxGoogle.compteur += 1;
      const id = `fichier-${fauxGoogle.compteur}`;
      fauxGoogle.fichiers.set(id, {
        id,
        name: meta.name,
        parents: meta.parents ?? [],
        appProperties: meta.appProperties ?? {},
        content: contenu,
        createdTime: new Date().toISOString(),
      });
      return json(200, { id });
    }
    const telechargement = url.pathname.match(/^\/drive\/v3\/files\/([^/]+)$/);
    if (req.method === 'GET' && telechargement) {
      const fichier = fauxGoogle.fichiers.get(decodeURIComponent(telechargement[1]));
      if (!fichier) return json(404, { error: 'notFound' });
      res.writeHead(200, { 'content-type': 'application/json' });
      return res.end(fichier.content);
    }
    return json(404, { error: 'route_inconnue', path: url.pathname });
  });
  await new Promise((resolve) => fauxGoogle.serveur.listen(port, '127.0.0.1', resolve));
  fauxGoogle.base = `http://127.0.0.1:${port}`;
}

function injecterFichier(dossier, contenu, appProperties = {}) {
  fauxGoogle.compteur += 1;
  const id = `fichier-${fauxGoogle.compteur}`;
  fauxGoogle.fichiers.set(id, {
    id,
    name: `injecte-${id}.json`,
    parents: [dossier],
    appProperties,
    content: Buffer.isBuffer(contenu) ? contenu : Buffer.from(contenu, 'utf8'),
    createdTime: new Date().toISOString(),
  });
  return id;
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
    GOOGLE_OAUTH_BASE_URL: fauxGoogle.base,
    GOOGLE_DRIVE_API_BASE_URL: fauxGoogle.base,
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
  await demarrerFauxGoogle(port + 1);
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
      for (const table082 of [
        'drive_connexions_personnelles',
        'drive_preferences_personnelles',
      ]) {
        const presente = await pool.query(
          `SELECT 1 FROM information_schema.tables WHERE table_name = $1`,
          [table082],
        );
        verifier(`migration 082 : table ${table082}`, presente.rowCount === 1);
      }
      const colonnesPerso = await pool.query(
        `SELECT column_name FROM information_schema.columns
          WHERE table_name = 'drive_connexions_personnelles'`,
      );
      const nomsPerso = colonnesPerso.rows.map((r) => r.column_name);
      verifier(
        'migration 082 : personnel sans church_id',
        nomsPerso.includes('user_id') && !nomsPerso.includes('church_id'),
      );
      const migration082 = await pool.query(
        `SELECT 1 FROM schema_migrations WHERE name = '082_drive_personnel_restauration'`,
      );
      verifier('migration 082 enregistrée', migration082.rowCount === 1);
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
      const mere = await appel(base, 'POST', '/auth/register', null, { confirmation_13_ans_plus: true,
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
        'statut non configuré : message Drive non branché',
        statut.json?.message === 'Drive plateforme non branché. Sauvegarde locale disponible.' &&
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
          autoriser.json?.message === 'Drive plateforme non branché. Sauvegarde locale disponible.',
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
          envoyer.json?.message === 'Drive plateforme non branché. Sauvegarde locale disponible.',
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

        // --- E. Faux Google, mère tutelle membre, restauration -------
        console.log('E. Drive complet avec faux Google :');
        async function connecter(cheminAutorisation, jeton, code) {
          const autorisation = await appel(base2, 'GET', cheminAutorisation, jeton);
          const etat = new URL(autorisation.json.authorize_url).searchParams.get('state');
          const retour = await appel(
            base2,
            'GET',
            `/drive/oauth/callback?code=${code}&state=${encodeURIComponent(etat)}`,
            null,
          );
          return { autorisation, etat, retour };
        }

        const connexionMere = await connecter(
          '/drive/oauth/authorize',
          jetonAdmin2,
          'code-mere',
        );
        verifier(
          'mère connectée par retour OAuth',
          connexionMere.retour.statut === 200 &&
            connexionMere.retour.texte.includes('mere@exemple.com'),
          connexionMere.retour.texte,
        );
        const statutMere = await appel(base2, 'GET', '/drive/statut', jetonAdmin2);
        verifier(
          'mère statut connecté, dossier nommé',
          statutMere.json?.connecte === true &&
            statutMere.json?.email === 'mere@exemple.com' &&
            statutMere.json?.dossier_nom === 'e-System Church',
          statutMere.texte,
        );
        const prefsMere = await appel(base2, 'PATCH', '/drive/preferences', jetonAdmin2, {
          sauvegarde_frequence: 'hebdomadaire',
          sauvegarde_heure: '06:00',
        });
        verifier(
          'mère préférences enregistrées',
          prefsMere.json?.sauvegarde_frequence === 'hebdomadaire' &&
            prefsMere.json?.sauvegarde_heure === '06:00',
          prefsMere.texte,
        );
        const sauvegardeMere = await appel(
          base2,
          'POST',
          '/drive/sauvegarder-maintenant',
          jetonAdmin2,
        );
        verifier(
          'mère sauvegarder maintenant',
          sauvegardeMere.statut === 201 && Boolean(sauvegardeMere.json?.fichier_id),
          sauvegardeMere.texte,
        );
        const fichierMereId = sauvegardeMere.json.fichier_id;
        const enveloppeMere = JSON.parse(
          fauxGoogle.fichiers.get(fichierMereId).content.toString('utf8'),
        );
        verifier(
          'mère enveloppe chiffrée restaurable',
          enveloppeMere.format === 'esystem-drive-v2' &&
            enveloppeMere.type === 'eglise' &&
            enveloppeMere.proprietaire_id === egliseId &&
            Boolean(enveloppeMere.iv) &&
            Boolean(enveloppeMere.tag) &&
            !fauxGoogle.fichiers.get(fichierMereId).content.toString('utf8').includes('Église mère T7'),
        );
        const fichiersMere = await appel(base2, 'GET', '/drive/fichiers', jetonAdmin2);
        verifier(
          'mère liste Drive',
          fichiersMere.json?.items?.some((f) => f.id === fichierMereId && f.type === 'eglise'),
          fichiersMere.texte,
        );
        const restaurationSansConfirmation = await appel(
          base2,
          'POST',
          '/drive/restaurer',
          jetonAdmin2,
          { fichier_id: fichierMereId, confirmation: 'oui' },
        );
        verifier(
          'mère restauration sans RESTAURER refusée',
          restaurationSansConfirmation.statut === 400,
          restaurationSansConfirmation.texte,
        );
        const restaurationMere = await appel(
          base2,
          'POST',
          '/drive/restaurer',
          jetonAdmin2,
          { fichier_id: fichierMereId, confirmation: 'RESTAURER' },
        );
        verifier(
          'mère restauration confirmée',
          restaurationMere.statut === 200 && restaurationMere.json?.ok === true,
          restaurationMere.texte,
        );

        const tutelle = await appel(base2, 'POST', '/auth/register', null, { confirmation_13_ans_plus: true,
          eglise: { name: 'Église tutelle T7', city: 'Abidjan' },
          admin: {
            full_name: 'Admin tutelle T7',
            email: 'admin-tutelle-t7@example.com',
            password: 'Test1234!',
          },
        });
        verifier('inscription tutelle', tutelle.statut === 201, tutelle.texte);
        const jetonTutelle = tutelle.json.token;
        const tutelleId = tutelle.json.church.id;
        await pool.query(
          `UPDATE abonnements a SET plan='base',plan_code='base',statut='actif',montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,publication_enseignements=p.publication_enseignements,date_expiration=CURRENT_DATE + INTERVAL '1 year' FROM plans_abonnement p WHERE p.code='base' AND a.church_id=$1`,
          [egliseId],
        );
        await pool.query(
          `UPDATE churches SET parent_church_id = $2 WHERE id = $1`,
          [tutelleId, egliseId],
        );
        await connecter('/drive/oauth/authorize', jetonTutelle, 'code-tutelle');
        const sauvegardeTutelle = await appel(
          base2,
          'POST',
          '/drive/sauvegarder-maintenant',
          jetonTutelle,
        );
        verifier(
          'tutelle compte séparé, sauvegarde propre',
          sauvegardeTutelle.statut === 201,
          sauvegardeTutelle.texte,
        );
        const fichiersTutelle = await appel(base2, 'GET', '/drive/fichiers', jetonTutelle);
        verifier(
          'tutelle ne liste pas le fichier mère',
          !fichiersTutelle.json?.items?.some((f) => f.id === fichierMereId),
          fichiersTutelle.texte,
        );
        const copieMereChezTutelle = injecterFichier(
          'dossier-tutelle',
          fauxGoogle.fichiers.get(fichierMereId).content,
          { esystem_type: 'eglise', esystem_format: 'v2' },
        );
        const restaurationCroisee = await appel(
          base2,
          'POST',
          '/drive/restaurer',
          jetonTutelle,
          { fichier_id: copieMereChezTutelle, confirmation: 'RESTAURER' },
        );
        verifier(
          'tutelle restauration mère refusée',
          restaurationCroisee.statut === 403,
          restaurationCroisee.texte,
        );

        const connexionMembre = await connecter(
          '/drive/personnel/oauth/authorize',
          jetonFidele,
          'code-membre',
        );
        const cibleMembre = verifierEtatDriveCible(connexionMembre.etat);
        verifier(
          'membre état OAuth personnel isolé',
          cibleMembre?.type === 'personnel' && cibleMembre?.id === users[0].id,
        );
        verifier(
          'membre connecté personnel',
          connexionMembre.retour.statut === 200,
          connexionMembre.retour.texte,
        );
        const prefsMembre = await appel(
          base2,
          'PATCH',
          '/drive/personnel/preferences',
          jetonFidele,
          { sauvegarde_frequence: 'quotidienne', sauvegarde_heure: '07:30' },
        );
        verifier(
          'membre préférences personnelles',
          prefsMembre.json?.sauvegarde_frequence === 'quotidienne' &&
            prefsMembre.json?.sauvegarde_heure === '07:30',
          prefsMembre.texte,
        );
        const contenuPersonnel = {
          notes: [{
            id: 'note-exemple',
            titre: 'Note EXEMPLE',
            texte: 'Texte personnel EXEMPLE',
            categorie: 'note',
            created_at: '2026-12-17T06:00:00.000Z',
            updated_at: '2026-12-17T06:00:00.000Z',
          }],
          preferences: { langue: 'fr', favoris_bible: [] },
        };
        const sauvegardeMembre = await appel(
          base2,
          'POST',
          '/drive/personnel/sauvegarder',
          jetonFidele,
          contenuPersonnel,
        );
        verifier(
          'membre sauvegarde personnelle',
          sauvegardeMembre.statut === 201,
          sauvegardeMembre.texte,
        );
        const fichierMembreId = sauvegardeMembre.json.fichier_id;
        verifier(
          'membre contenu chiffré sur Drive',
          !fauxGoogle.fichiers.get(fichierMembreId).content.toString('utf8')
            .includes('Texte personnel EXEMPLE'),
        );
        const fichiersMembre = await appel(
          base2,
          'GET',
          '/drive/personnel/fichiers',
          jetonFidele,
        );
        verifier(
          'membre liste personnelle seulement',
          fichiersMembre.json?.items?.length === 1 &&
            fichiersMembre.json.items[0].type === 'personnel',
          fichiersMembre.texte,
        );
        const restaurationMembreSansConfirmation = await appel(
          base2,
          'POST',
          '/drive/personnel/restaurer',
          jetonFidele,
          { fichier_id: fichierMembreId, confirmation: 'oui' },
        );
        verifier(
          'membre restauration sans RESTAURER refusée',
          restaurationMembreSansConfirmation.statut === 400,
        );
        const restaurationMembre = await appel(
          base2,
          'POST',
          '/drive/personnel/restaurer',
          jetonFidele,
          { fichier_id: fichierMembreId, confirmation: 'RESTAURER' },
        );
        verifier(
          'membre restauration confirmée',
          restaurationMembre.statut === 200 &&
            restaurationMembre.json?.notes?.[0]?.id === 'note-exemple',
          restaurationMembre.texte,
        );

        const { rows: autres } = await pool.query(
          `INSERT INTO users (email, password_hash, full_name) VALUES ($1, $2, $3) RETURNING id`,
          ['autre-t7@example.com', hash, 'Autre membre T7'],
        );
        await pool.query(
          `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
          [autres[0].id, egliseId],
        );
        const jetonAutre = await login(base2, 'autre-t7@example.com');
        await connecter('/drive/personnel/oauth/authorize', jetonAutre, 'code-autre');
        const copieMembreChezAutre = injecterFichier(
          'dossier-autre',
          fauxGoogle.fichiers.get(fichierMembreId).content,
          { esystem_type: 'personnel', esystem_format: 'v2' },
        );
        const restaurationAutre = await appel(
          base2,
          'POST',
          '/drive/personnel/restaurer',
          jetonAutre,
          { fichier_id: copieMembreChezAutre, confirmation: 'RESTAURER' },
        );
        verifier(
          'autre membre restauration croisée refusée',
          restaurationAutre.statut === 403,
          restaurationAutre.texte,
        );

        const ancienId = injecterFichier('dossier-mere', 'ancien-chiffre-sans-enveloppe');
        const restaurationAncienne = await appel(
          base2,
          'POST',
          '/drive/restaurer',
          jetonAdmin2,
          { fichier_id: ancienId, confirmation: 'RESTAURER' },
        );
        verifier(
          'ancien fichier sans enveloppe refusé proprement',
          restaurationAncienne.statut === 422,
          restaurationAncienne.texte,
        );

        fauxGoogle.echouerProchainEnvoi = true;
        const envoiEchoue = await appel(
          base2,
          'POST',
          '/drive/sauvegarder-maintenant',
          jetonAdmin2,
        );
        const statutEchec = await appel(base2, 'GET', '/drive/statut', jetonAdmin2);
        verifier(
          'échec envoi enregistré, erreur visible',
          envoiEchoue.statut === 502 &&
            statutEchec.json?.dernier_statut === 'echouee' &&
            Boolean(statutEchec.json?.derniere_erreur),
          `${envoiEchoue.texte} ${statutEchec.texte}`,
        );
        const reessai = await appel(
          base2,
          'POST',
          '/drive/sauvegarder-maintenant',
          jetonAdmin2,
        );
        const statutReessai = await appel(base2, 'GET', '/drive/statut', jetonAdmin2);
        verifier(
          'réessayer réussit, statut rétabli',
          reessai.statut === 201 && statutReessai.json?.dernier_statut === 'reussie',
          `${reessai.texte} ${statutReessai.texte}`,
        );

        fauxGoogle.expirerMere = true;
        const fichiersExpires = await appel(base2, 'GET', '/drive/fichiers', jetonAdmin2);
        const statutExpire = await appel(base2, 'GET', '/drive/statut', jetonAdmin2);
        verifier(
          'connexion expirée signalée',
          fichiersExpires.statut === 409 &&
            fichiersExpires.json?.error === 'drive_connexion_expiree' &&
            statutExpire.json?.dernier_statut === 'echouee',
          `${fichiersExpires.texte} ${statutExpire.texte}`,
        );
        fauxGoogle.expirerMere = false;

        const deconnexionMembre = await appel(
          base2,
          'DELETE',
          '/drive/personnel/connexion',
          jetonFidele,
        );
        verifier(
          'membre déconnexion, fichiers conservés',
          deconnexionMembre.statut === 200 &&
            deconnexionMembre.json?.fichiers_conserves === true &&
            fauxGoogle.fichiers.has(fichierMembreId) &&
            fauxGoogle.revocations.includes('refresh-membre'),
          deconnexionMembre.texte,
        );
        const deconnexionMere = await appel(
          base2,
          'DELETE',
          '/drive/connexion',
          jetonAdmin2,
        );
        verifier(
          'mère déconnexion, fichiers conservés',
          deconnexionMere.statut === 200 &&
            deconnexionMere.json?.fichiers_conserves === true &&
            fauxGoogle.fichiers.has(fichierMereId) &&
            fauxGoogle.revocations.includes('refresh-mere'),
          deconnexionMere.texte,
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
  fauxGoogle.serveur?.close();
  console.log(echecs === 0 ? 'TOUS LES TESTS T7 REUSSIS' : `${echecs} ECHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
