// Test PayPal Vault cartes hébergées, mock fetch seulement.
// Aucun appel réel PayPal ou Stripe, aucun paiement réel.
// Fausse base en mémoire, faux PayPal, fausse source de taux.
// Usage, depuis server/ : node test-paypal-vault-cartes.mjs
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-vault-0123456789abcdef0123456789";

const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], {
  cwd: SERVEUR,
  stdio: "inherit",
});
if (build.status !== 0) {
  console.log("ECHEC build TypeScript");
  process.exit(1);
}

const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
const { registerCartesPaiementRoutes } = await import(
  "./dist/routes/cartes_paiement.js"
);
const { registerPaiementsPaypalRoutes } = await import(
  "./dist/routes/paiements_paypal.js"
);
const { viderCacheTaux } = await import("./dist/taux_change_serveur.js");

let echecs = 0;
function verifier(nom, condition, detail = "") {
  if (condition) console.log(`  OK ${nom}`);
  else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

// -- Faux PayPal, Stripe et taux ---------------------------------------------
const appels = [];
let compteurSetup = 0;
let compteurCommande = 0;
let listeDistante = [];
let echecUserToken = false;
let echecSetup = false;
let vaultCapture = {
  id: "VAULT-CAPTURE",
  customer: { id: "CUST-1" },
  status: "VAULTED",
};

async function fauxFetch(url, init = {}) {
  const u = String(url);
  const methode = init.method ?? "GET";
  let corps = {};
  try {
    corps = init.body ? JSON.parse(init.body) : {};
  } catch {
    corps = Object.fromEntries(new URLSearchParams(String(init.body ?? "")));
  }
  const reponse = (status, data) => ({
    ok: status >= 200 && status < 300,
    status,
    json: async () => data,
  });
  if (u.includes("open.er-api.com")) {
    return reponse(200, {
      result: "success",
      rates: { CAD: 0.002283 },
      time_last_update_utc: "Wed, 16 Dec 2026 00:00:01 +0000",
    });
  }
  appels.push({ url: u, methode, corps });
  if (u.includes("api.stripe.com")) return reponse(200, { id: "pm_legacy" });
  if (u.endsWith("/v1/oauth2/token")) {
    if (echecUserToken && corps.response_type === "id_token") {
      return reponse(401, {
        name: "INVALID_CLIENT",
        debug_id: "DEBUG-SECRET-123",
        message: "client_id invalide DEBUG-SECRET-123",
      });
    }
    return reponse(200, {
      access_token: "jeton-test",
      expires_in: 3600,
      ...(corps.response_type === "id_token"
        ? { id_token: `user-token-${corps.target_customer_id ?? "new"}` }
        : {}),
    });
  }
  if (u.endsWith("/v3/vault/setup-tokens") && methode === "POST") {
    if (echecSetup) {
      return reponse(422, {
        name: "UNPROCESSABLE_ENTITY",
        debug_id: "DEBUG-SETUP-456",
        details: [{ issue: "CUSTOMER_NOT_FOUND", description: "CUST-SECRET" }],
      });
    }
    compteurSetup += 1;
    return reponse(201, {
      id: `SETUP-${compteurSetup}`,
      status: "PAYER_ACTION_REQUIRED",
      customer: { id: corps.customer?.id ?? "CUST-1" },
      payment_source: { card: {} },
    });
  }
  if (u.endsWith("/v3/vault/payment-tokens") && methode === "POST") {
    const setup = corps.payment_source?.token?.id ?? "";
    return reponse(201, {
      id: `VAULT-${setup}`,
      customer: { id: "CUST-1" },
      payment_source: {
        card: { brand: "VISA", last_digits: "1111", expiry: "2028-03" },
      },
    });
  }
  if (u.includes("/v3/vault/payment-tokens?") && methode === "GET") {
    return reponse(200, {
      customer: { id: "CUST-1" },
      payment_tokens: listeDistante,
      links: [],
    });
  }
  if (u.includes("/v3/vault/payment-tokens/") && methode === "DELETE") {
    return u.endsWith("VAULT-ABSENT") ? reponse(404, {}) : reponse(204, {});
  }
  if (u.endsWith("/v2/checkout/orders") && methode === "POST") {
    compteurCommande += 1;
    return reponse(201, {
      id: `ORDER-${compteurCommande}`,
      status: "CREATED",
      links: [{ rel: "approve", href: "https://paypal.example.invalid/a" }],
    });
  }
  if (u.includes("/capture") && methode === "POST") {
    return reponse(201, {
      status: "COMPLETED",
      payment_source: {
        card: {
          brand: "MASTERCARD",
          last_digits: "2222",
          attributes: { vault: vaultCapture },
        },
      },
      purchase_units: [
        {
          custom_id: "facture",
          payments: {
            captures: [
              {
                id: "CAPTURE-1",
                status: "COMPLETED",
                amount: { value: "342.45", currency_code: "CAD" },
                seller_receivable_breakdown: {
                  net_amount: { value: "440.00", currency_code: "CAD" },
                },
              },
            ],
          },
        },
      ],
    });
  }
  return reponse(404, {});
}

// -- Fausse base --------------------------------------------------------------
const clients = new Map();
const cartes = new Map();
const setupTokens = new Map();
const intentions = new Map();
const factures = new Map();
let compteurCarte = 0;
let compteurFacture = 0;
let prolongations = 0;

function nouvelIdCarte() {
  compteurCarte += 1;
  return `00000000-0000-4000-8000-${String(compteurCarte).padStart(12, "0")}`;
}

let compteurReference = 0;
async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ");
  if (q.includes("compteurs_references")) { compteurReference += 1; return { rows: [{ dernier: compteurReference }] }; }
  if (q.includes("substr(numero")) return { rows: [{ n: 0 }] };
  if (/^(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/.test(q.trim())) {
    return { rows: [] };
  }
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.includes("FROM church_users")) {
    return {
      rows: [
        { role: params[0] === "user-admin" ? "admin_eglise" : "membre" },
      ],
    };
  }
  if (q.includes("ancetres")) {
    return { rows: [{ id: "eglise-mere", name: "Mère", code: "ESC-0001" }] };
  }
  if (q.includes("to_regclass")) return { rows: [{ existe: false }] };
  if (q.includes("SELECT full_name FROM users")) {
    return { rows: [{ full_name: "Donateur Test" }] };
  }
  if (q.includes("SELECT reference_client FROM clients_paiement")) {
    const ref = clients.get(`${params[0]}|paypal`);
    return { rows: ref ? [{ reference_client: ref }] : [] };
  }
  if (q.includes("INSERT INTO clients_paiement")) {
    for (const [cle, ref] of clients) {
      if (ref === params[1] && !cle.startsWith(`${params[0]}|`)) {
        const e = new Error("duplicate");
        e.code = "23505";
        throw e;
      }
    }
    if (!clients.has(`${params[0]}|paypal`)) {
      clients.set(`${params[0]}|paypal`, params[1]);
    }
    return { rows: [] };
  }
  if (q.includes("INSERT INTO cartes_paiement")) {
    const existante = [...cartes.values()].find(
      (c) =>
        c.user_id === params[0] &&
        c.prestataire === "paypal" &&
        c.reference_prestataire === params[1],
    );
    if (existante) {
      existante.marque = params[2];
      existante.derniers_quatre = params[3];
      existante.exp_mois = params[4] ?? existante.exp_mois;
      existante.exp_annee = params[5] ?? existante.exp_annee;
      return { rows: [existante] };
    }
    const carte = {
      id: nouvelIdCarte(),
      user_id: params[0],
      prestataire: "paypal",
      reference_prestataire: params[1],
      marque: params[2],
      derniers_quatre: params[3],
      exp_mois: params[4],
      exp_annee: params[5],
      created_at: new Date().toISOString(),
    };
    cartes.set(carte.id, carte);
    return { rows: [carte] };
  }
  if (q.includes("DELETE FROM cartes_paiement") && q.includes("ANY")) {
    for (const carte of [...cartes.values()]) {
      if (
        carte.user_id === params[0] &&
        carte.prestataire === "paypal" &&
        !params[1].includes(carte.reference_prestataire)
      ) {
        cartes.delete(carte.id);
      }
    }
    return { rows: [] };
  }
  if (q.includes("DELETE FROM cartes_paiement")) {
    cartes.delete(params[0]);
    return { rows: [] };
  }
  if (q.includes("FROM cartes_paiement") && q.includes("WHERE id = $1")) {
    const carte = cartes.get(params[0]);
    const ok =
      carte &&
      carte.user_id === params[1] &&
      (!q.includes("prestataire = 'paypal'") ||
        carte.prestataire === "paypal");
    return { rows: ok ? [carte] : [] };
  }
  if (q.includes("FROM cartes_paiement")) {
    return {
      rows: [...cartes.values()].filter((c) => c.user_id === params[0]),
    };
  }
  if (q.includes("INSERT INTO jetons_configuration")) {
    setupTokens.set(params[1], {
      id: `setup-row-${setupTokens.size + 1}`,
      user_id: params[0],
      setup_token_hash: params[1],
      paypal_customer_id: params[2],
      statut: "en_attente",
      expire_at: params[3],
      carte_id: null,
    });
    return { rows: [] };
  }
  if (q.includes("FROM jetons_configuration")) {
    const row = setupTokens.get(params[0]);
    return { rows: row && row.user_id === params[1] ? [row] : [] };
  }
  if (q.includes("UPDATE jetons_configuration") && q.includes("consomme")) {
    const row = [...setupTokens.values()].find((r) => r.id === params[0]);
    if (row) {
      row.statut = "consomme";
      row.carte_id = params[1];
    }
    return { rows: [] };
  }
  if (q.includes("UPDATE jetons_configuration")) {
    for (const row of setupTokens.values()) {
      if (
        row.statut === "en_attente" &&
        new Date(row.expire_at).getTime() <= Date.now()
      ) {
        row.statut = "expire";
      }
    }
    return { rows: [] };
  }
  if (q.includes("INSERT INTO intentions_vault")) {
    const existante = intentions.get(params[0]);
    intentions.set(params[0], {
      facture_abonnement_id: q.includes("pack_espace_id") ? null : params[0],
      pack_espace_id: q.includes("pack_espace_id") ? params[0] : null,
      user_id: params[1],
      enregistrer_carte: params[2],
      carte_id: params[3],
      paypal_order_id: existante?.paypal_order_id ?? null,
    });
    return { rows: [] };
  }
  if (q.includes("UPDATE intentions_vault")) {
    const intention = intentions.get(params[0]);
    if (intention) intention.paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("FROM intentions_vault")) {
    const intention = intentions.get(params[0]);
    return { rows: intention ? [intention] : [] };
  }
  if (q.includes("INSERT INTO factures_abonnement")) {
    compteurFacture += 1;
    const facture = {
      id: `00000000-0000-4000-8000-${String(1000 + compteurFacture).padStart(12, "0")}`,
      church_id: params[0],
      numero: params[1],
      montant_fcfa: params[2],
      duree_annees: params[3],
      code_promo: params[4],
      devise: "CAD",
      montant_devise: params[5],
      taux_change: params[6],
      taux_date: params[7],
      taux_source: params[8],
      statut: "en_attente",
      donateur_user_id: params[9],
      donateur_nom: params[10],
      eglise_donatrice_id: params[11],
      prolongation_appliquee: false,
      paypal_order_id: null,
      created_at: new Date().toISOString(),
    };
    factures.set(facture.id, facture);
    return { rows: [facture] };
  }
  if (
    q.includes("FROM factures_abonnement") &&
    q.includes("created_at >=")
  ) {
    const facture = [...factures.values()]
      .filter(
        (f) =>
          f.church_id === params[0] &&
          f.duree_annees === params[1] &&
          f.montant_fcfa === params[2] &&
          f.statut === "en_attente" &&
          (f.code_promo ?? null) === params[3] &&
          (f.donateur_user_id ?? null) === params[4] &&
          (f.eglise_donatrice_id ?? null) === params[5],
      )
      .at(-1);
    return { rows: facture ? [facture] : [] };
  }
  if (q.includes("UPDATE factures_abonnement SET paypal_order_id")) {
    factures.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("statut = 'annulee'")) {
    factures.get(params[0]).statut = "annulee";
    return { rows: [] };
  }
  if (q.includes("FROM factures_abonnement WHERE paypal_order_id")) {
    const f = [...factures.values()].find(
      (x) => x.paypal_order_id === params[0],
    );
    if (!f) return { rows: [] };
    if (q.includes("church_id = $2") && f.church_id !== params[1]) {
      return { rows: [] };
    }
    if (q.includes("donateur_user_id = $2") && f.donateur_user_id !== params[1]) {
      return { rows: [] };
    }
    return { rows: [f] };
  }
  if (q.includes("FROM factures_abonnement WHERE id")) {
    const f = factures.get(params[0]);
    return { rows: f ? [f] : [] };
  }
  if (q.includes("INSERT INTO abonnements")) {
    prolongations += 1;
    return { rows: [{ date_expiration: "2027-12-16" }] };
  }
  if (q.includes("UPDATE factures_abonnement SET statut = 'payee'")) {
    const f = factures.get(params[0]);
    f.statut = "payee";
    f.prolongation_appliquee = true;
    return { rows: [{ id: f.id, statut: "payee" }] };
  }
  return { rows: [] };
}

