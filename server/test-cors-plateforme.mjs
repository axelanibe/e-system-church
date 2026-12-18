// Test CORS plateforme : le client envoie x-esystem-platform à chaque
// appel, le préflight navigateur doit l'autoriser depuis l'origine web
// exacte, et refuser toute origine inconnue. Sans base, pool factice,
// build requis avant lancement.
// Usage : node server/test-cors-plateforme.mjs

import assert from "node:assert/strict";
import { buildApp } from "./dist/index.js";

const ORIGINE_WEB = "https://e-system-church-web.onrender.com";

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

// Préflight connexion, origine exacte, en-tête plateforme demandé.
const preflight = await app.inject({
  method: "OPTIONS",
  url: "/auth/login",
  headers: {
    origin: ORIGINE_WEB,
    "access-control-request-method": "POST",
    "access-control-request-headers":
      "content-type,authorization,x-esystem-platform",
  },
});
assert.ok(
  preflight.statusCode === 200 || preflight.statusCode === 204,
  `préflight statut ${preflight.statusCode}`,
);
assert.equal(
  preflight.headers["access-control-allow-origin"],
  ORIGINE_WEB,
  "origine web exacte autorisée",
);
const entetesAutorises = String(
  preflight.headers["access-control-allow-headers"] ?? "",
).toLowerCase();
assert.ok(
  entetesAutorises.includes("x-esystem-platform"),
  `x-esystem-platform autorisé, reçu ${entetesAutorises}`,
);
assert.ok(entetesAutorises.includes("authorization"));
assert.ok(entetesAutorises.includes("content-type"));

// Origine inconnue, aucun accès CORS accordé.
const inconnu = await app.inject({
  method: "OPTIONS",
  url: "/auth/login",
  headers: {
    origin: "https://origine-inconnue.example",
    "access-control-request-method": "POST",
    "access-control-request-headers":
      "content-type,authorization,x-esystem-platform",
  },
});
assert.notEqual(
  inconnu.headers["access-control-allow-origin"],
  "https://origine-inconnue.example",
  "origine inconnue refusée",
);
assert.equal(
  inconnu.headers["access-control-allow-origin"],
  undefined,
  "aucun en-tête CORS pour origine inconnue",
);

// Appel réel simple depuis l'origine web, en-tête présent en réponse.
const sante = await app.inject({
  method: "GET",
  url: "/sante",
  headers: { origin: ORIGINE_WEB },
});
assert.equal(sante.statusCode, 200);
assert.equal(sante.headers["access-control-allow-origin"], ORIGINE_WEB);

await app.close();
console.log("OK CORS plateforme, préflight origine exacte, inconnue refusée");
