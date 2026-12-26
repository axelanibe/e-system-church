// Audit Offrir, mock fetch seulement, aucun paiement réel.
// Fidèle mère vers sa propre église, fidèle et admin tutelle
// vers la racine, prix serveur, reçu, historique, notifications.
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-offrir-audit-1234567890";
const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], {
  cwd: SERVEUR,
  stdio: "inherit",
});
if (build.status !== 0) process.exit(1);

const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
const { registerAbonnementsRoutes } = await import(
  "./dist/routes/abonnements.js"
);
const { registerPaiementsPaypalRoutes } = await import(
  "./dist/routes/paiements_paypal.js"
);
const { registerFideleRoutes } = await import("./dist/routes/fidele.js");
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
  [
    "eglise-mere",
    {
      id: "eglise-mere",
      name: "Église Mère",
      code: "ESC-0001",
      pays: "CI",
      devise: "FCFA",
      parent_church_id: null,
    },
  ],
  [
    "eglise-tutelle",
    {
      id: "eglise-tutelle",
      name: "Temple Tutelle",
      code: "ESC-0002",
      pays: "CI",
      devise: "FCFA",
      parent_church_id: "eglise-mere",
    },
  ],
]);
const roles = new Map([
  ["user-mere|eglise-mere", "membre"],
  ["user-tutelle|eglise-tutelle", "membre"],
  ["admin-tutelle|eglise-tutelle", "admin_eglise"],
  ["admin-mere|eglise-mere", "admin_eglise"],
  ["user-autre|eglise-tutelle", "membre"],
]);
const noms = new Map([
  ["user-mere", "Fidèle Mère"],
  ["user-tutelle", "Fidèle Tutelle"],
  ["admin-tutelle", "Admin Tutelle"],
  ["admin-mere", "Admin Mère"],
]);
const factures = new Map();
const intentions = new Map();
const notifications = [];
let compteurFacture = 0;
let compteurCommande = 0;
let prolongations = 0;

function racine(churchId) {
  let eglise = eglises.get(churchId);
  while (eglise?.parent_church_id) eglise = eglises.get(eglise.parent_church_id);
  return eglise;
}

