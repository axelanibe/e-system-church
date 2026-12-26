// Test PayPal abonnement, mock fetch seulement.
// Aucun appel réel PayPal, aucun taux réel, aucun paiement réel.
// Fausse base en mémoire, faux PayPal, fausse source de taux.
// Usage, depuis server/ : node test-paypal-abonnement.mjs
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-paypal-0123456789abcdef0123456789";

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
const { registerPaiementsPaypalRoutes, captureConforme } = await import(
  "./dist/routes/paiements_paypal.js"
);
const { etatConfigurationPaypal } = await import("./dist/paiements_paypal.js");
const { viderCacheTaux, totalCadFige } = await import(
  "./dist/taux_change_serveur.js"
);

let echecs = 0;
function verifier(nom, condition, detail = "") {
  if (condition) console.log(`  OK ${nom}`);
  else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

// -- Faux PayPal et fausse source de taux -----------------------------------
let tauxDisponible = true;
let oauthRefuse = false;
let compteurOauth = 0;
let captureMontant = "342.45";
let compteurCommande = 0;
let echecCommande = false;
const appelsPaypal = [];

async function fauxFetch(url, init = {}) {
  const u = String(url);
  let corps = {};
  try {
    corps = init.body ? JSON.parse(init.body) : {};
  } catch {
    corps = {};
  }
  const reponse = (status, data) => ({
    ok: status >= 200 && status < 300,
    status,
    json: async () => data,
  });
  if (u.includes("open.er-api.com")) {
    if (!tauxDisponible) return reponse(503, {});
    return reponse(200, {
      result: "success",
      rates: { CAD: 0.002283 },
      time_last_update_utc: "Wed, 16 Dec 2026 00:00:01 +0000",
    });
  }
  appelsPaypal.push({ url: u, corps, headers: init.headers ?? {} });
  if (u.endsWith("/v1/oauth2/token")) {
    compteurOauth += 1;
    if (oauthRefuse) return reponse(401, { error: "invalid_client" });
    return reponse(200, { access_token: "jeton-test", expires_in: 3600 });
  }
  if (u.endsWith("/v2/checkout/orders")) {
    if (echecCommande) {
      return reponse(422, {
        name: "UNPROCESSABLE_ENTITY",
        debug_id: "DEBUG-ORDER-789",
        details: [{ issue: "INSTRUMENT_DECLINED" }],
      });
    }
    compteurCommande += 1;
    return reponse(201, {
      id: `ORDER-${compteurCommande}`,
      status: "CREATED",
      links: [
        { rel: "approve", href: "https://paypal.example.invalid/approve" },
      ],
    });
  }
  if (u.includes("/capture")) {
    return reponse(201, {
      status: "COMPLETED",
      purchase_units: [
        {
          custom_id: "facture",
          payments: {
            captures: [
              {
                id: "CAPTURE-1",
                status: "COMPLETED",
                amount: { value: captureMontant, currency_code: "CAD" },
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
  if (u.endsWith("/v1/notifications/verify-webhook-signature")) {
    return reponse(200, {
      verification_status:
        corps.transmission_sig === "bonne-signature" ? "SUCCESS" : "FAILURE",
    });
  }
  return reponse(404, {});
}

// -- Fausse base --------------------------------------------------------------
const factures = new Map();
const evenements = new Map();
let prolongations = 0;
let compteurFacture = 0;

let compteurReference = 0;
async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ");
  if (q.includes("compteurs_references")) { compteurReference += 1; return { rows: [{ dernier: compteurReference }] }; }
  if (q.includes("substr(numero")) return { rows: [{ n: 0 }] };
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.includes("FROM church_users")) {
    return {
      rows: [
        { role: params[0] === "user-super" ? "super_admin" : "admin_eglise" },
      ],
    };
  }
  if (q.includes("ancetres")) {
    return { rows: [{ id: "eglise-mere", name: "Mère", code: "ESC-0001" }] };
  }
  if (q.includes("to_regclass")) return { rows: [{ existe: false }] };
  if (q.includes("INSERT INTO factures_abonnement")) {
    compteurFacture += 1;
    const facture = {
      id: `00000000-0000-4000-8000-${String(2000 + compteurFacture).padStart(12, "0")}`,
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
      prolongation_appliquee: false,
      paypal_order_id: null,
      montant_recu_cad: null,
      donateur_user_id: params[9],
      donateur_nom: params[10],
      eglise_donatrice_id: params[11],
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
  if (q.includes("SET paypal_order_id")) {
    factures.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("statut = 'annulee'")) {
    const facture = factures.get(params[0]);
    if (!facture || facture.statut !== "en_attente") return { rows: [] };
    if (q.includes("RETURNING") &&
        (facture.church_id !== params[1] || facture.donateur_user_id)) {
      return { rows: [] };
    }
    facture.statut = "annulee";
    return q.includes("RETURNING")
      ? { rows: [{ id: facture.id, numero: facture.numero, statut: "annulee" }] }
      : { rows: [] };
  }
  if (q.includes("FROM factures_abonnement WHERE paypal_order_id")) {
    const f = [...factures.values()].find(
      (x) => x.paypal_order_id === params[0],
    );
    return { rows: f ? [f] : [] };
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
    f.moyen_paiement = params[1];
    f.montant_recu_cad = params[2];
    f.prolongation_appliquee = true;
    return {
      rows: [
        {
          id: f.id,
          numero: f.numero,
          statut: "payee",
          moyen_paiement: params[1],
          montant_recu_cad: params[2],
          prolongation_appliquee: true,
          date_expiration_apres: params[3],
        },
      ],
    };
  }
  if (q.includes("INSERT INTO evenements_paiement")) {
    const cle = params[1];
    if (!evenements.has(cle)) evenements.set(cle, { statut: "recu" });
    return { rows: [{ statut: evenements.get(cle).statut }] };
  }
  if (q.includes("UPDATE evenements_paiement")) {
    evenements.get(params[0]).statut = params[1];
    return { rows: [] };
  }
  return { rows: [] };
}

const fausseDb = {
  query: fausseRequete,
  connect: async () => ({ query: fausseRequete, release: () => undefined }),
};

function jeton(userId) {
  return jwt.sign(
    { sub: userId, churchId: "eglise-mere", role: "admin_eglise", v: 0 },
    process.env.JWT_SECRET,
  );
}

function construireApp(env) {
  const app = Fastify();
  app.addContentTypeParser(
    "application/json",
    { parseAs: "string" },
    (req, body, done) => {
      req.rawBody = body;
      done(null, body === "" ? {} : JSON.parse(body));
    },
  );
  registerPaiementsPaypalRoutes(app, fausseDb, { fetchImpl: fauxFetch, env });
  return app;
}

const envComplet = {
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test-ne-doit-pas-sortir",
  PAYPAL_MODE: "sandbox",
  PAYPAL_WEBHOOK_ID: "webhook-test",
};

// -- Configuration, noms seulement -------------------------------------------
const etatVide = etatConfigurationPaypal({});
verifier("config vide non configurée", etatVide.configure === false);
verifier("config vide sandbox par défaut", etatVide.environnement === "sandbox");
verifier(
  "PAYPAL_MODE live reconnu",
  etatConfigurationPaypal({ PAYPAL_MODE: "live" }).environnement === "live",
);
verifier(
  "PAYPAL_MODE production reconnu",
  etatConfigurationPaypal({ PAYPAL_MODE: "production" }).environnement ===
    "live",
);
const etatSansWebhook = etatConfigurationPaypal({
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test",
  PAYPAL_MODE: "live",
});
verifier(
  "sans webhook, commande configurable, webhook non configuré",
  etatSansWebhook.configure === true &&
    etatSansWebhook.webhook_configure === false &&
    etatSansWebhook.variables.PAYPAL_MODE === true &&
    etatSansWebhook.variables.PAYPAL_WEBHOOK_ID === false,
);
verifier("total CAD figé exact", totalCadFige(200000, 0.002283) === "456.60");
verifier(
  "capture non conforme rejetée",
  captureConforme(
    { montant_devise: "456.60" },
    {
      captureStatut: "COMPLETED",
      devise: "CAD",
      montant: "1.00",
      montantNet: null,
    },
  ).conforme === false,
);

const appSansConfig = construireApp({});
const refus = await appSansConfig.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1 },
});
verifier("sans secrets, commande refusée 503", refus.statusCode === 503);
verifier(
  "noms manquants rapportés, sans valeur",
  refus.body.includes("PAYPAL_CLIENT_ID") &&
    refus.body.includes("PAYPAL_CLIENT_SECRET") &&
    !refus.body.includes("PAYPAL_MODE") &&
    !refus.body.includes("PAYPAL_WEBHOOK_ID"),
);
await appSansConfig.close();

// -- Aperçu, FCFA et CAD figés avant Payer -----------------------------------
viderCacheTaux();
const appApercu = construireApp(envComplet);
const apercu = await appApercu.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/apercu",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1, montant_cad: 1 },
});
const corpsApercu = JSON.parse(apercu.body);
verifier("aperçu 201", apercu.statusCode === 201, apercu.body);
verifier(
  "aperçu FCFA et CAD figés",
  corpsApercu.montant_fcfa === 150000 && corpsApercu.montant_cad === 342.45,
);
const apercu2 = await appApercu.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/apercu",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1 },
});
verifier(
  "aperçu sans facture, aucune attente avant carte",
  corpsApercu.facture_id === null &&
    Boolean(corpsApercu.apercu_token) &&
    JSON.parse(apercu2.body).facture_id === null &&
    factures.size === 0,
  apercu.body,
);
echecCommande = true;
const commandeRefusee = await appApercu.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1, apercu_token: corpsApercu.apercu_token },
});
verifier(
  "commande refusée erreur exacte sans identifiant",
  commandeRefusee.statusCode === 502 &&
    JSON.parse(commandeRefusee.body).message ===
      "Paiement refusé. Vérifiez la carte et réessayez." &&
    !commandeRefusee.body.includes("DEBUG-ORDER") &&
    !commandeRefusee.body.includes("INSTRUMENT_DECLINED"),
  commandeRefusee.body,
);
echecCommande = false;
const commandeApercu = await appApercu.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1, apercu_token: corpsApercu.apercu_token },
});
verifier(
  "commande sur aperçu même CAD",
  commandeApercu.statusCode === 201 &&
    JSON.parse(commandeApercu.body).montant_cad === corpsApercu.montant_cad &&
    Boolean(JSON.parse(commandeApercu.body).facture_id),
  commandeApercu.body,
);
const annulAbo = await appApercu.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/annuler",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { facture_id: JSON.parse(commandeApercu.body).facture_id },
});
verifier(
  "demande abonnement en attente annulable",
  annulAbo.statusCode === 200 &&
    JSON.parse(annulAbo.body).statut === "annulee",
  annulAbo.body,
);
await appApercu.close();

