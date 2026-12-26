// Test packs espace PayPal, mock fetch seulement.
// Prix grille, FCFA et CAD figés avant Payer, capture active.
// Usage, depuis server/ : node test-paypal-packs.mjs
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-packs-0123456789abcdef0123456789";
const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], {
  cwd: SERVEUR,
  stdio: "inherit",
});
if (build.status !== 0) process.exit(1);

const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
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

let prixGrille = null;
let echecCommande = false;
let compteurCommande = 0;
const appels = [];

async function fauxFetch(url, init = {}) {
  const u = String(url);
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
      rates: { CAD: 0.002283, XOF: 1 },
      time_last_update_utc: "Wed, 16 Dec 2026 00:00:01 +0000",
    });
  }
  appels.push({ url: u, corps, headers: init.headers ?? {} });
  if (u.endsWith("/v1/oauth2/token")) {
    return reponse(200, { access_token: "jeton-test", expires_in: 3600 });
  }
  if (u.endsWith("/v2/checkout/orders")) {
    if (echecCommande) {
      return reponse(422, {
        name: "UNPROCESSABLE_ENTITY",
        debug_id: "DEBUG-PACK-123",
        details: [{ issue: "INSTRUMENT_DECLINED" }],
      });
    }
    compteurCommande += 1;
    return reponse(201, {
      id: `ORDER-PACK-${compteurCommande}`,
      status: "CREATED",
      links: [{ rel: "approve", href: "https://paypal.example.invalid/a" }],
    });
  }
  if (u.includes("/capture")) {
    return reponse(201, {
      status: "COMPLETED",
      payment_source: {
        card: {
          brand: "VISA",
          last_digits: "4242",
          attributes: {
            vault: {
              id: "VAULT-PACK",
              customer: { id: "CUST-PACK" },
              status: "VAULTED",
            },
          },
        },
      },
      purchase_units: [
        {
          payments: {
            captures: [
              {
                id: "CAPTURE-PACK",
                status: "COMPLETED",
                amount: { value: "22.83", currency_code: "CAD" },
                seller_receivable_breakdown: {
                  net_amount: { value: "21.00", currency_code: "CAD" },
                },
              },
            ],
          },
        },
      ],
    });
  }
  if (u.endsWith("/v1/notifications/verify-webhook-signature")) {
    return reponse(200, { verification_status: "SUCCESS" });
  }
  return reponse(404, {});
}

const packs = new Map();
const intentions = new Map();
const cartes = new Map();
const clients = new Map();
const evenements = new Map();
let compteurPack = 0;

