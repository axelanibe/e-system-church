// Test d'intégration du verrouillage de l'essai et de l'abonnement
// (point O) : ligne Gratuit créée à l'inscription de l'église,
// lecture seule calculée à la lecture (essai expiré comme abonnement
// payé épuisé, après 5 jours de grâce), écritures rejetées 403 par le
// serveur, lectures libres, abonnement et paiement exemptés, annexe
// verrouillée par sa mère. Migration 052 (essai des églises existantes).
// Même forme que server/test-activites.mjs : base fraîche créée puis
// vidée par le test lui-même, application du schéma puis des migrations
// avec le vrai moteur de migration, démarrage de l'API, appels HTTP.
//
// Usage : `node server/test-verrouillage-essai.mjs`
// Variables : DATABASE_URL (ou PG*), PORT (défaut 4127).
// Si DATABASE_URL est manquant, la boucle de .github/workflows/server.yml
// crée la base d'après le nom du script avant de le lancer ; le script
// recrée sinon sa propre base e_system_church_test_verrouillage.
// Base locale : PostgreSQL est nécessaire.

import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { execFile } from 'node:child_process';
import { Client } from 'pg';

const exec = promisify(execFile);

const PORT = Number(process.env.PORT ?? 4127);
const BASE = `http://127.0.0.1:${PORT}`;
const DATABASE_URL =
  process.env.DATABASE_URL ??
  'postgres://postgres:postgres@127.0.0.1:5432/e_system_church_test_verrouillage';