const fausseDb = {
  query: fausseRequete,
  connect: async () => ({ query: fausseRequete, release: () => undefined }),
};

function jeton(userId, churchId, role) {
  return jwt.sign(
    { sub: userId, churchId, role, v: 0 },
    process.env.JWT_SECRET,
  );
}
const authAdmin = {
  authorization: `Bearer ${jeton("user-admin", "eglise-mere", "admin_eglise")}`,
};
const authDonateur = {
  authorization: `Bearer ${jeton("user-donateur", "eglise-annexe", "membre")}`,
};
const authAutre = {
  authorization: `Bearer ${jeton("user-autre", "eglise-annexe", "membre")}`,
};

const env = {
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test-ne-doit-pas-sortir",
  PAYPAL_MODE: "sandbox",
  STRIPE_SECRET_KEY: "stripe-test-ne-doit-pas-sortir",
};
const app = Fastify();
app.addContentTypeParser(
  "application/json",
  { parseAs: "string" },
  (req, body, done) => {
    req.rawBody = body;
    done(null, body === "" ? {} : JSON.parse(body));
  },
);
registerCartesPaiementRoutes(app, fausseDb, { fetchImpl: fauxFetch, env });
registerPaiementsPaypalRoutes(app, fausseDb, { fetchImpl: fauxFetch, env });
viderCacheTaux();

