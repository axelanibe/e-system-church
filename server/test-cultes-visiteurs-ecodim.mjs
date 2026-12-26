// Test d'intégration, migration 069 : cultes (fin explicite,
// dirigeant, programmation, type libre, conflits), visiteurs
// (habitation, salutation, suivi, responsable, culte, accord),
// présences (cible unique, culte de l'église, doublon 409),
// enfants Écodim (CRUD isolé par église), check-in rattaché au culte.
//
// Base fraîche, schéma et migrations avec le vrai moteur
// (dist/migrate.js), démarrage de l'API, appels HTTP.
// Même forme que server/test-maquette-esc-t2-culte.mjs.
//
// Usage (depuis la racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-cultes-visiteurs-ecodim.mjs`
// Variables : PORT (défaut 4131). PostgreSQL local requis
// (utilisateur postgres / postgres).

import { spawn, execFile } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';

const exec = promisify(execFile);
const JWT_SECRET = 'test-cultes-visiteurs-ecodim-secret-32-caracteres';
const PAYMENT_SECRETS_KEY =
  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
const ADMIN = 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const NOM_DB = 'e_system_church_test_cultes_visiteurs_ecodim';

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
  const port = Number(process.env.PORT ?? 4131);
  const base = `http://127.0.0.1:${port}`;
  const databaseUrl = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
  await creerBase(NOM_DB);
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });
  // Migration rejouée : idempotente, aucun échec au second passage.
  await exec('node', ['dist/migrate.js'], {
    cwd: 'server',
    env: { ...process.env, DATABASE_URL: databaseUrl, JWT_SECRET, PAYMENT_SECRETS_KEY },
  });
  const api = spawn('node', ['dist/index.js'], {
    cwd: 'server',
    env: {
      ...process.env,
      DATABASE_URL: databaseUrl,
      PORT: String(port),
      JWT_SECRET,
      PAYMENT_SECRETS_KEY,
    },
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

    pool = new Client({ connectionString: databaseUrl });
    await pool.connect();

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

    async function inscrire(nom, email) {
      const r = await appel('POST', '/auth/register', null, { confirmation_13_ans_plus: true,
        eglise: { name: nom, city: 'Abidjan' },
        admin: { full_name: `Admin ${nom}`, email, password: 'Test1234!' },
      });
      verifier(`inscription ${nom}`, r.statut === 201, r.texte);
      return r.json?.token;
    }
    const jetonA = await inscrire('Église A 069', 'admin-a-069@example.com');
    const jetonB = await inscrire('Église B 069', 'admin-b-069@example.com');

    console.log('A. Migration 069 :');
    const colonnes = await pool.query(
      `SELECT table_name, column_name FROM information_schema.columns
        WHERE (table_name = 'cultes' AND column_name IN
                 ('date_heure_fin', 'dirigeant', 'programmation', 'type_libelle'))
           OR (table_name = 'visiteurs' AND column_name IN
                 ('lieu_habitation', 'salue', 'suivi',
                  'responsable_member_id', 'culte_id'))
           OR table_name = 'enfants_ecodim'`,
    );
    verifier('colonnes 069 et table enfants_ecodim présentes',
      colonnes.rowCount >= 16, `reçu ${colonnes.rowCount}`);

    console.log('B. Cultes :');
    const culte = await appel('POST', '/cultes', jetonA, {
      titre: 'Culte du dimanche',
      date_heure: '2026-12-20T09:00:00.000Z',
      date_heure_fin: '2026-12-20T11:30:00.000Z',
      lieu: 'Temple principal',
      dirigeant: 'Frère Yao',
      programmation: 'recurrent',
      type_libelle: 'Culte dominical',
    });
    verifier('culte 069 créé, champs renvoyés',
      culte.statut === 201 &&
        culte.json?.dirigeant === 'Frère Yao' &&
        culte.json?.programmation === 'recurrent' &&
        culte.json?.type_libelle === 'Culte dominical' &&
        String(culte.json?.date_heure_fin ?? '').startsWith('2026-12-20T11:30'),
      culte.texte);
    const culteId = culte.json?.id;
    const churchId = culte.json?.church_id;

    const finAvant = await appel('POST', '/cultes', jetonA, {
      titre: 'Culte inversé',
      date_heure: '2026-12-20T09:00:00.000Z',
      date_heure_fin: '2026-12-20T08:00:00.000Z',
    });
    verifier('fin avant début à la création : 400', finAvant.statut === 400, finAvant.texte);

    const patchFin = await appel('PATCH', `/cultes/${culteId}`, jetonA, {
      date_heure_fin: '2026-12-20T08:30:00.000Z',
    });
    verifier('PATCH fin avant début existant : 400', patchFin.statut === 400, patchFin.texte);

    const patchOk = await appel('PATCH', `/cultes/${culteId}`, jetonA, {
      dirigeant: 'Sœur Aya',
    });
    verifier('PATCH dirigeant : 200', patchOk.statut === 200 &&
      patchOk.json?.dirigeant === 'Sœur Aya', patchOk.texte);

    console.log('C. Conflits :');
    const conflits = await appel('GET',
      '/cultes/conflits?debut=2026-12-20T10:00:00.000Z' +
        '&fin=2026-12-20T12:00:00.000Z' +
        '&lieu=Temple%20principal&dirigeant=S%C5%93ur%20Aya',
      jetonA);
    const conflit = (conflits.json?.items ?? []).find((c) => c.id === culteId);
    verifier('conflit trouvé, trois raisons',
      conflits.statut === 200 && conflit &&
        conflit.raisons.includes('chevauchement') &&
        conflit.raisons.includes('meme_lieu') &&
        conflit.raisons.includes('meme_responsable'),
      conflits.texte);
    const sansLui = await appel('GET',
      '/cultes/conflits?debut=2026-12-20T10:00:00.000Z' +
        `&fin=2026-12-20T12:00:00.000Z&exclure_id=${culteId}`,
      jetonA);
    verifier('exclure_id écarte le culte',
      sansLui.statut === 200 &&
        !(sansLui.json?.items ?? []).some((c) => c.id === culteId),
      sansLui.texte);
    const conflitsB = await appel('GET',
      '/cultes/conflits?debut=2026-12-20T10:00:00.000Z&fin=2026-12-20T12:00:00.000Z',
      jetonB);
    verifier('conflits isolés par église',
      conflitsB.statut === 200 && (conflitsB.json?.total ?? -1) === 0,
      conflitsB.texte);

    console.log('D. Visiteurs :');
    const membre = await pool.query(
      `INSERT INTO members (church_id, matricule, full_name, status)
       VALUES ($1, 'T069-001', 'MEMBRE TEST', 'actif') RETURNING id`,
      [churchId],
    );
    const membreId = membre.rows[0].id;
    const visiteur = await appel('POST', '/visiteurs', jetonA, {
      nom: 'Visiteur Test',
      telephone: '0700000000',
      lieu_habitation: 'Bingerville',
      salue: true,
      suivi: 'appel',
      responsable_member_id: membreId,
      culte_id: culteId,
    });
    verifier('visiteur 069 créé, champs renvoyés',
      visiteur.statut === 201 &&
        visiteur.json?.lieu_habitation === 'Bingerville' &&
        visiteur.json?.salue === true &&
        visiteur.json?.suivi === 'appel' &&
        visiteur.json?.responsable_member_id === membreId &&
        visiteur.json?.culte_id === culteId,
      visiteur.texte);
    const visiteurId = visiteur.json?.id;

    const parCulte = await appel('GET', `/visiteurs?culte_id=${culteId}`, jetonA);
    verifier('filtre visiteurs par culte',
      parCulte.statut === 200 &&
        (parCulte.json?.items ?? []).some((v) => v.id === visiteurId),
      parCulte.texte);

    const majVisiteur = await appel('PATCH', `/visiteurs/${visiteurId}`, jetonA, {
      salue: false,
      suivi: 'visite',
    });
    verifier('PATCH salue et suivi',
      majVisiteur.statut === 200 &&
        majVisiteur.json?.salue === false &&
        majVisiteur.json?.suivi === 'visite',
      majVisiteur.texte);

    const sansAccord = await appel('POST',
      `/visiteurs/${visiteurId}/devenir-membre`, jetonA, { member_id: membreId });
    verifier('devenir membre sans accord : 400 accord_requis',
      sansAccord.statut === 400 && sansAccord.json?.error === 'accord_requis',
      sansAccord.texte);
    const avecAccord = await appel('POST',
      `/visiteurs/${visiteurId}/devenir-membre`, jetonA,
      { member_id: membreId, accord: true });
    verifier('devenir membre avec accord : 200',
      avecAccord.statut === 200 && avecAccord.json?.statut === 'devenu_membre',
      avecAccord.texte);

    console.log('E. Présences :');
    const pointe = await appel('POST', '/presences/pointer', jetonA, {
      member_id: membreId, culte_id: culteId, statut: 'present', mode: 'manuel',
    });
    verifier('pointage culte : 200', pointe.statut === 200, pointe.texte);
    const doublon = await appel('POST', '/presences/pointer', jetonA, {
      member_id: membreId, culte_id: culteId, statut: 'absent', mode: 'manuel',
    });
    verifier('doublon pointage : 409 sans écrasement',
      doublon.statut === 409, doublon.texte);
    const relu = await pool.query(
      `SELECT statut FROM presences WHERE member_id = $1 AND culte_id = $2`,
      [membreId, culteId],
    );
    verifier('premier pointage intact en base',
      relu.rows[0]?.statut === 'present', JSON.stringify(relu.rows));
    const deuxCibles = await appel('POST', '/presences/pointer', jetonA, {
      member_id: membreId,
      culte_id: culteId,
      event_id: culteId,
      statut: 'present',
      mode: 'manuel',
    });
    verifier('culte et événement ensemble : 400',
      deuxCibles.statut === 400, deuxCibles.texte);
    const autreEglise = await appel('POST', '/presences/pointer', jetonB, {
      member_id: membreId, culte_id: culteId, statut: 'present', mode: 'manuel',
    });
    verifier('pointage depuis une autre église refusé',
      autreEglise.statut === 404, autreEglise.texte);

    console.log('F. Enfants Écodim :');
    const enfant = await appel('POST', '/ecodim/enfants', jetonA, {
      nom: 'Enfant Test',
      classe: 'Les Petits',
      parent_nom: 'Parent Test',
      telephone: '0700000001',
    });
    verifier('enfant Écodim créé, absent par défaut',
      enfant.statut === 201 && enfant.json?.present === false, enfant.texte);
    const enfantId = enfant.json?.id;
    const present = await appel('PATCH', `/ecodim/enfants/${enfantId}`, jetonA, {
      present: true, culte_id: culteId,
    });
    verifier('présence Écodim rattachée au culte',
      present.statut === 200 &&
        present.json?.present === true &&
        present.json?.culte_id === culteId,
      present.texte);
    const listeB = await appel('GET', '/ecodim/enfants', jetonB);
    verifier('enfants Écodim isolés par église',
      listeB.statut === 200 && (listeB.json?.total ?? -1) === 0, listeB.texte);
    const supprime = await appel('DELETE', `/ecodim/enfants/${enfantId}`, jetonA);
    verifier('suppression enfant Écodim', supprime.statut === 200, supprime.texte);

    console.log('G. Check-in enfant rattaché au culte :');
    const parent = await pool.query(
      `INSERT INTO members (church_id, matricule, full_name, status)
       VALUES ($1, 'T069-002', 'PARENT TEST', 'actif') RETURNING id`,
      [churchId],
    );
    const enfantMembre = await pool.query(
      `INSERT INTO members (church_id, matricule, full_name, status)
       VALUES ($1, 'T069-003', 'ENFANT MEMBRE TEST', 'actif') RETURNING id`,
      [churchId],
    );
    await pool.query(
      `INSERT INTO liens_parent_enfant
         (church_id, parent_member_id, enfant_member_id, lien, statut)
       VALUES ($1, $2, $3, 'pere', 'valide')`,
      [churchId, parent.rows[0].id, enfantMembre.rows[0].id],
    );
    const checkin = await appel('POST', '/checkins-enfants/checkin', jetonA, {
      enfant_member_id: enfantMembre.rows[0].id,
      parent_member_id: parent.rows[0].id,
      code_parent: 'T069-002',
      code_enfant: 'KIDS-T069',
      culte_id: culteId,
    });
    verifier('check-in avec culte_id stocké',
      checkin.statut === 201 && checkin.json?.culte_id === culteId,
      checkin.texte);
  } finally {
    if (pool) await pool.end().catch(() => {});
    api.kill();
  }
  console.log(echecs === 0 ? 'TOUT PASSE' : `${echecs} ECHEC(S)`);
  process.exitCode = echecs === 0 ? 0 : 1;
}

main().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