let compteurReference = 0;
async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ").trim();
  if (q.includes("compteurs_references")) { compteurReference += 1; return { rows: [{ dernier: compteurReference }] }; }
  if (q.includes("substr(numero")) return { rows: [{ n: 0 }] };
  if (/^(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE)/.test(q)) {
    return { rows: [] };
  }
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
  if (q.includes("SELECT full_name FROM users")) {
    return { rows: [{ full_name: noms.get(params[0]) ?? null }] };
  }
  if (q.includes("FROM churches WHERE id = ANY")) {
    return { rows: params[0].map((id) => eglises.get(id)).filter(Boolean) };
  }
  if (q.includes("FROM churches WHERE id = $1")) {
    const eglise = eglises.get(params[0]);
    return { rows: eglise ? [eglise] : [] };
  }
  if (q.includes("FROM abonnements WHERE church_id")) {
    return { rows: [{ statut: "actif", date_expiration: "2027-01-01" }] };
  }
  if (q.includes("WHERE f.donateur_user_id = $1")) {
    return {
      rows: [...factures.values()]
        .filter((f) => f.donateur_user_id === params[0])
        .map((f) => ({
          ...f,
          eglise_cible_nom: eglises.get(f.church_id)?.name,
          eglise_cible_code: eglises.get(f.church_id)?.code,
          eglise_mere_nom: eglises.get(f.church_id)?.name,
          eglise_mere_code: eglises.get(f.church_id)?.code,
          eglise_donatrice_nom: eglises.get(f.eglise_donatrice_id)?.name,
          eglise_donatrice_code: eglises.get(f.eglise_donatrice_id)?.code,
        })),
    };
  }
  if (q.includes("WHERE f.church_id = $1 OR f.donateur_user_id = $2")) {
    return {
      rows: [...factures.values()].filter(
        (f) => f.church_id === params[0] || f.donateur_user_id === params[1],
      ),
    };
  }
  if (q.includes("FROM factures_abonnement") && q.includes("created_at >=")) {
    const recente = [...factures.values()].find(
      (f) =>
        f.church_id === params[0] &&
        f.duree_annees === params[1] &&
        f.montant_fcfa === params[2] &&
        f.statut === "en_attente" &&
        (f.code_promo ?? null) === params[3] &&
        (f.donateur_user_id ?? null) === params[4] &&
        (f.eglise_donatrice_id ?? null) === params[5],
    );
    return { rows: recente ? [recente] : [] };
  }
  if (q.includes("INSERT INTO factures_abonnement")) {
    compteurFacture += 1;
    const avecPromo = q.includes("code_promo");
    const facture = {
      id: `00000000-0000-4000-8000-${String(compteurFacture).padStart(12, "0")}`,
      church_id: params[0],
      numero: params[1],
      montant_fcfa: params[2],
      duree_annees: params[3],
      code_promo: avecPromo ? params[4] : null,
      devise: "CAD",
      montant_devise: avecPromo ? params[5] : params[4],
      taux_change: avecPromo ? params[6] : params[5],
      taux_date: avecPromo ? params[7] : params[6],
      taux_source: avecPromo ? params[8] : params[7],
      moyen_paiement: avecPromo ? "paypal" : null,
      donateur_user_id: avecPromo ? params[9] : params[8],
      donateur_nom: avecPromo ? params[10] : params[9],
      eglise_donatrice_id: avecPromo ? params[11] : params[10],
      statut: "en_attente",
      prolongation_appliquee: false,
      paypal_order_id: null,
      created_at: new Date().toISOString(),
      payee_at: null,
      date_expiration_apres: null,
      montant_recu_cad: null,
    };
    factures.set(facture.id, facture);
    return { rows: [facture] };
  }
  if (q.includes("UPDATE factures_abonnement SET statut = 'annulee'")) {
    const facture = factures.get(params[0]);
    const ok = facture && facture.statut === "en_attente" &&
      (q.includes("donateur_user_id = $2")
        ? facture.donateur_user_id === params[1]
        : facture.church_id === params[1] && !facture.donateur_user_id);
    if (!ok) return { rows: [] };
    facture.statut = "annulee";
    return { rows: [{ id: facture.id, numero: facture.numero, statut: "annulee" }] };
  }
  if (q.includes("UPDATE factures_abonnement SET paypal_order_id")) {
    factures.get(params[0]).paypal_order_id = params[1];
    return { rows: [] };
  }
  if (q.includes("FROM factures_abonnement WHERE paypal_order_id")) {
    const facture = [...factures.values()].find(
      (f) => f.paypal_order_id === params[0],
    );
    if (!facture) return { rows: [] };
    if (q.includes("donateur_user_id = $2") && facture.donateur_user_id !== params[1]) {
      return { rows: [] };
    }
    if (q.includes("church_id = $2") && facture.church_id !== params[1]) {
      return { rows: [] };
    }
    return { rows: [facture] };
  }
  if (q.includes("FROM factures_abonnement WHERE id = $1 AND church_id")) {
    const facture = factures.get(params[0]);
    return { rows: facture?.church_id === params[1] ? [facture] : [] };
  }
  if (q.includes("FROM factures_abonnement WHERE id = $1")) {
    const facture = factures.get(params[0]);
    return { rows: facture ? [facture] : [] };
  }
  if (q.includes("INSERT INTO intentions_vault")) {
    intentions.set(params[0], {
      facture_abonnement_id: params[0],
      user_id: params[1],
      enregistrer_carte: params[2],
      carte_id: params[3],
      paypal_order_id: null,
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
  if (q.includes("SELECT reference_client FROM clients_paiement")) {
    return { rows: [] };
  }
  if (q.includes("FROM cartes_paiement")) return { rows: [] };
  if (q.includes("INSERT INTO abonnements")) {
    prolongations += 1;
    return { rows: [{ date_expiration: "2027-12-16" }] };
  }
  if (q.includes("UPDATE factures_abonnement SET statut = 'payee'")) {
    const facture = factures.get(params[0]);
    facture.statut = "payee";
    facture.moyen_paiement = params[1];
    facture.montant_recu_cad = params[2];
    facture.prolongation_appliquee = true;
    facture.date_expiration_apres = params[3];
    facture.payee_at = new Date().toISOString();
    return {
      rows: [
        {
          id: facture.id,
          numero: facture.numero,
          statut: "payee",
          moyen_paiement: params[1],
          montant_recu_cad: params[2],
          prolongation_appliquee: true,
          date_expiration_apres: params[3],
        },
      ],
    };
  }
  if (q.includes("INSERT INTO notifications") && q.includes("FROM church_users")) {
    for (const [cle, role] of roles) {
      const [userId, churchId] = cle.split("|");
      if (churchId === params[0] && role === "admin_eglise") {
        notifications.push({
          id: `notif-${notifications.length + 1}`,
          church_id: params[0],
          user_id: userId,
          titre: "Offrir l’abonnement",
          message: params[1],
          statut: "en_attente",
          type: "offrir_abonnement",
          reference_id: params[2],
          envoyer_le: null,
          created_at: new Date().toISOString(),
          lue_at: null,
        });
      }
    }
    return { rows: [] };
  }
  if (q.includes("INSERT INTO notifications")) {
    notifications.push({
      id: `notif-${notifications.length + 1}`,
      church_id: params[0],
      user_id: params[1],
      titre: "Offrir l’abonnement",
      message: params[2],
      statut: "en_attente",
      type: "offrir_abonnement",
      reference_id: params[3],
      envoyer_le: null,
      created_at: new Date().toISOString(),
      lue_at: null,
    });
    return { rows: [] };
  }
  if (q.includes("FROM notifications") && q.includes("user_id = $2")) {
    return {
      rows: notifications.filter(
        (n) => n.church_id === params[0] && n.user_id === params[1],
      ),
    };
  }
  return { rows: [] };
}

const fausseDb = {
  query: fausseRequete,
  connect: async () => ({ query: fausseRequete, release: () => undefined }),
};

async function fauxFetch(url, init = {}) {
  const u = String(url);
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
  if (u.endsWith("/v1/oauth2/token")) {
    return reponse(200, { access_token: "jeton-test", expires_in: 3600 });
  }
  if (u.endsWith("/v2/checkout/orders") && init.method === "POST") {
    compteurCommande += 1;
    return reponse(201, {
      id: `ORDER-${compteurCommande}`,
      status: "CREATED",
      links: [{ rel: "approve", href: "https://paypal.example.invalid/a" }],
    });
  }
  if (u.includes("/capture") && init.method === "POST") {
    const orderId = u.match(/orders\/([^/]+)\/capture/)?.[1];
    const facture = [...factures.values()].find(
      (f) => f.paypal_order_id === orderId,
    );
    return reponse(201, {
      status: "COMPLETED",
      purchase_units: [
        {
          payments: {
            captures: [
              {
                id: `CAPTURE-${orderId}`,
                status: "COMPLETED",
                amount: {
                  value: Number(facture.montant_devise).toFixed(2),
                  currency_code: "CAD",
                },
                seller_receivable_breakdown: {
                  net_amount: {
                    value: Number(facture.montant_devise).toFixed(2),
                    currency_code: "CAD",
                  },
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

const env = {
  PAYPAL_CLIENT_ID: "client-test",
  PAYPAL_CLIENT_SECRET: "secret-test",
  PAYPAL_MODE: "sandbox",
};
const app = Fastify();
registerAbonnementsRoutes(app, fausseDb, { fetchImpl: fauxFetch, env });
registerPaiementsPaypalRoutes(app, fausseDb, { fetchImpl: fauxFetch, env });
registerFideleRoutes(app, fausseDb);
viderCacheTaux();

function auth(userId, churchId) {
  return {
    authorization: `Bearer ${jwt.sign(
      { sub: userId, churchId, role: roles.get(`${userId}|${churchId}`), v: 0 },
      process.env.JWT_SECRET,
    )}`,
  };
}

async function offrir(userId, churchId, duree = 1) {
  const apercu = await app.inject({
    method: "POST",
    url: "/moi/abonnement/offrir-mere/paypal/apercu",
    headers: auth(userId, churchId),
    payload: { duree_annees: duree, montant_cad: 1, taux_change: 99 },
  });
  const corpsApercu = JSON.parse(apercu.body);
  const facturesApresApercu = factures.size;
  const commande = await app.inject({
    method: "POST",
    url: "/moi/abonnement/offrir-mere/paypal/commande",
    headers: auth(userId, churchId),
    payload: {
      duree_annees: duree,
      apercu_token: corpsApercu.apercu_token,
      montant_devise: 1,
      taux_change: 99,
    },
  });
  const corpsCommande = JSON.parse(commande.body);
  const capture = await app.inject({
    method: "POST",
    url: "/moi/abonnement/offrir-mere/paypal/capture",
    headers: auth(userId, churchId),
    payload: { order_id: corpsCommande.order_id },
  });
  return { apercu, corpsApercu, facturesApresApercu, commande, corpsCommande, capture };
}

const getMere = await app.inject({
  method: "GET",
  url: "/moi/abonnement/offrir-mere",
  headers: auth("user-mere", "eglise-mere"),
});
const corpsGetMere = JSON.parse(getMere.body);
verifier(
  "fidèle mère, propre église, FCFA CAD serveur",
  getMere.statusCode === 200 &&
    corpsGetMere.est_mere === true &&
    corpsGetMere.eglise_cible_nom === "Église Mère" &&
    corpsGetMere.offres.some((o) => o.plan_code === 'base' && o.duree_annees === 1 && o.montant_fcfa === 150000 && o.montant_cad === 342.45) &&
    corpsGetMere.plans.some((plan) => plan.code === 'gratuit' && plan.membres_max === 50),
  getMere.body,
);

const mere = await offrir("user-mere", "eglise-mere");
const recuMere = JSON.parse(mere.capture.body).recu_donateur;
verifier(
  "fidèle mère paie sa propre église, reçu complet",
  mere.apercu.statusCode === 201 &&
    mere.corpsApercu.facture_id === null &&
    Boolean(mere.corpsApercu.apercu_token) &&
    mere.facturesApresApercu === 0 &&
    mere.commande.statusCode === 201 &&
    mere.capture.statusCode === 200 &&
    recuMere.church_id === "eglise-mere" &&
    recuMere.eglise_donatrice_id === "eglise-mere" &&
    recuMere.montant_fcfa === 150000 &&
    recuMere.montant_cad === 342.45 &&
    recuMere.statut === "payee" &&
    recuMere.date_expiration_apres === "2027-12-16",
  mere.capture.body,
);

const getTutelle = await app.inject({
  method: "GET",
  url: "/moi/abonnement/offrir-mere",
  headers: auth("user-tutelle", "eglise-tutelle"),
});
const corpsGetTutelle = JSON.parse(getTutelle.body);
verifier(
  "fidèle tutelle, cible racine",
  corpsGetTutelle.est_annexe === true &&
    corpsGetTutelle.eglise_cible_nom === "Église Mère",
  getTutelle.body,
);
const tutelle = await offrir("user-tutelle", "eglise-tutelle", 3);
const recuTutelle = JSON.parse(tutelle.capture.body).recu_donateur;
verifier(
  "fidèle tutelle paie la racine, prix client ignoré",
  recuTutelle.church_id === "eglise-mere" &&
    recuTutelle.eglise_donatrice_id === "eglise-tutelle" &&
    recuTutelle.montant_fcfa === 405000 &&
    recuTutelle.montant_cad === 924.61,
  tutelle.capture.body,
);

const adminTutelle = await offrir("admin-tutelle", "eglise-tutelle", 10);
const recuAdmin = JSON.parse(adminTutelle.capture.body).recu_donateur;
verifier(
  "admin tutelle offre à la racine",
  adminTutelle.capture.statusCode === 200 &&
    recuAdmin.church_id === "eglise-mere" &&
    recuAdmin.eglise_donatrice_id === "eglise-tutelle" &&
    recuAdmin.montant_fcfa === 1200000 &&
    recuAdmin.montant_cad === 2739.6,
  adminTutelle.capture.body,
);
verifier("trois prolongations", prolongations === 3, String(prolongations));

const historique = await app.inject({
  method: "GET",
  url: "/moi/abonnement/offrir-mere",
  headers: auth("admin-tutelle", "eglise-tutelle"),
});
const corpsHistorique = JSON.parse(historique.body);
verifier(
  "historique donateur complet",
  corpsHistorique.historique.length === 1 &&
    corpsHistorique.historique[0].numero === recuAdmin.numero &&
    corpsHistorique.historique[0].montant_cad === 2739.6 &&
    corpsHistorique.historique[0].eglise_cible_nom === "Église Mère",
  historique.body,
);

const facturesAdmin = await app.inject({
  method: "GET",
  url: "/moi/abonnement/factures",
  headers: auth("admin-tutelle", "eglise-tutelle"),
});
verifier(
  "factures admin tutelle, reçu donateur inclus",
  JSON.parse(facturesAdmin.body).items.some((f) => f.id === recuAdmin.id),
  facturesAdmin.body,
);

verifier(
  "notifications donateurs et admins cible",
  notifications.some(
    (n) => n.user_id === "user-mere" && n.church_id === "eglise-mere",
  ) &&
    notifications.some(
      (n) => n.user_id === "user-tutelle" && n.church_id === "eglise-tutelle",
    ) &&
    notifications.some(
      (n) => n.user_id === "admin-tutelle" && n.church_id === "eglise-tutelle",
    ) &&
    notifications.filter((n) => n.user_id === "admin-mere").length === 3 &&
    notifications.every((n) => n.message.includes("FCFA")),
  JSON.stringify(notifications),
);

const notifsAdmin = await app.inject({
  method: "GET",
  url: "/moi/notifications",
  headers: auth("admin-tutelle", "eglise-tutelle"),
});
verifier(
  "notification admin tutelle lisible",
  notifsAdmin.statusCode === 200 &&
    JSON.parse(notifsAdmin.body).notifications.some(
      (n) => n.type === "offrir_abonnement",
    ),
  notifsAdmin.body,
);

// Demande en attente annulable par le donateur seul.
const apercuAnnul = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/apercu",
  headers: auth("user-mere", "eglise-mere"),
  payload: { duree_annees: 1 },
});
const commandeAnnul = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/commande",
  headers: auth("user-mere", "eglise-mere"),
  payload: {
    duree_annees: 1,
    apercu_token: JSON.parse(apercuAnnul.body).apercu_token,
  },
});
const factureAnnul = JSON.parse(commandeAnnul.body).facture_id;
const annulAutre = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/annuler",
  headers: auth("user-tutelle", "eglise-tutelle"),
  payload: { facture_id: factureAnnul },
});
const annul = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/annuler",
  headers: auth("user-mere", "eglise-mere"),
  payload: { facture_id: factureAnnul },
});
verifier(
  "demande en attente annulée par donateur seul",
  commandeAnnul.statusCode === 201 &&
    annulAutre.statusCode === 404 &&
    annul.statusCode === 200 &&
    JSON.parse(annul.body).statut === "annulee" &&
    factures.get(factureAnnul).statut === "annulee",
  annul.body,
);
const captureAnnulee = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/capture",
  headers: auth("user-mere", "eglise-mere"),
  payload: { order_id: JSON.parse(commandeAnnul.body).order_id },
});
verifier(
  "capture demande annulée refusée, aucune prolongation",
  captureAnnulee.statusCode === 409 && prolongations === 3,
  captureAnnulee.body,
);

const autreCapture = await app.inject({
  method: "POST",
  url: "/moi/abonnement/offrir-mere/paypal/capture",
  headers: auth("user-autre", "eglise-tutelle"),
  payload: { order_id: adminTutelle.corpsCommande.order_id },
});
verifier("capture autre donateur refusée", autreCapture.statusCode === 404);

await app.close();
console.log(echecs === 0 ? "TOUT PASSE" : `${echecs} ECHEC(S)`);
process.exit(echecs === 0 ? 0 : 1);