const compteAppels = (fragment, methode) =>
  appels.filter(
    (a) => a.url.includes(fragment) && (!methode || a.methode === methode),
  ).length;

// -- GET config, client_id, environnement, user_id_token, items ---------------
const config1 = await app.inject({
  method: "GET",
  url: "/moi/cartes-paiement",
  headers: authAdmin,
});
const corpsConfig1 = JSON.parse(config1.body);
verifier("config 200", config1.statusCode === 200, config1.body);
verifier(
  "config client_id et environnement",
  corpsConfig1.client_id === "client-test" &&
    corpsConfig1.environnement === "sandbox",
);
verifier(
  "user_id_token premier payeur",
  corpsConfig1.user_id_token === "user-token-new" &&
    Array.isArray(corpsConfig1.items),
);
verifier(
  "aucun secret dans config",
  !config1.body.includes("secret-test") &&
    !config1.body.includes("stripe-test"),
);

echecUserToken = true;
const configSansUserToken = await app.inject({
  method: "GET",
  url: "/moi/cartes-paiement/config",
  headers: authAdmin,
});
const corpsSansUserToken = JSON.parse(configSansUserToken.body);
verifier(
  "config client_id gardé si user token échoue",
  configSansUserToken.statusCode === 200 &&
    corpsSansUserToken.client_id === "client-test" &&
    corpsSansUserToken.user_id_token === null &&
    corpsSansUserToken.user_id_token_disponible === false &&
    Array.isArray(corpsSansUserToken.items),
  configSansUserToken.body,
);
verifier(
  "config erreur sans identifiant",
  !configSansUserToken.body.includes("DEBUG-SECRET") &&
    !configSansUserToken.body.includes("INVALID_CLIENT"),
);
echecUserToken = false;
echecSetup = true;
const setupRefuse = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/paypal/setup-token",
  headers: authAdmin,
  payload: {},
});
verifier(
  "setup refusé erreur exacte propre",
  setupRefuse.statusCode === 502 &&
    JSON.parse(setupRefuse.body).message ===
      "Carte non enregistrée. Vérifiez la carte et réessayez." &&
    !setupRefuse.body.includes("DEBUG-SETUP") &&
    !setupRefuse.body.includes("CUSTOMER_NOT_FOUND") &&
    !setupRefuse.body.includes("CUST-SECRET"),
  setupRefuse.body,
);
echecSetup = false;