async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ");
  if (/^(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/.test(q.trim())) {
    return { rows: [] };
  }
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.includes("FROM church_users")) {
    return { rows: [{ role: "admin_eglise" }] };
  }
  if (q.includes("ancetres")) {
    return { rows: [{ id: "eglise-mere", name: "Mère", code: "ESC-0001" }] };
  }
  if (q.includes("pays_facturation_iso") && q.includes("FROM churches")) {
    return { rows: [{ pays: "CI", pays_facturation_iso: "CI", devise: "FCFA" }] };
  }
  if (q.includes("enseignements_audio_grille_prix")) {
    return { rows: prixGrille === null ? [] : [{ montant: prixGrille }] };
  }
  if (q.includes("SELECT reference_client FROM clients_paiement")) {
    const ref = clients.get(params[0]);
    return { rows: ref ? [{ reference_client: ref }] : [] };
  }
  if (q.includes("INSERT INTO clients_paiement")) {
    if (!clients.has(params[0])) clients.set(params[0], params[1]);
    return { rows: [] };
  }
  if (q.includes("INSERT INTO cartes_paiement")) {
    const carte = {
      id: "00000000-0000-4000-8000-000000000777",
      user_id: params[0],
      prestataire: "paypal",
      reference_prestataire: params[1],
      marque: params[2],
      derniers_quatre: params[3],
      exp_mois: params[4],
      exp_annee: params[5],
    };
    cartes.set(carte.id, carte);
    return { rows: [carte] };
  }
  if (q.includes("INSERT INTO intentions_vault")) {
    intentions.set(params[0], {
      pack_espace_id: params[0],
      user_id: params[1],
      enregistrer_carte: params[2],
      carte_id: params[3],
      paypal_order_id: intentions.get(params[0])?.paypal_order_id ?? null,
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
  if (q.includes("INSERT INTO enseignements_audio_packs")) {
    compteurPack += 1;
    const pack = {
      id: `00000000-0000-4000-8000-${String(3000 + compteurPack).padStart(12, "0")}`,
      church_id: params[0],
      taille_go: params[1],
      statut: "en_attente_paiement",
      origine: "paiement",
      prix_montant: params[2],
      prix_devise: params[3],
      pays: params[4],
      taux_change: params[5],
      total_fige_montant: params[6],
      total_fige_devise: "CAD",
      montant_fcfa: params[7],
      montant_cad: params[6],
      taux_date: params[8],
      taux_source: params[9],
      paypal_order_id: null,
      date_expiration: null,
      created_at: new Date().toISOString(),
    };
    packs.set(pack.id, pack);
    return { rows: [pack] };
  }
  if (
    q.includes("FROM enseignements_audio_packs") &&
    q.includes("created_at >=")
  ) {
    const pack = [...packs.values()]
      .filter(
        (item) =>
          item.church_id === params[0] &&
          item.taille_go === params[1] &&
          item.statut === "en_attente_paiement" &&
          Number(item.prix_montant) === Number(params[2]) &&
          item.prix_devise === params[3],
      )
      .at(-1);
    return { rows: pack ? [pack] : [] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("paypal_order_id = $2")) {
    packs.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("statut = 'actif'")) {
    const pack = packs.get(params[0]);
    pack.statut = "actif";
    pack.montant_recu_cad = params[1];
    pack.paypal_capture_id = params[2];
    pack.date_expiration = "2027-12-17";
    return { rows: [] };
  }
  if (q.includes("FROM enseignements_audio_packs") && q.includes("paypal_order_id = $1")) {
    const pack = [...packs.values()].find(
      (item) => item.paypal_order_id === params[0],
    );
    if (!pack) return { rows: [] };
    if (q.includes("church_id = $2") && pack.church_id !== params[1]) {
      return { rows: [] };
    }
    return { rows: [pack] };
  }
  if (q.includes("FROM enseignements_audio_packs")) {
    const pack = packs.get(params[0]);
    if (!pack) return { rows: [] };
    if (q.includes("church_id = $2") && pack.church_id !== params[1]) {
      return { rows: [] };
    }
    return { rows: [pack] };
  }
  if (q.includes("INSERT INTO evenements_paiement")) {
    if (!evenements.has(params[1])) evenements.set(params[1], { statut: "recu" });
    return { rows: [evenements.get(params[1])] };
  }
  if (q.includes("UPDATE evenements_paiement")) {
    evenements.get(params[0]).statut = params[1];
    return { rows: [] };
  }
  return { rows: [] };
}

const db = {
  query: fausseRequete,
  connect: async () => ({ query: fausseRequete, release: () => undefined }),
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
registerPaiementsPaypalRoutes(app, db, {
  fetchImpl: fauxFetch,
  env: {
    PAYPAL_CLIENT_ID: "client-test",
    PAYPAL_CLIENT_SECRET: "secret-test",
    PAYPAL_MODE: "sandbox",
    PAYPAL_WEBHOOK_ID: "webhook-test",
  },
});
viderCacheTaux();
const headers = {
  authorization: `Bearer ${jwt.sign(
    { sub: "user-admin", churchId: "eglise-mere", role: "admin_eglise", v: 0 },
    process.env.JWT_SECRET,
  )}`,
};

const sansPrix = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/apercu",
  headers,
  payload: { taille_go: 5 },
});
verifier(
  "sans prix grille refus propre",
  sansPrix.statusCode === 409 &&
    JSON.parse(sansPrix.body).message ===
      "Prix à configurer par la plateforme." &&
    packs.size === 0 &&
    compteurCommande === 0,
  sansPrix.body,
);

prixGrille = 10000;
const apercu = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/apercu",
  headers,
  payload: { taille_go: 5, montant_cad: 1 },
});
const corpsApercu = JSON.parse(apercu.body);
verifier("aperçu pack 201", apercu.statusCode === 201, apercu.body);
verifier(
  "pack FCFA et CAD figés grille",
  corpsApercu.prix_montant === 10000 &&
    corpsApercu.montant_fcfa === 10000 &&
    corpsApercu.montant_cad === 22.83,
);
const apercu2 = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/apercu",
  headers,
  payload: { taille_go: 5 },
});
verifier(
  "aperçu pack réutilisé",
  JSON.parse(apercu2.body).pack_id === corpsApercu.pack_id && packs.size === 1,
);

