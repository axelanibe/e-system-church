// Sécurité lien réinitialisation admin.
// Admin limité à sa propre église. Rôles Plateforme toujours exclus,
// même si le compte possède aussi un rôle ordinaire dans cette église.
// Usage racine dépôt, après build serveur :
// node server/test-securite-lien-reinitialisation.mjs
// PostgreSQL local requis, utilisateur postgres.

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const JWT_SECRET = 'test-secret-lien-reinit-32-caracteres';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_lien_reinit';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

async function baseAdmin(sql) {
  const admin = new Client({ connectionString: ADMIN });
  await admin.connect();
  try {
    await admin.query(sql);
  } finally {
    await admin.end();
  }
}

async function main() {
  const port = Number(process.env.PORT ?? 4113);
  const base = `http://127.0.0.1:${port}`;
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  await baseAdmin(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  await baseAdmin(`CREATE DATABASE ${NOM_DB}`);
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl },
  });

  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: {
      ...process.env,
      DATABASE_URL: databaseUrl,
      PORT: String(port),
      JWT_SECRET,
      PAYMENT_SECRETS_KEY,
    },
    stdio: 'pipe',
  });
  let pool = null;
  try {
    let pret = false;
    for (let i = 0; i < 40 && !pret; i += 1) {
      await sleep(500);
      try {
        pret = (await fetch(`${base}/sante`)).ok;
      } catch {
        pret = false;
      }
    }
    verifier('API démarrée', pret);
    if (!pret) return;

    pool = new Client({ connectionString: databaseUrl });
    await pool.connect();

    async function appel(methode, chemin, jeton, corps) {
      const reponse = await fetch(`${base}${chemin}`, {
        method: methode,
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
      const r = await appel('POST', '/auth/login', null, {
        email,
        password: motDePasse,
      });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    }

    const egliseA = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Église A lien', city: 'Abidjan' },
      admin: {
        full_name: 'Admin A lien',
        email: 'admin-a-lien@example.com',
        password: 'MotDePasse123!',
      },
    });
    verifier('inscription église A', egliseA.statut === 201, egliseA.texte);
    const jetonAdminA = egliseA.json?.token;
    const egliseIdA = egliseA.json?.church?.id;

    const egliseB = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Église B lien', city: 'Bouaké' },
      admin: {
        full_name: 'Admin B lien',
        email: 'admin-b-lien@example.com',
        password: 'MotDePasse123!',
      },
    });
    verifier('inscription église B', egliseB.statut === 201, egliseB.texte);
    const egliseIdB = egliseB.json?.church?.id;

    const hash = await argon2.hash('Test1234!');
    async function creerCompte(email, roles, motDePasseHash = hash) {
      const { rows } = await pool.query(
        `INSERT INTO users (email, password_hash, full_name)
         VALUES ($1, $2, $3) RETURNING id`,
        [email, motDePasseHash, email],
      );
      for (const [churchId, role] of roles) {
        await pool.query(
          `INSERT INTO church_users (user_id, church_id, role)
           VALUES ($1, $2, $3)`,
          [rows[0].id, churchId, role],
        );
      }
      return rows[0].id;
    }

    await creerCompte('membre-a-lien@example.com', [[egliseIdA, 'membre']]);
    const jetonMembre = await login('membre-a-lien@example.com');

    const hashSuper = await argon2.hash('AncienMot123!');
    await creerCompte(
      'super-admin-lien@example.com',
      [
        [egliseIdA, 'membre'],
        [egliseIdB, 'super_admin'],
      ],
      hashSuper,
    );
    await creerCompte('aide-plateforme-lien@example.com', [
      [egliseIdA, 'aide_plateforme'],
    ]);

    const demanderLien = (jeton, email) =>
      appel('POST', '/auth/admin/lien-reinitialisation', jeton, { email });

    const r1 = await demanderLien(jetonAdminA, 'membre-a-lien@example.com');
    verifier(
      'admin vers membre propre église, 200 lien',
      r1.statut === 200 &&
        typeof r1.json?.lien === 'string' &&
        typeof r1.json?.expires_at === 'string',
      r1.texte,
    );
    const jetonReset = new URL(r1.json?.lien ?? '', base).searchParams.get(
      'token',
    );
    verifier('jeton extrait du lien', Boolean(jetonReset), r1.json?.lien ?? '');
    const reset = await appel('POST', '/auth/reinitialiser-mot-de-passe', null, {
      token: jetonReset,
      mot_de_passe: 'NouveauMot123!',
    });
    verifier('réinitialisation membre, 200', reset.statut === 200, reset.texte);
    const loginNouveau = await appel('POST', '/auth/login', null, {
      email: 'membre-a-lien@example.com',
      password: 'NouveauMot123!',
    });
    verifier(
      'connexion nouveau mot de passe, 200',
      loginNouveau.statut === 200,
      loginNouveau.texte,
    );

    const r2 = await demanderLien(jetonAdminA, 'admin-b-lien@example.com');
    verifier('admin vers autre église, 404', r2.statut === 404, r2.texte);

    const r3 = await demanderLien(
      jetonAdminA,
      'super-admin-lien@example.com',
    );
    verifier(
      'admin vers super_admin membre local, 404',
      r3.statut === 404,
      r3.texte,
    );
    const loginSuper = await appel('POST', '/auth/login', null, {
      email: 'super-admin-lien@example.com',
      password: 'AncienMot123!',
    });
    verifier(
      'super_admin ancien mot de passe intact',
      loginSuper.statut === 200,
      loginSuper.texte,
    );

    const r4 = await demanderLien(
      jetonAdminA,
      'aide-plateforme-lien@example.com',
    );
    verifier('admin vers aide Plateforme, 404', r4.statut === 404, r4.texte);

    const r5 = await demanderLien(jetonAdminA, 'inconnu-lien@example.com');
    verifier('admin vers inconnu, même 404', r5.statut === 404, r5.texte);

    const r6 = await demanderLien(
      loginNouveau.json?.token,
      'membre-a-lien@example.com',
    );
    verifier('membre appelant route admin, 403', r6.statut === 403, r6.texte);
  } finally {
    if (pool) await pool.end().catch(() => undefined);
    api.kill();
    await once(api, 'exit').catch(() => undefined);
    await baseAdmin(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  }

  console.log(echecs === 0 ? 'TOUS LES TESTS PASSENT' : `${echecs} ECHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
