// Test d'intégration de la tranche T1 (maquette admin ESC) — Groupes
// permanents / temporaires et groupe automatique du cours de baptême
// (migration 044).
//
// Périmètre : colonnes 044 sur `conversations` et `cours_ecole` ;
// POST /messagerie/conversations (temporaire sans durée : 400,
// temporaire sur directe : 400, temporaire avec durée : 201 avec
// date_fin calculée, permanent par défaut : date_fin null) ;
// groupes expirés masqués à la lecture (liste, détail, messages :
// 404) sans écriture en base lors de la lecture ; CRUD /cours-ecole
// (est_bapteme, groupe_duree_type, groupe_duree_mois) ; POST
// /inscriptions-ecole sur un cours de baptême (groupe créé à la
// première inscription, réutilisé à la deuxième, membre ajouté ;
// aucun groupe pour un cours ordinaire).
//
// La purge horaire des groupes expirés (balayage de confiance.ts)
// n'est pas testée ici : le balayage tourne toutes les heures, le
// test ne l'attend pas. Le masquage à la lecture, lui, est vérifié.
//
// Base fraîche, application du schéma puis des migrations avec le vrai
// moteur (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-lot-b-t9-ecole-biblique.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-maquette-esc-t1-groupes.mjs`
// Variables : PORT (défaut 4121). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const JWT_SECRET = 'test-secret-t1-groupes-0123456789abcdef';
const PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_t1_groupes';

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
  const port = Number(process.env.PORT ?? 4121);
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
      eglise: { name: 'Église mère T1', city: 'Abidjan' },
      admin: {
        full_name: 'Admin mère T1',
        email: 'admin-mere-t1@example.com',
        password: 'Test1234!',
      },
    });
    verifier('inscription église mère', mere.statut === 201, mere.texte);
    const jetonAdmin = mere.json?.token;
    const egliseId = mere.json?.church?.id;
    const adminUserId = mere.json?.user?.id;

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
    const idAdmin = await creerMembre('Admin Membre T1');
    await pool.query(`UPDATE users SET member_id = $1 WHERE id = $2`, [idAdmin, adminUserId]);
    const idFidele = await creerMembre('Fidèle Élève T1');
    const idAutre = await creerMembre('Autre Membre T1');
    await creerCompte('fidele-t1@example.com', 'membre', idFidele);
    await creerCompte('autre-t1@example.com', 'membre', idAutre);
    const jetonFidele = await login('fidele-t1@example.com');
    const jetonAutre = await login('autre-t1@example.com');

    // --- A. Migration 044 : colonnes présentes ------------------------
    console.log('A. Migration 044 :');
    const colonnes = await pool.query(
      `SELECT table_name, column_name FROM information_schema.columns
        WHERE table_name IN ('conversations', 'cours_ecole')
          AND column_name IN ('duree_type', 'date_fin', 'cours_ecole_id',
            'est_bapteme', 'groupe_duree_type', 'groupe_duree_mois')`,
    );
    verifier('migration 044 : 6 colonnes présentes', colonnes.rowCount === 6, `reçu ${colonnes.rowCount}`);
    const migration = await pool.query(
      `SELECT 1 FROM schema_migrations WHERE name = '044_groupes_temporaires_bapteme'`,
    );
    verifier('migration 044 enregistrée dans schema_migrations', migration.rowCount === 1);

    // --- B. Groupes permanents / temporaires --------------------------
    console.log('B. Groupes permanents / temporaires :');
    const sansDuree = await appel('POST', '/messagerie/conversations', jetonAdmin, {
      type: 'groupe_eglise',
      title: 'Groupe sans durée',
      participant_member_ids: [idFidele],
      duree_type: 'temporaire',
    });
    verifier('temporaire sans durée en mois : 400', sansDuree.statut === 400, sansDuree.texte);
    const directeTemp = await appel('POST', '/messagerie/conversations', jetonAdmin, {
      type: 'directe',
      participant_member_ids: [idFidele],
      duree_type: 'temporaire',
      duree_mois: 3,
    });
    verifier('temporaire sur directe : 400', directeTemp.statut === 400, directeTemp.texte);
    const temporaire = await appel('POST', '/messagerie/conversations', jetonAdmin, {
      type: 'groupe_eglise',
      title: 'Groupe temporaire',
      participant_member_ids: [idFidele],
      duree_type: 'temporaire',
      duree_mois: 2,
    });
    const finTemp = temporaire.json?.date_fin ? new Date(temporaire.json.date_fin) : null;
    const dansDeuxMois = new Date();
    dansDeuxMois.setMonth(dansDeuxMois.getMonth() + 2);
    verifier(
      'temporaire 2 mois : 201, date_fin dans environ 2 mois',
      temporaire.statut === 201 &&
        temporaire.json?.duree_type === 'temporaire' &&
        finTemp !== null &&
        Math.abs(finTemp.getTime() - dansDeuxMois.getTime()) < 5 * 60 * 1000,
      temporaire.texte,
    );
    const permanent = await appel('POST', '/messagerie/conversations', jetonAdmin, {
      type: 'groupe_eglise',
      title: 'Groupe permanent',
      participant_member_ids: [idFidele],
    });
    verifier(
      'permanent par défaut : 201, date_fin null',
      permanent.statut === 201 &&
        permanent.json?.duree_type === 'permanent' &&
        permanent.json?.date_fin === null,
      permanent.texte,
    );

    // Groupe expiré, inséré directement en base : masqué à la lecture.
    const expire = await pool.query(
      `INSERT INTO conversations (church_id, type, title, created_by, duree_type, date_fin)
       VALUES ($1, 'groupe_eglise', 'Groupe expiré', $2, 'temporaire', now() - interval '1 day')
       RETURNING id`,
      [egliseId, idAdmin],
    );
    const idExpire = expire.rows[0].id;
    await pool.query(
      `INSERT INTO conversation_participants (conversation_id, church_id, member_id, role)
       VALUES ($1, $2, $3, 'membre'), ($1, $2, $4, 'membre')`,
      [idExpire, egliseId, idAdmin, idFidele],
    );
    const avantLecture = await pool.query(
      `SELECT count(*)::int AS n FROM conversations WHERE id = $1`,
      [idExpire],
    );
    const liste = await appel('GET', '/messagerie/conversations', jetonFidele);
    const idsListe = Array.isArray(liste.json) ? liste.json.map((c) => c.id) : [];
    verifier(
      'groupe expiré absent de la liste',
      liste.statut === 200 && !idsListe.includes(idExpire),
      liste.texte.slice(0, 200),
    );
    const detail = await appel('GET', `/messagerie/conversations/${idExpire}`, jetonFidele);
    verifier('groupe expiré en détail : 404', detail.statut === 404, detail.texte);
    const messages = await appel('GET', `/messagerie/conversations/${idExpire}/messages`, jetonFidele);
    verifier('groupe expiré, messages : 404', messages.statut === 404, messages.texte);
    const apresLecture = await pool.query(
      `SELECT count(*)::int AS n FROM conversations WHERE id = $1`,
      [idExpire],
    );
    verifier(
      'lecture sans écriture : le groupe expiré est toujours en base',
      avantLecture.rows[0].n === 1 && apresLecture.rows[0].n === 1,
    );

    // --- C. Cours de baptême et groupe automatique --------------------
    console.log('C. Cours de baptême :');
    const coursOrdinaire = await appel('POST', '/cours-ecole', jetonAdmin, {
      titre: 'Fondements de la foi',
      niveau: 'debutant',
    });
    verifier(
      'cours ordinaire : est_bapteme faux, groupe temporaire 3 mois par défaut',
      coursOrdinaire.statut === 201 &&
        coursOrdinaire.json?.est_bapteme === false &&
        coursOrdinaire.json?.groupe_duree_type === 'temporaire' &&
        coursOrdinaire.json?.groupe_duree_mois === 3,
      coursOrdinaire.texte,
    );
    const coursBapteme = await appel('POST', '/cours-ecole', jetonAdmin, {
      titre: 'Préparation au baptême',
      niveau: 'debutant',
      est_bapteme: true,
      groupe_duree_type: 'temporaire',
      groupe_duree_mois: 6,
    });
    verifier(
      'cours de baptême créé : 201, 6 mois',
      coursBapteme.statut === 201 &&
        coursBapteme.json?.est_bapteme === true &&
        coursBapteme.json?.groupe_duree_mois === 6,
      coursBapteme.texte,
    );
    const coursId = coursBapteme.json?.id;
    const majCours = await appel('PATCH', `/cours-ecole/${coursId}`, jetonAdmin, {
      groupe_duree_type: 'permanent',
    });
    verifier(
      'PATCH cours : durée du groupe passée à permanent',
      majCours.statut === 200 && majCours.json?.groupe_duree_type === 'permanent',
      majCours.texte,
    );
    // Remise en temporaire 6 mois pour la suite du test.
    await appel('PATCH', `/cours-ecole/${coursId}`, jetonAdmin, {
      groupe_duree_type: 'temporaire',
      groupe_duree_mois: 6,
    });

    const inscription1 = await appel('POST', '/inscriptions-ecole', jetonFidele, {
      cours_id: coursId,
    });
    verifier('inscription 1 au cours de baptême : 201', inscription1.statut === 201, inscription1.texte);
    const groupesBapteme = await pool.query(
      `SELECT id, type, title, duree_type, date_fin FROM conversations
        WHERE church_id = $1 AND cours_ecole_id = $2
          AND (date_fin IS NULL OR date_fin > now())`,
      [egliseId, coursId],
    );
    const finGroupe = groupesBapteme.rows[0]?.date_fin
      ? new Date(groupesBapteme.rows[0].date_fin)
      : null;
    const dansSixMois = new Date();
    dansSixMois.setMonth(dansSixMois.getMonth() + 6);
    verifier(
      'groupe de baptême créé : 1 groupe, type groupe_eglise, temporaire, fin dans environ 6 mois',
      groupesBapteme.rowCount === 1 &&
        groupesBapteme.rows[0].type === 'groupe_eglise' &&
        groupesBapteme.rows[0].title === 'Cours de baptême — Préparation au baptême' &&
        groupesBapteme.rows[0].duree_type === 'temporaire' &&
        finGroupe !== null &&
        Math.abs(finGroupe.getTime() - dansSixMois.getTime()) < 5 * 60 * 1000,
      JSON.stringify(groupesBapteme.rows),
    );
    const groupeId = groupesBapteme.rows[0]?.id;
    const listeFidele = await appel('GET', '/messagerie/conversations', jetonFidele);
    verifier(
      'groupe de baptême visible dans la liste du fidèle',
      Array.isArray(listeFidele.json) &&
        listeFidele.json.some((c) => c.id === groupeId && c.duree_type === 'temporaire'),
      listeFidele.texte.slice(0, 200),
    );

    const inscription2 = await appel('POST', '/inscriptions-ecole', jetonAutre, {
      cours_id: coursId,
    });
    verifier('inscription 2 au cours de baptême : 201', inscription2.statut === 201, inscription2.texte);
    const groupesApres2 = await pool.query(
      `SELECT count(*)::int AS n FROM conversations
        WHERE church_id = $1 AND cours_ecole_id = $2`,
      [egliseId, coursId],
    );
    const participants = await pool.query(
      `SELECT count(*)::int AS n FROM conversation_participants
        WHERE conversation_id = $1`,
      [groupeId],
    );
    verifier(
      'deuxième inscription : groupe réutilisé (toujours 1), 2 membres inscrits ajoutés',
      groupesApres2.rows[0].n === 1 && participants.rows[0].n === 2,
      `groupes ${groupesApres2.rows[0].n}, participants ${participants.rows[0].n}`,
    );

    const inscriptionOrdinaire = await appel('POST', '/inscriptions-ecole', jetonFidele, {
      cours_id: coursOrdinaire.json?.id,
    });
    verifier('inscription au cours ordinaire : 201', inscriptionOrdinaire.statut === 201, inscriptionOrdinaire.texte);
    const groupesOrdinaires = await pool.query(
      `SELECT count(*)::int AS n FROM conversations
        WHERE church_id = $1 AND cours_ecole_id = $2`,
      [egliseId, coursOrdinaire.json?.id],
    );
    verifier(
      'cours ordinaire : aucun groupe créé',
      groupesOrdinaires.rows[0].n === 0,
      `reçu ${groupesOrdinaires.rows[0].n}`,
    );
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
  console.log(`\nT1 groupes : ${echecs === 0 ? 'OK' : `${echecs} échec(s)`}.`);
  process.exit(echecs > 0 ? 1 : 0);
}

await main();
