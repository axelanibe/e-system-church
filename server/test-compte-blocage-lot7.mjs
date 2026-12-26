// Test d'intégration lot 7 refonte : profil modifiable, suppression
// de compte, blocage messagerie. Même harnais que
// test-annexe-detail-mere.mjs : base fraîche, schéma et migrations
// par dist/migrate.js, API compilée dist/index.js.
// Usage : `node server/test-compte-blocage-lot7.mjs` depuis la racine,
// après `npm run build` dans server/. PostgreSQL local nécessaire.

import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { execFile } from 'node:child_process';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4118);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/e_system_church_test_compte_lot7';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
const JWT_SECRET = 'secret-de-test-compte-lot7-jamais-en-production';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const MDP = 'MotDePasse123!';

let echecs = 0;
let total = 0;
function verifier(nom, condition, detail = '') {
  total += 1;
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

  const direct = new Client({ connectionString: DATABASE_URL });
  await direct.connect();
  const q = async (sql, p = []) => (await direct.query(sql, p)).rows;

  const eglise = async (code, nom) =>
    (
      await q(
        `INSERT INTO churches (code, code_fidele, name, city, status)
         VALUES ($1, $2, $3, 'Abidjan', 'active') RETURNING id`,
        [code, `${code}-F`, nom],
      )
    )[0].id;
  const church = await eglise('ESC-LOT7', 'Église Lot 7 EXEMPLE');
  const autre = await eglise('ESC-LOT7B', 'Autre Église EXEMPLE');
  const solo = await eglise('ESC-LOT7C', 'Église Solo EXEMPLE');
  const course = await eglise('ESC-LOT7D', 'Église Course EXEMPLE');

  const hash = await argon2.hash(MDP);
  // Compte + fiche membre liée, comme un fidèle inscrit.
  const personne = async (email, nom, churchId, role, matricule) => {
    const m = (
      await q(
        `INSERT INTO members (church_id, matricule, full_name, email, status)
         VALUES ($1, $2, $3, $4, 'actif') RETURNING id`,
        [churchId, matricule, nom, email],
      )
    )[0].id;
    const u = (
      await q(
        `INSERT INTO users (email, password_hash, full_name, member_id)
         VALUES ($1, $2, $3, $4) RETURNING id`,
        [email, hash, nom, m],
      )
    )[0].id;
    await q(`UPDATE members SET user_id = $1 WHERE id = $2`, [u, m]);
    await q(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
      [u, churchId, role],
    );
    return { userId: u, memberId: m };
  };
  const a = await personne('a-lot7@example.com', 'AWA EXEMPLE', church, 'membre', 'M-L7-01');
  const b = await personne('b-lot7@example.com', 'BAKARY EXEMPLE', church, 'membre', 'M-L7-02');
  const adm = await personne('adm-lot7@example.com', 'ADMIN EXEMPLE', church, 'admin_eglise', 'M-L7-03');
  const etranger = await personne('x-lot7@example.com', 'ETRANGER EXEMPLE', autre, 'membre', 'M-L7-04');
  // Admin unique d'une église où un autre compte existe.
  const seul = await personne('seul-lot7@example.com', 'SEUL EXEMPLE', autre, 'admin_eglise', 'M-L7-05');
  // Admin unique sans aucun autre compte dans son église.
  const soloAdmin = await personne('solo-lot7@example.com', 'SOLO EXEMPLE', solo, 'admin_eglise', 'M-L7-06');
  // Deux administrateurs, suppression personnelle simultanée.
  const courseA = await personne('course-a-lot7@example.com', 'COURSE A EXEMPLE', course, 'admin_eglise', 'M-L7-07');
  const courseB = await personne('course-b-lot7@example.com', 'COURSE B EXEMPLE', course, 'admin_eglise', 'M-L7-08');

  await q(
    `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status, note)
     VALUES ($1, $2, 'dime', 10000, 'especes', 'confirme', 'Note personnelle EXEMPLE')`,
    [church, a.memberId],
  );

  const culte = (
    await q(
      `INSERT INTO cultes (church_id, titre, date_heure)
       VALUES ($1, 'Culte EXEMPLE', now()) RETURNING id`,
      [church],
    )
  )[0].id;
  await q(
    `INSERT INTO demandes_priere (church_id, member_id, demandeur_nom, sujet, details)
     VALUES ($1, $2, 'AWA EXEMPLE', 'Sujet EXEMPLE', 'Note EXEMPLE')`,
    [church, a.memberId],
  );
  await q(
    `INSERT INTO presences (church_id, culte_id, member_id)
     VALUES ($1, $2, $3)`,
    [church, culte, a.memberId],
  );
  await q(
    `INSERT INTO rendez_vous (church_id, member_id, date_souhaitee, motif)
     VALUES ($1, $2, CURRENT_DATE, 'Motif EXEMPLE')`,
    [church, a.memberId],
  );
  await q(
    `INSERT INTO messages_fidele (church_id, member_id, auteur, corps)
     VALUES ($1, $2, 'membre', 'Message EXEMPLE')`,
    [church, a.memberId],
  );
  await q(
    `INSERT INTO liens_parent_enfant
       (church_id, parent_member_id, enfant_member_id, lien, statut)
     VALUES ($1, $2, $3, 'mere', 'valide')`,
    [church, a.memberId, b.memberId],
  );
  await q(
    `INSERT INTO checkins_enfants
       (church_id, enfant_member_id, parent_member_id, code_enfant)
     VALUES ($1, $2, $3, 'KIDS-AB12')`,
    [church, b.memberId, a.memberId],
  );
  await q(
    `INSERT INTO enfants_ecodim (church_id, nom, parent_nom, telephone)
     VALUES ($1, 'ENFANT EXEMPLE', 'AWA NOUVEAU EXEMPLE', '+225708091011')`,
    [church],
  );
  await q(
    `INSERT INTO centre_accueil_demandes
       (church_id, type, nom, source, motif, partager_contact, telephone)
     VALUES ($1, 'priere', 'AWA NOUVEAU EXEMPLE', 'accueil',
             'Motif EXEMPLE', true, '+225708091011')`,
    [church],
  );
  const personnel = (
    await q(
      `INSERT INTO personnel
         (church_id, member_id, nom, identifiant_declaration, notes)
       VALUES ($1, $2, 'AWA EXEMPLE', 'ID-EXEMPLE', 'Note EXEMPLE')
       RETURNING id`,
      [church, a.memberId],
    )
  )[0].id;
  await q(
    `INSERT INTO paies_personnel
       (church_id, personnel_id, periode, net_a_payer_fcfa, bulletin_numero)
     VALUES ($1, $2, '2026-12', 100000, 'BUL-EXEMPLE')`,
    [church, personnel],
  );
  await q(
    `INSERT INTO documents_personnel (church_id, personnel_id, titre, notes)
     VALUES ($1, $2, 'Document EXEMPLE', 'Note EXEMPLE')`,
    [church, personnel],
  );
  await q(
    `INSERT INTO imports_generaux (church_id, user_id, type, nom_fichier)
     VALUES ($1, $2, 'finances', 'import-exemple.csv')`,
    [church, a.userId],
  );
  await q(
    `INSERT INTO sauvegardes
       (church_id, cree_par, taille_octets, empreinte, contenu_chiffre, iv, tag)
     VALUES ($1, $2, 10, 'ancienne-empreinte', 'ancien', 'iv', 'tag')`,
    [church, a.userId],
  );

  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, PORT: String(PORT), JWT_SECRET, PAYMENT_SECRETS_KEY },
    stdio: 'pipe',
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
    verifier('API démarrée (/sante)', pret);
    if (!pret) return;

    const login = async (email) => {
      const r = await appel('POST', '/auth/login', null, { email, password: MDP });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    };
    const tokA = await login('a-lot7@example.com');
    const tokB = await login('b-lot7@example.com');
    const tokSeul = await login('seul-lot7@example.com');
    const tokSolo = await login('solo-lot7@example.com');
    const tokCourseA = await login('course-a-lot7@example.com');
    const tokCourseB = await login('course-b-lot7@example.com');

    console.log('Âge minimum inscription :');
    let r = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Église Âge EXEMPLE', city: 'Abidjan' },
      admin: {
        full_name: 'ADMIN AGE EXEMPLE',
        email: 'age@example.com',
        password: MDP,
      },
    });
    verifier('organisation sans confirmation 13 ans refusée', r.statut === 400, r.texte.slice(0, 200));
    r = await appel('POST', '/auth/inscription-par-code', null, {
      nom_prenom: 'ENFANT EXEMPLE',
      email: 'enfant@example.com',
      mot_de_passe: MDP,
      code_eglise: 'ESC-LOT7-F',
      birth_date: '2020-01-01',
      confirmation_13_ans_plus: true,
    });
    verifier('membre moins 13 ans refusé', r.statut === 400, r.texte.slice(0, 200));

    console.log('Profil modifiable :');
    r = await appel('PATCH', '/moi/profil', tokA, {
      full_name: 'AWA NOUVEAU EXEMPLE',
      phone: '07 08 09 10 11',
    });
    verifier(
      'nom et téléphone modifiés, téléphone normalisé',
      r.statut === 200 &&
        r.json.user.full_name === 'AWA NOUVEAU EXEMPLE' &&
        r.json.user.phone === '+225708091011',
      r.texte.slice(0, 300),
    );
    const fiche = (await q(`SELECT full_name, phone FROM members WHERE id = $1`, [a.memberId]))[0];
    verifier(
      'fiche membre synchronisée',
      fiche.full_name === 'AWA NOUVEAU EXEMPLE' && fiche.phone === '+225708091011',
    );
    r = await appel('PATCH', '/moi/profil', tokA, { email: 'b-lot7@example.com' });
    verifier('e-mail déjà pris refusé 409', r.statut === 409, r.texte.slice(0, 200));
    r = await appel('PATCH', '/moi/profil', tokA, { phone: 'abc' });
    verifier('téléphone invalide refusé 400', r.statut === 400);
    r = await appel('PATCH', '/moi/profil', tokA, { email: '', phone: '' });
    verifier('retirer les deux contacts refusé 400', r.statut === 400);
    r = await appel('PATCH', '/moi/profil', null, { full_name: 'X Y' });
    verifier('sans jeton refusé 401', r.statut === 401);
    r = await appel('GET', '/moi', tokA);
    verifier(
      'GET /moi montre le nouveau nom',
      r.statut === 200 && r.json.user.full_name === 'AWA NOUVEAU EXEMPLE',
    );

    console.log('Blocage messagerie :');
    r = await appel('POST', '/messagerie/conversations', tokA, {
      type: 'directe',
      participant_member_ids: [b.memberId],
    });
    verifier('conversation directe créée', r.statut === 201, r.texte.slice(0, 200));
    const directe = r.json.id;
    r = await appel('POST', `/messagerie/conversations/${directe}/messages`, tokB, {
      content: 'Bonjour EXEMPLE',
    });
    verifier('message avant blocage accepté', r.statut === 201, r.texte.slice(0, 200));
    const messageB = r.json.id;

    r = await appel('POST', '/messagerie/blocages', tokA, { member_id: a.memberId });
    verifier('se bloquer soi-même refusé 400', r.statut === 400);
    r = await appel('POST', '/messagerie/blocages', tokA, { member_id: etranger.memberId });
    verifier('bloquer un membre d’une autre église refusé 404', r.statut === 404);
    r = await appel('POST', '/messagerie/blocages', tokA, { member_id: b.memberId });
    verifier('blocage posé 201', r.statut === 201, r.texte.slice(0, 200));
    r = await appel('GET', '/messagerie/blocages', tokA);
    verifier(
      'liste des bloqués nominative',
      r.statut === 200 && r.json.length === 1 && r.json[0].full_name === 'BAKARY EXEMPLE',
      r.texte.slice(0, 200),
    );
    r = await appel('GET', '/messagerie/blocages', tokB);
    verifier('le bloqué ne voit pas le blocage', r.statut === 200 && r.json.length === 0);
    r = await appel('POST', `/messagerie/conversations/${directe}/messages`, tokB, {
      content: 'Encore EXEMPLE',
    });
    verifier('envoi du bloqué en directe refusé 403', r.statut === 403);
    r = await appel('POST', `/messagerie/conversations/${directe}/messages`, tokA, {
      content: 'Moi aussi EXEMPLE',
    });
    verifier('envoi vers le bloqué en directe refusé 403', r.statut === 403);
    r = await appel('POST', '/messagerie/conversations', tokB, {
      type: 'directe',
      participant_member_ids: [a.memberId],
    });
    verifier('nouvelle directe du bloqué refusée 403', r.statut === 403);
    r = await appel('GET', `/messagerie/conversations/${directe}`, tokA);
    verifier(
      'détail conversation : participants et autre_bloque',
      r.statut === 200 && r.json.autre_bloque === true && r.json.participants.length === 2,
      r.texte.slice(0, 300),
    );
    r = await appel('GET', `/messagerie/conversations/${directe}/messages`, tokA);
    verifier(
      'message du bloqué masqué chez le bloqueur',
      r.statut === 200 && r.json.every((m) => !m.content.includes('Bonjour')),
      r.texte.slice(0, 300),
    );

    // Groupe : envoi possible, masqué chez le bloqueur seulement.
    r = await appel('POST', '/messagerie/conversations', tokB, {
      type: 'groupe_eglise',
      title: 'Groupe EXEMPLE',
      participant_member_ids: [a.memberId, adm.memberId],
    });
    const groupe = r.json.id;
    r = await appel('POST', `/messagerie/conversations/${groupe}/messages`, tokB, {
      content: 'Message de groupe EXEMPLE',
    });
    verifier('envoi en groupe malgré blocage accepté', r.statut === 201, r.texte.slice(0, 200));
    r = await appel('GET', `/messagerie/conversations/${groupe}/messages`, tokA);
    verifier(
      'groupe masqué chez le bloqueur',
      r.json.every((m) => !m.content.includes('groupe EXEMPLE')),
    );
    r = await appel('GET', `/messagerie/conversations/${groupe}/messages`, tokB);
    verifier(
      'groupe clair chez l’auteur',
      r.json.some((m) => m.content.includes('groupe EXEMPLE')),
    );

    // Signalement gardé malgré le blocage.
    r = await appel('POST', '/messagerie/signalements', tokA, {
      target_type: 'message',
      target_id: messageB,
      reason: 'spam',
    });
    verifier('signalement toujours possible', [200, 201].includes(r.statut), r.texte.slice(0, 200));

    r = await appel('DELETE', `/messagerie/blocages/${b.memberId}`, tokA);
    verifier('déblocage 200', r.statut === 200 && r.json.bloque === false);
    r = await appel('POST', `/messagerie/conversations/${directe}/messages`, tokB, {
      content: 'Après déblocage EXEMPLE',
    });
    verifier('envoi après déblocage accepté', r.statut === 201, r.texte.slice(0, 200));

    console.log('Suppression de compte :');
    r = await appel('DELETE', '/moi/compte', tokSeul, { mot_de_passe: MDP });
    verifier(
      'admin unique avec autres comptes refusé 409',
      r.statut === 409 && r.json.error === 'admin_unique',
      r.texte.slice(0, 300),
    );
    r = await appel('DELETE', '/moi/compte', tokSolo, { mot_de_passe: MDP });
    verifier(
      'admin unique sans autre compte refusé 409',
      r.statut === 409 && r.json.error === 'admin_unique',
      r.texte.slice(0, 300),
    );
    r = await appel('GET', '/moi', tokSolo);
    verifier('compte admin solo intact après refus', r.statut === 200);
    // Transfert, nommer l’autre compte administrateur, puis partir.
    r = await appel('PATCH', `/parametres/roles/${etranger.userId}`, tokSeul, {
      role: 'admin_eglise',
    });
    verifier(
      'transfert administration accepté',
      r.statut === 200 && r.json.role === 'admin_eglise',
      r.texte.slice(0, 300),
    );
    r = await appel('DELETE', '/moi/compte', tokSeul, { mot_de_passe: MDP });
    verifier(
      'suppression personnelle après transfert acceptée',
      r.statut === 200 && r.json.supprime === true,
      r.texte.slice(0, 300),
    );
    const adminsAutre = (
      await q(
        `SELECT count(*)::int AS n FROM church_users
          WHERE church_id = $1 AND role = 'admin_eglise'`,
        [autre],
      )
    )[0];
    verifier('un administrateur reste après transfert', adminsAutre.n === 1);
    // Course, deux administrateurs suppriment en même temps.
    const courseResultats = await Promise.all([
      appel('DELETE', '/moi/compte', tokCourseA, { mot_de_passe: MDP }),
      appel('DELETE', '/moi/compte', tokCourseB, { mot_de_passe: MDP }),
    ]);
    const statutsCourse = courseResultats.map((x) => x.statut).sort();
    verifier(
      'suppressions simultanées, une acceptée une bloquée',
      statutsCourse[0] === 200 && statutsCourse[1] === 409,
      JSON.stringify(courseResultats.map((x) => x.texte.slice(0, 160))),
    );
    const adminsCourse = (
      await q(
        `SELECT count(*)::int AS n FROM church_users
          WHERE church_id = $1 AND role = 'admin_eglise'`,
        [course],
      )
    )[0];
    verifier('un administrateur reste après course', adminsCourse.n === 1);
    r = await appel('DELETE', '/moi/compte', tokA, { mot_de_passe: 'Mauvais123!' });
    verifier('mauvais mot de passe refusé 401', r.statut === 401);
    r = await appel('DELETE', '/moi/compte', tokA, { mot_de_passe: MDP });
    verifier('suppression acceptée', r.statut === 200 && r.json.supprime === true, r.texte.slice(0, 300));
    r = await appel('GET', '/moi', tokA);
    verifier('ancien jeton refusé après suppression', r.statut === 401);
    r = await appel('POST', '/auth/login', null, {
      email: 'a-lot7@example.com',
      password: MDP,
    });
    verifier('connexion impossible après suppression', r.statut !== 200);
    const contrib = (
      await q(`SELECT member_id, note, amount_fcfa FROM contributions WHERE church_id = $1`, [church])
    )[0];
    verifier(
      'contribution gardée, anonymisée',
      contrib.member_id === null && contrib.note === null && contrib.amount_fcfa === 10000,
    );
    const membreA = (
      await q(`SELECT full_name, email, phone, status, user_id FROM members WHERE id = $1`, [a.memberId])
    )[0];
    verifier(
      'fiche membre anonymisée',
      membreA.full_name === 'Membre supprimé' &&
        membreA.email === null &&
        membreA.phone === null &&
        membreA.status === 'inactif' &&
        membreA.user_id === null,
    );
    const compteA = (
      await q(`SELECT email, phone, password_hash, member_id FROM users WHERE id = $1`, [a.userId])
    )[0];
    verifier(
      'compte anonymisé, mot de passe effacé',
      compteA.email === null && compteA.phone === null &&
        compteA.password_hash === null && compteA.member_id === null,
    );
    const restes = (
      await q(
        `SELECT (SELECT count(*)::int FROM church_users WHERE user_id = $1) AS acces,
                (SELECT count(*)::int FROM refresh_tokens WHERE user_id = $1) AS jetons,
                (SELECT count(*)::int FROM messages WHERE sender_id = $2 AND content <> '') AS messages_clairs`,
        [a.userId, a.memberId],
      )
    )[0];
    verifier(
      'accès, jetons et messages effacés',
      restes.acces === 0 && restes.jetons === 0 && restes.messages_clairs === 0,
      JSON.stringify(restes),
    );
    const categories = (
      await q(
        `SELECT
           (SELECT count(*)::int FROM demandes_priere WHERE member_id = $1) AS prieres,
           (SELECT count(*)::int FROM presences WHERE member_id = $1) AS presences,
           (SELECT count(*)::int FROM rendez_vous WHERE member_id = $1) AS notes,
           (SELECT count(*)::int FROM messages_fidele WHERE member_id = $1) AS messages,
           (SELECT count(*)::int FROM liens_parent_enfant WHERE parent_member_id = $1) AS liens_enfant,
           (SELECT count(*)::int FROM checkins_enfants WHERE parent_member_id = $1) AS checkins,
           (SELECT count(*)::int FROM enfants_ecodim
             WHERE church_id = $3 AND (parent_nom IS NOT NULL OR telephone IS NOT NULL)) AS contact_enfant,
           (SELECT count(*)::int FROM centre_accueil_demandes
             WHERE church_id = $3 AND nom = 'AWA NOUVEAU EXEMPLE') AS centre,
           (SELECT count(*)::int FROM documents_personnel WHERE personnel_id = $4) AS documents,
           (SELECT count(*)::int FROM imports_generaux WHERE user_id = $2) AS imports,
           (SELECT count(*)::int FROM sauvegardes
             WHERE church_id = $3 AND empreinte = 'ancienne-empreinte') AS anciennes_sauvegardes,
           (SELECT count(*)::int FROM sauvegardes WHERE church_id = $3) AS sauvegardes,
           (SELECT count(*)::int FROM audit_logs
             WHERE user_id = $2 OR details::text LIKE '%' || $2::text || '%') AS audit_identifie`,
        [a.memberId, a.userId, church, personnel],
      )
    )[0];
    verifier(
      'prières notes présences enfant imports supprimés',
      categories.prieres === 0 && categories.presences === 0 &&
        categories.notes === 0 && categories.messages === 0 &&
        categories.liens_enfant === 0 && categories.checkins === 0 &&
        categories.contact_enfant === 0 && categories.centre === 0 &&
        categories.documents === 0 && categories.imports === 0,
      JSON.stringify(categories),
    );
    verifier(
      'sauvegarde locale remplacée, audit anonymisé',
      categories.anciennes_sauvegardes === 0 &&
        categories.sauvegardes === 1 && categories.audit_identifie === 0,
      JSON.stringify(categories),
    );
    const paie = (
      await q(
        `SELECT p.nom, p.member_id, p.identifiant_declaration,
                pa.net_a_payer_fcfa, pa.bulletin_numero
           FROM personnel p
           JOIN paies_personnel pa ON pa.personnel_id = p.id
          WHERE p.id = $1`,
        [personnel],
      )
    )[0];
    verifier(
      'personnel et paie anonymisés, montant gardé',
      paie.nom === 'Personnel supprimé' && paie.member_id === null &&
        paie.identifiant_declaration === null &&
        paie.net_a_payer_fcfa === 100000 && paie.bulletin_numero === null,
      JSON.stringify(paie),
    );
    // L'autre membre n'est pas touché.
    r = await appel('GET', '/moi', tokB);
    verifier('autre compte intact', r.statut === 200);
  } finally {
    api.kill();
    await direct.end();
  }

  console.log(`\n${total - echecs}/${total} vérifications OK`);
  if (echecs > 0) process.exit(1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
