// Test d'intégration du rejeu hors ligne bureau (lot 5).
// POST /file-hors-ligne exécute immédiatement, idempotent par
// cle_client, conflit avant/apres en 409 avec action echouee gardée,
// nouvel essai même clé avec charge corrigée ou _resolution local.
// Tous les types bureau sont exercés, rôles finances et autres,
// périmètre église de la session. Données EXEMPLE seulement.
// Usage (racine du dépôt, après `npm run build` dans server/) :
//   `node server/test-rejeu-bureau-lot5.mjs`
// PostgreSQL local requis (postgres / postgres), PORT défaut 4117.

import { spawn, execFile } from 'node:child_process';
import { once } from 'node:events';
import { setTimeout as sleep } from 'node:timers/promises';
import { promisify } from 'node:util';
import { Client } from 'pg';
import argon2 from 'argon2';

const exec = promisify(execFile);
const PORT = Number(process.env.PORT ?? 4117);
const BASE = `http://127.0.0.1:${PORT}`;
const NOM_DB = 'e_system_church_test_rejeu_bureau';
const DATABASE_URL = `postgres://postgres:postgres@127.0.0.1:5432/${NOM_DB}`;
const JWT_SECRET = 'secret-test-rejeu-bureau-lot5-0123456789';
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
  const admin = new Client({
    connectionString: 'postgres://postgres:postgres@127.0.0.1:5432/postgres',
  });
  await admin.connect();
  await admin.query(`DROP DATABASE IF EXISTS ${NOM_DB}`);
  await admin.query(`CREATE DATABASE ${NOM_DB}`);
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
  let direct = null;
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

    direct = new Client({ connectionString: DATABASE_URL });
    await direct.connect();

    const mere = await appel('POST', '/auth/register', null, {
      eglise: { name: 'Église EXEMPLE rejeu', city: 'Abidjan', phone: '+2250102030405' },
      admin: {
        full_name: 'Admin EXEMPLE',
        email: 'admin-rejeu@example.com',
        phone: '+2250102030405',
        password: 'MotDePasse123!',
      },
      channel: 'web', confirmation_13_ans_plus: true,
    });
    verifier('inscription église', mere.statut === 201, mere.texte);
    const jetonAdmin = mere.json?.token;
    const egliseId = mere.json?.church?.id;

    const hash = await argon2.hash('Test1234!');
    async function creerCompte(email, role) {
      const { rows } = await direct.query(
        `INSERT INTO users (email, password_hash, full_name)
         VALUES ($1, $2, $3) RETURNING id`,
        [email, hash, email],
      );
      await direct.query(
        `INSERT INTO church_users (user_id, church_id, role) VALUES ($1, $2, $3)`,
        [rows[0].id, egliseId, role],
      );
    }
    await creerCompte('tresorier-rejeu@example.com', 'tresorier');
    await creerCompte('responsable-rejeu@example.com', 'responsable_culte');
    async function login(email) {
      const r = await appel('POST', '/auth/login', null, {
        email,
        password: 'Test1234!',
      });
      if (r.statut !== 200) throw new Error(`login ${email} : ${r.texte}`);
      return r.json.token;
    }
    const jetonTresorier = await login('tresorier-rejeu@example.com');
    const jetonResponsable = await login('responsable-rejeu@example.com');

    let compteurCle = 0;
    const meta = (extra = {}) => ({
      avant: '',
      apres: '',
      motif: '',
      auteur: 'Admin EXEMPLE',
      eglise_id: egliseId,
      ...extra,
    });
    async function poster(jeton, type, charge, cle) {
      compteurCle += 1;
      return appel('POST', '/file-hors-ligne', jeton, {
        type_action: type,
        charge,
        cle_client: cle ?? `cle-rejeu-${compteurCle}`,
      });
    }

    // -- Membre : création immédiate, doublon sans réappliquer ---------------
    const membreCharge = {
      id: null, nom: 'Membre Rejeu EXEMPLE', telephone: '', email: '',
      departement: 'Accueil', fonction: 'Porte', cellule: '', statut: 'actif',
      ...meta({ apres: 'Membre Rejeu EXEMPLE · Accueil · Porte · actif' }),
    };
    const membre = await poster(
      jetonResponsable, 'bureau.membre.creer', membreCharge, 'cle-membre-1',
    );
    verifier(
      'membre créé immédiatement, rejouee',
      membre.statut === 201 && membre.json?.statut === 'rejouee' &&
        Boolean(membre.json?.resultat?.id),
      membre.texte,
    );
    const membreId = membre.json?.resultat?.id;
    const membreDoublon = await poster(
      jetonResponsable, 'bureau.membre.creer', membreCharge, 'cle-membre-1',
    );
    verifier(
      'même clé déjà rejouee : succès sans réappliquer',
      membreDoublon.statut === 200 && membreDoublon.json?.deja_rejouee === true,
      membreDoublon.texte,
    );
    const listeMembres = await appel(
      'GET', '/membres?q=Membre%20Rejeu%20EXEMPLE', jetonAdmin,
    );
    verifier(
      'un seul membre créé',
      listeMembres.json?.total === 1,
      listeMembres.texte.slice(0, 200),
    );

    // -- Membre : conflit avant/apres, puis résolution locale -----------------
    const modifierCharge = {
      id: membreId, nom: 'Membre Renommé EXEMPLE', telephone: '', email: '',
      departement: 'Accueil', fonction: 'Porte', cellule: '', statut: 'actif',
      ...meta({
        avant: 'Ancien Nom · Accueil · Porte',
        apres: 'Membre Renommé EXEMPLE · Accueil · Porte · actif',
        motif: 'Correction EXEMPLE',
      }),
    };
    const conflit = await poster(
      jetonResponsable, 'bureau.membre.modifier', modifierCharge, 'cle-membre-modif',
    );
    verifier(
      'conflit modification : 409 exploitable avec état serveur',
      conflit.statut === 409 && conflit.json?.error === 'conflit_synchro' &&
        String(conflit.json?.serveur ?? '').includes('Membre Rejeu EXEMPLE') &&
        conflit.json?.statut === 'echouee',
      conflit.texte,
    );
    const membreApresConflit = await appel('GET', `/membres/${membreId}`, jetonAdmin);
    verifier(
      'conflit : rien écrasé',
      membreApresConflit.json?.full_name === 'Membre Rejeu EXEMPLE',
      membreApresConflit.texte.slice(0, 200),
    );
    const force = await poster(
      jetonResponsable,
      'bureau.membre.modifier',
      { ...modifierCharge, _resolution: 'local' },
      'cle-membre-modif',
    );
    verifier(
      'même clé, résolution locale : appliquée',
      force.statut === 200 && force.json?.statut === 'rejouee' &&
        force.json?.resultat?.full_name === 'Membre Renommé EXEMPLE',
      force.texte,
    );

    const statutMembre = await poster(jetonResponsable, 'bureau.membre.statut', {
      id: membreId, statut: 'suspendu',
      ...meta({ avant: 'Actif', apres: 'suspendu', motif: 'Motif EXEMPLE' }),
    });
    verifier(
      'statut membre rejoué',
      statutMembre.statut === 201 && statutMembre.json?.resultat?.statut === 'suspendu',
      statutMembre.texte,
    );

    // -- Groupes et affectations ----------------------------------------------
    const departement = await poster(jetonResponsable, 'bureau.groupe.departement', {
      id: null, nom: 'Département Rejeu EXEMPLE', detail: 'Détail EXEMPLE',
      responsable_id: membreId, effacer: false,
      ...meta({ apres: `Département Rejeu EXEMPLE · ${membreId}` }),
    });
    verifier('département créé', departement.statut === 201, departement.texte);
    const departementId = departement.json?.resultat?.id;

    const famille = await poster(jetonAdmin, 'bureau.groupe.famille', {
      id: null, nom: 'Famille Rejeu EXEMPLE', detail: 'Quartier EXEMPLE',
      responsable_id: '', effacer: false, ...meta(),
    });
    verifier('famille créée', famille.statut === 201, famille.texte);
    const familleId = famille.json?.resultat?.id;

    const cellule = await poster(jetonAdmin, 'bureau.groupe.cellule', {
      id: null, nom: 'Cellule Rejeu EXEMPLE', detail: 'Quartier EXEMPLE',
      responsable_id: membreId, effacer: false, ...meta(),
    });
    verifier('cellule créée', cellule.statut === 201, cellule.texte);
    const celluleId = cellule.json?.resultat?.id;

    const groupeModifie = await poster(jetonAdmin, 'bureau.groupe.departement', {
      id: departementId, nom: 'Département Renommé EXEMPLE',
      detail: 'Détail EXEMPLE', responsable_id: membreId, effacer: false,
      ...meta({
        avant: 'Département Rejeu EXEMPLE · Membre Renommé EXEMPLE',
        apres: `Département Renommé EXEMPLE · ${membreId}`,
      }),
    });
    verifier(
      'groupe modifié sans conflit',
      groupeModifie.statut === 201 &&
        groupeModifie.json?.resultat?.nom === 'Département Renommé EXEMPLE',
      groupeModifie.texte,
    );

    for (const [type, groupeId] of [
      ['departement', departementId],
      ['famille', familleId],
      ['cellule', celluleId],
    ]) {
      const affectation = await poster(jetonAdmin, 'bureau.groupe.affectation', {
        type, membre_id: membreId, groupe_id: groupeId, affectation_id: null,
        ...meta({ avant: membreId }),
      });
      verifier(
        `affectation ${type} ajoutée`,
        affectation.statut === 201 && Boolean(affectation.json?.resultat?.id),
        affectation.texte,
      );
      if (type === 'famille') {
        const retrait = await poster(jetonAdmin, 'bureau.groupe.affectation', {
          type, membre_id: membreId, groupe_id: groupeId,
          affectation_id: affectation.json.resultat.id,
          ...meta({ avant: membreId }),
        });
        verifier(
          'affectation famille retirée',
          retrait.statut === 201 && retrait.json?.resultat?.retiree === true,
          retrait.texte,
        );
      }
    }

    // -- Culte et présences -----------------------------------------------------
    const culte = await poster(jetonResponsable, 'bureau.culte.creer', {
      id: null, titre: 'Culte Rejeu EXEMPLE', debut: '2026-12-20T09:00',
      fin: '2026-12-20T11:00', lieu: 'Temple EXEMPLE', dirigeant: 'Dirigeant EXEMPLE',
      ...meta({ apres: '2026-12-20T09:00 → 2026-12-20T11:00 · Temple EXEMPLE' }),
    });
    verifier('culte créé', culte.statut === 201, culte.texte);
    const culteId = culte.json?.resultat?.id;

    const culteModifie = await poster(jetonResponsable, 'bureau.culte.modifier', {
      id: culteId, titre: 'Culte Renommé EXEMPLE', debut: '2026-12-20T09:00',
      fin: '2026-12-20T11:00', lieu: 'Temple EXEMPLE', dirigeant: 'Dirigeant EXEMPLE',
      ...meta({
        avant: '2026-12-20T09:00 → 2026-12-20T11:00 · Temple EXEMPLE',
        apres: '2026-12-20T09:00 → 2026-12-20T11:00 · Temple EXEMPLE',
      }),
    });
    verifier(
      'culte modifié sans faux conflit de date',
      culteModifie.statut === 201 &&
        culteModifie.json?.resultat?.titre === 'Culte Renommé EXEMPLE',
      culteModifie.texte,
    );

    const presence = await poster(jetonResponsable, 'presence.pointer', {
      culte_id: culteId, member_id: membreId, matricule: null,
      statut: 'present', mode: 'manuel', ...meta({ apres: 'present' }),
    });
    verifier('présence pointée', presence.statut === 201, presence.texte);
    const presenceId = presence.json?.resultat?.id;
    const retraitPresence = await poster(jetonResponsable, 'bureau.presence.retirer', {
      id: presenceId, ...meta(),
    });
    verifier(
      'présence retirée',
      retraitPresence.statut === 201 && retraitPresence.json?.resultat?.retiree === true,
      retraitPresence.texte,
    );
    const presence2 = await poster(jetonAdmin, 'presence.pointer', {
      culte_id: culteId, member_id: membreId, matricule: null,
      statut: 'present', mode: 'manuel', ...meta({ apres: 'present' }),
    });
    verifier('présence repointée', presence2.statut === 201, presence2.texte);
    const presenceDeja = await poster(jetonAdmin, 'presence.pointer', {
      culte_id: culteId, member_id: membreId, matricule: null,
      statut: 'present', mode: 'manuel', ...meta({ apres: 'present' }),
    });
    verifier(
      'présence déjà pointée même statut : succès sans doublon',
      presenceDeja.statut === 201 && presenceDeja.json?.resultat?.deja === true,
      presenceDeja.texte,
    );
    const presenceConflitCharge = {
      culte_id: culteId, member_id: membreId, matricule: null,
      statut: 'absent', mode: 'manuel', ...meta({ apres: 'absent' }),
    };
    const presenceConflit = await poster(
      jetonAdmin, 'presence.pointer', presenceConflitCharge, 'cle-presence-conflit',
    );
    verifier(
      'présence statut différent : 409 conflit',
      presenceConflit.statut === 409 &&
        presenceConflit.json?.error === 'conflit_synchro',
      presenceConflit.texte,
    );
    const presenceForcee = await poster(
      jetonAdmin,
      'presence.pointer',
      { ...presenceConflitCharge, _resolution: 'local' },
      'cle-presence-conflit',
    );
    verifier(
      'présence forcée en résolution locale',
      presenceForcee.statut === 200 &&
        presenceForcee.json?.resultat?.statut === 'absent',
      presenceForcee.texte,
    );

    // -- Visiteur ---------------------------------------------------------------
    const visiteur = await poster(jetonResponsable, 'bureau.visiteur.creer', {
      id: null, nom: 'Visiteur Rejeu EXEMPLE', telephone: '', habitation: 'Quartier EXEMPLE',
      salue: false, suivi: 'aucun', responsable_id: '', culte_id: culteId,
      ...meta({ apres: 'salué false · suivi aucun' }),
    });
    verifier('visiteur créé', visiteur.statut === 201, visiteur.texte);
    const visiteurId = visiteur.json?.resultat?.id;

    const visiteurModifie = await poster(jetonResponsable, 'bureau.visiteur.modifier', {
      id: visiteurId, nom: 'Visiteur Rejeu EXEMPLE', telephone: '',
      habitation: 'Quartier EXEMPLE', salue: true, suivi: 'appel',
      responsable_id: membreId, culte_id: culteId,
      ...meta({ apres: 'salué true · suivi appel' }),
    });
    verifier(
      'visiteur suivi modifié',
      visiteurModifie.statut === 201 && visiteurModifie.json?.resultat?.suivi === 'appel',
      visiteurModifie.texte,
    );

    const visiteurMembre = await poster(jetonResponsable, 'bureau.visiteur.membre', {
      visiteur_id: visiteurId, accord: true,
      ...meta({ motif: 'accord explicite' }),
    });
    verifier(
      'visiteur devenu membre, membre créé dans la même transaction',
      visiteurMembre.statut === 201 &&
        visiteurMembre.json?.resultat?.statut === 'devenu_membre' &&
        Boolean(visiteurMembre.json?.resultat?.membre?.id),
      visiteurMembre.texte,
    );
    const visiteurMembreBis = await poster(jetonResponsable, 'bureau.visiteur.membre', {
      visiteur_id: visiteurId, accord: true,
      ...meta({ motif: 'accord explicite' }),
    });
    verifier(
      'visiteur déjà membre : 409, pas de second membre',
      visiteurMembreBis.statut === 409 && visiteurMembreBis.json?.statut === 'echouee',
      visiteurMembreBis.texte,
    );

    // -- Finances : rôles, contribution, confirmation ---------------------------
    const financeRefusee = await poster(jetonResponsable, 'contribution.creer', {
      type: 'offrande', amount_fcfa: 1000, payment_method: 'especes',
      member_id: membreId, payment_ref: null, note: null, date_contribution: null,
      ...meta(),
    });
    verifier(
      'finances refusées au responsable : 403',
      financeRefusee.statut === 403,
      financeRefusee.texte,
    );
    const nonFinanceRefusee = await poster(jetonTresorier, 'bureau.membre.creer', {
      id: null, nom: 'Membre Refusé EXEMPLE', telephone: '', email: '',
      departement: '', fonction: '', cellule: '', statut: 'actif', ...meta(),
    });
    verifier(
      'non-finances refusées au trésorier : 403',
      nonFinanceRefusee.statut === 403,
      nonFinanceRefusee.texte,
    );

    const contribution = await poster(jetonTresorier, 'contribution.creer', {
      type: 'offrande', amount_fcfa: 5000, payment_method: 'especes',
      member_id: membreId, payment_ref: null, note: 'Note EXEMPLE',
      date_contribution: null,
      ...meta({ apres: 'offrande · 5000 · especes' }),
    });
    verifier(
      'contribution créée en attente',
      contribution.statut === 201 &&
        contribution.json?.resultat?.status === 'en_attente',
      contribution.texte,
    );
    const contributionId = contribution.json?.resultat?.id;

    const confirmeCharge = {
      id: contributionId, statut: 'confirme',
      ...meta({ avant: 'en_attente', apres: 'confirme' }),
    };
    const confirmeTresorier = await poster(
      jetonTresorier, 'bureau.contribution.statut', confirmeCharge, 'cle-confirme-1',
    );
    verifier(
      'confirmation par trésorier : 409, echouee gardée',
      confirmeTresorier.statut === 409 &&
        confirmeTresorier.json?.error === 'forbidden' &&
        confirmeTresorier.json?.statut === 'echouee',
      confirmeTresorier.texte,
    );
    const confirmeAdmin = await poster(
      jetonAdmin, 'bureau.contribution.statut', confirmeCharge, 'cle-confirme-1',
    );
    verifier(
      'même clé rejouée par admin : confirmée avec reçu',
      confirmeAdmin.statut === 200 &&
        confirmeAdmin.json?.resultat?.status === 'confirme' &&
        Boolean(confirmeAdmin.json?.resultat?.recu_numero),
      confirmeAdmin.texte,
    );

    // -- Dépense : motif récupéré, validation en deux temps ---------------------
    const depense = await poster(jetonTresorier, 'bureau.depense.creer', {
      montant_fcfa: 25000, mode_paiement: 'especes', justificatif_ref: null,
      date_depense: null, fournisseur_beneficiaire: 'Fournisseur EXEMPLE',
      ...meta({ apres: 'Achat chaises EXEMPLE · 25000 · especes' }),
    });
    verifier(
      'dépense créée, motif récupéré depuis apres, référence DEP',
      depense.statut === 201 &&
        depense.json?.resultat?.motif === 'Achat chaises EXEMPLE' &&
        String(depense.json?.resultat?.reference ?? '').startsWith('DEP-'),
      depense.texte,
    );
    const depenseId = depense.json?.resultat?.id;

    const etape1 = await poster(jetonTresorier, 'bureau.depense.statut', {
      id: depenseId, statut: 'validee_tresorier',
      ...meta({ avant: 'soumise', apres: 'validee_tresorier' }),
    });
    verifier('dépense validée trésorier', etape1.statut === 201, etape1.texte);

    const etape2Charge = {
      id: depenseId, statut: 'validee_pasteur',
      ...meta({ avant: 'validee_tresorier', apres: 'validee_pasteur' }),
    };
    const etape2Tresorier = await poster(
      jetonTresorier, 'bureau.depense.statut', etape2Charge, 'cle-depense-etape2',
    );
    verifier(
      'étape pasteur par trésorier : 409 echouee',
      etape2Tresorier.statut === 409 && etape2Tresorier.json?.statut === 'echouee',
      etape2Tresorier.texte,
    );
    const etape2Admin = await poster(
      jetonAdmin, 'bureau.depense.statut', etape2Charge, 'cle-depense-etape2',
    );
    verifier('étape pasteur par admin, même clé', etape2Admin.statut === 200, etape2Admin.texte);

    const payee = await poster(jetonTresorier, 'bureau.depense.statut', {
      id: depenseId, statut: 'payee',
      ...meta({ avant: 'validee_pasteur', apres: 'payee' }),
    });
    verifier('dépense payée', payee.statut === 201, payee.texte);

    const caisse = await poster(jetonTresorier, 'bureau.caisse.mouvement', {
      type: 'entree', montant_fcfa: 10000, reference: 'REF-EXEMPLE',
      ...meta({ apres: 'entree · 10000' }),
    });
    verifier(
      'mouvement de caisse rejoué',
      caisse.statut === 201 && caisse.json?.resultat?.montant_fcfa === 10000,
      caisse.texte,
    );
    const solde = await appel('GET', '/finances/caisse', jetonAdmin);
    verifier(
      'caisse : confirmation, dépense payée et mouvement comptés',
      solde.json?.entrees === 15000 && solde.json?.sorties === 25000,
      solde.texte,
    );

    // -- Échec gardé, charge corrigée même clé ----------------------------------
    const invalide = await poster(
      jetonTresorier,
      'contribution.creer',
      {
        type: 'offrande', amount_fcfa: -5, payment_method: 'especes',
        member_id: membreId, payment_ref: null, note: null,
        date_contribution: null, ...meta(),
      },
      'cle-corrigee-1',
    );
    verifier(
      'charge invalide : 409, echouee gardée',
      invalide.statut === 409 && invalide.json?.statut === 'echouee',
      invalide.texte,
    );
    const corrigee = await poster(
      jetonTresorier,
      'contribution.creer',
      {
        type: 'offrande', amount_fcfa: 3000, payment_method: 'especes',
        member_id: membreId, payment_ref: null, note: null,
        date_contribution: null, ...meta(),
      },
      'cle-corrigee-1',
    );
    verifier(
      'charge corrigée même clé : appliquée',
      corrigee.statut === 200 && corrigee.json?.statut === 'rejouee',
      corrigee.texte,
    );

    // -- Autre église dans la charge ---------------------------------------------
    const autreEglise = await poster(
      jetonAdmin,
      'bureau.presence.retirer',
      {
        id: '55555555-5555-4555-8555-555555555555',
        ...meta({ eglise_id: '66666666-6666-4666-8666-666666666666' }),
      },
      'cle-eglise-1',
    );
    verifier(
      'eglise_id différent : 409 echouee, rien appliqué',
      autreEglise.statut === 409 && autreEglise.json?.error === 'eglise_differente',
      autreEglise.texte,
    );
    const egliseCorrigee = await poster(
      jetonAdmin,
      'bureau.presence.retirer',
      { id: '55555555-5555-4555-8555-555555555555', ...meta() },
      'cle-eglise-1',
    );
    verifier(
      'eglise_id corrigé même clé : succès, déjà absente',
      egliseCorrigee.statut === 200 &&
        egliseCorrigee.json?.resultat?.deja_absente === true,
      egliseCorrigee.texte,
    );

    // -- Rejeu unitaire d'une action echouee --------------------------------------
    const aRejouer = await poster(
      jetonAdmin,
      'bureau.caisse.mouvement',
      { type: 'sortie', montant_fcfa: -1, reference: null, ...meta() },
      'cle-a-rejouer-1',
    );
    verifier('action à rejouer en échec', aRejouer.statut === 409, aRejouer.texte);
    await direct.query(
      `UPDATE actions_hors_ligne
          SET charge = jsonb_set(charge, '{montant_fcfa}', '2000')
        WHERE cle_client = 'cle-a-rejouer-1'`,
    );
    const rejouee = await appel(
      'POST',
      `/file-hors-ligne/${aRejouer.json.id}/rejouer`,
      jetonAdmin,
      {},
    );
    verifier(
      'rejeu unitaire après correction : rejouee',
      rejouee.statut === 200 && rejouee.json?.statut === 'rejouee',
      rejouee.texte,
    );
    const rejoueeBis = await appel(
      'POST',
      `/file-hors-ligne/${aRejouer.json.id}/rejouer`,
      jetonAdmin,
      {},
    );
    verifier(
      'rejeu unitaire déjà rejouee : succès sans réappliquer',
      rejoueeBis.statut === 200 && rejoueeBis.json?.deja_rejouee === true,
      rejoueeBis.texte,
    );

    // -- File visible, isolation des rôles -----------------------------------------
    const fileTresorier = await appel('GET', '/file-hors-ligne?limit=100', jetonTresorier);
    verifier(
      'trésorier voit ses actions seulement',
      fileTresorier.statut === 200 &&
        fileTresorier.json.items.every((a) => a.type_action !== 'bureau.membre.creer'),
      fileTresorier.texte.slice(0, 200),
    );
  } finally {
    if (direct) await direct.end().catch(() => {});
    api.kill();
    await once(api, 'exit').catch(() => {});
  }
  console.log(echecs === 0 ? 'TOUS LES TESTS PASSENT' : `${echecs} ÉCHEC(S)`);
  process.exit(echecs === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
