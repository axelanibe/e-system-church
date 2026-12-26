// Test intégration QR intelligent présence, migration 091.
// Session bureau, jeton signé renouvelé, scan membre connecté,
// doublon refusé, visiteur consentements séparés, unicité,
// borne USB HID, recherche accueil, pause, renouvellement,
// autre église refusée, page publique.
// Base fraîche, schéma et migrations avec le vrai moteur.
// Usage racine dépôt, après npm run build dans server :
//   node server/test-qr-intelligent-presence.mjs
// PORT défaut 4147. PostgreSQL local requis.

import { spawn, execFile } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';

const exec = promisify(execFile);
const JWT_SECRET = 'test-qr-presence-secret-0123456789abcdef';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_qr_presence';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) console.log(`  OK ${nom}`);
  else { echecs += 1; console.log(`  ECHEC ${nom} ${detail}`); }
}

async function main() {
  const port = Number(process.env.PORT ?? 4147);
  const base = `http://127.0.0.1:${port}`;
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  const admin = new Client({ connectionString: ADMIN });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  await admin.query(`CREATE DATABASE ${NOM_DB}`);
  await admin.end();
  const env = { ...process.env, DATABASE_URL: databaseUrl, JWT_SECRET, PAYMENT_SECRETS_KEY };
  await exec('node', ['dist/migrate.js'], { cwd: 'server', env });
  await exec('node', ['dist/migrate.js'], { cwd: 'server', env });
  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server', env: { ...env, PORT: String(port) }, stdio: 'pipe',
  });
  let pool = null;
  try {
    let pret = false;
    for (let i = 0; i < 30 && !pret; i += 1) {
      await sleep(500);
      try { pret = (await fetch(`${base}/sante`)).ok; } catch { pret = false; }
    }
    verifier('API démarrée', pret);
    if (!pret) return;
    pool = new Client({ connectionString: databaseUrl });
    await pool.connect();

    async function appel(methode, chemin, jeton, corps) {
      const r = await fetch(`${base}${chemin}`, {
        method: methode,
        signal: AbortSignal.timeout(15000),
        headers: {
          'content-type': 'application/json',
          ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
        },
        body: corps === undefined ? undefined : JSON.stringify(corps),
      });
      const texte = await r.text();
      let json = null;
      try { json = JSON.parse(texte); } catch { json = null; }
      return { statut: r.status, json, texte };
    }

    async function inscrire(nom, email) {
      const r = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
        eglise: { name: nom, city: 'Abidjan' },
        admin: { full_name: `Admin ${nom}`, email, password: 'Test1234!' },
      });
      verifier(`inscription ${nom}`, r.statut === 201, r.texte);
      return r.json?.token;
    }
    const jetonA = await inscrire('Église QR A', 'admin-qr-a@example.com');
    const jetonB = await inscrire('Église QR B', 'admin-qr-b@example.com');

    console.log('A. Migration 091 :');
    const tables = await pool.query(
      `SELECT table_name FROM information_schema.tables
        WHERE table_name IN ('sessions_qr_presence','qr_presence_tentatives')`);
    verifier('tables session et tentatives', tables.rowCount === 2);
    const mig = await pool.query(
      `SELECT 1 FROM schema_migrations WHERE name = '091_qr_intelligent_presence'`);
    verifier('migration 091 enregistrée', mig.rowCount === 1);

    // Culte en cours, fenêtre ouverte.
    const debut = new Date(Date.now() - 10 * 60000).toISOString();
    const fin = new Date(Date.now() + 90 * 60000).toISOString();
    const culte = await appel('POST', '/cultes', jetonA, {
      titre: 'Culte QR', date_heure: debut, date_heure_fin: fin,
      lieu: 'Temple', programmation: 'date',
    });
    verifier('culte créé', culte.statut === 201, culte.texte);
    const culteId = culte.json.id;

    // Membres, un lié au compte admin, deux pour borne et recherche.
    const eglise = await pool.query(
      `SELECT church_id FROM cultes WHERE id = $1`, [culteId]);
    const churchId = eglise.rows[0].church_id;
    const adminUser = await pool.query(
      `SELECT id FROM users WHERE email = 'admin-qr-a@example.com'`);
    async function membre(nom, matricule, userId = null) {
      const r = await pool.query(
        `INSERT INTO members (church_id, full_name, matricule, user_id, phone)
         VALUES ($1,$2,$3,$4,'0700000000') RETURNING id`,
        [churchId, nom, matricule, userId]);
      return r.rows[0].id;
    }
    const membreAdmin = await membre('Membre Connecte', 'QR-001', adminUser.rows[0].id);
    await pool.query(`UPDATE users SET member_id = $1 WHERE id = $2`,
      [membreAdmin, adminUser.rows[0].id]);
    const membreBorne = await membre('Membre Borne', 'QR-002');
    const membreRecherche = await membre('Membre Recherche', 'QR-003');

    console.log('B. Session bureau :');
    const session = await appel('POST', '/qr-presence/sessions', jetonA, {
      culte_id: culteId, rayon_metres: 150,
    });
    verifier('session ouverte', session.statut === 200, session.texte);
    const sessionId = session.json.session.id;
    const jetonQr = session.json.session.jeton;
    verifier('jeton signé présent', typeof jetonQr === 'string' && jetonQr.includes('.'));
    verifier('QR contenu URL publique',
      session.json.session.qr_contenu.includes('/qr-presence/p?t='));
    verifier('renouvellement 30 secondes',
      session.json.session.renouvelle_dans_secondes >= 1 &&
      session.json.session.renouvelle_dans_secondes <= 30);
    const reprise = await appel('POST', '/qr-presence/sessions', jetonA, {
      culte_id: culteId,
    });
    verifier('reprise même session', reprise.json.session.id === sessionId);
    const autreEgliseSession = await appel(
      'GET', `/qr-presence/sessions/${sessionId}`, jetonB);
    verifier('session autre église invisible', autreEgliseSession.statut === 404);

    console.log('C. Scan membre connecté :');
    const scan = await appel('POST', '/qr-presence/scan', jetonA, { jeton: jetonQr });
    verifier('membre pointé', scan.statut === 200 && scan.json.type === 'membre', scan.texte);
    const scan2 = await appel('POST', '/qr-presence/scan', jetonA, { jeton: jetonQr });
    verifier('doublon membre 409', scan2.statut === 409 &&
      scan2.json.error === 'deja_pointe', scan2.texte);
    const scanAutre = await appel('POST', '/qr-presence/scan', jetonB, { jeton: jetonQr });
    verifier('autre église 403', scanAutre.statut === 403 &&
      scanAutre.json.error === 'autre_eglise', scanAutre.texte);
    const scanFaux = await appel('POST', '/qr-presence/scan', jetonA, {
      jeton: `${jetonQr.slice(0, -3)}abc`,
    });
    verifier('signature fausse refusée', scanFaux.statut === 410, scanFaux.texte);

    console.log('D. Visiteur consentements :');
    const echange = await appel('POST', '/qr-presence/scan', null, { jeton: jetonQr });
    verifier('ticket visiteur', echange.statut === 200 &&
      echange.json.type === 'visiteur' && echange.json.ticket_visiteur, echange.texte);
    const ticket = echange.json.ticket_visiteur;
    const sansConsentement = await appel('POST', '/qr-presence/visiteur', null, {
      ticket_visiteur: ticket, nom: 'Visiteur Sans Accord',
      consentement_presence: false,
    });
    verifier('sans consentement refusé', sansConsentement.statut === 400 &&
      sansConsentement.json.error === 'consentement_requis', sansConsentement.texte);
    const visiteur = await appel('POST', '/qr-presence/visiteur', null, {
      ticket_visiteur: ticket, nom: 'Visiteur Nouveau',
      contact: '0708091011', lieu_habitation: 'Cocody',
      consentement_presence: true, consentement_suivi: true,
      consentement_compte: false,
    });
    verifier('visiteur enregistré', visiteur.statut === 201, visiteur.texte);
    verifier('aucun compte créé', visiteur.json.compte_cree === false);
    const visiteurDoublon = await appel('POST', '/qr-presence/visiteur', null, {
      ticket_visiteur: ticket, nom: 'Visiteur Nouveau',
      contact: '0708091011', lieu_habitation: 'Cocody',
      consentement_presence: true,
    });
    verifier('doublon visiteur 409', visiteurDoublon.statut === 409, visiteurDoublon.texte);
    const fiche = await pool.query(
      `SELECT suivi, lieu_habitation FROM visiteurs
        WHERE church_id = $1 AND nom = 'Visiteur Nouveau'`, [churchId]);
    verifier('fiche suivi accueil', fiche.rowCount === 1 &&
      fiche.rows[0].suivi === 'appel', JSON.stringify(fiche.rows));

    console.log('E. Borne USB HID et recherche :');
    const borne = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/borne`, jetonA, { code: 'QR-002' });
    verifier('borne pointe carte', borne.statut === 200, borne.texte);
    const borne2 = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/borne`, jetonA, { code: 'QR-002' });
    verifier('borne doublon 409', borne2.statut === 409, borne2.texte);
    const borneSession = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/borne`, jetonA,
      { code: session.json.session.qr_contenu });
    verifier('QR session à la borne refusé', borneSession.statut === 400, borneSession.texte);
    const recherche = await appel(
      'GET', `/qr-presence/sessions/${sessionId}/recherche?q=Recherche`, jetonA);
    verifier('recherche trouve membre', recherche.statut === 200 &&
      recherche.json.items.some((m) => m.id === membreRecherche), recherche.texte);
    const pointer = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/recherche/pointer`, jetonA,
      { member_id: membreRecherche });
    verifier('recherche pointe', pointer.statut === 200, pointer.texte);
    const pointer2 = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/recherche/pointer`, jetonA,
      { member_id: membreRecherche });
    verifier('recherche doublon 409', pointer2.statut === 409, pointer2.texte);
    void membreBorne;

    console.log('F. Compteurs, pause, renouvellement :');
    const vue = await appel('GET', `/qr-presence/sessions/${sessionId}`, jetonA);
    verifier('compteurs présents 4', vue.json.compteurs.presents === 4,
      JSON.stringify(vue.json.compteurs));
    verifier('membres 3 visiteurs 1', vue.json.compteurs.membres === 3 &&
      vue.json.compteurs.visiteurs === 1);
    verifier('doublons comptés', vue.json.compteurs.doublons_refuses >= 4,
      JSON.stringify(vue.json.compteurs));
    verifier('arrivées récentes', vue.json.arrivees.length === 4);
    const renouvele = await appel(
      'POST', `/qr-presence/sessions/${sessionId}/renouveler`, jetonA, {});
    verifier('renouvellement génération', renouvele.statut === 200 &&
      renouvele.json.session.jeton !== jetonQr, renouvele.texte);
    const ancien = await appel('POST', '/qr-presence/scan', null, { jeton: jetonQr });
    verifier('ancien jeton refusé', ancien.statut === 410, ancien.texte);
    const pause = await appel('PATCH', `/qr-presence/sessions/${sessionId}`, jetonA, {
      statut: 'pause',
    });
    verifier('pause sans QR', pause.json.session.statut === 'pause' &&
      pause.json.session.qr_contenu === null, pause.texte);
    const scanPause = await appel('POST', '/qr-presence/scan', null, {
      jeton: renouvele.json.session.jeton,
    });
    verifier('scan en pause refusé', scanPause.statut === 409, scanPause.texte);
    const repriseSession = await appel(
      'PATCH', `/qr-presence/sessions/${sessionId}`, jetonA, {
        statut: 'ouverte', visiteurs_qr: false, rayon_metres: 200,
        invitation_zone: true, balise_entree: true,
      });
    verifier('reprise réglages', repriseSession.json.session.statut === 'ouverte' &&
      repriseSession.json.session.rayon_metres === 200, repriseSession.texte);
    const visiteurFerme = await appel('POST', '/qr-presence/scan', null, {
      jeton: repriseSession.json.session.jeton,
    });
    verifier('visiteurs QR fermés', visiteurFerme.statut === 403, visiteurFerme.texte);

    console.log('G. Invitation GPS et Bluetooth, migration 094 :');
    const mig094 = await pool.query(
      `SELECT 1 FROM schema_migrations
        WHERE name = '094_invitation_presence_gps_bluetooth'`);
    verifier('migration 094 enregistrée', mig094.rowCount === 1);
    const colonnes = await pool.query(
      `SELECT column_name FROM information_schema.columns
        WHERE table_name = 'churches'
          AND column_name IN ('balise_uuid','balise_majeur','balise_seuil_rssi')`);
    verifier('colonnes balise église', colonnes.rowCount === 3);
    const reglages = await appel('PATCH', '/qr-presence/reglages', jetonA, {
      latitude: 5.3599, longitude: -4.0083,
      balise_uuid: '11111111-2222-3333-4444-555555555555',
      balise_majeur: 1, balise_seuil_rssi: -70,
    });
    verifier('réglages bureau enregistrés', reglages.statut === 200 &&
      reglages.json.latitude === 5.3599 &&
      reglages.json.balise_majeur === 1 &&
      reglages.json.balise_seuil_rssi === -70, reglages.texte);
    const reglagesLus = await appel('GET', '/qr-presence/reglages', jetonA);
    verifier('réglages bureau relus', reglagesLus.statut === 200 &&
      reglagesLus.json.balise_uuid ===
        '11111111-2222-3333-4444-555555555555', reglagesLus.texte);
    const reglagesAutre = await appel('GET', '/qr-presence/reglages', jetonB);
    verifier('réglages autre église isolés', reglagesAutre.statut === 200 &&
      reglagesAutre.json.latitude === null &&
      reglagesAutre.json.balise_uuid === null, reglagesAutre.texte);
    const uuidFaux = await appel('PATCH', '/qr-presence/reglages', jetonA, {
      balise_uuid: 'pas-un-uuid',
    });
    verifier('UUID balise invalide refusé', uuidFaux.statut === 400,
      uuidFaux.texte);
    const avantLecture = await pool.query(
      `SELECT (SELECT count(*)::int FROM qr_presence_tentatives) AS tentatives,
              (SELECT count(*)::int FROM presences) AS presences,
              (SELECT updated_at FROM sessions_qr_presence WHERE id = $1)
                AS session_maj`,
      [sessionId]);
    const invitation = await appel(
      'GET', `/qr-presence/invitation?culte_id=${culteId}`, jetonA);
    verifier('invitation membre lue', invitation.statut === 200 &&
      invitation.json.session_ouverte === true &&
      invitation.json.invitation_zone === true &&
      invitation.json.balise_entree === true &&
      invitation.json.latitude === 5.3599 &&
      invitation.json.balise_seuil_rssi === -70, invitation.texte);
    verifier('invitation sans jeton QR',
      invitation.json.jeton === undefined &&
      invitation.json.qr_contenu === undefined, invitation.texte);
    const apresLecture = await pool.query(
      `SELECT (SELECT count(*)::int FROM qr_presence_tentatives) AS tentatives,
              (SELECT count(*)::int FROM presences) AS presences,
              (SELECT updated_at FROM sessions_qr_presence WHERE id = $1)
                AS session_maj`,
      [sessionId]);
    verifier('lecture invitation sans écriture',
      avantLecture.rows[0].tentatives === apresLecture.rows[0].tentatives &&
      avantLecture.rows[0].presences === apresLecture.rows[0].presences &&
      String(avantLecture.rows[0].session_maj) ===
        String(apresLecture.rows[0].session_maj));
    const invitationAutre = await appel(
      'GET', `/qr-presence/invitation?culte_id=${culteId}`, jetonB);
    verifier('invitation autre église 404', invitationAutre.statut === 404,
      invitationAutre.texte);
    const invitationSansCompte = await appel(
      'GET', `/qr-presence/invitation?culte_id=${culteId}`, null);
    verifier('invitation sans compte 401',
      invitationSansCompte.statut === 401, invitationSansCompte.texte);

    console.log('H. Page publique :');
    const page = await fetch(
      `${base}/qr-presence/p?t=${repriseSession.json.session.jeton}`);
    const html = await page.text();
    verifier('page formulaire', page.status === 200 &&
      html.includes('Première visite') &&
      html.includes('Aucun compte créé sans votre accord'),
      `${page.status} ${html.slice(0, 200)}`);

    const presences = await pool.query(
      `SELECT mode, count(*)::int AS n FROM presences
        WHERE church_id = $1 AND culte_id = $2 GROUP BY mode ORDER BY mode`,
      [churchId, culteId]);
    verifier('modes pointage distincts', presences.rowCount === 3,
      JSON.stringify(presences.rows));
  } finally {
    if (pool) await pool.end().catch(() => {});
    api.kill('SIGTERM');
  }
  console.log(echecs === 0 ? '\nQR intelligent : tout passe.' :
    `\nQR intelligent : ${echecs} échec(s).`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => { console.error(e); process.exit(1); });
