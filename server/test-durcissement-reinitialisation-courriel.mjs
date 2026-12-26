// Durcissement réinitialisation par courriel.
// Réponse identique, jetons invalidés, validité 1 heure, limites
// persistantes courriel et IP, expéditeur, Reply-To, HTML et texte.
// Aucun vrai courriel, transport mémoire seulement.
// Usage racine dépôt, après build serveur :
// node server/test-durcissement-reinitialisation-courriel.mjs
// PostgreSQL local requis, utilisateur postgres.

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import nodemailer from 'nodemailer';
import { createHash } from 'node:crypto';
import {
  EXPEDITEUR_E_SYSTEM,
  REPONSE_E_SYSTEM,
  sendMail,
  setTransportCourrielPourTests,
} from './dist/mailer.js';

const exec = promisify(execFile);
const JWT_SECRET = 'test-secret-reset-courriel-32-caracteres';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_reset_courriel';
const COURRIEL = 'admin-reset-courriel@example.com';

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

async function testerMailer() {
  const transport = nodemailer.createTransport({
    streamTransport: true,
    buffer: true,
  });
  const captures = [];
  const envoyerOrigine = transport.sendMail.bind(transport);
  transport.sendMail = async (mail) => {
    const info = await envoyerOrigine(mail);
    captures.push(info);
    return info;
  };
  setTransportCourrielPourTests(transport);
  try {
    const ok = await sendMail(
      'membre@example.com',
      'Réinitialisation',
      'Texte valable 1 heure',
      [],
      {
        from: EXPEDITEUR_E_SYSTEM,
        replyTo: REPONSE_E_SYSTEM,
        html: '<p>HTML valable 1 heure</p>',
      },
    );
    // En-tête logo allonge le HTML, quoted-printable coupe les lignes
    // par « =\n » au milieu des phrases. Normaliser avant recherche.
    const message = String(captures[0]?.message ?? '').replace(/=\r?\n/g, '');
    verifier('mailer envoi simulé', ok === true);
    verifier(
      'expéditeur e-System Church support',
      message.includes('"e-System Church" <support@connexionprophetique.com>'),
      message.slice(0, 500),
    );
    verifier(
      'Reply-To alias e-system',
      message.includes('Reply-To: e-system@connexionprophetique.com'),
      message.slice(0, 500),
    );
    verifier(
      'texte et HTML présents',
      message.includes('Texte valable 1 heure') &&
        message.includes('HTML valable 1 heure'),
      message.slice(0, 1000),
    );
    verifier(
      'logo pro en-tête HTML',
      message.includes('/icons/Icon-192.png?v=3Dlogo-pro') &&
        message.includes('alt=3D"e-System Church"'),
      message.slice(0, 1000),
    );
  } finally {
    setTransportCourrielPourTests(null);
  }
}