// -- Setup token lié user, empreinte, expiration ------------------------------
const brutRefuse = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/setup-token",
  headers: authAdmin,
  payload: { number: "4111111111111111", cvc: "123" },
});
verifier("donnée carte brute refusée 400", brutRefuse.statusCode === 400);
verifier(
  "aucun setup PayPal supplémentaire sur donnée brute",
  compteAppels("/v3/vault/setup-tokens", "POST") === 1,
);
const setup = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/setup-token",
  headers: authAdmin,
  payload: {},
});
const corpsSetup = JSON.parse(setup.body);
verifier("setup token 201", setup.statusCode === 201, setup.body);
const ligneSetup = [...setupTokens.values()][0];
verifier(
  "setup lié user, empreinte seule, expiration future",
  ligneSetup.user_id === "user-admin" &&
    /^[0-9a-f]{64}$/.test(ligneSetup.setup_token_hash) &&
    ligneSetup.setup_token_hash !== corpsSetup.setup_token &&
    new Date(ligneSetup.expire_at).getTime() > Date.now(),
);
const payloadSetup = appels.find((a) =>
  a.url.endsWith("/v3/vault/setup-tokens"),
)?.corps;
verifier(
  "setup carte hébergée sans numéro",
  payloadSetup.payment_source.card.verification_method ===
    "SCA_WHEN_REQUIRED" &&
    !JSON.stringify(payloadSetup).includes("4111"),
);

