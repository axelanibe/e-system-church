import assert from 'node:assert/strict';
import fs from 'node:fs';
const { LIMITES_GARDE_FOUS, niveauAlerte, verifierDebitApi } =
  await import('./dist/garde_fous.js');

assert.equal(LIMITES_GARDE_FOUS.base.comptes_actifs_90j, 2000);
assert.equal(LIMITES_GARDE_FOUS.base.sessions_simultanees, 250);
assert.equal(LIMITES_GARDE_FOUS.base.administrateurs, 15);
assert.equal(LIMITES_GARDE_FOUS.base.notifications_mois, 100000);
assert.equal(LIMITES_GARDE_FOUS.base.requetes_api_minute_eglise, 1000);
assert.equal(LIMITES_GARDE_FOUS.gratuit.imports_jour, 2);
assert.equal(LIMITES_GARDE_FOUS.reseau.exports_jour, 400);
assert.equal(niveauAlerte(79, 100), 'ok');
assert.equal(niveauAlerte(80, 100), 'alerte_80');
assert.equal(niveauAlerte(100, 100), 'bloque_100');
assert.equal(niveauAlerte(999999, null), 'ok');
assert.equal(verifierDebitApi('test-gf', 2, 1000), true);
assert.equal(verifierDebitApi('test-gf', 2, 2000), true);
assert.equal(verifierDebitApi('test-gf', 2, 3000), false);
assert.equal(verifierDebitApi('test-gf', 2, 70000), true);
const sql = fs.readFileSync(
  new URL('../db/migrations/121_garde_fous_usage_mensuel.sql', import.meta.url), 'utf8');
assert.ok(sql.includes('usage_mensuel_eglise'));
assert.ok(sql.includes('usage_journalier_eglise'));
console.log('Tests garde-fous réussis.');
