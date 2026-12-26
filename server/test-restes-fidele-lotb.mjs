// Test d'intégration — restes fidèle lot B (16/12) : cotisation
// non configurée / inactive / active (GET /moi/cotisation), liste
// des membres réels de ma cellule (GET /moi/cellule, isolation),
// notifications ciblées du fidèle (GET /moi/notifications).
// Base fraîche créée puis vidée par le test, schéma + migrations
// par le vrai moteur, API démarrée, appels HTTP. EXEMPLE seulement.
//
// Usage : `node server/test-restes-fidele-lotb.mjs` depuis la
// racine du dépôt. Variables : DATABASE_URL, PORT (défaut 4127).

import { spawn, execFile } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4127);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/test_restes_fidele_lotb';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
const JWT_SECRET = 'secret-test-restes-fidele-lotb-0123456789';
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
    env: {
      ...process.env,
      DATABASE_URL,
      PORT: String(PORT),
      JWT_SECRET,
      PAYMENT_SECRETS_KEY,
    },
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
          `INSERT INTO members (church_id, matricule, full_name, fonction, status)
           VALUES ($1, $2, $3, 'Fidèle', 'actif') RETURNING id`,
          [eglise, `M-EX-${suffixe}`, `Fidèle EXEMPLE ${suffixe}`],
        )
      )[0].id;
      const user = (
        await q(
          `INSERT INTO users (email, password_hash, full_name, member_id)
           VALUES ($1, $2, $3, $4) RETURNING id`,
          [`fidele-${suffixe}@example.ci`, hash, `Fidèle EXEMPLE ${suffixe}`, membre],
        )
      )[0].id;
      await q(
        `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, 'membre')`,
        [user, eglise],
      );
      const login = await appel('POST', '/auth/login', null, {
        identifiant: `fidele-${suffixe}@example.ci`,
        password: 'MotDePasse123!',
        channel: 'web', confirmation_13_ans_plus: true,
      });
      verifier(`login fidèle ${suffixe}`, login.statut === 200 && !!login.json?.token, login.texte);
      return { eglise, membre, user, jeton: login.json?.token };
    }
    const a = await preparer('1', 'ESC-9101', 'ESC-F-9101');
    const b = await preparer('2', 'ESC-9102', 'ESC-F-9102');

    // 1) Cotisation : config absente chez A (cas MEC SHILO possible),
    //    config inactive chez B, puis config active chez A.
    let r = await appel('GET', '/moi/cotisation', a.jeton);
    verifier('config absente : 200', r.statut === 200, r.texte);
    verifier(
      'config absente : non_configuree, montant et reste null',
      r.json?.statut === 'non_configuree' &&
        r.json?.configuree === false &&
        r.json?.montant_fcfa === null &&
        r.json?.reste_fcfa === null,
      JSON.stringify(r.json),
    );
    await q(
      `INSERT INTO cotisations_config (church_id, montant_fcfa, periodicite, actif)
       VALUES ($1, 5000, 'mensuelle', false)`,
      [b.eglise],
    );
    r = await appel('GET', '/moi/cotisation', b.jeton);
    verifier(
      'config inactive : configuree, actif false, non_configuree',
      r.json?.configuree === true &&
        r.json?.actif === false &&
        r.json?.statut === 'non_configuree' &&
        r.json?.montant_fcfa === 5000 &&
        r.json?.reste_fcfa === null,
      JSON.stringify(r.json),
    );
    await q(
      `INSERT INTO cotisations_config (church_id, montant_fcfa, periodicite, actif)
       VALUES ($1, 5000, 'mensuelle', true)`,
      [a.eglise],
    );
    r = await appel('GET', '/moi/cotisation', a.jeton);
    verifier(
      'config active : impayee, reste 5 000, échéance présente',
      r.json?.statut === 'impayee' &&
        r.json?.reste_fcfa === 5000 &&
        typeof r.json?.echeance === 'string',
      JSON.stringify(r.json),
    );

    // 2) Ma cellule : membres réels, isolation stricte.
    const cellule = (
      await q(
        `INSERT INTO cellules (church_id, nom, quartier, responsable_member_id, jour_reunion, heure_reunion)
         VALUES ($1, 'Cellule EXEMPLE', 'Bingerville', $2, 'Mercredi', '18 h') RETURNING id`,
        [a.eglise, a.membre],
      )
    )[0].id;
    await q(
      `INSERT INTO membre_cellules (church_id, member_id, cellule_id) VALUES ($1, $2, $3)`,
      [a.eglise, a.membre, cellule],
    );
    // Membre de A rattaché par cell_group seulement.
    await q(
      `INSERT INTO members (church_id, matricule, full_name, fonction, cell_group, status)
       VALUES ($1, 'M-EX-3', 'Membre Cellule EXEMPLE', 'Intercesseur', 'Cellule EXEMPLE', 'actif')`,
      [a.eglise],
    );
    // Membre de A sans cellule (cell_group vide) : exclu.
    await q(
      `INSERT INTO members (church_id, matricule, full_name, cell_group, status)
       VALUES ($1, 'M-EX-4', 'Sans Cellule EXEMPLE', '', 'actif')`,
      [a.eglise],
    );
    // Membre de B avec le même nom de cellule : exclu (autre église).
    await q(
      `UPDATE members SET cell_group = 'Cellule EXEMPLE' WHERE id = $1`,
      [b.membre],
    );
    r = await appel('GET', '/moi/cellule', a.jeton);
    verifier('GET /moi/cellule 200', r.statut === 200, r.texte);
    const noms = (r.json?.membres_liste ?? []).map((m) => m.full_name);
    verifier(
      'cellule : 2 membres réels listés',
      r.json?.membres === 2 && noms.length === 2,
      JSON.stringify(r.json),
    );
    verifier(
      'cellule : moi + membre cell_group, responsable en tête',
      noms[0] === 'Fidèle EXEMPLE 1' && noms.includes('Membre Cellule EXEMPLE'),
      JSON.stringify(noms),
    );
    verifier(
      'cellule : ni sans-cellule ni autre église',
      !noms.includes('Sans Cellule EXEMPLE') && !noms.includes('Fidèle EXEMPLE 2'),
      JSON.stringify(noms),
    );
    verifier(
      'cellule : fonction exposée, aucune coordonnée',
      (r.json?.membres_liste ?? []).every(
        (m) => 'fonction' in m && !('phone' in m) && !('email' in m) && !('birth_date' in m),
      ),
      JSON.stringify(r.json?.membres_liste),
    );
    r = await appel('GET', '/moi/cellule', b.jeton);
    verifier(
      'isolation : B sans cellule réelle, liste vide',
      r.json?.cellule === null && (r.json?.membres_liste ?? []).length === 0,
      JSON.stringify(r.json),
    );

    // 3) Notifications ciblées : seul le rappel chaîne échu paraît,
    //    non lu. Le rappel futur n'est pas encore une notification,
    //    il ne compte pas dans la cloche avant son heure. Annulée
    //    exclue, diffusion sans destinataire exclue, notification
    //    de B invisible pour A.
    const rappelEchu = (
      await q(
        `INSERT INTO notifications (church_id, user_id, canal, titre, message, statut, type, envoyer_le)
         VALUES ($1, $2, 'push', 'Chaîne de prière', 'Votre créneau commence à 5 h 00.', 'envoyee', 'chaine_priere', now() - interval '5 minutes')
         RETURNING id`,
        [a.eglise, a.user],
      )
    )[0].id;
    await q(
      `INSERT INTO notifications (church_id, user_id, canal, titre, message, statut, type, envoyer_le)
       VALUES ($1, $2, 'push', 'Chaîne de prière', 'Rappel futur.', 'en_attente', 'chaine_priere', now() + interval '2 hours')`,
      [a.eglise, a.user],
    );
    await q(
      `INSERT INTO notifications (church_id, user_id, canal, titre, message, statut, type)
       VALUES ($1, $2, 'push', 'Chaîne de prière', 'Annulée.', 'annulee', 'chaine_priere')`,
      [a.eglise, a.user],
    );
    await q(
      `INSERT INTO notifications (church_id, canal, titre, message, statut)
       VALUES ($1, 'push', 'Diffusion', 'Sans destinataire.', 'en_attente')`,
      [a.eglise],
    );
    await q(
      `INSERT INTO notifications (church_id, user_id, canal, titre, message, statut)
       VALUES ($1, $2, 'push', 'Pour B', 'Autre église.', 'en_attente')`,
      [b.eglise, b.user],
    );
    r = await appel('GET', '/moi/notifications', a.jeton);
    verifier('GET /moi/notifications 200', r.statut === 200, r.texte);
    const titres = (r.json?.notifications ?? []).map((n) => n.titre);
    verifier(
      'notifications : seul mon rappel chaîne',
      titres.length === 1 && titres[0] === 'Chaîne de prière',
      JSON.stringify(r.json),
    );
    verifier(
      'notifications : rappel échu non lu, futur absent',
      r.json?.notifications?.[0]?.id === rappelEchu &&
        r.json?.notifications?.[0]?.lue_at === null,
      JSON.stringify(r.json),
    );
    r = await appel('POST', `/moi/notifications/${rappelEchu}/lue`, a.jeton);
    verifier('notifications : marquer lue 200', r.statut === 200, r.texte);
    r = await appel('GET', '/moi/notifications', a.jeton);
    verifier(
      'notifications : lue_at posé après ouverture',
      r.json?.notifications?.length === 1 &&
        typeof r.json?.notifications?.[0]?.lue_at === 'string',
      JSON.stringify(r.json),
    );
    r = await appel('GET', '/moi/notifications', null);
    verifier('notifications : sans jeton 401', r.statut === 401, `statut=${r.statut}`);

    await db.end();
  } finally {
    api.kill();
  }
  if (echecs > 0) {
    console.log(`ECHECS : ${echecs}`);
    process.exit(1);
  }
  console.log('TOUT PASSE');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