// -- Échange payment token, autre user refusé, renvoi idempotent -------------
const echangeAutre = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/payment-token",
  headers: authAutre,
  payload: { setup_token: corpsSetup.setup_token },
});
verifier("setup token autre user 404", echangeAutre.statusCode === 404);
verifier(
  "aucun échange PayPal autre user",
  compteAppels("/v3/vault/payment-tokens", "POST") === 0,
);
const echange = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/payment-token",
  headers: authAdmin,
  payload: { setup_token: corpsSetup.setup_token },
});
const corpsEchange = JSON.parse(echange.body);
verifier("payment token 201", echange.statusCode === 201, echange.body);
verifier(
  "carte Vault stockée marque, 4 derniers, expiration",
  corpsEchange.carte.marque === "VISA" &&
    corpsEchange.carte.derniers_quatre === "1111" &&
    corpsEchange.carte.exp_mois === 3 &&
    corpsEchange.carte.exp_annee === 2028,
);
verifier(
  "customer PayPal lié",
  clients.get("user-admin|paypal") === "CUST-1" &&
    ligneSetup.statut === "consomme",
);
const echange2 = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/payment-token",
  headers: authAdmin,
  payload: { setup_token: corpsSetup.setup_token },
});
verifier(
  "renvoi payment token idempotent",
  JSON.parse(echange2.body).deja_enregistree === true &&
    compteAppels("/v3/vault/payment-tokens", "POST") === 1,
);
const config2 = await app.inject({
  method: "GET",
  url: "/moi/cartes-paiement/config",
  headers: authAdmin,
});
verifier(
  "user_id_token payeur connu",
  JSON.parse(config2.body).user_id_token === "user-token-CUST-1",
);

