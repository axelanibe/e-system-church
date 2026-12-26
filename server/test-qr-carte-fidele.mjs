// Test d'intégration — lot C, QR carte fidèle sans code de tutelle
// (écart E-01) : nouveau QR matricule seul accepté au pointage,
// ancien QR `CODE:MATRICULE` et ancien JSON portefeuille toujours
// acceptés (compatibilité lecture), QR d'une autre église refusé
// même si le matricule existe dans l'église de la session,
// isolation (matricule d'une autre église introuvable), check-in
// enfant avec QR parent ancien/nouveau, et aucun code de tutelle
// renvoyé au fidèle par GET /moi/carte ni /moi/carte/portefeuille.
// Base fraîche créée puis vidée par le test, schéma + migrations
// par le vrai moteur, API démarrée, appels HTTP. Données EXEMPLE.
//
// Usage : `node server/test-qr-carte-fidele.mjs` (après build)
// Variables : DATABASE_URL (ou défaut local), PORT (défaut 4121).

import { spawn, execFile } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4121);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/test_qr_carte_fidele';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
const JWT_SECRET = 'secret-test-qr-carte-fidele-0123456789';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

// Codes EXEMPLE seulement, jamais de vrai code d'église.
const CODE_A = 'ESC-9101';
const CODE_B = 'ESC-9102';

