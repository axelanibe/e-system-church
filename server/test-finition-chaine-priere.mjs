// Tests purs finition chaîne de prière, sans base.
// Usage : node server/test-finition-chaine-priere.mjs, après tsc.
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import {
  creneauxProgramme, creneauDansProgramme, joursPlage,
  rappelValide, suiviChaine, validerProgramme,
} from './dist/chaine_priere.js';

const prog = { theme: 'Intercession', but: null, date_jour: '2026-12-14',
  heure_debut: 6, heure_fin: 8, duree_minutes: 30, publie: true };
assert.equal(creneauxProgramme(prog).length, 4);
assert.equal(creneauxProgramme(null).length, 24);
assert.equal(creneauDansProgramme(prog, 6, 30), true);
assert.equal(creneauDansProgramme(prog, 5, 0), false);
assert.deepEqual(joursPlage('2026-12-14', '2026-12-16'),
  ['2026-12-14', '2026-12-15', '2026-12-16']);
assert.equal(joursPlage('2026-12-14', '2027-02-01'), null);
assert.equal(rappelValide(15), true);
assert.equal(rappelValide(10), false);
assert.equal(rappelValide(null), true);
const suivi = suiviChaine(prog, [{ heure: 6, minute: 0 }]);
assert.equal(suivi.couverts, 1);
assert.equal(suivi.total, 4);
assert.equal(suivi.trous.length, 3);
assert.equal(validerProgramme({ theme: 'Thème', date_debut: '2026-12-14',
  date_fin: '2026-12-15', heure_debut: 6, heure_fin: 8, duree_minutes: 30, publie: true }), null);
assert.ok(validerProgramme({ theme: '', date_debut: '2026-12-14' }));
assert.ok(validerProgramme({ theme: 'Thème', date_debut: '2026-12-14', duree_minutes: 45 }));
const migration = readFileSync(new URL('../db/migrations/056_chaine_priere_programmes_rappels.sql', import.meta.url), 'utf8');
assert.match(migration, /minute SMALLINT/);
assert.match(migration, /rappel_minutes/);
assert.match(migration, /envoyer_le/);
console.log('finition chaîne de prière : OK');