echecCommande = true;
const commandeRefusee = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/commande",
  headers,
  payload: {
    taille_go: 5,
    pack_id: corpsApercu.pack_id,
    enregistrer_carte: true,
  },
});
verifier(
  "commande pack refusée erreur propre",
  commandeRefusee.statusCode === 502 &&
    JSON.parse(commandeRefusee.body).message ===
      "Paiement refusé. Vérifiez la carte et réessayez." &&
    !commandeRefusee.body.includes("DEBUG-PACK") &&
    !commandeRefusee.body.includes("INSTRUMENT_DECLINED"),
  commandeRefusee.body,
);
echecCommande = false;
const commande = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/commande",
  headers,
  payload: {
    taille_go: 5,
    pack_id: corpsApercu.pack_id,
    enregistrer_carte: true,
  },
});
const corpsCommande = JSON.parse(commande.body);
const creation = appels.filter((a) => a.url.endsWith("/v2/checkout/orders")).at(-1);
verifier("commande pack 201", commande.statusCode === 201, commande.body);
verifier(
  "commande pack CAD figé et Vault",
  creation?.corps.purchase_units?.[0]?.amount?.value === "22.83" &&
    creation?.corps.payment_source?.card?.attributes?.vault?.store_in_vault ===
      "ON_SUCCESS",
);
const capture = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/capture",
  headers,
  payload: { order_id: corpsCommande.order_id },
});
verifier(
  "capture pack active",
  JSON.parse(capture.body).statut === "active" &&
    packs.get(corpsApercu.pack_id).statut === "actif" &&
    packs.get(corpsApercu.pack_id).montant_recu_cad === 21,
  capture.body,
);
verifier(
  "carte pack enregistrée",
  [...cartes.values()].some((c) => c.reference_prestataire === "VAULT-PACK"),
);
const capture2 = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/capture",
  headers,
  payload: { order_id: corpsCommande.order_id },
});
verifier(
  "capture pack idempotente",
  JSON.parse(capture2.body).statut === "deja_active",
);

const apercuWebhook = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/apercu",
  headers,
  payload: { taille_go: 10 },
});
const packWebhook = JSON.parse(apercuWebhook.body);
const commandeWebhook = await app.inject({
  method: "POST",
  url: "/enseignements-audio/packs/paypal/commande",
  headers,
  payload: { taille_go: 10, pack_id: packWebhook.pack_id },
});
const webhook = await app.inject({
  method: "POST",
  url: "/webhooks/paypal",
  headers: {
    "paypal-auth-algo": "SHA256withRSA",
    "paypal-cert-url": "https://paypal.example.invalid/cert",
    "paypal-transmission-id": "transmission-pack",
    "paypal-transmission-sig": "bonne-signature",
    "paypal-transmission-time": "2026-12-17T00:00:00Z",
  },
  payload: {
    id: "WH-PACK-1",
    event_type: "CHECKOUT.ORDER.APPROVED",
    resource: { id: JSON.parse(commandeWebhook.body).order_id },
  },
});
verifier(
  "webhook pack active",
  webhook.statusCode === 200 &&
    packs.get(packWebhook.pack_id).statut === "actif",
  webhook.body,
);

await app.close();
console.log(echecs === 0 ? "TOUT PASSE" : `${echecs} ECHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