const DB_NAME = new URL(DATABASE_URL).pathname.replace(/^\//, '');
// Secrets de test seulement, jamais utilisés en production (mêmes valeurs
// factices que test-messagerie-t0).
const JWT_SECRET = 'test-secret-verrouillage-32-caracteres-min';
const PAYMENT_SECRETS_KEY = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

async function appel(methode, chemin, jeton, corps, plateforme) {
  const reponse = await fetch(`${BASE}${chemin}`, {
    method: methode,
    headers: {
      'content-type': 'application/json',
      ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
      ...(plateforme ? { 'x-esystem-platform': plateforme } : {}),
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

function dateJours(decalage) {
  const d = new Date();
  d.setUTCDate(d.getUTCDate() + decalage);
  return d.toISOString().slice(0, 10);
}

async function main() {
  // Base fraîche (celle de DATABASE_URL, recréée par le test lui-même).
  const nomBase = `"${DB_NAME.replace(/"/g, '""')}"`;
  const admin = new Client({
    connectionString: 'postgres://postgres:postgres@127.0.0.1:5432/postgres',
  });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${nomBase}`);
  await admin.query(`CREATE DATABASE ${nomBase}`);
  await admin.end();

  // Schéma + migrations avec le vrai moteur (dont la 052).
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });

  const base = new Client({ connectionString: DATABASE_URL });
  await base.connect();
  const migration052 = await base.query(
    `SELECT 1 FROM schema_migrations WHERE name = '052_essai_eglises_existantes'`,
  );
  verifier('migration 052 appliquée', migration052.rowCount === 1);

  // Démarrage de l'API.
  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL, PORT: String(PORT), JWT_SECRET, PAYMENT_SECRETS_KEY },
    stdio: 'pipe',
  });
  try {
    // Attente de /sante.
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

    // --- 1. Inscription de l'église mère : ligne Gratuit créée ------
    const mere = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Église mère EXEMPLE', city: 'Abidjan', phone: '+2250102030405' },
      admin: {
        full_name: 'Admin EXEMPLE',
        email: 'admin-exemple-verrou@example.com',
        password: 'MotDePasse123!',
        phone: '+22507000011',
      },
      channel: 'web', confirmation_13_ans_plus: true,
    });
    verifier('inscription église mère', mere.statut === 201, mere.texte);
    const jetonMere = mere.json?.token;
    const egliseMereId = mere.json?.church?.id;

    const aboEssai = await appel('GET', '/moi/abonnement', jetonMere);
    verifier(
      'Gratuit créé à l\u2019inscription : 50 membres, enseignements fermés',
      aboEssai.statut === 200 &&
        aboEssai.json?.abonnement?.statut === 'gratuit' &&
        aboEssai.json?.abonnement?.plan_code === 'gratuit' &&
        aboEssai.json?.abonnement?.membres_max === 50 &&
        aboEssai.json?.abonnement?.publication_enseignements === false &&
        aboEssai.json?.abonnement?.montant_fcfa === 0 &&
        aboEssai.json?.abonnement?.date_expiration === null &&
        aboEssai.json?.abonnement?.lecture_seule === false,
      aboEssai.texte,
    );

    // --- 2. Écriture autorisée pendant l'essai -----------------------
    const membre = await appel('POST', '/membres', jetonMere, {
      full_name: 'Jean EXEMPLE',
      phone: '+22507000001',
    });
    verifier('écriture en Gratuit : POST /membres 201', membre.statut === 201, membre.texte);
    const membreId = membre.json?.id ?? membre.json?.membre?.id;

    // --- 3. Annexe rattachée à la mère -------------------------------
    await base.query(
      `UPDATE abonnements a SET plan='base',plan_code='base',statut='actif',
         montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,
         annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,
         publication_enseignements=p.publication_enseignements,
         date_expiration=CURRENT_DATE + INTERVAL '1 year'
       FROM plans_abonnement p WHERE p.code='base' AND a.church_id=$1`,
      [egliseMereId],
    );
    const annexe = await appel('POST', '/auth/register', null, {
      eglise: {
        name: 'Annexe EXEMPLE',
        city: 'Abidjan',
        phone: '+2250504030201',
        parent_code: mere.json?.church?.code,
      },
      admin: {
        full_name: 'Admin annexe EXEMPLE',
        email: 'admin-annexe-exemple-verrou@example.com',
        password: 'MotDePasse123!',
        phone: '+22507000012',
      },
      channel: 'web', confirmation_13_ans_plus: true,
    });
    verifier('inscription annexe', annexe.statut === 201, annexe.texte);
    const jetonAnnexe = annexe.json?.token;
    const egliseAnnexeId = annexe.json?.church?.id;

    const demandes = await appel('GET', '/rattachements', jetonMere);
    const demande = (demandes.json?.recues ?? []).find(
      (r) => r.eglise_id === egliseAnnexeId,
    );
    verifier('demande de rattachement visible par la mère', Boolean(demande), demandes.texte);
    if (demande) {
      const accepte = await appel('POST', `/rattachements/${demande.id}/accepter`, jetonMere);
      verifier('mère accepte le rattachement', accepte.statut === 200, accepte.texte);
    }

    // --- 4. Base expirée depuis 3 jours : grâce, écriture libre -----
    await base.query(
      `UPDATE abonnements SET date_expiration = CURRENT_DATE - 3 WHERE church_id = $1`,
      [egliseMereId],
    );
    const aboGrace = await appel('GET', '/moi/abonnement', jetonMere);
    verifier(
      'Base expirée depuis 3 j : grâce, lecture_seule fausse',
      aboGrace.statut === 200 && aboGrace.json?.abonnement?.lecture_seule === false,
      aboGrace.texte,
    );
    const ecritGrace = await appel('POST', '/membres', jetonMere, {
      full_name: 'Marie EXEMPLE',
      phone: '+22507000002',
    });
    verifier('écriture pendant la grâce : POST /membres 201', ecritGrace.statut === 201, ecritGrace.texte);

    // --- 5. Base expirée depuis 6 jours : lecture seule -------------
    await base.query(
      `UPDATE abonnements SET date_expiration = CURRENT_DATE - 6 WHERE church_id = $1`,
      [egliseMereId],
    );
    const aboVerrou = await appel('GET', '/moi/abonnement', jetonMere);
    verifier(
      'Base expirée depuis 6 j : lecture_seule vraie',
      aboVerrou.statut === 200 && aboVerrou.json?.abonnement?.lecture_seule === true,
      aboVerrou.texte,
    );

    const aboIos = await appel('GET', '/moi/abonnement', jetonMere, undefined, 'ios');
    verifier(
      'iOS jamais suspendu : lecture_seule fausse après grâce',
      aboIos.statut === 200 && aboIos.json?.abonnement?.lecture_seule === false,
      aboIos.texte,
    );
    const ecritIos = await appel('POST', '/membres', jetonMere, {
      full_name: 'Paul iOS EXEMPLE',
      phone: '+22507000013',
    }, 'ios');
    verifier('iOS jamais suspendu : écriture 201 après grâce', ecritIos.statut === 201, ecritIos.texte);
    const ecritAndroid = await appel('POST', '/membres', jetonMere, {
      full_name: 'Paul Android EXEMPLE',
      phone: '+22507000014',
    }, 'android');
    verifier(
      'Android suspendu après grâce : écriture 403 lecture_seule',
      ecritAndroid.statut === 403 && ecritAndroid.json?.error === 'lecture_seule',
      ecritAndroid.texte,
    );
    const ecritWeb = await appel('POST', '/membres', jetonMere, {
      full_name: 'Paul Web EXEMPLE',
      phone: '+22507000015',
    }, 'web');
    verifier(
      'Site suspendu après grâce : écriture 403 lecture_seule',
      ecritWeb.statut === 403 && ecritWeb.json?.error === 'lecture_seule',
      ecritWeb.texte,
    );

    const ecritBloquee = await appel('POST', '/membres', jetonMere, {
      full_name: 'Paul EXEMPLE',
      phone: '+22507000003',
    });
    verifier(
      'écriture verrouillée : POST /membres 403 lecture_seule',
      ecritBloquee.statut === 403 && ecritBloquee.json?.error === 'lecture_seule',
      ecritBloquee.texte,
    );
    if (membreId) {
      const modifBloquee = await appel('PATCH', `/membres/${membreId}`, jetonMere, {
        full_name: 'Jean EXEMPLE',
        phone: '+22507000001',
      });
      verifier(
        'écriture verrouillée : PATCH /membres/:id 403',
        modifBloquee.statut === 403 && modifBloquee.json?.error === 'lecture_seule',
        modifBloquee.texte,
      );
      const supprBloquee = await appel('DELETE', `/membres/${membreId}`, jetonMere);
      verifier(
        'écriture verrouillée : DELETE /membres/:id 403',
        supprBloquee.statut === 403 && supprBloquee.json?.error === 'lecture_seule',
        supprBloquee.texte,
      );
    }
    const lectureAutorisee = await appel('GET', '/membres', jetonMere);
    verifier('lecture libre : GET /membres 200', lectureAutorisee.statut === 200, lectureAutorisee.texte);

    // Abonnement et paiement restent ouverts pour débloquer.
    const codePromo = await appel('POST', '/moi/abonnement/code-promo', jetonMere, {
      code: 'INCONNU',
      duree_annees: 1,
    });
    verifier(
      'abonnement exempté : code-promo 404, pas 403',
      codePromo.statut === 404,
      codePromo.texte,
    );
    const paiement = await appel('POST', '/paiements/executer', jetonMere, {});
    verifier(
      'paiement exempté : /paiements/executer pas 403',
      paiement.statut !== 403,
      paiement.texte,
    );

    // --- 6. Annexe verrouillée par sa mère ---------------------------
    const ecritAnnexe = await appel('POST', '/membres', jetonAnnexe, {
      full_name: 'Luc EXEMPLE',
      phone: '+22507000004',
    });
    verifier(
      'annexe verrouillée par la mère : POST /membres 403',
      ecritAnnexe.statut === 403 && ecritAnnexe.json?.error === 'lecture_seule',
      ecritAnnexe.texte,
    );
    const lectureAnnexe = await appel('GET', '/membres', jetonAnnexe);
    verifier('annexe : lecture libre GET /membres 200', lectureAnnexe.statut === 200, lectureAnnexe.texte);

    // --- 7. Abonnement payé d'un an épuisé ----------------------------
    const mere2 = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Deuxième mère EXEMPLE', city: 'Abidjan', phone: '+2250102030406' },
      admin: {
        full_name: 'Admin 2 EXEMPLE',
        email: 'admin2-exemple-verrou@example.com',
        password: 'MotDePasse123!',
        phone: '+22507000013',
      },
      channel: 'web', confirmation_13_ans_plus: true,
    });
    verifier('inscription deuxième mère', mere2.statut === 201, mere2.texte);
    const jetonMere2 = mere2.json?.token;
    const egliseMere2Id = mere2.json?.church?.id;
    await base.query(
      `UPDATE abonnements a
          SET plan='base',plan_code='base',statut='actif',
              montant_fcfa=p.prix_annuel_fcfa,membres_max=p.membres_max,
              annexes_max=p.annexes_max,stockage_octets=p.stockage_octets,
              publication_enseignements=p.publication_enseignements,
              date_debut = CURRENT_DATE - 400,
              date_expiration = CURRENT_DATE - 3
         FROM plans_abonnement p
        WHERE p.code='base' AND a.church_id = $1`,
      [egliseMere2Id],
    );
    const aboPayeGrace = await appel('GET', '/moi/abonnement', jetonMere2);
    verifier(
      'abonnement payé expiré depuis 3 j : grâce, lecture_seule fausse',
      aboPayeGrace.statut === 200 &&
        aboPayeGrace.json?.abonnement?.statut === 'actif' &&
        aboPayeGrace.json?.abonnement?.lecture_seule === false,
      aboPayeGrace.texte,
    );
    const ecritPayeGrace = await appel('POST', '/membres', jetonMere2, {
      full_name: 'Anne EXEMPLE',
      phone: '+22507000005',
    });
    verifier('abonnement payé en grâce : écriture 201', ecritPayeGrace.statut === 201, ecritPayeGrace.texte);
    await base.query(
      `UPDATE abonnements SET date_expiration = CURRENT_DATE - 6 WHERE church_id = $1`,
      [egliseMere2Id],
    );
    const aboPayeVerrou = await appel('GET', '/moi/abonnement', jetonMere2);
    verifier(
      'abonnement payé expiré depuis 6 j : lecture_seule vraie',
      aboPayeVerrou.statut === 200 && aboPayeVerrou.json?.abonnement?.lecture_seule === true,
      aboPayeVerrou.texte,
    );
    const ecritPayeBloquee = await appel('POST', '/membres', jetonMere2, {
      full_name: 'Marc EXEMPLE',
      phone: '+22507000006',
    });
    verifier(
      'abonnement payé épuisé : écriture 403 lecture_seule',
      ecritPayeBloquee.statut === 403 && ecritPayeBloquee.json?.error === 'lecture_seule',
      ecritPayeBloquee.texte,
    );
    const lecturePaye = await appel('GET', '/membres', jetonMere2);
    verifier('abonnement payé épuisé : lecture libre 200', lecturePaye.statut === 200, lecturePaye.texte);
    const codePromo2 = await appel('POST', '/moi/abonnement/code-promo', jetonMere2, {
      code: 'INCONNU',
      duree_annees: 1,
    });
    verifier(
      'abonnement payé épuisé : code-promo exempté 404',
      codePromo2.statut === 404,
      codePromo2.texte,
    );

    // --- 8. Migration 052 : essai des églises existantes --------------
    await base.query(`DELETE FROM abonnements WHERE church_id = $1`, [egliseMereId]);
    await base.query(
      `DELETE FROM schema_migrations WHERE name = '052_essai_eglises_existantes'`,
    );
    await exec('node', ['dist/migrate.js'], {
      cwd: 'server',
      env: { ...process.env, DATABASE_URL, JWT_SECRET, PAYMENT_SECRETS_KEY },
    });
    const essaiRecree = await base.query(
      `SELECT statut, date_debut, date_expiration FROM abonnements WHERE church_id = $1`,
      [egliseMereId],
    );
    verifier(
      'migration 052 rejouée : essai recréé pour la mère existante',
      essaiRecree.rowCount === 1 &&
        essaiRecree.rows[0].statut === 'essai' &&
        new Date(essaiRecree.rows[0].date_debut).toISOString().slice(0, 10) === dateJours(0) &&
        new Date(essaiRecree.rows[0].date_expiration).toISOString().slice(0, 10) === dateJours(30),
      JSON.stringify(essaiRecree.rows),
    );

    await base.end();
  } finally {
    api.kill();
    await once(api, 'exit').catch(() => undefined);
  }

  console.log(echecs === 0 ? 'TOUS LES TESTS PASSENT' : `${echecs} ÉCHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
