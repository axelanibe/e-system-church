// Test pack Go même facture, mocks seulement.
// Aucun appel réel, aucun paiement réel, aucun secret réel.
// Usage, depuis server/ : node test-pack-go-facture.mjs
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-pack-go-0123456789abcdef";
const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], {
  cwd: SERVEUR,
  stdio: "inherit",
});
if (build.status !== 0) process.exit(1);

const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
const { registerAbonnementsRoutes } = await import("./dist/routes/abonnements.js");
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

const eglises = new Map([
  ["mere", { id: "mere", name: "Mère", code: "ESC-0001", pays: "CI", devise: "FCFA", parent_church_id: null }],
  ["tutelle", { id: "tutelle", name: "Tutelle", code: "ESC-0002", pays: "CI", devise: "FCFA", parent_church_id: "mere" }],
]);
const roles = new Map([
  ["admin|mere", "admin_eglise"],
  ["fidele|tutelle", "membre"],
]);
let grille = new Map([
  ["CI|FCFA|5", 10000],
  ["CI|FCFA|10", 18000],
  ["CI|FCFA|25", 40000],
]);
const factures = new Map();
const packs = new Map();
const intentions = new Map();
const evenements = new Map();
let compteurFacture = 0;
let compteurPack = 0;
let compteurCommande = 0;
let prolongations = 0;
let activationsPack = 0;
let captureMontant = "0.00";
const commandesPaypal = [];