// -- Commande, total figé serveur, montant client ignoré ----------------------
viderCacheTaux();
const app = construireApp(envComplet);
const commande = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1, montant_cad: 1, montant_fcfa: 1 },
});
const corpsCommande = JSON.parse(commande.body);
verifier("commande créée 201", commande.statusCode === 201, commande.body);
verifier("total CAD figé 342,45", corpsCommande.montant_cad === 342.45);
verifier("prix FCFA serveur 150 000", corpsCommande.montant_fcfa === 150000);
verifier("lien approbation rendu", Boolean(corpsCommande.approve_url));
const creationPaypal = appelsPaypal.find((a) =>
  a.url.endsWith("/v2/checkout/orders"),
);
verifier(
  "montant PayPal égal au total figé",
  creationPaypal?.corps.purchase_units?.[0]?.amount?.value === "342.45" &&
    creationPaypal?.corps.purchase_units?.[0]?.amount?.currency_code === "CAD",
);

// -- Capture, activation une seule fois ---------------------------------------
const capture = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { order_id: corpsCommande.order_id },
});
verifier("capture active", JSON.parse(capture.body).statut === "active", capture.body);
verifier("une prolongation", prolongations === 1);
verifier(
  "montant net reçu stocké",
  factures.get(corpsCommande.facture_id).montant_recu_cad === 440,
);
const capture2 = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { order_id: corpsCommande.order_id },
});
verifier(
  "seconde capture idempotente",
  JSON.parse(capture2.body).statut === "deja_active" && prolongations === 1,
);

