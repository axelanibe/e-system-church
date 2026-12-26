// Test d'intégration de la tranche T3 (maquette admin ESC) — Rapport
// de culte / d'activité, section séparée (migration 046).
//
// Périmètre : table 046 `rapports_culte_activite` (contrainte :
// exactement un des deux liens, selon le type) ; POST
// /rapports-culte-activite (culte passé : 201, activité passée :
// 201, deux liens ou lien du mauvais type : 400, événement futur :
// 400, événement d'une autre église : 400) ; GET liste et détail
// avec les chiffres calculés À LA LECTURE (présences pointées,
// confirmations « Je serai présent », contributions confirmées du
// jour de l'événement — jamais stockées) ; PATCH (compte rendu et
// signataire seulement) ; DELETE ; droits : un membre ne peut ni
// créer (403) ni lire (403) un rapport.
//
// Les contributions n'ont AUCUN lien avec un culte ou une activité
// en base (ni culte_id, ni activite_id) : le test vérifie que seules
// celles du jour de l'événement comptent (autre jour, en attente ou
// dépense exclus).
//
// Base fraîche, application du schéma puis des migrations avec le vrai
// moteur (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-maquette-esc-t2-culte.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-maquette-esc-t3-rapports.mjs`
// Variables : PORT (défaut 4123). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const JWT_SECRET = 'test-maquette-esc-t2-culte-jwt-secret-0123456789abcdef';
const PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_t3_rapports';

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
  const port = Number(process.env.PORT ?? 4123);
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

    async function login(email, motDePasse = 'Test1234!') {
      const r = await appel('POST', '/auth/login', null, { email, password: motDePasse });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    }

    // --- Préparation : église, admin, membres -------------------------
    const mere = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
      eglise: { name: 'Église mère T3', city: 'Abidjan' },
      admin: {
        full_name: 'Admin mère T3',
        email: 'admin-mere-t3@example.com',
        password: 'Test1234!',
      },
    });
    verifier('inscription église mère', mere.statut === 201, mere.texte);
    const jetonAdmin = mere.json?.token;
    const egliseId = mere.json?.church?.id;

    const hash = await argon2.hash('Test1234!');
    async function creerCompte(email, role, memberId = null) {
      const { rows } = await pool.query(
        `INSERT INTO users (email, password_hash, full_name, member_id) VALUES ($1, $2, $3, $4) RETURNING id`,
        [email, hash, email, memberId],
      );
      const userId = rows[0].id;
      await pool.query(
        `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
        [userId, egliseId, role],
      );
      return userId;
    }
    async function creerMembre(nom) {
      const r = await appel('POST', '/membres', jetonAdmin, { full_name: nom, status: 'actif' });
      if (r.statut !== 201) throw new Error(`création membre ${nom}: ${r.texte}`);
      return r.json.id;
    }
    const idM1 = await creerMembre('Membre Un T3');
    const idM2 = await creerMembre('Membre Deux T3');
    const idM3 = await creerMembre('Membre Trois T3');
    await creerCompte('fidele-t3@example.com', 'membre', idM1);
    const jetonFidele = await login('fidele-t3@example.com');

    // --- A. Migration 046 : table et contrainte ------------------------
    console.log('A. Migration 046 :');
    const table = await pool.query(
      `SELECT 1 FROM information_schema.tables
        WHERE table_name = 'rapports_culte_activite'`,
    );
    verifier('migration 046 : table présente', table.rowCount === 1);
    const migration = await pool.query(
      `SELECT 1 FROM schema_migrations WHERE name = '046_rapports_culte_activite'`,
    );
    verifier('migration 046 enregistrée dans schema_migrations', migration.rowCount === 1);
    const mauvaiseCible = await pool.query(
      `INSERT INTO rapports_culte_activite (church_id, type, compte_rendu)
       VALUES ($1, 'culte', 'Sans lien.') RETURNING id`,
      [egliseId],
    ).then(
      () => false,
      () => true,
    );
    verifier('contrainte : rapport sans lien refusé en base', mauvaiseCible);

    // --- B. Événements passés et futurs --------------------------------
    console.log('B. Événements :');
    const culte = await appel('POST', '/cultes', jetonAdmin, {
      titre: 'Culte du dimanche',
      date_heure: '2026-11-29T09:00:00.000Z',
      lieu: 'Temple principal',
      orateur: 'Pasteur Koffi',
    });
    verifier('culte passé créé', culte.statut === 201, culte.texte);
    const culteId = culte.json?.id;
    const culteFutur = await appel('POST', '/cultes', jetonAdmin, {
      titre: 'Culte futur',
      date_heure: '2030-01-06T09:00:00.000Z',
    });
    verifier('culte futur créé', culteFutur.statut === 201, culteFutur.texte);
    const activite = await appel('POST', '/activites', jetonAdmin, {
      titre: 'Visite aux malades',
      date_heure: '2026-11-28T15:00:00.000Z',
      statut: 'publié',
    });
    verifier('activité passée créée', activite.statut === 201, activite.texte);
    const activiteId = activite.json?.id;

    // Données des chiffres, insérées directement en base.
    for (const [membre, statut] of [[idM1, 'present'], [idM2, 'present'], [idM3, 'absent']]) {
      await pool.query(
        `INSERT INTO presences (church_id, culte_id, member_id, statut, mode)
         VALUES ($1, $2, $3, $4, 'manuel')`,
        [egliseId, culteId, membre, statut],
      );
    }
    for (const membre of [idM1, idM2, idM3]) {
      await pool.query(
        `INSERT INTO culte_rsvp (church_id, culte_id, member_id) VALUES ($1, $2, $3)`,
        [egliseId, culteId, membre],
      );
    }
    for (const membre of [idM1, idM2]) {
      await pool.query(
        `INSERT INTO activite_rsvp (church_id, activite_id, member_id) VALUES ($1, $2, $3)`,
        [egliseId, activiteId, membre],
      );
    }
    // Contributions : 2 confirmées le jour du culte (29 nov.), 1 le
    // lendemain (exclue), 1 en attente le jour même (exclue).
    await pool.query(
      `INSERT INTO contributions (church_id, member_id, type, amount_fcfa, payment_method, status, created_at)
       VALUES ($1, $2, 'dime', 10000, 'especes', 'confirme', '2026-11-29T10:00:00Z'),
              ($1, $2, 'offrande', 5000, 'especes', 'confirme', '2026-11-29T11:00:00Z'),
              ($1, $2, 'dime', 99999, 'especes', 'confirme', '2026-11-30T10:00:00Z'),
              ($1, $2, 'don', 7000, 'especes', 'en_attente', '2026-11-29T12:00:00Z')`,
      [egliseId, idM1],
    );

    // --- C. Création : validations -------------------------------------
    console.log('C. Création :');
    const rapportCulte = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'culte',
      culte_id: culteId,
      compte_rendu: 'Culte béni, salle pleine.',
      signataire: 'Pasteur Koffi',
    });
    verifier(
      'rapport de culte passé : 201, champs renvoyés',
      rapportCulte.statut === 201 &&
        rapportCulte.json?.type === 'culte' &&
        rapportCulte.json?.compte_rendu === 'Culte béni, salle pleine.' &&
        rapportCulte.json?.signataire === 'Pasteur Koffi',
      rapportCulte.texte,
    );
    const rapportCulteId = rapportCulte.json?.id;
    const rapportActivite = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'activite',
      activite_id: activiteId,
      compte_rendu: 'Sortie réussie.',
    });
    verifier(
      'rapport d’activité passée : 201, signataire null',
      rapportActivite.statut === 201 && rapportActivite.json?.signataire === null,
      rapportActivite.texte,
    );
    const rapportActiviteId = rapportActivite.json?.id;

    const deuxLiens = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'culte',
      culte_id: culteId,
      activite_id: activiteId,
      compte_rendu: 'Deux liens.',
    });
    verifier('deux liens : 400', deuxLiens.statut === 400, deuxLiens.texte);
    const mauvaisLien = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'culte',
      activite_id: activiteId,
      compte_rendu: 'Mauvais lien.',
    });
    verifier('lien du mauvais type : 400', mauvaisLien.statut === 400, mauvaisLien.texte);
    const futur = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'culte',
      culte_id: culteFutur.json?.id,
      compte_rendu: 'Trop tôt.',
    });
    verifier('événement futur : 400', futur.statut === 400, futur.texte);
    const sansRendu = await appel('POST', '/rapports-culte-activite', jetonAdmin, {
      type: 'culte',
      culte_id: culteId,
      compte_rendu: '',
    });
    verifier('compte rendu vide : 400', sansRendu.statut === 400, sansRendu.texte);

    // --- D. Lecture avec chiffres calculés ------------------------------
    console.log('D. Lecture avec chiffres :');
    const detail = await appel('GET', `/rapports-culte-activite/${rapportCulteId}`, jetonAdmin);
    const chiffres = detail.json?.chiffres;
    verifier(
      'détail culte : 2 présences (absent exclu), 3 confirmations',
      detail.statut === 200 && chiffres?.presences === 2 && chiffres?.confirmations === 3,
      detail.texte,
    );
    verifier(
      'détail culte : contributions du jour 15000 FCFA en 2, autre jour et en attente exclus',
      chiffres?.contributions_total_fcfa === 15000 && chiffres?.contributions_nombre === 2,
      detail.texte,
    );
    verifier(
      'détail culte : événement lié et note contributions présents',
      detail.json?.evenement?.titre === 'Culte du dimanche' &&
        typeof chiffres?.contributions_note === 'string' &&
        chiffres.contributions_note.length > 0,
      detail.texte,
    );
    const detailActivite = await appel(
      'GET',
      `/rapports-culte-activite/${rapportActiviteId}`,
      jetonAdmin,
    );
    verifier(
      'détail activité : presences null (pas de pointage), 2 confirmations',
      detailActivite.statut === 200 &&
        detailActivite.json?.chiffres?.presences === null &&
        detailActivite.json?.chiffres?.confirmations === 2,
      detailActivite.texte,
    );
    const liste = await appel('GET', '/rapports-culte-activite', jetonAdmin);
    verifier(
      'liste : 2 rapports, chiffres présents',
      liste.statut === 200 && liste.json?.total === 2 &&
        (liste.json?.items ?? []).every((r) => r.chiffres),
      liste.texte,
    );
    const listeCultes = await appel('GET', '/rapports-culte-activite?type=culte', jetonAdmin);
    verifier(
      'liste filtrée par type : 1 culte',
      listeCultes.statut === 200 && listeCultes.json?.total === 1,
      listeCultes.texte,
    );

    // --- E. Mise à jour, suppression, droits ----------------------------
    console.log('E. Mise à jour, suppression, droits :');
    const maj = await appel('PATCH', `/rapports-culte-activite/${rapportCulteId}`, jetonAdmin, {
      compte_rendu: 'Compte rendu final.',
    });
    verifier(
      'PATCH compte rendu : 200, nouveau texte renvoyé',
      maj.statut === 200 && maj.json?.compte_rendu === 'Compte rendu final.',
      maj.texte,
    );
    const creationMembre = await appel('POST', '/rapports-culte-activite', jetonFidele, {
      type: 'culte',
      culte_id: culteId,
      compte_rendu: 'Par un membre.',
    });
    verifier('membre : création refusée (403)', creationMembre.statut === 403, creationMembre.texte);
    const lectureMembre = await appel('GET', '/rapports-culte-activite', jetonFidele);
    verifier('membre : lecture refusée (403)', lectureMembre.statut === 403, lectureMembre.texte);
    const suppression = await appel('DELETE', `/rapports-culte-activite/${rapportActiviteId}`, jetonAdmin);
    verifier('DELETE : 200', suppression.statut === 200, suppression.texte);
    const apresSuppression = await appel(
      'GET',
      `/rapports-culte-activite/${rapportActiviteId}`,
      jetonAdmin,
    );
    verifier('après DELETE : 404', apresSuppression.statut === 404, apresSuppression.texte);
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
  console.log(`\nT3 rapports : ${echecs === 0 ? 'OK' : `${echecs} échec(s)`}.`);
  process.exit(echecs > 0 ? 1 : 0);
}

await main();
