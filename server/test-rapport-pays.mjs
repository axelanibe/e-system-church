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
const routesAuth = readFileSync(new URL("./src/routes/auth.ts", import.meta.url), "utf8");
// Actualisation session, même pays que connexion. CP Canada CA.
assert.match(routesAuth, /nom_temple, temple_reduit, abreviation, commune, pays,[\s\S]*?modele_financier,[\s\S]*?pays_facturation_iso/);
assert.match(routesAuth, /c\.pays, c\.country, c\.prefere_temple_reduit,[\s\S]*?c\.modele_financier, c\.pays_facturation_iso/);
assert.match(routesAuth, /pays: m\.pays,[\s\S]*?modele_financier: m\.modele_financier/);
const identite = readFileSync(new URL("./src/identite.ts", import.meta.url), "utf8");
assert.match(identite, /pays_iso: eglise\.pays/);
console.log("test-rapport-pays : OK");