let echecs = 0;
let total = 0;
function verifier(nom, condition, detail = '') {
  total += 1;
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
    const hash = await argon2.hash('MotDePasse123!');

    async function eglise(code, codeFidele, nom) {
      return (
        await q(
          `INSERT INTO churches (code, code_fidele, name, city, commune, status, fuseau_horaire)
           VALUES ($1, $2, $3, 'Bingerville', 'Bingerville', 'active', 'Africa/Abidjan')
           RETURNING id`,
          [code, codeFidele, nom],
        )
      )[0].id;
    }
    async function membre(churchId, matricule, nom) {
      return (
        await q(
          `INSERT INTO members (church_id, matricule, full_name, fonction, status)
           VALUES ($1, $2, $3, 'Chantre', 'actif') RETURNING id`,
          [churchId, matricule, nom],
        )
      )[0].id;
    }
    async function utilisateur(email, churchId, role, memberId = null) {
      const id = (
        await q(
          `INSERT INTO users (email, password_hash, full_name, member_id)
           VALUES ($1, $2, 'Utilisateur EXEMPLE', $3) RETURNING id`,
          [email, hash, memberId],
        )
      )[0].id;
      await q(
        `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
        [id, churchId, role],
      );
      const login = await appel('POST', '/auth/login', null, {
        identifiant: email,
        password: 'MotDePasse123!',
        channel: 'web', confirmation_13_ans_plus: true,
      });
      verifier(`login ${email}`, login.statut === 200 && !!login.json?.token, login.texte);
      return { id, jeton: login.json?.token };
    }
    async function culte(churchId, titre) {
      return (
        await q(
          `INSERT INTO cultes (church_id, titre, date_heure)
           VALUES ($1, $2, now()) RETURNING id`,
          [churchId, titre],
        )
      )[0].id;
    }

    const egliseA = await eglise(CODE_A, 'ESC-F-9101', 'Église EXEMPLE A');
    const egliseB = await eglise(CODE_B, 'ESC-F-9102', 'Église EXEMPLE B');
    const adminA = await utilisateur('admin-a@example.ci', egliseA, 'admin_eglise');

    // Fidèle A (compte membre lié) + membres à pointer, un par format.
    const fideleA = await membre(egliseA, 'M-EX-9101', 'Fidèle EXEMPLE A');
    const compteFideleA = await utilisateur(
      'fidele-a@example.ci',
      egliseA,
      'membre',
      fideleA,
    );
    await membre(egliseA, 'M-EX-9102', 'Ancien QR EXEMPLE');
    await membre(egliseA, 'M-EX-9103', 'Nouveau QR EXEMPLE');
    await membre(egliseA, 'M-EX-9104', 'JSON QR EXEMPLE');
    const parentA = await membre(egliseA, 'M-EX-9105', 'Parent EXEMPLE');
    const enfantA = await membre(egliseA, 'M-EX-9106', 'Enfant EXEMPLE');
    await q(
      `INSERT INTO liens_parent_enfant (church_id, parent_member_id, enfant_member_id, lien, statut)
       VALUES ($1, $2, $3, 'pere', 'valide')`,
      [egliseA, parentA, enfantA],
    );
    // Membre de B, matricule absent de A : isolation.
    await membre(egliseB, 'M-EX-9201', 'Membre EXEMPLE B');

    const culteA = await culte(egliseA, 'Culte EXEMPLE A');
    const pointer = (matricule) =>
      appel('POST', '/presences/pointer', adminA.jeton, {
        matricule,
        culte_id: culteA,
        statut: 'present',
        mode: 'scan_qr',
      });

    // 1. Ancien QR CODE:MATRICULE de la même église : accepté.
    let r = await pointer(`${CODE_A}:M-EX-9102`);
    verifier('ancien QR CODE:MATRICULE accepté', r.statut === 200, r.texte);

    // 2. Nouveau QR matricule seul : accepté.
    r = await pointer('M-EX-9103');
    verifier('nouveau QR matricule seul accepté', r.statut === 200, r.texte);

    // 3. Ancien JSON portefeuille de la même église : accepté.
    r = await pointer(
      JSON.stringify({ type: 'carte_membre', matricule: 'M-EX-9104', eglise: CODE_A }),
    );
    verifier('ancien JSON portefeuille accepté', r.statut === 200, r.texte);

    // 4. Ancien QR d'une autre église, matricule existant aussi en A :
    //    refusé 403, code jamais renvoyé, aucun pointage créé.
    r = await pointer(`${CODE_B}:M-EX-9101`);
    verifier('QR autre église refusé 403', r.statut === 403 && r.json?.error === 'autre_eglise', r.texte);
    verifier('refus sans révéler le code lu', !r.texte.includes(CODE_B), r.texte);
    const presencesFidele = await q(
      `SELECT count(*)::int AS n FROM presences WHERE church_id = $1 AND member_id = $2`,
      [egliseA, fideleA],
    );
    verifier('aucun pointage créé par le QR refusé', presencesFidele[0].n === 0);

    // 5. Nouveau QR d'un membre d'une autre église : introuvable ici.
    r = await pointer('M-EX-9201');
    verifier('isolation : matricule de B refusé en A (404)', r.statut === 404, r.texte);

    // 6. Payload illisible : 400, pas de pointage.
    r = await pointer('{"type":"autre","matricule":"M-EX-9101"}');
    verifier('payload invalide refusé 400', r.statut === 400, r.texte);

    // 7. Fidèle : /moi/carte sans code de tutelle, code fidèle présent.
    r = await appel('GET', '/moi/carte', compteFideleA.jeton);
    verifier('GET /moi/carte 200', r.statut === 200, r.texte);
    verifier('carte fidèle : pas de champ code (tutelle)', r.json?.church && !('code' in r.json.church), r.texte);
    verifier('carte fidèle : code_fidele présent', r.json?.church?.code_fidele === 'ESC-F-9101', r.texte);
    verifier('carte fidèle : code tutelle absent du corps', !r.texte.includes(CODE_A), r.texte);

    // 8. Fidèle : portefeuille sans code, qr_donnees = matricule seul.
    r = await appel('GET', '/moi/carte/portefeuille', compteFideleA.jeton);
    verifier('GET /moi/carte/portefeuille 200', r.statut === 200, r.texte);
    verifier('portefeuille : pas de eglise_code', r.json && !('eglise_code' in r.json), r.texte);
    verifier('portefeuille : qr_donnees matricule seul', r.json?.qr_donnees === 'M-EX-9101', r.texte);
    verifier('portefeuille : code tutelle absent du corps', !r.texte.includes(CODE_A), r.texte);

    // 9. Check-in enfant : QR parent ancien d'une autre église refusé,
    //    puis nouveau QR parent (matricule seul) accepté, sortie idem.
    r = await appel('POST', '/checkins-enfants/checkin', adminA.jeton, {
      enfant_member_id: enfantA,
      parent_member_id: parentA,
      code_parent: `${CODE_B}:M-EX-9105`,
      code_enfant: 'KIDS-AB12',
    });
    verifier('check-in QR parent autre église refusé 403', r.statut === 403, r.texte);
    verifier('check-in refus sans révéler le code', !r.texte.includes(CODE_B), r.texte);

    r = await appel('POST', '/checkins-enfants/checkin', adminA.jeton, {
      enfant_member_id: enfantA,
      parent_member_id: parentA,
      code_parent: 'M-EX-9105',
      code_enfant: 'KIDS-AB12',
    });
    verifier('check-in nouveau QR parent accepté 201', r.statut === 201, r.texte);
    const checkinId = r.json?.id;
    const secretSortie = r.json?.secret_sortie;

    r = await appel('POST', `/checkins-enfants/${checkinId}/sortie`, adminA.jeton, {
      code_enfant: 'KIDS-AB12',
      code_parent: `${CODE_A}:M-EX-9105`,
      secret_sortie: secretSortie,
    });
    verifier('sortie ancien QR parent même église acceptée', r.statut === 200, r.texte);

    await db.end();
  } finally {
    api.kill();
  }
  console.log(`\n${total - echecs}/${total} vérifications vertes`);
  if (echecs > 0) process.exit(1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