// -- Synchroniser, réconciliation, Stripe ancienne gardée ---------------------
const idStale = nouvelIdCarte();
cartes.set(idStale, {
  id: idStale,
  user_id: "user-admin",
  prestataire: "paypal",
  reference_prestataire: "VAULT-STALE",
  marque: "VISA",
  derniers_quatre: "9999",
  exp_mois: 1,
  exp_annee: 2030,
});
const idStripe = nouvelIdCarte();
cartes.set(idStripe, {
  id: idStripe,
  user_id: "user-admin",
  prestataire: "stripe",
  reference_prestataire: "pm_legacy",
  marque: "visa",
  derniers_quatre: "4242",
  exp_mois: 1,
  exp_annee: 2030,
});
listeDistante = [
  {
    id: "VAULT-SETUP-1",
    customer: { id: "CUST-1" },
    payment_source: {
      card: { brand: "VISA", last_digits: "1111", expiry: "2028-03" },
    },
  },
  {
    id: "VAULT-2",
    customer: { id: "CUST-1" },
    payment_source: {
      card: { brand: "AMEX", last_digits: "3333", expiry: "2029-05" },
    },
  },
];
const sync = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/synchroniser",
  headers: authAdmin,
  payload: {},
});
verifier("synchroniser 200", sync.statusCode === 200, sync.body);
verifier(
  "réconciliation ajout, retrait stale, Stripe gardée",
  [...cartes.values()].some((c) => c.reference_prestataire === "VAULT-2") &&
    !cartes.has(idStale) &&
    cartes.has(idStripe),
);

// -- Suppressions, Stripe ancienne puis Vault ---------------------------------
const suppressionStripe = await app.inject({
  method: "DELETE",
  url: `/moi/cartes-paiement/${idStripe}`,
  headers: authAdmin,
});
verifier(
  "ancienne Stripe détachée puis retirée",
  suppressionStripe.statusCode === 200 &&
    compteAppels("api.stripe.com", "POST") === 1 &&
    !cartes.has(idStripe),
);
const carteVault2 = [...cartes.values()].find(
  (c) => c.reference_prestataire === "VAULT-2",
);
const suppressionVault = await app.inject({
  method: "DELETE",
  url: `/moi/cartes-paiement/${carteVault2.id}`,
  headers: authAdmin,
});
verifier(
  "carte Vault supprimée chez PayPal puis locale",
  suppressionVault.statusCode === 200 &&
    compteAppels("/v3/vault/payment-tokens/VAULT-2", "DELETE") === 1 &&
    !cartes.has(carteVault2.id),
);

// -- Abonnement, enregistrer_carte, capture stocke Vault ----------------------
const commandeSave = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: authAdmin,
  payload: { duree_annees: 1, enregistrer_carte: true, montant_cad: 1 },
});
const corpsSave = JSON.parse(commandeSave.body);
verifier("commande enregistrer 201", commandeSave.statusCode === 201, commandeSave.body);
const payloadSave = appels
  .filter((a) => a.url.endsWith("/v2/checkout/orders"))
  .at(-1)?.corps;
