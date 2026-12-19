import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const mig = readFileSync(new URL("../db/migrations/092_rapport_pays.sql", import.meta.url), "utf8");
assert.match(mig, /côte d’ivoire' THEN 'CI'/);
assert.match(mig, /canada' THEN 'CA'/);
assert.match(mig, /modele_financier IS NULL/);
assert.doesNotMatch(mig, /Bingerville|city/);
const auth = readFileSync(new URL("./src/auth.ts", import.meta.url), "utf8");
assert.match(auth, /pays, country, modele_financier/);
assert.match(auth, /pays_facturation_iso/);
// country est NOT NULL avec défaut historique : jamais de null explicite.
assert.match(auth, /COALESCE\(\$8, 'Côte d’Ivoire'\)/);
console.log("test-rapport-pays : OK");
