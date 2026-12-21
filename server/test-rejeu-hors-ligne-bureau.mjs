// Tests unitaires du rejeu hors ligne bureau (lot 5), sans base réelle.
// Fonctions pures exportées par routes/confiance.ts + exécution sur
// fausse base en mémoire (verrou, conflit, force, idempotence).
// Prérequis : `npm run build` dans server/ (importe dist/).
// Usage : `node server/test-rejeu-hors-ligne-bureau.mjs`

import {
  TYPES_REJEU_HORS_LIGNE,
  conflitRejeuHorsLigne,
  executerActionHorsLigneStockee,
  motifDepenseRejeu,
  rolesRejeuHorsLigne,
  validerChargeRejeuHorsLigne,
} from './dist/routes/confiance.js';

let echecs = 0;
function verifier(nom, condition, detail = '') {
  if (condition) {
    console.log(`  OK ${nom}`);
  } else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

const EGLISE = '11111111-1111-4111-8111-111111111111';
const AUTRE_EGLISE = '22222222-2222-4222-8222-222222222222';
const MEMBRE = '33333333-3333-4333-8333-333333333333';
const CONTRIBUTION = '44444444-4444-4444-8444-444444444444';
const META = {
  avant: '',
  apres: '',
  motif: '',
  auteur: 'Admin EXEMPLE',
  eglise_id: EGLISE,
};

// -- Types et rôles -----------------------------------------------------------
verifier('21 types bureau rejouables', TYPES_REJEU_HORS_LIGNE.length === 21);
for (const type of [
  'bureau.membre.creer', 'bureau.membre.modifier', 'bureau.membre.statut',
  'bureau.groupe.departement', 'bureau.groupe.famille', 'bureau.groupe.cellule',
  'bureau.groupe.affectation', 'bureau.culte.creer', 'bureau.culte.modifier',
  'presence.pointer', 'bureau.presence.retirer', 'bureau.visiteur.creer',
  'bureau.visiteur.modifier', 'bureau.visiteur.membre', 'contribution.creer',
  'bureau.depense.creer', 'bureau.contribution.statut',
  'bureau.depense.statut', 'bureau.caisse.mouvement',
  'centre_accueil.creer', 'centre_accueil.maj',
]) {
  verifier(`type présent : ${type}`, TYPES_REJEU_HORS_LIGNE.includes(type));
}
verifier(
  'centre accueil : accueil et régie inclus',
  JSON.stringify(rolesRejeuHorsLigne('centre_accueil.creer')) ===
    JSON.stringify(['super_admin', 'admin_eglise', 'responsable_culte', 'accueil_culte', 'regie_culte']),
);
verifier(
  'finances : admin et trésorier seulement',
  JSON.stringify(rolesRejeuHorsLigne('bureau.caisse.mouvement')) ===
    JSON.stringify(['admin_eglise', 'tresorier']),
);
verifier(
  'autres : admin et responsable seulement',
  JSON.stringify(rolesRejeuHorsLigne('bureau.membre.creer')) ===
    JSON.stringify(['admin_eglise', 'responsable_culte']),
);
verifier('type inconnu : aucun rôle', rolesRejeuHorsLigne('bureau.inconnu').length === 0);

// -- Validation stricte ---------------------------------------------------------
const membreOk = validerChargeRejeuHorsLigne('bureau.membre.creer', {
  id: null, nom: 'Membre EXEMPLE', telephone: '', email: '',
  departement: '', fonction: '', cellule: '', statut: 'actif', ...META,
});
verifier('membre creer, vides acceptés', membreOk.ok && membreOk.data.telephone === null);
verifier(
  'champ inconnu refusé',
  !validerChargeRejeuHorsLigne('bureau.membre.creer', {
    id: null, nom: 'Membre EXEMPLE', statut: 'actif', champ_surprise: 1, ...META,
  }).ok,
);
verifier(
  'creer avec id refusé',
  !validerChargeRejeuHorsLigne('bureau.membre.creer', {
    id: MEMBRE, nom: 'Membre EXEMPLE', statut: 'actif', ...META,
  }).ok,
);
verifier(
  'modifier sans id refusé',
  !validerChargeRejeuHorsLigne('bureau.culte.modifier', {
    titre: 'Culte EXEMPLE', debut: '2026-12-20T09:00', fin: '2026-12-20T11:00',
    lieu: '', dirigeant: '', ...META,
  }).ok,
);
verifier(
  'culte fin avant début refusé',
  !validerChargeRejeuHorsLigne('bureau.culte.creer', {
    id: null, titre: 'Culte EXEMPLE', debut: '2026-12-20T11:00',
    fin: '2026-12-20T09:00', lieu: '', dirigeant: '', ...META,
  }).ok,
);
verifier(
  'visiteur membre sans accord refusé',
  !validerChargeRejeuHorsLigne('bureau.visiteur.membre', {
    visiteur_id: MEMBRE, accord: false, ...META,
  }).ok,
);
verifier(
  'montant négatif refusé',
  !validerChargeRejeuHorsLigne('contribution.creer', {
    type: 'offrande', amount_fcfa: -5, payment_method: 'especes',
    member_id: null, payment_ref: null, note: null, date_contribution: null, ...META,
  }).ok,
);
verifier(
  'motif dépense récupéré depuis apres',
  motifDepenseRejeu({
    motif: '', apres: 'Achat chaises · 25000 · especes', montant_fcfa: 25000,
  }) === 'Achat chaises',
);
const depenseOk = validerChargeRejeuHorsLigne('bureau.depense.creer', {
  montant_fcfa: 25000, mode_paiement: 'mtn_momo', justificatif_ref: null,
  date_depense: null, fournisseur_beneficiaire: null,
  ...META, apres: 'Achat chaises · 25000 · mtn_money',
});
verifier(
  'dépense : motif récupéré, mtn_momo normalisé',
  depenseOk.ok && depenseOk.data.motif === 'Achat chaises' &&
    depenseOk.data.mode_paiement === 'mtn_money',
  JSON.stringify(depenseOk),
);
const caisseOk = validerChargeRejeuHorsLigne('bureau.caisse.mouvement', {
  type: 'entree', montant_fcfa: 10000, reference: null,
  ...META, apres: 'entree · 10000',
});
verifier(
  'caisse : motif générique quand libellé écrasé',
  caisseOk.ok && caisseOk.data.motif.length >= 2,
);
verifier(
  '_resolution autre que local refusée',
  !validerChargeRejeuHorsLigne('bureau.presence.retirer', {
    id: MEMBRE, ...META, _resolution: 'serveur',
  }).ok,
);

// -- Conflit avant/apres --------------------------------------------------------
verifier('avant vide : pas de conflit', !conflitRejeuHorsLigne('', 'B', ['C']));
verifier('serveur égal avant : pas de conflit', !conflitRejeuHorsLigne('A', 'B', ['A']));
verifier('serveur égal apres : pas de conflit', !conflitRejeuHorsLigne('A', 'B', ['B']));
verifier('serveur différent des deux : conflit', conflitRejeuHorsLigne('A', 'B', ['C']));
verifier(
  'résolution locale : pas de conflit',
  !conflitRejeuHorsLigne('A', 'B', ['C'], 'local'),
);

// -- Exécution sur fausse base ---------------------------------------------------
function fausseBase() {
  const etat = {
    action: null,
    membre: {
      id: MEMBRE, full_name: 'Nom Serveur', phone: null, email: null,
      department: 'Accueil', fonction: 'Porte', cell_group: null, status: 'actif',
    },
    contribution: {
      id: CONTRIBUTION, type: 'offrande', amount_fcfa: 5000, status: 'confirme',
    },
    majMembre: 0,
    audits: 0,
  };
  async function query(sql, params = []) {
    const s = String(sql);
    if (/^(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/.test(s.trim())) return { rows: [] };
    if (s.includes('pg_advisory_xact_lock')) return { rows: [] };
    if (s.includes('FROM audit_logs')) return { rows: [] };
    if (s.includes('INSERT INTO audit_logs')) { etat.audits += 1; return { rows: [] }; }
    if (s.includes('FROM actions_hors_ligne') && s.includes('FOR UPDATE')) {
      return { rows: etat.action ? [etat.action] : [] };
    }
    if (s.includes('UPDATE actions_hors_ligne') && s.includes("SET statut = 'rejouee'")) {
      etat.action = { ...etat.action, statut: 'rejouee', erreur: null };
      return { rows: [etat.action] };
    }
    if (s.includes('UPDATE actions_hors_ligne') && s.includes("SET statut = 'echouee'")) {
      etat.action = { ...etat.action, statut: 'echouee', erreur: params[2] };
      return { rows: [etat.action] };
    }
    if (s.includes('FROM actions_hors_ligne')) {
      return { rows: etat.action ? [etat.action] : [] };
    }
    if (s.includes('FROM members') && s.includes('FOR UPDATE')) {
      return { rows: [etat.membre] };
    }
    if (s.includes('UPDATE members') && s.includes('full_name')) {
      etat.majMembre += 1;
      etat.membre = {
        ...etat.membre, full_name: params[2], department: params[5],
        fonction: params[6], status: params[8],
      };
      return { rows: [{ ...etat.membre, church_id: EGLISE, matricule: 'M-EX-000000-01' }] };
    }
    if (s.includes('FROM contributions') && s.includes('FOR UPDATE')) {
      return { rows: [etat.contribution] };
    }
    throw new Error(`SQL non simulé : ${s.slice(0, 120)}`);
  }
  const client = { query, release() {} };
  const db = { query, connect: async () => client };
  return { db, etat };
}

const chargeMembre = {
  id: MEMBRE, nom: 'Nom Local', telephone: '', email: '',
  departement: 'Accueil', fonction: 'Porte', cellule: '', statut: 'actif',
  ...META,
  avant: 'Ancien Nom · Accueil · Porte',
  apres: 'Nom Local · Accueil · Porte · actif',
};

{
  const { db, etat } = fausseBase();
  etat.action = {
    id: 'action-1', church_id: EGLISE, user_id: 'user-1',
    type_action: 'bureau.membre.modifier', charge: chargeMembre,
    cle_client: 'cle-test-1', statut: 'en_attente', erreur: null,
  };
  const conflit = await executerActionHorsLigneStockee(db, 'action-1', EGLISE, {
    userId: 'user-1', role: 'responsable_culte',
  });
  verifier(
    'conflit : échec exploitable, rien écrasé',
    !conflit.ok && conflit.error === 'conflit_synchro' &&
      conflit.details?.serveur?.includes('Nom Serveur') &&
      etat.membre.full_name === 'Nom Serveur' && etat.majMembre === 0,
    JSON.stringify(conflit),
  );
  verifier('conflit : action echouee gardée', etat.action.statut === 'echouee');

  etat.action = {
    ...etat.action,
    charge: { ...chargeMembre, _resolution: 'local' },
  };
  const force = await executerActionHorsLigneStockee(db, 'action-1', EGLISE, {
    userId: 'user-1', role: 'responsable_culte',
  });
  verifier(
    'résolution locale : appliquée une fois',
    force.ok && etat.membre.full_name === 'Nom Local' && etat.majMembre === 1 &&
      etat.action.statut === 'rejouee',
    JSON.stringify(force),
  );
  const doublon = await executerActionHorsLigneStockee(db, 'action-1', EGLISE, {
    userId: 'user-1', role: 'responsable_culte',
  });
  verifier(
    'déjà rejouee : succès sans réappliquer',
    doublon.ok && doublon.deja_rejouee === true && etat.majMembre === 1,
  );
}

{
  const { db, etat } = fausseBase();
  etat.action = {
    id: 'action-2', church_id: EGLISE, user_id: 'user-1',
    type_action: 'bureau.membre.modifier',
    charge: { ...chargeMembre, avant: '', eglise_id: AUTRE_EGLISE },
    cle_client: 'cle-test-2', statut: 'en_attente', erreur: null,
  };
  const refus = await executerActionHorsLigneStockee(db, 'action-2', EGLISE, {
    userId: 'user-1', role: 'admin_eglise',
  });
  verifier(
    'autre église : refus, echouee, rien appliqué',
    !refus.ok && refus.error === 'eglise_differente' &&
      etat.action.statut === 'echouee' && etat.majMembre === 0,
    JSON.stringify(refus),
  );
}

{
  const { db, etat } = fausseBase();
  etat.action = {
    id: 'action-3', church_id: EGLISE, user_id: 'user-1',
    type_action: 'bureau.contribution.statut',
    charge: {
      id: CONTRIBUTION, statut: 'confirme', ...META,
      avant: 'en_attente', apres: 'confirme',
    },
    cle_client: 'cle-test-3', statut: 'echouee', erreur: 'ancien échec',
  };
  const deja = await executerActionHorsLigneStockee(db, 'action-3', EGLISE, {
    userId: 'user-1', role: 'tresorier',
  });
  verifier(
    'contribution déjà confirmée : succès sans double effet',
    deja.ok && deja.resultat?.deja === true && etat.action.statut === 'rejouee',
    JSON.stringify(deja),
  );
}

{
  const { db, etat } = fausseBase();
  etat.action = {
    id: 'action-4', church_id: EGLISE, user_id: 'user-1',
    type_action: 'bureau.caisse.mouvement',
    charge: { type: 'entree', montant_fcfa: 1000, reference: null, ...META },
    cle_client: 'cle-test-4', statut: 'en_attente', erreur: null,
  };
  const refus = await executerActionHorsLigneStockee(db, 'action-4', EGLISE, {
    userId: 'user-1', role: 'responsable_culte',
  });
  verifier(
    'finances refusées au responsable, echouee gardée',
    !refus.ok && refus.error === 'forbidden' && etat.action.statut === 'echouee',
    JSON.stringify(refus),
  );
}

console.log(echecs === 0 ? 'TOUS LES TESTS PASSENT' : `${echecs} ÉCHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