function racine(id) {
  let e = eglises.get(id);
  while (e?.parent_church_id) e = eglises.get(e.parent_church_id);
  return e;
}
const uuid = (n) =>
  `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

let compteurReference = 0;
async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ").trim();
  if (q.includes("compteurs_references")) { compteurReference += 1; return { rows: [{ dernier: compteurReference }] }; }
  if (q.includes("substr(numero")) return { rows: [{ n: 0 }] };
  if (/^(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/.test(q)) return { rows: [] };
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.startsWith("SELECT role FROM church_users")) {
    const role = roles.get(`${params[0]}|${params[1]}`);
    return { rows: role ? [{ role }] : [] };
  }
  if (q.includes("ancetres")) {
    const mere = racine(params[0]);
    return { rows: mere ? [{ id: mere.id, name: mere.name, code: mere.code }] : [] };
  }
  if (q.includes("to_regclass")) return { rows: [{ existe: false }] };
  if (q.includes("FROM codes_promo_utilisations")) return { rows: [{ total: 0 }] };
  if (q.includes("FROM codes_promo")) {
    return params[0] === "PROMO10"
      ? { rows: [{ id: "promo-pack-go", code: "PROMO10", type_reduction: "pourcentage", valeur: 10,
          date_debut: null, date_fin: "2099-12-31", debut_at: null, fin_at: null,
          actif: true, archive_at: null, plans_cibles: [], cible_eglises: "toutes",
          eglises_cibles: [], utilisations: 0, utilisations_max: null,
          utilisations_max_par_eglise: null, repetition_annuelle: false,
          notification_active: false, notification_avant_jours: 0 }] }
      : { rows: [] };
  }
  if (q.includes("pays_facturation_iso") && q.includes("FROM churches")) {
    const e = eglises.get(params[0]);
    return { rows: e ? [{ pays: e.pays, pays_facturation_iso: e.pays, devise: e.devise }] : [] };
  }
  if (q.includes("enseignements_audio_grille_prix")) {
    if (q.includes("taille_go = $3")) {
      const montant = grille.get(`${params[0]}|${params[1]}|${params[2]}`);
      return { rows: montant ? [{ montant }] : [] };
    }
    const rows = [...grille.entries()]
      .filter(([cle]) => cle.startsWith(`${params[0]}|${params[1]}|`))
      .map(([cle, montant]) => ({ taille_go: Number(cle.split("|")[2]), montant }));
    return { rows };
  }
  if (q.includes("SELECT full_name FROM users")) {
    return { rows: [{ full_name: "Fidèle Test" }] };
  }
  if (q.includes("FROM churches WHERE id = ANY")) {
    return { rows: params[0].map((id) => eglises.get(id)).filter(Boolean) };
  }
  if (q.includes("FROM churches WHERE id = $1")) {
    const e = eglises.get(params[0]);
    return { rows: e ? [e] : [] };
  }
  if (q.includes("FROM abonnements WHERE church_id")) {
    return { rows: [{ statut: "actif", plan_code: "base", date_expiration: "2027-01-01" }] };
  }
  if (q.includes("INSERT INTO abonnements")) {
    prolongations += 1;
    return { rows: [{ date_expiration: "2027-12-18" }] };
  }
  if (q.includes("WHERE f.donateur_user_id = $1")) {
    return { rows: [...factures.values()].filter((f) => f.donateur_user_id === params[0]) };
  }
  if (q.includes("WHERE f.church_id = $1 OR f.donateur_user_id = $2")) {
    return {
      rows: [...factures.values()].filter(
        (f) => f.church_id === params[0] || f.donateur_user_id === params[1],
      ),
    };
  }
  if (q.includes("FROM factures_abonnement") && q.includes("created_at >=")) {
    const f = [...factures.values()].find(
      (x) =>
        x.church_id === params[0] && x.duree_annees === params[1] &&
        x.montant_fcfa === params[2] && x.statut === "en_attente" &&
        (x.code_promo ?? null) === params[3] &&
        (x.donateur_user_id ?? null) === params[4] &&
        (x.eglise_donatrice_id ?? null) === params[5] &&
        (x.pack_taille_go ?? null) === params[7] &&
        (x.pack_duree_annees ?? null) === params[8] &&
        (x.montant_pack_fcfa ?? 0) === params[9],
    );
    return { rows: f ? [f] : [] };
  }
  if (q.includes("INSERT INTO factures_abonnement")) {
    compteurFacture += 1;
    const paypal = q.includes("code_promo, devise");
    const d = paypal ? 0 : -1;
    const facture = {
      id: uuid(1000 + compteurFacture),
      church_id: params[0], numero: params[1], montant_fcfa: params[2],
      duree_annees: params[3], code_promo: paypal ? params[4] : null,
      devise: "CAD", montant_devise: params[5 + d], taux_change: params[6 + d],
      taux_date: params[7 + d], taux_source: params[8 + d],
      moyen_paiement: paypal ? "paypal" : null,
      donateur_user_id: params[9 + d], donateur_nom: params[10 + d],
      eglise_donatrice_id: params[11 + d], plan_code: params[12 + d],
      montant_abonnement_fcfa: params[13 + d],
      montant_pack_fcfa: params[14 + d],
      pack_taille_go: params[15 + d], pack_duree_annees: params[16 + d],
      pack_prix_annuel: params[17 + d], pack_devise: params[18 + d],
      pack_pays: params[19 + d],
      statut: "en_attente", prolongation_appliquee: false,
      paypal_order_id: null, montant_recu_cad: null,
      created_at: new Date().toISOString(), payee_at: null,
      date_expiration_apres: null,
    };
    factures.set(facture.id, facture);
    return { rows: [facture] };
  }
  if (q.includes("INSERT INTO enseignements_audio_packs")) {
    compteurPack += 1;
    let pack;
    if (q.includes("facture_abonnement_id)") && q.includes("'en_attente_paiement'")) {
      const existant = [...packs.values()].find(
        (x) => x.facture_abonnement_id === params[7],
      );
      if (existant) return { rows: [] };
      pack = {
        id: uuid(2000 + compteurPack), church_id: params[0],
        taille_go: params[1], duree_annees: params[2],
        statut: "en_attente_paiement", origine: "paiement",
        prix_montant: params[3], prix_devise: params[4], pays: params[5],
        montant_fcfa: params[6], facture_abonnement_id: params[7],
        montant_cad: null, paypal_order_id: null, date_expiration: null,
      };
    } else if (q.includes("'actif'")) {
      pack = {
        id: uuid(2000 + compteurPack), church_id: params[0],
        taille_go: params[1], duree_annees: params[2], statut: "actif",
        origine: "paiement", prix_montant: params[3],
        prix_devise: params[4], pays: params[5], montant_fcfa: params[6],
        facture_abonnement_id: params[9], montant_cad: null,
        paypal_order_id: null,
        date_expiration: `${2026 + params[2]}-12-18`,
      };
      activationsPack += 1;
    } else {
      pack = {
        id: uuid(2000 + compteurPack), church_id: params[0],
        taille_go: params[1], statut: "en_attente_paiement",
        origine: "paiement", prix_montant: params[2],
        prix_devise: params[3], pays: params[4], taux_change: params[5],
        total_fige_montant: params[6], total_fige_devise: "CAD",
        montant_fcfa: params[7], montant_cad: params[6],
        taux_date: params[8], taux_source: params[9],
        duree_annees: params[10] ?? 1, facture_abonnement_id: null,
        paypal_order_id: null, date_expiration: null,
        created_at: new Date().toISOString(),
      };
    }
    packs.set(pack.id, pack);
    return { rows: [pack] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("statut = 'annule'")) {
    for (const pack of packs.values()) {
      if (pack.facture_abonnement_id === params[0] && pack.statut === "en_attente_paiement") {
        pack.statut = "annule";
      }
    }
    return { rows: [] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("facture_abonnement_id = $1")) {
    const pack = [...packs.values()].find(
      (x) => x.facture_abonnement_id === params[0] && x.statut === "en_attente_paiement",
    );
    if (!pack) return { rows: [] };
    pack.statut = "actif";
    pack.moyen_paiement = params[1];
    pack.date_expiration = `${2026 + (pack.duree_annees ?? 1)}-12-18`;
    activationsPack += 1;
    return { rows: [{ id: pack.id }] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("paypal_order_id = $2")) {
    packs.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("UPDATE enseignements_audio_packs") && q.includes("statut = 'actif'")) {
    const pack = packs.get(params[0]);
    pack.statut = "actif";
    pack.date_expiration = `${2026 + (pack.duree_annees ?? 1)}-12-18`;
    activationsPack += 1;
    return { rows: [] };
  }
  if (q.includes("FROM enseignements_audio_packs") && q.includes("created_at >=")) {
    const pack = [...packs.values()].filter(
      (x) => x.church_id === params[0] && x.taille_go === params[1] &&
        x.statut === "en_attente_paiement" && !x.facture_abonnement_id &&
        Number(x.prix_montant) === Number(params[2]) &&
        x.prix_devise === params[3] && (x.duree_annees ?? 1) === params[4],
    ).at(-1);
    return { rows: pack ? [pack] : [] };
  }
  if (q.includes("FROM enseignements_audio_packs") && q.includes("paypal_order_id = $1")) {
    const pack = [...packs.values()].find((x) => x.paypal_order_id === params[0]);
    return { rows: pack ? [pack] : [] };
  }
  if (q.includes("FROM enseignements_audio_packs")) {
    const pack = packs.get(params[0]);
    return { rows: pack ? [pack] : [] };
  }
  if (q.includes("INSERT INTO intentions_vault")) {
    intentions.set(params[0], {
      user_id: params[1], enregistrer_carte: params[2],
      carte_id: params[3], paypal_order_id: null,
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
  if (q.includes("clients_paiement") || q.includes("cartes_paiement")) {
    return { rows: [] };
  }
  if (q.includes("UPDATE factures_abonnement SET statut = 'annulee'")) {
    const f = factures.get(params[0]);
    const ok = f && f.statut === "en_attente" &&
      (q.includes("donateur_user_id = $2")
        ? f.donateur_user_id === params[1]
        : f.church_id === params[1] && !f.donateur_user_id);
    if (!ok) return { rows: [] };
    f.statut = "annulee";
    return { rows: [{ id: f.id, numero: f.numero, statut: "annulee" }] };
  }
  if (q.includes("UPDATE factures_abonnement SET paypal_order_id")) {
    factures.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("UPDATE factures_abonnement SET statut = 'payee'")) {
    const f = factures.get(params[0]);
    f.statut = "payee";
    f.moyen_paiement = params[1];
    f.montant_recu_cad = params[2];
    f.prolongation_appliquee = true;
    f.date_expiration_apres = params[3];
    return { rows: [{ id: f.id, numero: f.numero, statut: "payee" }] };
  }
  if (q.includes("FROM factures_abonnement WHERE paypal_order_id")) {
    const f = [...factures.values()].find((x) => x.paypal_order_id === params[0]);
    if (!f) return { rows: [] };
    if (q.includes("donateur_user_id = $2") && f.donateur_user_id !== params[1]) return { rows: [] };
    if (q.includes("church_id = $2") && f.church_id !== params[1]) return { rows: [] };
    return { rows: [f] };
  }
  if (q.includes("FROM factures_abonnement WHERE id")) {
    const f = factures.get(params[0]);
    if (q.includes("church_id = $2") && f?.church_id !== params[1]) return { rows: [] };
    return { rows: f ? [f] : [] };
  }
  if (q.includes("INSERT INTO evenements_paiement")) {
    if (!evenements.has(params[1])) evenements.set(params[1], { statut: "recu" });
    return { rows: [{ statut: evenements.get(params[1]).statut }] };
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

async function fauxFetch(url, init = {}) {
  const u = String(url);
  const reponse = (status, data) => ({
    ok: status >= 200 && status < 300, status, json: async () => data,
  });
  if (u.includes("open.er-api.com")) {
    const base = u.split("/").at(-1);
    const rates = base === "EUR" ? { XOF: 650, CAD: 1.5 } : { CAD: 0.002 };
    return reponse(200, {
      result: "success", rates,
      time_last_update_utc: "Fri, 18 Dec 2026 00:00:01 +0000",
    });
  }
  let corps = {};
  try { corps = init.body ? JSON.parse(init.body) : {}; } catch { corps = {}; }
  if (u.endsWith("/v1/oauth2/token")) {
    return reponse(200, { access_token: "jeton-test", expires_in: 3600 });
  }
  if (u.endsWith("/v2/checkout/orders")) {
    compteurCommande += 1;
    commandesPaypal.push(corps);
    return reponse(201, {
      id: `ORDER-${compteurCommande}`, status: "CREATED",
      links: [{ rel: "approve", href: "https://paypal.example.invalid/approve" }],
    });
  }
  if (u.includes("/capture")) {
    return reponse(201, {
      status: "COMPLETED",
      purchase_units: [{
        payments: { captures: [{
          id: "CAPTURE-1", status: "COMPLETED",
          amount: { value: captureMontant, currency_code: "CAD" },
          seller_receivable_breakdown: {
            net_amount: { value: captureMontant, currency_code: "CAD" },
          },
        }] },
      }],
    });
  }
  if (u.endsWith("/v1/notifications/verify-webhook-signature")) {
    return reponse(200, { verification_status: "SUCCESS" });
  }
  return reponse(404, {});
}

const env = {
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test",
  PAYPAL_MODE: "sandbox",
  PAYPAL_WEBHOOK_ID: "webhook-test",
  JWT_SECRET: process.env.JWT_SECRET,
};
const app = Fastify();
app.addContentTypeParser("application/json", { parseAs: "string" },
  (req, body, done) => {
    req.rawBody = body;
    done(null, body === "" ? {} : JSON.parse(body));
  });
registerAbonnementsRoutes(app, db, { fetchImpl: fauxFetch, env });
registerPaiementsPaypalRoutes(app, db, { fetchImpl: fauxFetch, env });

const jeton = (sub, churchId, role) =>
  `Bearer ${jwt.sign({ sub, churchId, role, v: 0 }, process.env.JWT_SECRET)}`;
const admin = { authorization: jeton("admin", "mere", "admin_eglise") };
const fidele = { authorization: jeton("fidele", "tutelle", "membre") };
const post = (url, headers, payload) =>
  app.inject({ method: "POST", url, headers, payload });
const corps = (r) => JSON.parse(r.body);

// Aperçu abonnement plus pack, aucune facture ni pack créé.
viderCacheTaux();
const apercu = await post("/moi/abonnement/paypal/apercu", admin, {
  duree_annees: 1, pack_taille_go: 10, pack_duree_annees: 3,
  montant_fcfa: 1,
});
const cApercu = corps(apercu);
verifier("aperçu pack 201", apercu.statusCode === 201, apercu.body);
verifier("aperçu lignes et total",
  cApercu.montant_abonnement_fcfa === 150000 &&
  cApercu.montant_pack_fcfa === 54000 &&
  cApercu.montant_fcfa === 204000 &&
  cApercu.pack_taille_go === 10 && cApercu.pack_duree_annees === 3 &&
  cApercu.pack_prix_annuel === 18000 && cApercu.pack_devise === "FCFA" &&
  cApercu.pack_pays === "CI", apercu.body);
verifier("aperçu sans facture ni pack",
  factures.size === 0 && packs.size === 0 && cApercu.facture_id === null);

const incomplet = await post("/moi/abonnement/paypal/apercu", admin, {
  duree_annees: 1, pack_taille_go: 10,
});
verifier("pack incomplet refusé 400", incomplet.statusCode === 400, incomplet.body);

// Promo abonnement seulement, pack après promo.
const apercuPromo = await post("/moi/abonnement/paypal/apercu", admin, {
  duree_annees: 1, code_promo: "PROMO10",
  pack_taille_go: 5, pack_duree_annees: 1,
});
const cPromo = corps(apercuPromo);
verifier("promo seulement abonnement",
  cPromo.montant_abonnement_fcfa === 135000 &&
  cPromo.montant_pack_fcfa === 10000 &&
  cPromo.montant_fcfa === 145000, apercuPromo.body);

// Commande token, facture et pack pending lié, une commande.
const commande = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, pack_taille_go: 10, pack_duree_annees: 3,
  apercu_token: cApercu.apercu_token,
});
const cCommande = corps(commande);
verifier("commande pack 201", commande.statusCode === 201, commande.body);
verifier("commande champs pack",
  cCommande.montant_abonnement_fcfa === 150000 &&
  cCommande.montant_pack_fcfa === 54000 &&
  cCommande.montant_fcfa === 204000, commande.body);
const packLie = [...packs.values()].find(
  (x) => x.facture_abonnement_id === cCommande.facture_id,
);
verifier("pack pending lié créé à la commande",
  packLie?.statut === "en_attente_paiement" && packLie.taille_go === 10 &&
  packLie.duree_annees === 3 && packLie.church_id === "mere");
verifier("une commande PayPal au total",
  commandesPaypal.length === 1 &&
  JSON.stringify(commandesPaypal[0]).includes(cCommande.montant_cad.toFixed(2)),
  JSON.stringify(commandesPaypal[0]));

// Reprise pending, même pack accepté, autre pack refusé.
const repriseOk = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, pack_taille_go: 10, pack_duree_annees: 3,
  facture_id: cCommande.facture_id,
});
verifier("reprise même pack",
  repriseOk.statusCode === 201 &&
  corps(repriseOk).order_id === cCommande.order_id, repriseOk.body);
const repriseKo = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, pack_taille_go: 5, pack_duree_annees: 3,
  facture_id: cCommande.facture_id,
});
verifier("reprise autre pack refusée 409", repriseKo.statusCode === 409, repriseKo.body);
const repriseSansPack = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, facture_id: cCommande.facture_id,
});
verifier("reprise sans pack refusée 409",
  repriseSansPack.statusCode === 409, repriseSansPack.body);

// Capture directe, abonnement et pack une seule fois.
captureMontant = cCommande.montant_cad.toFixed(2);
const capture = await post("/moi/abonnement/paypal/capture", admin, {
  order_id: cCommande.order_id,
});
verifier("capture active", capture.statusCode === 200 &&
  corps(capture).statut === "active", capture.body);
verifier("pack actif expiration durée propre",
  packLie.statut === "actif" && packLie.date_expiration === "2029-12-18");
verifier("prolongation et activation uniques",
  prolongations === 1 && activationsPack === 1);

// Webhook rejoué, aucun double effet.
const webhook = await post("/webhooks/paypal", {
  "paypal-auth-algo": "SHA256withRSA",
  "paypal-cert-url": "https://paypal.example.invalid/cert",
  "paypal-transmission-id": "transmission-test",
  "paypal-transmission-sig": "signature-test",
  "paypal-transmission-time": "2026-12-18T00:00:00Z",
}, {
  id: "EVT-1", event_type: "PAYMENT.CAPTURE.COMPLETED",
  resource: {
    custom_id: cCommande.facture_id,
    supplementary_data: { related_ids: { order_id: cCommande.order_id } },
  },
});
verifier("webhook après capture sans double effet",
  webhook.statusCode === 200 && prolongations === 1 && activationsPack === 1,
  webhook.body);

// Webhook d'abord, même activation unique du pack lié.
const commandeWebhook = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, pack_taille_go: 5, pack_duree_annees: 1,
});
const cWebhook = corps(commandeWebhook);
captureMontant = cWebhook.montant_cad.toFixed(2);
const activationsAvant = activationsPack;
const webhookDabord = await post("/webhooks/paypal", {
  "paypal-auth-algo": "SHA256withRSA",
  "paypal-cert-url": "https://paypal.example.invalid/cert",
  "paypal-transmission-id": "transmission-test-2",
  "paypal-transmission-sig": "signature-test",
  "paypal-transmission-time": "2026-12-18T00:00:00Z",
}, {
  id: "EVT-2", event_type: "CHECKOUT.ORDER.APPROVED",
  resource: { id: cWebhook.order_id, custom_id: cWebhook.facture_id },
});
const packWebhook = [...packs.values()].find(
  (x) => x.facture_abonnement_id === cWebhook.facture_id,
);
verifier("webhook active abonnement et pack lié",
  webhookDabord.statusCode === 200 && packWebhook?.statut === "actif" &&
  activationsPack === activationsAvant + 1, webhookDabord.body);

// Factures admin, champs pack exposés.
const liste = await app.inject({
  method: "GET", url: "/moi/abonnement/factures", headers: admin,
});
const factureListe = corps(liste).items.find((f) => f.id === cCommande.facture_id);
verifier("historique factures champs pack",
  factureListe?.montant_abonnement_fcfa === 150000 &&
  factureListe?.montant_pack_fcfa === 54000 &&
  factureListe?.pack_taille_go === 10, liste.body);

// GET Offrir, catalogue packs mère.
const getOffrir = await app.inject({
  method: "GET", url: "/moi/abonnement/offrir-mere", headers: fidele,
});
const cGetOffrir = corps(getOffrir);
verifier("GET Offrir packs catalogue mère",
  Array.isArray(cGetOffrir.packs) && cGetOffrir.packs.length === 3 &&
  cGetOffrir.packs[1].taille_go === 10 &&
  cGetOffrir.packs[1].prix_montant === 18000 &&
  cGetOffrir.packs[1].prix_devise === "FCFA" &&
  cGetOffrir.packs[1].pays === "CI" &&
  cGetOffrir.packs[1].etat === "configure", getOffrir.body);

// Offrir tutelle avec pack, aperçu puis commande puis capture.
const apercuOffrir = await post(
  "/moi/abonnement/offrir-mere/paypal/apercu", fidele,
  { duree_annees: 1, pack_taille_go: 25, pack_duree_annees: 1 },
);
const cApercuOffrir = corps(apercuOffrir);
verifier("aperçu Offrir pack",
  cApercuOffrir.montant_abonnement_fcfa === 150000 &&
  cApercuOffrir.montant_pack_fcfa === 40000 &&
  cApercuOffrir.montant_fcfa === 190000, apercuOffrir.body);
const commandeOffrir = await post(
  "/moi/abonnement/offrir-mere/paypal/commande", fidele,
  { duree_annees: 1, pack_taille_go: 25, pack_duree_annees: 1,
    apercu_token: cApercuOffrir.apercu_token },
);
const cCommandeOffrir = corps(commandeOffrir);
verifier("commande Offrir reçu champs pack",
  commandeOffrir.statusCode === 201 &&
  cCommandeOffrir.recus_donateur === undefined &&
  cCommandeOffrir.recu_donateur?.montant_pack_fcfa === 40000 &&
  cCommandeOffrir.recu_donateur?.pack_taille_go === 25,
  commandeOffrir.body);
captureMontant = cCommandeOffrir.montant_cad.toFixed(2);
const captureOffrir = await post(
  "/moi/abonnement/offrir-mere/paypal/capture", fidele,
  { order_id: cCommandeOffrir.order_id },
);
const packOffrir = [...packs.values()].find(
  (x) => x.facture_abonnement_id === cCommandeOffrir.facture_id,
);
verifier("capture Offrir pack actif reçu complet",
  captureOffrir.statusCode === 200 && packOffrir?.statut === "actif" &&
  corps(captureOffrir).recu_donateur?.montant_fcfa === 190000 &&
  corps(captureOffrir).recu_donateur?.montant_abonnement_fcfa === 150000,
  captureOffrir.body);

// Annulation facture pending, pack lié annulé.
const commandeAnnul = await post("/moi/abonnement/paypal/commande", admin, {
  duree_annees: 1, pack_taille_go: 5, pack_duree_annees: 1,
});
const cAnnul = corps(commandeAnnul);
const packAnnul = [...packs.values()].find(
  (x) => x.facture_abonnement_id === cAnnul.facture_id,
);
const annulation = await post("/moi/abonnement/paypal/annuler", admin, {
  facture_id: cAnnul.facture_id,
});
verifier("annulation facture annule pack pending",
  annulation.statusCode === 200 && packAnnul.statut === "annule",
  annulation.body);

// Offrir sans PayPal, facture et pack pending liés.
const offrirDirect = await post("/moi/abonnement/offrir-mere", fidele, {
  duree_annees: 3, pack_taille_go: 5, pack_duree_annees: 10,
});
const cOffrirDirect = corps(offrirDirect);
verifier("Offrir direct pack durée indépendante",
  offrirDirect.statusCode === 201 &&
  cOffrirDirect.montant_pack_fcfa === 100000 &&
  cOffrirDirect.pack_duree_annees === 10 &&
  cOffrirDirect.recu_donateur?.montant_pack_fcfa === 100000,
  offrirDirect.body);

// Devise grille non FCFA, ligne pack convertie serveur figée.
eglises.get("mere").pays = "FR";
eglises.get("mere").devise = "EUR";
grille = new Map([["FR|EUR|5", 30]]);
viderCacheTaux();
const apercuEur = await post("/moi/abonnement/paypal/apercu", admin, {
  duree_annees: 1, pack_taille_go: 5, pack_duree_annees: 3,
});
const cEur = corps(apercuEur);
verifier("pack EUR converti FCFA serveur",
  cEur.pack_prix_annuel === 30 && cEur.pack_devise === "EUR" &&
  cEur.pack_pays === "FR" && cEur.montant_pack_fcfa === 58500 &&
  cEur.montant_fcfa === 208500, apercuEur.body);
eglises.get("mere").pays = "CI";
eglises.get("mere").devise = "FCFA";
grille = new Map([
  ["CI|FCFA|5", 10000], ["CI|FCFA|10", 18000], ["CI|FCFA|25", 40000],
]);
viderCacheTaux();

// Pack autonome, durée fournie respectée, défaut un an.
const apercuPack3 = await post("/enseignements-audio/packs/paypal/apercu",
  admin, { taille_go: 5, duree_annees: 3 });
const cPack3 = corps(apercuPack3);
verifier("pack autonome durée 3 total triple",
  apercuPack3.statusCode === 201 && cPack3.duree_annees === 3 &&
  cPack3.montant_fcfa === 30000, apercuPack3.body);
const commandePack3 = await post("/enseignements-audio/packs/paypal/commande",
  admin, { taille_go: 5, duree_annees: 3, pack_id: cPack3.pack_id });
const cCommandePack3 = corps(commandePack3);
captureMontant = cCommandePack3.montant_cad.toFixed(2);
const capturePack3 = await post("/enseignements-audio/packs/paypal/capture",
  admin, { order_id: cCommandePack3.order_id });
verifier("pack autonome expiration 3 ans",
  capturePack3.statusCode === 200 &&
  corps(capturePack3).date_expiration === "2029-12-18", capturePack3.body);
const apercuPackDefaut = await post("/enseignements-audio/packs/paypal/apercu",
  admin, { taille_go: 10 });
verifier("pack autonome défaut un an",
  corps(apercuPackDefaut).duree_annees === 1 &&
  corps(apercuPackDefaut).montant_fcfa === 18000, apercuPackDefaut.body);

await app.close();
console.log(echecs === 0 ? "TOUT PASSE" : `${echecs} ECHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
