// Test Android sans achat : routes achat numérique refusées
// au client Android natif, site et iOS inchangés, statut,
// support et annulation ouverts. Sans base, pool factice,
// build requis avant lancement.
// Usage : node server/test-android-sans-achat.mjs

import assert from "node:assert/strict";
import { buildApp } from "./dist/index.js";
import {
  estClientAndroid,
  planSansPrix,
  routeAchatRefuseeAndroid,
} from "./dist/achats_android.js";

assert.equal(estClientAndroid({ "x-esystem-platform": "android" }), true);
assert.equal(estClientAndroid({ "x-esystem-platform": " Android " }), true);
assert.equal(estClientAndroid({ "x-esystem-platform": "web" }), false);
assert.equal(estClientAndroid({ "x-esystem-platform": "ios" }), false);

for (const url of [
  "/moi/abonnement/code-promo",
  "/moi/abonnement/factures",
  "/moi/abonnement/offrir-mere",
  "/moi/abonnement/offrir-mere/paypal/commande",
  "/moi/abonnement/paypal/apercu",
  "/moi/abonnement/paypal/commande",
  "/moi/abonnement/paypal/capture",
  "/enseignements-audio/packs/paypal/commande",
  "/moi/cartes-paiement",
  "/moi/cartes-paiement/paypal/setup-token",
]) {
  assert.equal(routeAchatRefuseeAndroid("POST", url), true, url);
}
for (const url of [
  "/moi/abonnement",
  "/moi/abonnement/annuler",
  "/moi/abonnement/support",
  "/moi/abonnement/paypal/annuler",
  "/moi/abonnement/offrir-mere/paypal/annuler",
  "/moi/contributions",
  "/webhooks/paypal",
]) {
  assert.equal(routeAchatRefuseeAndroid("POST", url), false, url);
}

const plan = planSansPrix({
  code: "base",
  nom: "Base",
  membres_max: 5000,
  prix_annuel_fcfa: 200000,
  prix_durees_fcfa: { 1: 200000 },
});
assert.deepEqual(plan, { code: "base", nom: "Base", membres_max: 5000 });

const poolFactice = {
  query: async () => ({ rows: [], rowCount: 0 }),
  connect: async () => ({
    query: async () => ({ rows: [], rowCount: 0 }),
    release: () => {},
  }),
  on: () => {},
  end: async () => {},
};

const app = buildApp(poolFactice);
await app.ready();

for (const [method, url] of [
  ["POST", "/moi/abonnement/code-promo"],
  ["GET", "/moi/abonnement/factures"],
  ["GET", "/moi/abonnement/offrir-mere"],
  ["POST", "/moi/abonnement/paypal/commande"],
  ["GET", "/moi/cartes-paiement"],
]) {
  const android = await app.inject({
    method,
    url,
    headers: { "x-esystem-platform": "android" },
    payload: {},
  });
  assert.equal(android.statusCode, 403, `android ${url}`);
  assert.equal(android.json().error, "achat_indisponible");

  for (const plateforme of ["web", "ios"]) {
    const autre = await app.inject({
      method,
      url,
      headers: { "x-esystem-platform": plateforme },
      payload: {},
    });
    assert.notEqual(autre.statusCode, 403, `${plateforme} ${url}`);
  }
}

// Statut, support, annulation ouverts Android, auth ensuite.
for (const [method, url] of [
  ["GET", "/moi/abonnement"],
  ["GET", "/moi/abonnement/support"],
  ["POST", "/moi/abonnement/annuler"],
]) {
  const reponse = await app.inject({
    method,
    url,
    headers: { "x-esystem-platform": "android" },
    payload: {},
  });
  assert.notEqual(reponse.statusCode, 403, `android ouvert ${url}`);
}

await app.close();
console.log("android sans achat, OK");