// -- Webhook, signature, idempotence ------------------------------------------
const commande2 = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1 },
});
const corps2 = JSON.parse(commande2.body);
const entetesWebhook = (sig) => ({
  "paypal-auth-algo": "SHA256withRSA",
  "paypal-cert-url": "https://paypal.example.invalid/cert",
  "paypal-transmission-id": "transmission-1",
  "paypal-transmission-sig": sig,
  "paypal-transmission-time": "2026-12-16T00:00:00Z",
});
const evenement = {
  id: "WH-1",
  event_type: "CHECKOUT.ORDER.APPROVED",
  resource: { id: corps2.order_id },
};
const webhookRefuse = await app.inject({
  method: "POST",
  url: "/webhooks/paypal",
  headers: entetesWebhook("mauvaise"),
  payload: evenement,
});
verifier("webhook signature invalide 401", webhookRefuse.statusCode === 401);
verifier("aucune activation sur signature invalide", prolongations === 1);
const webhook = await app.inject({
  method: "POST",
  url: "/webhooks/paypal",
  headers: entetesWebhook("bonne-signature"),
  payload: evenement,
});
verifier("webhook approbation active", webhook.statusCode === 200, webhook.body);
verifier("prolongation webhook unique", prolongations === 2);
const webhookRejoue = await app.inject({
  method: "POST",
  url: "/webhooks/paypal",
  headers: entetesWebhook("bonne-signature"),
  payload: evenement,
});
verifier(
  "webhook rejoué idempotent",
  JSON.parse(webhookRejoue.body).deja_traite === true && prolongations === 2,
);

