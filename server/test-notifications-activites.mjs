// Test d'intégration notification fidèle, activité publiée seulement.
// Mère et tutelle publient, fidèles de cette église seulement, cloche
// et badge des non lues, push si canal disponible, toucher ouvre
// l'activité par GET /moi/activites/:id, brouillon silencieux, aucun
// doublon, préférence Ne pas rappeler respectée, modification
// importante date ou lieu seulement.
// Base fraîche créée par le test, schéma et migrations réels, API HTTP.
// Usage depuis la racine : node server/test-notifications-activites.mjs
// Variables : DATABASE_URL, PORT défaut 4187. PostgreSQL nécessaire.

import { spawn } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { execFile } from 'node:child_process';
import { Client, Pool } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4187);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/e_system_church_test_notifications_activites';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
const JWT_SECRET = 'secret-test-notifications-activites-0123456789';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

let echecs = 0;
function verifier(nom, condition, detail = '') {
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
  try { json = JSON.parse(texte); } catch { json = null; }
  return { statut: reponse.status, json, texte };
}

async function main() {
  const nomBase = `"${DB_NAME.replace(/"/g, '""')}"`;
  const adminDb = new Client({
    connectionString: 'postgres://postgres:postgres@127.0.0.1:5432/postgres',
  });
  await adminDb.connect();
  await adminDb.query(`DROP DATABASE IF EXISTS ${nomBase}`);
  await adminDb.query(`CREATE DATABASE ${nomBase}`);
  await adminDb.end();

  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });

  const direct = new Client({ connectionString: DATABASE_URL });
  await direct.connect();

  const migration = await direct.query(
    `SELECT 1 FROM schema_migrations WHERE name = '080_notifications_activites'`,
  );
  verifier('migration 080 enregistrée', migration.rowCount === 1);

  const eglise = async (code, nom, parent) => (
    await direct.query(
      `INSERT INTO churches (code, code_fidele, name, parent_church_id, city,
           country, address, phone, email, status, devise, fuseau_horaire)
       VALUES ($1, $2, $3, $4, 'Abidjan', 'Côte d’Ivoire', 'Rue EXEMPLE',
         '+2250102030405', 'exemple@example.com', 'active', 'FCFA',
         'Africa/Abidjan')
       RETURNING id`,
      [code, `${code}-F`, nom, parent],
    )
  ).rows[0].id;
  const mereId = await eglise('ESC-MERE78', 'Église Mère 78', null);
  const tutelleId = await eglise('ESC-TUT78', 'Église Tutelle 78', mereId);
  const autreId = await eglise('ESC-AUT78', 'Église Autre 78', null);

  const hash = await argon2.hash('MotDePasse123!');
  let rang = 0;
  const compte = async (email, churchId, role, options = {}) => {
    rang += 1;
    const userId = (
      await direct.query(
        `INSERT INTO users (email, password_hash, full_name)
         VALUES ($1, $2, $3) RETURNING id`,
        [email, hash, email],
      )
    ).rows[0].id;
    await direct.query(
      `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
      [userId, churchId, role],
    );
    let memberId = null;
    if (options.fiche) {
      memberId = (
        await direct.query(
          `INSERT INTO members (church_id, user_id, matricule, full_name,
               status, activites_ne_pas_rappeler)
           VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
          [
            churchId, userId, `ESC78-${rang}`, email,
            options.statutMembre ?? 'actif',
            options.nePasRappeler ?? false,
          ],
        )
      ).rows[0].id;
      await direct.query(`UPDATE users SET member_id = $2 WHERE id = $1`, [
        userId, memberId,
      ]);
      if (options.jeton) {
        await direct.query(
          `INSERT INTO device_tokens (member_id, church_id, token, platform)
           VALUES ($1, $2, $3, 'android')`,
          [memberId, churchId, options.jeton],
        );
      }
    }
    return { userId, memberId };
  };

  await compte('admin-mere78@example.com', mereId, 'admin_eglise');
  await compte('admin-tutelle78@example.com', tutelleId, 'admin_eglise');
  const fideleMere = await compte('fidele-mere78@example.com', mereId, 'membre', {
    fiche: true, jeton: 'jeton-mere-78',
  });
  await compte('fidele-silence78@example.com', mereId, 'membre', {
    fiche: true, nePasRappeler: true, jeton: 'jeton-silence-78',
  });
  await compte('fidele-inactif78@example.com', mereId, 'membre', {
    fiche: true, statutMembre: 'inactif',
  });
  const fideleTutelle = await compte(
    'fidele-tutelle78@example.com', tutelleId, 'membre',
    { fiche: true, jeton: 'jeton-tutelle-78' },
  );
  await compte('fidele-autre78@example.com', autreId, 'membre', { fiche: true });

  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: {
      ...process.env, DATABASE_URL, PORT: String(PORT), JWT_SECRET,
      PAYMENT_SECRETS_KEY,
    },
    stdio: 'pipe',
  });
  try {
    let pret = false;
    for (let i = 0; i < 40 && !pret; i += 1) {
      await sleep(500);
      try { pret = (await fetch(`${BASE}/sante`)).ok; } catch { pret = false; }
    }
    verifier('API démarrée', pret);
    if (!pret) return;

    const login = async (email) => {
      const r = await appel('POST', '/auth/login', null, {
        email, password: 'MotDePasse123!',
      });
      if (r.statut !== 200) throw new Error(`login ${email}: ${r.texte}`);
      return r.json.token;
    };
    const tokAdminMere = await login('admin-mere78@example.com');
    const tokAdminTutelle = await login('admin-tutelle78@example.com');
    const tokMere = await login('fidele-mere78@example.com');
    const tokSilence = await login('fidele-silence78@example.com');
    const tokTutelle = await login('fidele-tutelle78@example.com');
    const tokAutre = await login('fidele-autre78@example.com');

    const notifications = async (jeton) => {
      const r = await appel('GET', '/moi/notifications', jeton);
      return r.json?.notifications ?? [];
    };
    const activiteNotifications = async (jeton, id) =>
      (await notifications(jeton)).filter((n) => n.reference_id === id);

    // Brouillon mère, silencieux partout.
    const brouillon = await appel('POST', '/activites', tokAdminMere, {
      titre: 'Veillée EXEMPLE',
      date_heure: '2027-02-01T19:00:00.000Z',
      lieu: 'Temple EXEMPLE',
    });
    verifier('brouillon mère créé', brouillon.statut === 201, brouillon.texte);
    const idMere = brouillon.json.id;
    verifier(
      'brouillon silencieux, aucune cloche',
      (await activiteNotifications(tokMere, idMere)).length === 0,
    );
    const detailBrouillon = await appel('GET', `/moi/activites/${idMere}`, tokMere);
    verifier('détail brouillon fidèle, 404', detailBrouillon.statut === 404);

    // Publication mère, fidèle mère seulement.
    const publie = await appel('PATCH', `/activites/${idMere}`, tokAdminMere, {
      statut: 'publié',
    });
    verifier('publication mère', publie.statut === 200, publie.texte);
    const notifsMere = await activiteNotifications(tokMere, idMere);
    verifier(
      'cloche fidèle mère, une, non lue, type et référence',
      notifsMere.length === 1 &&
        notifsMere[0].type === 'activite_publiee' &&
        notifsMere[0].lue_at === null &&
        notifsMere[0].titre === 'Nouvelle activité',
      JSON.stringify(notifsMere),
    );
    verifier(
      'préférence Ne pas rappeler respectée',
      (await activiteNotifications(tokSilence, idMere)).length === 0,
    );
    verifier(
      'isolation tutelle, activité mère absente',
      (await activiteNotifications(tokTutelle, idMere)).length === 0,
    );
    verifier(
      'isolation autre église',
      (await activiteNotifications(tokAutre, idMere)).length === 0,
    );
    const compteDb = await direct.query(
      `SELECT count(*)::int AS n FROM notifications
        WHERE reference_id = $1 AND canal = 'application'`,
      [idMere],
    );
    verifier(
      'un seul destinataire en base, inactif et silence exclus',
      compteDb.rows[0].n === 1,
      JSON.stringify(compteDb.rows),
    );

    // Toucher ouvre l'activité, puis lue, badge recalculé.
    const detail = await appel('GET', `/moi/activites/${idMere}`, tokMere);
    verifier(
      'toucher ouvre activité mère',
      detail.statut === 200 && detail.json?.activite?.id === idMere,
      detail.texte,
    );
    const detailTutelle = await appel('GET', `/moi/activites/${idMere}`, tokTutelle);
    verifier('détail mère refusé fidèle tutelle', detailTutelle.statut === 404);
    const lue = await appel(
      'POST', `/moi/notifications/${notifsMere[0].id}/lue`, tokMere,
    );
    const apresLue = await activiteNotifications(tokMere, idMere);
    verifier(
      'ouverture marque lue, badge tombe',
      lue.statut === 200 && apresLue[0].lue_at !== null,
    );

    // Modification mineure, aucune. Importante lieu, une. Rejeu, aucun doublon.
    await appel('PATCH', `/activites/${idMere}`, tokAdminMere, {
      titre: 'Veillée EXEMPLE corrigée',
      description: 'Description corrigée.',
    });
    verifier(
      'modification mineure silencieuse',
      (await activiteNotifications(tokMere, idMere)).length === 1,
    );
    await appel('PATCH', `/activites/${idMere}`, tokAdminMere, {
      lieu: 'Salle EXEMPLE',
    });
    let notifsApresLieu = await activiteNotifications(tokMere, idMere);
    verifier(
      'modification importante lieu, une notification',
      notifsApresLieu.length === 2 &&
        notifsApresLieu.some((n) => n.type === 'activite_modifiee'),
      JSON.stringify(notifsApresLieu),
    );
    await appel('PATCH', `/activites/${idMere}`, tokAdminMere, {
      lieu: 'Salle EXEMPLE',
    });
    verifier(
      'rejeu même lieu, aucun doublon',
      (await activiteNotifications(tokMere, idMere)).length === 2,
    );

    // Dépublication puis republication, aucun doublon publication.
    await appel('PATCH', `/activites/${idMere}`, tokAdminMere, { statut: 'brouillon' });
    await appel('PATCH', `/activites/${idMere}`, tokAdminMere, { statut: 'publié' });
    notifsApresLieu = await activiteNotifications(tokMere, idMere);
    verifier(
      'republication, aucun doublon',
      notifsApresLieu.filter((n) => n.type === 'activite_publiee').length === 1,
    );

    // Correction importante date, même règle.
    const correction = await appel(
      'POST', `/corrections/activite/${idMere}/corriger`, tokAdminMere,
      { motif: 'Report EXEMPLE', champs: { date_heure: '2027-02-02T19:00:00.000Z' } },
    );
    verifier('correction date acceptée', correction.statut === 200, correction.texte);
    verifier(
      'correction date importante notifiée une fois',
      (await activiteNotifications(tokMere, idMere))
        .filter((n) => n.type === 'activite_modifiee').length === 2,
    );

    // Publication tutelle, fidèle tutelle seulement, jamais mère.
    const creeTutelle = await appel('POST', '/activites', tokAdminTutelle, {
      titre: 'Formation tutelle EXEMPLE',
      date_heure: '2027-03-01T09:00:00.000Z',
      lieu: 'Annexe EXEMPLE',
      statut: 'publié',
    });
    verifier('activité tutelle publiée à la création', creeTutelle.statut === 201, creeTutelle.texte);
    const idTutelle = creeTutelle.json.id;
    verifier(
      'cloche fidèle tutelle, une',
      (await activiteNotifications(tokTutelle, idTutelle)).length === 1,
    );
    verifier(
      'isolation mère, activité tutelle absente',
      (await activiteNotifications(tokMere, idTutelle)).length === 0,
    );
    const detailTutelleOk = await appel('GET', `/moi/activites/${idTutelle}`, tokTutelle);
    verifier(
      'toucher ouvre activité tutelle',
      detailTutelleOk.statut === 200 &&
        detailTutelleOk.json?.activite?.id === idTutelle,
    );

    // Activité passée publiée, historique silencieux.
    const passee = await appel('POST', '/activites', tokAdminMere, {
      titre: 'Activité passée EXEMPLE',
      date_heure: '2020-01-01T09:00:00.000Z',
      statut: 'publié',
    });
    verifier(
      'activité passée publiée silencieuse',
      passee.statut === 201 &&
        (await activiteNotifications(tokMere, passee.json.id)).length === 0,
    );

    // Préférence modifiable par le fidèle, serveur fait foi.
    const consentements = await appel('GET', '/moi/consentements', tokMere);
    verifier(
      'préférence activités lue, faux par défaut',
      consentements.json?.activites_ne_pas_rappeler === false,
      consentements.texte,
    );
    const majPref = await appel('PATCH', '/moi/consentements', tokMere, {
      activites_ne_pas_rappeler: true,
    });
    verifier(
      'préférence Ne pas rappeler enregistrée',
      majPref.json?.activites_ne_pas_rappeler === true,
      majPref.texte,
    );
    const creeSilence = await appel('POST', '/activites', tokAdminMere, {
      titre: 'Activité silence EXEMPLE',
      date_heure: '2027-04-01T09:00:00.000Z',
      statut: 'publié',
    });
    verifier(
      'nouvelle publication respecte préférence activée',
      (await activiteNotifications(tokMere, creeSilence.json.id)).length === 0,
    );
    await appel('PATCH', '/moi/consentements', tokMere, {
      activites_ne_pas_rappeler: false,
    });

    // Push, transport simulé en processus sur la vraie fonction.
    // Canal disponible, jeton de cette église seulement, activité portée.
    const { creerNotificationsActivite, envoyerPushNotificationActivite } =
      await import('./dist/notifications_activites.js');
    const { definirTransportFcmPourTest } = await import('./dist/fcm.js');
    const envois = [];
    definirTransportFcmPourTest(async (jetons, charge) => {
      envois.push({ jetons, charge });
      return { livres: jetons, invalides: [] };
    });
    const pool = new Pool({ connectionString: DATABASE_URL });
    try {
      const activitePush = (
        await direct.query(
          `INSERT INTO activites (church_id, titre, date_heure, lieu, statut)
           VALUES ($1, 'Push EXEMPLE', '2027-05-01T09:00:00.000Z',
                   'Temple EXEMPLE', 'publié')
           RETURNING *`,
          [mereId],
        )
      ).rows[0];
      const notification = await creerNotificationsActivite(
        pool,
        { ...activitePush, statut: 'brouillon' },
        activitePush,
      );
      await envoyerPushNotificationActivite(pool, notification);
      verifier(
        'push seulement fidèle mère éligible, activité portée',
        envois.length === 1 &&
          JSON.stringify(envois[0].jetons) === JSON.stringify(['jeton-mere-78']) &&
          envois[0].charge.activiteId === activitePush.id &&
          envois[0].charge.type === 'activite_publiee',
        JSON.stringify(envois),
      );
      const rejeu = await creerNotificationsActivite(
        pool,
        { ...activitePush, statut: 'brouillon' },
        activitePush,
      );
      await envoyerPushNotificationActivite(pool, rejeu);
      verifier(
        'rejeu push, aucun doublon',
        rejeu.destinataires === 0 && envois.length === 1,
      );
      verifier(
        'destinataire push membre mère attendu',
        notification.memberIds.length === 1 &&
          notification.memberIds[0] === fideleMere.memberId &&
          fideleTutelle.memberId !== fideleMere.memberId,
      );
    } finally {
      definirTransportFcmPourTest(null);
      await pool.end();
    }
  } finally {
    api.kill('SIGTERM');
    await direct.end();
  }

  console.log(
    echecs === 0
      ? '\nNotifications activités : tous les contrôles OK.'
      : `\nNotifications activités : ${echecs} échec(s).`,
  );
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