verifier(
  "commande store_in_vault ON_SUCCESS, customer lié, total figé",
  payloadSave.payment_source.card.attributes.vault.store_in_vault ===
    "ON_SUCCESS" &&
    payloadSave.payment_source.card.attributes.customer.id === "CUST-1" &&
    payloadSave.purchase_units[0].amount.value === "342.45" &&
    !JSON.stringify(payloadSave).includes("4111"),
);
verifier(
  "intention consentement figée",
  intentions.get(corpsSave.facture_id)?.enregistrer_carte === true &&
    intentions.get(corpsSave.facture_id)?.user_id === "user-admin",
);
const captureSave = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: authAdmin,
  payload: { order_id: corpsSave.order_id },
});
const corpsCaptureSave = JSON.parse(captureSave.body);
verifier(
  "capture active et carte enregistrée",
  corpsCaptureSave.statut === "active" &&
    corpsCaptureSave.enregistrement_carte === "enregistree" &&
    Boolean(corpsCaptureSave.carte_id),
  captureSave.body,
);
verifier(
  "carte capture stockée sans expiration inventée",
  [...cartes.values()].some(
    (c) =>
      c.reference_prestataire === "VAULT-CAPTURE" &&
      c.marque === "MASTERCARD" &&
      c.derniers_quatre === "2222" &&
      c.exp_mois === null,
  ),
);
const prolongationsApresSave = prolongations;
const captureSave2 = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: authAdmin,
  payload: { order_id: corpsSave.order_id },
});
verifier(
  "seconde capture idempotente",
  JSON.parse(captureSave2.body).statut === "deja_active" &&
    prolongations === prolongationsApresSave,
);

// -- Abonnement, carte_id Vault existante -------------------------------------
const carteExistante = [...cartes.values()].find(
  (c) => c.reference_prestataire === "VAULT-SETUP-1",
);
const commandeVaultId = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: authAdmin,
  payload: { duree_annees: 1, carte_id: carteExistante.id },
});
const corpsVaultId = JSON.parse(commandeVaultId.body);
const payloadVaultId = appels
  .filter((a) => a.url.endsWith("/v2/checkout/orders"))
  .at(-1)?.corps;
verifier(
  "commande vault_id sans store_in_vault",
  commandeVaultId.statusCode === 201 &&
    payloadVaultId.payment_source.card.vault_id === "VAULT-SETUP-1" &&
    !payloadVaultId.payment_source.card.attributes.vault,
  commandeVaultId.body,
);
const captureVaultId = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: authAdmin,
  payload: { order_id: corpsVaultId.order_id },
});
verifier(
  "capture carte existante active",
  JSON.parse(captureVaultId.body).statut === "active",
);
const facturesAvantRefus = factures.size;
const choixIncoherent = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: authAdmin,
  payload: {
    duree_annees: 1,
    enregistrer_carte: true,
    carte_id: carteExistante.id,
  },
});
const carteAutre = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: authAdmin,
  payload: {
    duree_annees: 1,
    carte_id: "00000000-0000-4000-8000-000000009999",
  },
});
verifier(
  "choix incohérent et carte inconnue refusés sans facture",
  choixIncoherent.statusCode === 400 &&
    carteAutre.statusCode === 404 &&
    factures.size === facturesAvantRefus,
);

