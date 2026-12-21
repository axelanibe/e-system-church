// Rappels dépôt rapport, J-30 J-7 J-1, déposé aucun rappel.
// Base factice, aucun DATABASE_URL requis.
import {
  echeanceDepotRapport,
  programmerRappelsDepotRapport,
} from './dist/routes/depot_sycebnl.js';

let echecs = 0;
const verifier = (nom, ok, detail = '') => {
  console.log(`${ok ? '  OK' : '  ECHEC'} ${nom} ${ok ? '' : detail}`);
  if (!ok) echecs += 1;
};

verifier(
  'Canada T3010 échéance 30 juin',
  echeanceDepotRapport('canada_t3010', 'CA', 2026)?.toISOString().slice(0, 10) ===
    '2027-06-30',
);
verifier(
  'SYCEBNL Sénégal aucune date inventée',
  echeanceDepotRapport('sycebnl', 'SN', 2026) === null,
);

function fausseBase(statut) {
  const notifications = [];
  return {
    notifications,
    async query(sql, params = []) {
      if (sql.includes('FROM churches c')) {
        return {
          rows: [
            {
              church_id: 'eglise-1',
              pays: 'CA',
              pays_facturation_iso: 'CA',
              modele_financier: 'canada_t3010',
              user_id: 'admin-1',
            },
            {
              church_id: 'eglise-1',
              pays: 'CA',
              pays_facturation_iso: 'CA',
              modele_financier: 'canada_t3010',
              user_id: 'tresorier-1',
            },
          ],
        };
      }
      if (sql.includes('FROM depots_sycebnl')) {
        return { rows: statut ? [{ statut }] : [] };
      }
      if (sql.includes('INSERT INTO notifications')) {
        const cle = params[5];
        if (notifications.some((n) => n.cle === cle && n.user === params[1])) {
          return { rows: [], rowCount: 0 };
        }
        notifications.push({ user: params[1], cle, message: params[3] });
        return { rows: [{ id: 'n1' }], rowCount: 1 };
      }
      return { rows: [], rowCount: 0 };
    },
  };
}

const avant = fausseBase(null);
const creeesAvant = await programmerRappelsDepotRapport(
  avant,
  new Date('2027-05-01T12:00:00Z'),
);
verifier('avant J-30 aucun rappel', creeesAvant === 0);

const j7 = fausseBase(null);
const creeesJ7 = await programmerRappelsDepotRapport(
  j7,
  new Date('2027-06-23T12:00:00Z'),
);
verifier(
  'J-7 admin et trésorier rappelés',
  creeesJ7 === 2 && j7.notifications.every((n) => n.cle.endsWith(':7')),
  JSON.stringify(j7.notifications),
);
const encore = await programmerRappelsDepotRapport(
  j7,
  new Date('2027-06-23T13:00:00Z'),
);
verifier('rappel dédupliqué', encore === 0);

const depose = fausseBase('depose');
const creeesDepose = await programmerRappelsDepotRapport(
  depose,
  new Date('2027-06-29T12:00:00Z'),
);
verifier('rapport déposé aucun rappel', creeesDepose === 0);

if (echecs > 0) process.exit(1);