async function main() {
  await testerMailer();

  const port = Number(process.env.PORT ?? 4114);
  const base = `http://127.0.0.1:${port}`;
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  await baseAdmin(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  await baseAdmin(`CREATE DATABASE ${NOM_DB}`);
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl },
  });

  let api = null;
  let pool = null;

  async function demarrerApi() {
    api = spawn('node', ['dist/index.js'], {
      cwd: 'server',
      env: {
        ...process.env,
        DATABASE_URL: databaseUrl,
        PORT: String(port),
        JWT_SECRET,
        PAYMENT_SECRETS_KEY,
        NODE_ENV: 'test',
        MAIL_TRANSPORT: 'stream',
        APP_URL: 'https://e-system-church-web.onrender.com',
      },
      stdio: 'pipe',
    });
    for (let i = 0; i < 40; i += 1) {
      await sleep(500);
      try {
        if ((await fetch(`${base}/sante`)).ok) return true;
      } catch {
        // Attendre le démarrage.
      }
    }
    return false;
  }

  async function arreterApi() {
    if (!api) return;
    api.kill();
    await once(api, 'exit').catch(() => undefined);
    api = null;
  }

  async function appel(methode, chemin, jeton, corps, ip) {
    const reponse = await fetch(`${base}${chemin}`, {
      method: methode,
      headers: {
        'content-type': 'application/json',
        ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
        ...(ip ? { 'x-forwarded-for': ip } : {}),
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

  const oublier = (email, ip) =>
    appel('POST', '/auth/mot-de-passe-oublie', null, { email }, ip);

  async function attendreJetons(nombre) {
    for (let i = 0; i < 40; i += 1) {
      const { rows } = await pool.query(
        `SELECT id, expires_at, used_at,
                extract(epoch FROM (expires_at - created_at)) / 60 AS minutes
           FROM auth_tokens
          WHERE type = 'reinitialisation'
          ORDER BY created_at, id`,
      );
      if (rows.length >= nombre) return rows;
      await sleep(250);
    }
    return [];
  }

  try {
    verifier('API démarrée', await demarrerApi());
    pool = new Client({ connectionString: databaseUrl });
    await pool.connect();

    const inscription = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
      eglise: { name: 'Église reset courriel', city: 'Abidjan' },
      admin: {
        full_name: 'Admin reset courriel',
        email: COURRIEL,
        password: 'MotDePasse123!',
      },
    });
    verifier('inscription compte connu', inscription.statut === 201, inscription.texte);
    const jetonAdmin = inscription.json?.token;

    const inconnu = await oublier('inconnu-reset@example.com', '198.51.100.1');
    const connu = await oublier(COURRIEL, '198.51.100.2');
    verifier(
      'réponse connu inconnu strictement identique',
      inconnu.statut === 200 &&
        connu.statut === inconnu.statut &&
        connu.texte === inconnu.texte &&
        !connu.texte.includes('email_envoye'),
      `${inconnu.texte} / ${connu.texte}`,
    );

    let jetons = await attendreJetons(1);
    verifier('premier jeton créé en arrière-plan', jetons.length === 1);
    verifier(
      'validité jeton une heure',
      Number(jetons[0]?.minutes) > 59 && Number(jetons[0]?.minutes) <= 60,
      String(jetons[0]?.minutes),
    );

    const deuxieme = await oublier(COURRIEL, '198.51.100.3');
    verifier('deuxième demande acceptée', deuxieme.statut === 200, deuxieme.texte);
    jetons = await attendreJetons(2);
    verifier(
      'nouvelle demande invalide ancien jeton',
      jetons.length === 2 &&
        jetons[0].used_at !== null &&
        jetons[1].used_at === null,
      JSON.stringify(jetons),
    );

    const lienAdmin = await appel(
      'POST',
      '/auth/admin/lien-reinitialisation',
      jetonAdmin,
      { email: COURRIEL },
    );
    verifier('lien admin aucun brut retourné', (lienAdmin.statut === 200 || lienAdmin.statut === 502) && !lienAdmin.json?.lien, lienAdmin.texte);
    const jetonBrut = new URL(lienAdmin.json?.lien ?? '', base).searchParams.get(
      'token',
    );
    jetons = await attendreJetons(3);
    verifier(
      'demande admin invalide jetons précédents, échec courriel invalide nouveau',
      jetons.length === 3 &&
        jetons[1].used_at !== null &&
        (lienAdmin.statut === 200 ? jetons[2].used_at === null : jetons[2].used_at !== null),
      JSON.stringify(jetons),
    );

    const { rows: codeRows } = await pool.query(
      `SELECT user_id, code_hash FROM auth_tokens
        WHERE type = 'reinitialisation' AND code_hash IS NOT NULL
        ORDER BY created_at DESC LIMIT 1`,
    );
    verifier(
      'code courriel hashé seulement en base',
      /^[0-9a-f]{64}$/.test(codeRows[0]?.code_hash ?? ''),
      JSON.stringify(codeRows),
    );
    const codeConnu = '123456';
    await pool.query(
      `UPDATE auth_tokens SET code_hash = $1, code_attempts = 0
        WHERE user_id = $2 AND type = 'reinitialisation' AND used_at IS NULL`,
      [
        createHash('sha256')
          .update(`reset-code:${codeRows[0].user_id}:${codeConnu}`)
          .digest('hex'),
        codeRows[0].user_id,
      ],
    );
    const codeFaux = await appel(
      'POST',
      '/auth/reinitialiser-mot-de-passe-code',
      null,
      { email: COURRIEL, code: '000000', mot_de_passe: 'NouveauMot123!' },
    );
    verifier('code faux refusé', codeFaux.statut === 400, codeFaux.texte);
    const reset = await appel(
      'POST',
      '/auth/reinitialiser-mot-de-passe-code',
      null,
      { email: COURRIEL, code: codeConnu, mot_de_passe: 'NouveauMot123!' },
    );
    verifier('réinitialisation par code réussie', reset.statut === 200, reset.texte);
    const codeReutilise = await appel(
      'POST',
      '/auth/reinitialiser-mot-de-passe-code',
      null,
      { email: COURRIEL, code: codeConnu, mot_de_passe: 'AutreMot123!' },
    );
    verifier('code réutilisé refusé', codeReutilise.statut === 400, codeReutilise.texte);
    const { rows: apresReset } = await pool.query(
      `SELECT count(*) FILTER (WHERE used_at IS NULL)::int AS actifs
         FROM auth_tokens WHERE type = 'reinitialisation'`,
    );
    verifier(
      'tous jetons invalidés après réinitialisation',
      apresReset[0].actifs === 0,
      JSON.stringify(apresReset),
    );
    const reutilise = await appel(
      'POST',
      '/auth/reinitialiser-mot-de-passe',
      null,
      { token: jetonBrut, mot_de_passe: 'AutreMot123!' },
    );
    verifier('jeton réutilisé refusé', reutilise.statut === 400, reutilise.texte);

    // Compte connu, deux demandes déjà comptées. Trois autres passent,
    // la sixième dans l'heure est refusée.
    for (let i = 4; i <= 6; i += 1) {
      const r = await oublier(COURRIEL, `198.51.100.${i}`);
      verifier(`demande courriel connu ${i - 1}`, r.statut === 200, r.texte);
    }
    const limiteConnu = await oublier(COURRIEL, '198.51.100.7');
    verifier('limite courriel connu 429', limiteConnu.statut === 429, limiteConnu.texte);

    // Même comptage pour un courriel inconnu, même réponse de limite.
    for (let i = 8; i <= 11; i += 1) {
      const r = await oublier('inconnu-reset@example.com', `198.51.100.${i}`);
      verifier(`demande courriel inconnu ${i - 6}`, r.statut === 200, r.texte);
    }
    const limiteInconnu = await oublier(
      'inconnu-reset@example.com',
      '198.51.100.12',
    );
    verifier(
      'limite courriel inconnu réponse identique',
      limiteInconnu.statut === limiteConnu.statut &&
        limiteInconnu.texte === limiteConnu.texte,
      `${limiteConnu.texte} / ${limiteInconnu.texte}`,
    );

    // Limite IP, vingt courriels distincts passent, le suivant refuse.
    let ipOk = true;
    for (let i = 1; i <= 20; i += 1) {
      const r = await oublier(`ip-reset-${i}@example.com`, '203.0.113.50');
      ipOk = ipOk && r.statut === 200;
    }
    verifier('vingt demandes même IP acceptées', ipOk);
    const limiteIp = await oublier('ip-reset-21@example.com', '203.0.113.50');
    verifier('limite IP 429', limiteIp.statut === 429, limiteIp.texte);

    const { rows: demandes } = await pool.query(
      `SELECT email_hash, ip_hash FROM password_reset_requests LIMIT 1`,
    );
    verifier(
      'demandes stockées en empreintes seulement',
      /^[0-9a-f]{64}$/.test(demandes[0]?.email_hash ?? '') &&
        /^[0-9a-f]{64}$/.test(demandes[0]?.ip_hash ?? ''),
      JSON.stringify(demandes),
    );

    await arreterApi();
    verifier('API redémarrée', await demarrerApi());
    const limiteApresRedemarrage = await oublier(
      'ip-reset-apres-redemarrage@example.com',
      '203.0.113.50',
    );
    verifier(
      'limite IP persistante après redémarrage',
      limiteApresRedemarrage.statut === 429,
      limiteApresRedemarrage.texte,
    );
  } finally {
    if (pool) await pool.end().catch(() => undefined);
    await arreterApi();
    await baseAdmin(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  }

  console.log(echecs === 0 ? 'TOUS LES TESTS PASSENT' : `${echecs} ECHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
