// Test d'intégration — tranche serveur fidèle (maquette refonte 15/12,
// contenus des onglets) : fonction et statut cotisation sur
// GET /moi/carte, GET /moi/cotisation (montant, périodicité, payé,
// reste, échéance, isolation), préférences de conversation par
// participant (migration 073 : épingler, archiver, silence).
// Base fraîche créée puis vidée par le test, schéma + migrations par le
// vrai moteur, API démarrée, appels HTTP. Données EXEMPLE seulement.
//
// Usage : `node server/test-fidele-serveur-maquette.mjs`
// Variables : DATABASE_URL (ou défaut local), PORT (défaut 4119).
// Si DATABASE_URL est manquant, la boucle CI crée la base d'après le
// nom du script ; le script recrée sinon sa propre base.

import { spawn, execFile } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4119);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/test_fidele_serveur_maquette';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
const JWT_SECRET = 'secret-test-fidele-serveur-maquette';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

async function appel(methode, chemin, jeton, corps) {
  const reponse = await fetch(`${BASE}${chemin}`, {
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

async function main() {
  const nomBase = `"${DB_NAME.replace(/"/g, '""')}"`;
  const admin = new Client({
    connectionString: 'postgres://postgres:postgres@127.0.0.1:5432/postgres',
  });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${nomBase}`);
  await admin.query(`CREATE DATABASE ${nomBase}`);
  await admin.end();

  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });

  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, PORT: String(PORT), JWT_SECRET, PAYMENT_SECRETS_KEY },
    stdio: 'pipe',
  });
  try {
    let pret = false;
    for (let i = 0; i < 40 && !pret; i += 1) {
      await sleep(500);
      try {
        const r = await fetch(`${BASE}/sante`);
        pret = r.ok;
      } catch {
        pret = false;
      }
    }
    verifier('API démarrée (/sante)', pret);
    if (!pret) return;

    const db = new Client({ connectionString: DATABASE_URL });
    await db.connect();
    const q = async (sql, p = []) => (await db.query(sql, p)).rows;

    const colonnes = await q(
      `SELECT column_name FROM information_schema.columns
        WHERE table_name = 'conversation_participants'
          AND column_name IN ('pinned_at', 'archived_at', 'notifications_muted')`,
    );
    verifier('migration 073 : 3 colonnes préférences', colonnes.length === 3);
    const mig = await q(
      `SELECT 1 FROM schema_migrations WHERE name = '073_preferences_conversation_participant'`,
    );
    verifier('migration 073 enregistrée', mig.length === 1);

    // Deux églises, un fidèle chacune, cotisation mensuelle 5 000.
    const hash = await argon2.hash('MotDePasse123!');
    async function preparer(suffixe, code, codeFidele) {
      const eglise = (
        await q(
          `INSERT INTO churches (code, code_fidele, name, city, status, fuseau_horaire)
           VALUES ($1, $2, $3, 'Bingerville', 'active', 'Africa/Abidjan') RETURNING id`,
          [code, codeFidele, `Église EXEMPLE ${suffixe}`],
        )
      )[0].id;
      const membre = (
        await q(
          `INSERT INTO members (church_id, matricule, full_name, phone, email, fonction, status)
           VALUES ($1, $2, $3, $4, $5, 'Chantre', 'actif') RETURNING id`,
          [
            eglise,
            `M-EX-${suffixe}`,
            `Fidèle EXEMPLE ${suffixe}`,
            `+22507000000${suffixe}`,
            `fidele-${suffixe}@example.ci`,
          ],
        )
      )[0].id;
      const user = (
        await q(
          `INSERT INTO users (email, password_hash, full_name, phone, member_id)
           VALUES ($1, $2, $3, $4, $5) RETURNING id`,
          [
            `fidele-${suffixe}@example.ci`,
            hash,
            `Fidèle EXEMPLE ${suffixe}`,
            `+22507000000${suffixe}`,
            membre,
          ],
        )
      )[0].id;
      await q(
        `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
        [user, eglise],
      );
      await q(
        `INSERT INTO cotisations_config (church_id, montant_fcfa, periodicite, actif)
         VALUES ($1, 5000, 'mensuelle', true)`,
        [eglise],
      );
      const login = await appel('POST', '/auth/login', null, {
        identifiant: `fidele-${suffixe}@example.ci`,
        password: 'MotDePasse123!',
        channel: 'web', confirmation_13_ans_plus: true,
      });
      verifier(`login fidèle ${suffixe}`, login.statut === 200 && !!login.json?.token, login.texte);
      return { eglise, membre, user, jeton: login.json?.token };
    }
    const a = await preparer('1', 'ESC-9001', 'ESC-F-9001');
    const b = await preparer('2', 'ESC-9002', 'ESC-F-9002');

    // A a payé 2 000 ce mois-ci (confirmé) + 5 000 le mois dernier ;
    // un paiement en attente ne compte pas.
    await q(
      `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status)
       VALUES ($1, $2, 'cotisation', 2000, 'wave', 'confirme')`,
      [a.eglise, a.membre],
    );
    await q(
      `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status, created_at)
       VALUES ($1, $2, 'cotisation', 5000, 'wave', 'confirme', now() - interval '40 days')`,
      [a.eglise, a.membre],
    );
    await q(
      `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status)
       VALUES ($1, $2, 'cotisation', 3000, 'wave', 'en_attente')`,
      [a.eglise, a.membre],
    );

    let r = await appel('GET', '/moi/cotisation', a.jeton);
    verifier('GET /moi/cotisation 200', r.statut === 200, r.texte);
    verifier('montant 5 000 mensuelle', r.json?.montant_fcfa === 5000 && r.json?.periodicite === 'mensuelle');
    verifier('payé période 2 000', r.json?.paye_periode_fcfa === 2000, JSON.stringify(r.json));
    verifier('reste 3 000', r.json?.reste_fcfa === 3000);
    verifier('total versé 7 000', r.json?.total_verse_fcfa === 7000);
    verifier('statut partielle', r.json?.statut === 'partielle');
    verifier(
      'échéance = dernier jour du mois',
      typeof r.json?.echeance === 'string' &&
        r.json.echeance.startsWith(r.json.periode) &&
        Number(r.json.echeance.slice(8, 10)) >= 28,
      JSON.stringify(r.json),
    );

    r = await appel('GET', '/moi/cotisation', b.jeton);
    verifier('isolation : B impayée, reste 5 000', r.json?.statut === 'impayee' && r.json?.reste_fcfa === 5000, JSON.stringify(r.json));
    verifier('isolation : B total versé 0', r.json?.total_verse_fcfa === 0);

    r = await appel('GET', '/moi/carte', a.jeton);
    verifier('GET /moi/carte 200', r.statut === 200, r.texte);
    verifier('carte : fonction Chantre', r.json?.member?.fonction === 'Chantre');
    verifier(
      'carte : statut cotisation partielle, reste 3 000',
      r.json?.cotisation?.statut === 'partielle' && r.json?.cotisation?.reste_fcfa === 3000,
      JSON.stringify(r.json?.cotisation),
    );

    // Conversation directe A <-> second membre de A ; B n'y est pas.
    const autre = (
      await q(
        `INSERT INTO members (church_id, matricule, full_name, status)
         VALUES ($1, 'M-EX-9', 'Autre EXEMPLE', 'actif') RETURNING id`,
        [a.eglise],
      )
    )[0].id;
    const conv = (
      await q(
        `INSERT INTO conversations (church_id, type, title, created_by)
         VALUES ($1, 'directe', NULL, $2) RETURNING id`,
        [a.eglise, a.user],
      )
    )[0].id;
    for (const m of [a.membre, autre]) {
      await q(
        `INSERT INTO conversation_participants (conversation_id, church_id, member_id)
         VALUES ($1, $2, $3)`,
        [conv, a.eglise, m],
      );
    }

    r = await appel('PATCH', `/messagerie/conversations/${conv}/preferences`, a.jeton, {
      epingler: true,
      silence: true,
    });
    verifier('PATCH préférences épingler+silence 200', r.statut === 200, r.texte);
    verifier('pinned_at posé', !!r.json?.pinned_at);
    verifier('notifications_muted vrai', r.json?.notifications_muted === true);
    verifier('archived_at null', r.json?.archived_at === null);

    r = await appel('GET', '/messagerie/conversations', a.jeton);
    const ligne = Array.isArray(r.json) ? r.json.find((c) => c.id === conv) : null;
    verifier('liste : préférences présentes', !!ligne && !!ligne.pinned_at && ligne.notifications_muted === true, JSON.stringify(ligne));

    r = await appel('PATCH', `/messagerie/conversations/${conv}/preferences`, a.jeton, {
      archiver: true,
    });
    verifier('PATCH archiver 200', r.statut === 200 && !!r.json?.archived_at, r.texte);
    verifier('épinglage conservé après archivage', !!r.json?.pinned_at);

    r = await appel('PATCH', `/messagerie/conversations/${conv}/preferences`, b.jeton, {
      epingler: false,
    });
    verifier('isolation : B reçoit 404', r.statut === 404, `statut=${r.statut}`);

    r = await appel('PATCH', `/messagerie/conversations/${conv}/preferences`, a.jeton, {});
    verifier('corps vide 400', r.statut === 400, `statut=${r.statut}`);

    // Les préférences de A ne touchent pas l'autre participant.
    const prefsAutre = await q(
      `SELECT pinned_at, archived_at, notifications_muted
         FROM conversation_participants
        WHERE conversation_id = $1 AND member_id = $2`,
      [conv, autre],
    );
    verifier(
      'autre participant intact',
      prefsAutre[0].pinned_at === null &&
        prefsAutre[0].archived_at === null &&
        prefsAutre[0].notifications_muted === false,
    );

    await db.end();
  } finally {
    api.kill();
  }
  console.log(echecs === 0 ? 'TOUT PASSE' : `${echecs} ÉCHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
