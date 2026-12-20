// Test d'intégration « Détail annexe vu par la mère » : routes
// GET /annexes/:id/membres (nominatif, recherche, pagination) et
// GET /annexes/:id/finances (soldes, contributions et dépenses
// récentes paginées), lecture seule, admin de la mère seulement.
// Même forme que server/test-chaine-priere.mjs : base fraîche créée
// puis vidée par le test lui-même, schéma et migrations par le vrai
// moteur compilé (dist/migrate.js, dont la 021 abonnements exigée
// par le garde lecture_seule), API compilée (dist/index.js).
//
// Usage : `node server/test-annexe-detail-mere.mjs` depuis la racine,
// après `npm run build` dans server/.
// Variables : DATABASE_URL (ou PG*), PORT (défaut 4117).
// Base locale : PostgreSQL est nécessaire.

import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { execFile } from 'node:child_process';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4117);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/e_system_church_test_annexe_detail_mere';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
// Secrets de test seulement, jamais utilisés en production.
const JWT_SECRET = 'test-secret-annexe-detail-mere-32-caracteres';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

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

  const direct = new Client({ connectionString: DATABASE_URL });
  await direct.connect();
  const q = async (sql, p = []) => (await direct.query(sql, p)).rows;

  // Arbre : mère, annexe, sœur ; autre mère sans lien.
  const eglise = async (code, nom, parent) =>
    (
      await q(
        `INSERT INTO churches (code, code_fidele, name, city, status, parent_church_id)
         VALUES ($1, $2, $3, 'Abidjan', 'active', $4) RETURNING id`,
        [code, `${code}-F`, nom, parent],
      )
    )[0].id;
  const mere = await eglise('ESC-MERE17', 'Église Mère EXEMPLE', null);
  const annexe = await eglise('ESC-ANNX17', 'Annexe EXEMPLE', mere);
  const soeur = await eglise('ESC-SOEU17', 'Annexe Sœur EXEMPLE', mere);
  const autreMere = await eglise('ESC-AUTR17', 'Autre Mère EXEMPLE', null);

  const hash = await argon2.hash('MotDePasse123!');
  const compte = async (email, churchId, role) => {
    const u = (
      await q(
        `INSERT INTO users (email, password_hash, full_name) VALUES ($1, $2, $3) RETURNING id`,
        [email, hash, email],
      )
    )[0].id;
    await q(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
      [u, churchId, role],
    );
    return u;
  };
  await compte('admin-mere17@example.com', mere, 'admin_eglise');
  const adminAnnexe = await compte(
    'admin-annexe17@example.com',
    annexe,
    'admin_eglise',
  );
  await compte('regie-annexe17@example.com', annexe, 'regie_culte');
  await compte('accueil-annexe17@example.com', annexe, 'accueil_culte');
  await compte('membre-mere17@example.com', mere, 'membre');
  await compte('admin-autre17@example.com', autreMere, 'admin_eglise');

  // Membres de l'annexe : département par membre_departements pour le
  // premier, colonne department pour la deuxième, rien pour le troisième.
  const membre = async (matricule, nom, extra = {}) =>
    (
      await q(
        `INSERT INTO members (church_id, matricule, full_name, fonction, department, phone, email, status)
         VALUES ($1, $2, $3, $4, $5, $6, $7, 'actif') RETURNING id`,
        [
          annexe,
          matricule,
          nom,
          extra.fonction ?? null,
          extra.department ?? null,
          extra.phone ?? null,
          extra.email ?? null,
        ],
      )
    )[0].id;
  const m1 = await membre('M-0001', 'KOFFI JEAN EXEMPLE', {
    fonction: 'Chantre',
    phone: '0707070707',
  });
  await membre('M-0002', 'DIALLO MARIE EXEMPLE', {
    fonction: 'Intercesseur',
    department: 'Intercession',
    email: 'marie@example.com',
  });
  await membre('M-0003', 'TRAORE PAUL EXEMPLE');
  const dep = (
    await q(
      `INSERT INTO departements (church_id, nom) VALUES ($1, 'Louange') RETURNING id`,
      [annexe],
    )
  )[0].id;
  await q(
    `INSERT INTO membre_departements (church_id, member_id, departement_id, statut)
     VALUES ($1, $2, $3, 'active')`,
    [annexe, m1, dep],
  );

  // Finances de l'annexe.
  const contribution = (type, montant, statut, note = null) =>
    q(
      `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status, note)
       VALUES ($1, $2, $3, $4, 'especes', $5, $6)`,
      [annexe, m1, type, montant, statut, note],
    );
  await contribution('dime', 10000, 'confirme');
  await contribution('offrande', 5000, 'en_attente');
  await contribution('depense', 1500, 'confirme', 'Carburant EXEMPLE');
  await q(
    `INSERT INTO depenses (church_id, montant_fcfa, motif, statut, mode_paiement, reference)
     VALUES ($1, 2000, 'Location de chaises EXEMPLE', 'payee', 'especes', 'DEP-2026-0001'),
            ($1, 700, 'Achat de piles EXEMPLE', 'soumise', 'especes', 'DEP-2026-0002')`,
    [annexe],
  );
  await q(
    `INSERT INTO caisse_mouvements (church_id, type, montant_fcfa, motif, canal)
     VALUES ($1, 'entree', 10000, 'Dîme EXEMPLE', 'especes'),
            ($1, 'sortie', 2000, 'Chaises EXEMPLE', 'especes')`,
    [annexe],
  );
  // Activité Projection autonome de la tutelle. La mère supervise
  // les compteurs et titres récents, jamais le contenu média.
  const sessionProjection = (
    await q(
      `INSERT INTO projection_tablette_sessions
         (church_id, code_hash, jeton_hash, cree_par, code_expire_le,
          appaire_user, appaire_role, appareil, appaire_le,
          session_expire_le, revoquee)
       VALUES ($1, 'hash-code-exemple', 'hash-jeton-exemple', $2,
               now() + interval '5 minutes', $2, 'admin_eglise',
               'Tablette EXEMPLE', now(), now() + interval '6 hours', FALSE)
       RETURNING id`,
      [annexe, adminAnnexe],
    )
  )[0].id;
  await q(
    `INSERT INTO projection_tablette_demandes
       (church_id, session_id, envoyeur, envoyeur_nom, envoyeur_role,
        type, titre, nom_fichier, mime, taille, statut, direct,
        transport, chemin_stockage, client_uuid)
     VALUES
       ($1, $2, $3, 'Admin Annexe EXEMPLE', 'admin_eglise',
        'photo', 'Annonce EXEMPLE', 'annonce.png', 'image/png', 123,
        'projetee', TRUE, 'local', '/secret/exemple.png', 'client-exemple-1'),
       ($1, $2, $3, 'Régie EXEMPLE', 'regie_culte',
        'video', 'Chant EXEMPLE', 'chant.mp4', 'video/mp4', 456,
        'en_attente', FALSE, 'internet', NULL, 'client-exemple-2')`,
    [annexe, sessionProjection, adminAnnexe],
  );
  const comptesAvant = (
    await q(
      `SELECT (SELECT count(*)::int FROM members WHERE church_id = $1) AS membres,
              (SELECT count(*)::int FROM contributions WHERE church_id = $1) AS contributions,
              (SELECT count(*)::int FROM depenses WHERE church_id = $1) AS depenses`,
      [annexe],
    )
  )[0];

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
        const r = await fetch(`${BASE}/sante`);
        pret = r.ok;
      } catch {
        pret = false;
      }
    }
    verifier('API démarrée (/sante)', pret);
    if (!pret) return;

    const login = async (email) => {
      const r = await appel('POST', '/auth/login', null, {
        email,
        password: 'MotDePasse123!',
      });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    };
    const tokMere = await login('admin-mere17@example.com');
    const tokAnnexe = await login('admin-annexe17@example.com');
    const tokRegieAnnexe = await login('regie-annexe17@example.com');
    const tokAccueilAnnexe = await login('accueil-annexe17@example.com');
    const tokMembre = await login('membre-mere17@example.com');
    const tokAutre = await login('admin-autre17@example.com');

    console.log('Membres nominatifs, mère légitime :');
    let r = await appel('GET', `/annexes/${annexe}/membres?limit=2`, tokMere);
    verifier(
      'page 1 : 2 membres, total 3, suite à 2',
      r.statut === 200 &&
        r.json.membres.length === 2 &&
        r.json.total === 3 &&
        r.json.next_offset === 2,
      r.texte.slice(0, 300),
    );
    const premier = r.json.membres.find((m) => m.matricule === 'M-0001');
    verifier(
      'nominatif complet : fonction, département joint, contact',
      premier?.full_name === 'KOFFI JEAN EXEMPLE' &&
        premier?.fonction === 'Chantre' &&
        premier?.department === 'Louange' &&
        premier?.phone === '0707070707',
      JSON.stringify(premier),
    );
    r = await appel('GET', `/annexes/${annexe}/membres?limit=2&offset=2`, tokMere);
    verifier(
      'page 2 : 1 membre, plus de suite',
      r.statut === 200 && r.json.membres.length === 1 && r.json.next_offset === null,
      r.texte.slice(0, 300),
    );
    r = await appel('GET', `/annexes/${annexe}/membres?q=Louange`, tokMere);
    verifier('recherche par département : 1', r.json?.total === 1, r.texte.slice(0, 200));
    r = await appel('GET', `/annexes/${annexe}/membres?q=M-0002`, tokMere);
    verifier(
      'recherche par matricule : Marie, e-mail présent',
      r.json?.total === 1 && r.json.membres[0].email === 'marie@example.com',
      r.texte.slice(0, 200),
    );
    r = await appel('GET', `/annexes/${annexe}/membres?q=070707`, tokMere);
    verifier('recherche par téléphone : 1', r.json?.total === 1, r.texte.slice(0, 200));
    r = await appel('GET', `/annexes/${annexe}/membres?limit=0`, tokMere);
    verifier('pagination limit=0 : 400', r.statut === 400, String(r.statut));
    r = await appel('GET', `/annexes/${annexe}/membres?limit=201`, tokMere);
    verifier('pagination limit=201 : 400', r.statut === 400, String(r.statut));

    console.log('Finances en détail, mère légitime :');
    r = await appel('GET', `/annexes/${annexe}/finances?limit=1`, tokMere);
    const s = r.json?.soldes ?? {};
    verifier(
      'soldes : caisse 8000, contributions confirmées 10000, dépenses 3500',
      r.statut === 200 &&
        s.solde_caisse_fcfa === 8000 &&
        s.entrees_caisse_fcfa === 10000 &&
        s.sorties_caisse_fcfa === 2000 &&
        s.total_contributions_confirmees_fcfa === 10000 &&
        s.nombre_contributions_confirmees === 1 &&
        s.depenses_payees_fcfa === 2000 &&
        s.depenses_contributions_confirmees_fcfa === 1500 &&
        s.total_depenses_fcfa === 3500,
      JSON.stringify(s),
    );
    verifier(
      'contributions récentes : total 2 hors dépense, suite à 1',
      r.json.contributions_total === 2 &&
        r.json.contributions_recentes.length === 1 &&
        r.json.contributions_next_offset === 1 &&
        r.json.contributions_recentes[0].membre_nom === 'KOFFI JEAN EXEMPLE',
      r.texte.slice(0, 300),
    );
    verifier(
      'dépenses récentes : total 3 des deux formes, suite à 1',
      r.json.depenses_total === 3 &&
        r.json.depenses_recentes.length === 1 &&
        r.json.depenses_next_offset === 1,
      r.texte.slice(0, 300),
    );
    r = await appel(
      'GET',
      `/annexes/${annexe}/finances?limit=10&contributions_offset=1&depenses_offset=1`,
      tokMere,
    );
    verifier(
      'page 2 finances : 1 contribution, 2 dépenses, plus de suite',
      r.json.contributions_recentes.length === 1 &&
        r.json.contributions_next_offset === null &&
        r.json.depenses_recentes.length === 2 &&
        r.json.depenses_next_offset === null &&
        r.json.depenses_recentes.some((d) => d.source === 'contribution' && d.montant_fcfa === 1500),
      r.texte.slice(0, 400),
    );
    r = await appel('GET', `/annexes/${annexe}`, tokMere);
    verifier(
      'détail agrégé existant toujours servi',
      r.statut === 200 && r.json.membres_actifs === 3 && r.json.total_fcfa === 10000,
      r.texte.slice(0, 200),
    );
    verifier(
      'mère voit activité Projection tutelle en lecture seule',
      r.json.projection?.demandes === 2 &&
        r.json.projection?.en_attente === 1 &&
        r.json.projection?.projetees === 1 &&
        r.json.projection?.directes === 1 &&
        r.json.projection?.locales === 1 &&
        r.json.projection?.sessions_actives === 1 &&
        r.json.projection?.recentes?.some(
          (d) => d.titre === 'Annonce EXEMPLE' && d.transport === 'local',
        ),
      JSON.stringify(r.json.projection),
    );
    verifier(
      'supervision sans contenu, chemin, jeton ni clé',
      !r.texte.includes('/secret/exemple.png') &&
        !r.texte.includes('hash-jeton-exemple') &&
        !r.texte.includes('contenu_base64') &&
        !r.texte.includes('chemin_stockage'),
      r.texte.slice(0, 400),
    );

    console.log('Isolation :');
    for (const [nom, jeton, cible] of [
      ['admin annexe sur elle-même', tokAnnexe, annexe],
      ['admin annexe sur sa sœur', tokAnnexe, soeur],
      ['admin annexe sur sa mère', tokAnnexe, mere],
      ['membre de la mère', tokMembre, annexe],
      ["mère d'un autre arbre", tokAutre, annexe],
    ]) {
      const rm = await appel('GET', `/annexes/${cible}/membres`, jeton);
      const rf = await appel('GET', `/annexes/${cible}/finances`, jeton);
      const rd = await appel('GET', `/annexes/${cible}`, jeton);
      verifier(
        `${nom} : 403 détail, membres et finances`,
        rm.statut === 403 && rf.statut === 403 && rd.statut === 403,
        `${rd.statut}/${rm.statut}/${rf.statut}`,
      );
    }
    for (const [nom, jeton] of [
      ['admin annexe', tokAnnexe],
      ['régie annexe', tokRegieAnnexe],
      ['accueil annexe', tokAccueilAnnexe],
    ]) {
      const rp = await appel('GET', '/projection-tablette', jeton);
      verifier(
        `${nom} garde Projection tablette autonome`,
        rp.statut === 200 && rp.json.demandes?.length === 2,
        `${rp.statut} ${rp.texte.slice(0, 200)}`,
      );
    }
    r = await appel('GET', `/annexes/${annexe}/membres`, null);
    verifier('sans jeton : 401', r.statut === 401, String(r.statut));
    r = await appel(
      'GET',
      '/annexes/00000000-0000-4000-8000-000000000017/membres',
      tokMere,
    );
    verifier('annexe inconnue : 404', r.statut === 404, String(r.statut));

    console.log('Lecture seule :');
    for (const methode of ['POST', 'PATCH', 'DELETE']) {
      const rm = await appel(methode, `/annexes/${annexe}/membres`, tokMere, {});
      const rf = await appel(methode, `/annexes/${annexe}/finances`, tokMere, {});
      verifier(
        `${methode} membres et finances : 404, aucune route d'écriture`,
        rm.statut === 404 && rf.statut === 404,
        `${rm.statut}/${rf.statut}`,
      );
    }
    const comptesApres = (
      await q(
        `SELECT (SELECT count(*)::int FROM members WHERE church_id = $1) AS membres,
                (SELECT count(*)::int FROM contributions WHERE church_id = $1) AS contributions,
                (SELECT count(*)::int FROM depenses WHERE church_id = $1) AS depenses`,
        [annexe],
      )
    )[0];
    verifier(
      'données de l’annexe inchangées après toutes les lectures',
      JSON.stringify(comptesApres) === JSON.stringify(comptesAvant),
      `${JSON.stringify(comptesAvant)} -> ${JSON.stringify(comptesApres)}`,
    );
  } finally {
    api.kill('SIGTERM');
    await direct.end();
  }
  console.log(`\n${total - echecs} OK, ${echecs} KO`);
  process.exitCode = echecs === 0 ? 0 : 1;
}

await main();