// -- Capture non conforme, aucune activation ----------------------------------
captureMontant = "1.00";
const commande3 = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1 },
});
const captureRefusee = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/capture",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { order_id: JSON.parse(commande3.body).order_id },
});
verifier("capture non conforme 409", captureRefusee.statusCode === 409);
verifier("aucune prolongation non conforme", prolongations === 2);
captureMontant = "342.45";

// -- Webhook absent, aucun identifiant inventé ---------------------------------
const appSansWebhook = construireApp({
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test",
  PAYPAL_MODE: "sandbox",
});
const webhookAbsent = await appSansWebhook.inject({
  method: "POST",
  url: "/webhooks/paypal",
  headers: entetesWebhook("bonne-signature"),
  payload: { id: "WH-ABSENT", event_type: "CHECKOUT.ORDER.APPROVED", resource: {} },
});
verifier("webhook sans identifiant refusé 503", webhookAbsent.statusCode === 503);
await appSansWebhook.close();

// -- Taux indisponible, aucune commande ----------------------------------------
viderCacheTaux();
tauxDisponible = false;
const avant = factures.size;
const sansTaux = await app.inject({
  method: "POST",
  url: "/moi/abonnement/paypal/commande",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
  payload: { duree_annees: 1 },
});
verifier("taux absent 503", sansTaux.statusCode === 503);
verifier("aucune facture sans taux", factures.size === avant);
tauxDisponible = true;

// -- Configuration super admin, booléens seulement -----------------------------
const config = await app.inject({
  method: "GET",
  url: "/plateforme/paypal/configuration",
  headers: { authorization: `Bearer ${jeton("user-super")}` },
});
verifier("configuration 200", config.statusCode === 200, config.body);
verifier(
  "aucun secret dans la configuration",
  !config.body.includes("secret-test") && !config.body.includes("client-test"),
);
verifier(
  "booléens de présence vrais",
  JSON.parse(config.body).variables.PAYPAL_CLIENT_ID === true &&
    JSON.parse(config.body).configure === true,
);

// -- Diagnostic OAuth super admin, aucun jeton ni paiement -------------------
const oauthAvant = compteurOauth;
const commandesAvant = compteurCommande;
const testOauth = await app.inject({
  method: "POST",
  url: "/plateforme/paypal/test-oauth",
  headers: { authorization: `Bearer ${jeton("user-super")}` },
});
verifier("test OAuth 200", testOauth.statusCode === 200, testOauth.body);
verifier(
  "test OAuth environnement succès",
  JSON.parse(testOauth.body).environnement === "sandbox" &&
    JSON.parse(testOauth.body).oauth_ok === true &&
    JSON.parse(testOauth.body).webhook_configure === true,
);
verifier(
  "aucun jeton secret client rendu",
  !testOauth.body.includes("jeton-test") &&
    !testOauth.body.includes("secret-test") &&
    !testOauth.body.includes("client-test"),
);
verifier("OAuth forcé hors cache", compteurOauth === oauthAvant + 1);
verifier("aucune commande diagnostic", compteurCommande === commandesAvant);

const testOauthAdmin = await app.inject({
  method: "POST",
  url: "/plateforme/paypal/test-oauth",
  headers: { authorization: `Bearer ${jeton("user-admin")}` },
});
verifier("test OAuth admin église refusé", testOauthAdmin.statusCode === 403);

const testOauthSansSession = await app.inject({
  method: "POST",
  url: "/plateforme/paypal/test-oauth",
});
verifier("test OAuth sans session refusé", testOauthSansSession.statusCode === 401);

oauthRefuse = true;
const testOauthRefuse = await app.inject({
  method: "POST",
  url: "/plateforme/paypal/test-oauth",
  headers: { authorization: `Bearer ${jeton("user-super")}` },
});
oauthRefuse = false;
verifier("test OAuth refusé 502", testOauthRefuse.statusCode === 502, testOauthRefuse.body);
verifier(
  "test OAuth refusé état propre",
  JSON.parse(testOauthRefuse.body).oauth_ok === false &&
    JSON.parse(testOauthRefuse.body).environnement === "sandbox" &&
    !testOauthRefuse.body.includes("secret-test"),
);

const appSansConfigOauth = construireApp({});
const testOauthSansConfig = await appSansConfigOauth.inject({
  method: "POST",
  url: "/plateforme/paypal/test-oauth",
  headers: { authorization: `Bearer ${jeton("user-super")}` },
});
verifier("test OAuth sans config 503", testOauthSansConfig.statusCode === 503);
verifier(
  "variables manquantes noms seulement",
  JSON.parse(testOauthSansConfig.body).variables_manquantes.join(",") ===
    "PAYPAL_CLIENT_ID,PAYPAL_CLIENT_SECRET",
);
await appSansConfigOauth.close();

await app.close();
console.log(echecs === 0 ? "TOUT PASSE" : `${echecs} ECHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