// -- Offrir, CAD réel figé serveur, facture donateur, capture donateur --------
const offrir = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/commande",
  headers: authDonateur,
  payload: {
    duree_annees: 1,
    enregistrer_carte: true,
    montant_cad: 1,
    montant_devise: 1,
    taux_change: 99,
    devise: "USD",
  },
});
const corpsOffrir = JSON.parse(offrir.body);
verifier("offrir commande 201", offrir.statusCode === 201, offrir.body);
const factureOffrir = factures.get(corpsOffrir.facture_id);
verifier(
  "offrir CAD figé serveur, facture donateur mère",
  corpsOffrir.montant_cad === 342.45 &&
    factureOffrir.church_id === "eglise-mere" &&
    factureOffrir.donateur_user_id === "user-donateur" &&
    factureOffrir.eglise_donatrice_id === "eglise-annexe" &&
    factureOffrir.devise === "CAD" &&
    Number(factureOffrir.montant_devise) === 342.45,
);
const captureAutreDonateur = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/capture",
  headers: authAutre,
  payload: { order_id: corpsOffrir.order_id },
});
verifier(
  "capture offrir autre donateur 404",
  captureAutreDonateur.statusCode === 404,
);
vaultCapture = {
  id: "VAULT-OFFRIR",
  customer: { id: "CUST-DONATEUR" },
  status: "VAULTED",
};
const prolongationsAvantOffrir = prolongations;
const captureOffrir = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/capture",
  headers: authDonateur,
  payload: { order_id: corpsOffrir.order_id },
});
verifier(
  "capture offrir donateur active, carte donateur stockée",
  JSON.parse(captureOffrir.body).statut === "active" &&
    prolongations === prolongationsAvantOffrir + 1 &&
    [...cartes.values()].some(
      (c) =>
        c.user_id === "user-donateur" &&
        c.reference_prestataire === "VAULT-OFFRIR",
    ),
  captureOffrir.body,
);
const offrirMere = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/commande",
  headers: authAdmin,
  payload: { duree_annees: 1 },
});
verifier("offrir depuis mère accepté", offrirMere.statusCode === 201, offrirMere.body);

// -- Vault APPROVED sans id, en attente puis synchroniser ---------------------
vaultCapture = { customer: { id: "CUST-1" }, status: "APPROVED" };
const commandeApproved = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: authAdmin,
  payload: { duree_annees: 1, enregistrer_carte: true },
});
const captureApproved = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: authAdmin,
  payload: { order_id: JSON.parse(commandeApproved.body).order_id },
});
verifier(
  "vault APPROVED, activation sans fausse carte",
  JSON.parse(captureApproved.body).statut === "active" &&
    JSON.parse(captureApproved.body).enregistrement_carte === "en_attente",
  captureApproved.body,
);
listeDistante = [
  ...listeDistante.filter((t) => t.id !== "VAULT-2"),
  {
    id: "VAULT-APPROVED",
    customer: { id: "CUST-1" },
    payment_source: {
      card: { brand: "MASTERCARD", last_digits: "2222", expiry: "2030-01" },
    },
  },
  {
    id: "VAULT-CAPTURE",
    customer: { id: "CUST-1" },
    payment_source: {
      card: { brand: "MASTERCARD", last_digits: "2222", expiry: "2030-01" },
    },
  },
];
await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/synchroniser",
  headers: authAdmin,
  payload: {},
});
verifier(
  "synchroniser récupère vault APPROVED et expiration capture",
  [...cartes.values()].some(
    (c) => c.reference_prestataire === "VAULT-APPROVED",
  ) &&
    [...cartes.values()].find(
      (c) => c.reference_prestataire === "VAULT-CAPTURE",
    )?.exp_annee === 2030,
);

// -- Setup expiré ---------------------------------------------------------------
const setupExpire = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/paypal/setup-token",
  headers: authAdmin,
  payload: {},
});
verifier("alias setup-token application", setupExpire.statusCode === 201);
const tokenExpire = JSON.parse(setupExpire.body).setup_token;
for (const row of setupTokens.values()) {
  if (row.statut === "en_attente") {
    row.expire_at = new Date(Date.now() - 1000).toISOString();
  }
}
const echangesAvant = compteAppels("/v3/vault/payment-tokens", "POST");
const echangeExpire = await app.inject({
  method: "POST",
  url: "/moi/cartes-paiement/payment-token",
  headers: authAdmin,
  payload: { setup_token: tokenExpire },
});
verifier(
  "setup expiré 410 sans échange PayPal",
  echangeExpire.statusCode === 410 &&
    compteAppels("/v3/vault/payment-tokens", "POST") === echangesAvant,
);

await app.close();
console.log(echecs === 0 ? "TOUT PASSE" : `${echecs} ECHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
