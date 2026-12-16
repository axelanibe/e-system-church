// Test pays IP : en-têtes hébergeur, codes inconnus rejetés,
// Canada inclus. Pur, sans base. Build requis avant lancement.
// Usage : node server/test-pays-ip.mjs

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import {
  normaliserCodePays,
  paysDepuisEntetes,
} from "./dist/pays_ip.js";

assert.equal(paysDepuisEntetes({ "cf-ipcountry": "CA" }), "CA");
assert.equal(paysDepuisEntetes({ "x-vercel-ip-country": "ci" }), "CI");
assert.equal(
  paysDepuisEntetes({ "cloudfront-viewer-country": "FR" }),
  "FR",
);
assert.equal(
  paysDepuisEntetes({
    "cf-ipcountry": "XX",
    "x-vercel-ip-country": "CA",
  }),
  "CA",
);
assert.equal(paysDepuisEntetes({ "cf-ipcountry": "T1" }), null);
assert.equal(paysDepuisEntetes({}), null);
assert.equal(normaliserCodePays(" ca "), "CA");
assert.equal(normaliserCodePays("Canada"), null);
assert.equal(normaliserCodePays(["BE", "FR"]), "BE");

// Route publique et migration état lu présentes.
const route = readFileSync(new URL("./src/routes/pays.ts", import.meta.url), "utf8");
assert.match(route, /\/public\/pays/);
assert.match(route, /no-store/);
const migration = readFileSync(
  new URL("../db/migrations/074_notifications_lue.sql", import.meta.url),
  "utf8",
);
assert.match(migration, /lue_at/);

console.log("OK pays IP, en-têtes, Canada, inconnus rejetés");
