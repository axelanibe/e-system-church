// Test plateforme smart, mocks seulement, aucune base réelle.
// Promo NOËL normalisé NOEL, erreurs par champ, chiffres par période.
// Usage, depuis server/ : node test-plateforme-smart.mjs
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

process.env.JWT_SECRET = "secret-test-plateforme-smart-0123456789";
const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], {
  cwd: SERVEUR,
  stdio: "inherit",
});
if (build.status !== 0) process.exit(1);

const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
const { registerPlateformeRoutes, analyserPeriodeChiffres } = await import(
  "./dist/routes/plateforme.js"
);
const {
  normaliserCodePromo,
  registerAbonnementsRoutes,
  validerCodePromoAbonnement,
} = await import("./dist/routes/abonnements.js");

let echecs = 0;
function verifier(nom, condition, detail = "") {
  if (condition) console.log(`  OK ${nom}`);
  else {
    echecs += 1;
    console.log(`  ECHEC ${nom} ${detail}`);
  }
}

const jour = (decalage) => {
  const d = new Date(Date.now() + decalage * 24 * 3600 * 1000);
  return d.toISOString().slice(0, 10);
};
const instant = (decalage, heure = 12) =>
  `${jour(decalage)}T${String(heure).padStart(2, "0")}:00:00.000Z`;
const dateFuture = jour(365);

// État mock : codes promo et factures.
const codesPromo = [];
const factures = [
  { statut: "payee", montant_fcfa: 100000, payee_at: instant(-5), created_at: instant(-6) },
  { statut: "payee", montant_fcfa: 50000, payee_at: instant(-1, 23), created_at: instant(-2) },
  { statut: "payee", montant_fcfa: 70000, payee_at: instant(0), created_at: instant(0) },
  { statut: "en_attente", montant_fcfa: 999000, payee_at: null, created_at: instant(-3) },
  { statut: "payee", montant_fcfa: 30000, payee_at: null, created_at: instant(-4) },
  { statut: "payee", montant_fcfa: 11000, payee_at: instant(-400), created_at: instant(-400) },
];
let derniereRequeteChiffres = null;

function dansPeriode(facture, debutIso, finExclusiveIso) {
  const moment = facture.payee_at ?? facture.created_at;
  if (debutIso && moment < debutIso) return false;
  if (finExclusiveIso && moment >= finExclusiveIso) return false;
  return true;
}

async function fausseRequete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ").trim();
  if (/^(BEGIN|COMMIT|ROLLBACK)/.test(q)) return { rows: [] };
  if (q.includes("pg_advisory_xact_lock")) return { rows: [] };
  if (q.includes("FROM audit_logs")) return { rows: [] };
  if (q.includes("INSERT INTO audit_logs")) return { rows: [] };
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.startsWith("SELECT role FROM church_users")) {
    return { rows: [{ role: params[0] === "admin" ? "admin_eglise" : "super_admin" }] };
  }
  if (q.includes("to_regclass")) return { rows: [{ existe: false }] };
  if (q.includes("revenus_periode_fcfa")) {
    derniereRequeteChiffres = { q, params: [...params] };
    const [debutIso = null, finExclusiveIso = null] =
      params.length > 0 ? params : [new Date(Date.now() - 365 * 24 * 3600 * 1000).toISOString(), null];
    const periode = factures.filter((f) => dansPeriode(f, debutIso, finExclusiveIso));
    const payees = periode.filter((f) => f.statut === "payee");
    const defaut = factures.filter(
      (f) => f.statut === "payee"
        && dansPeriode(f, new Date(Date.now() - 365 * 24 * 3600 * 1000).toISOString(), null),
    );
    return {
      rows: [{
        eglises_meres: 1, branches: 0, eglises_total: 1, membres_actifs: 10,
        nombre_contributions: 0, total_contributions_fcfa: 0, depenses_fcfa: 0,
        eglises_clientes: 1, essais_en_cours: 0, abonnements_actifs: 1,
        revenus_12_mois_fcfa: defaut.reduce((t, f) => t + f.montant_fcfa, 0),
        revenus_periode_fcfa: payees.reduce((t, f) => t + f.montant_fcfa, 0),
        factures_periode: payees.length,
        factures_payees_periode: payees.length,
        factures_total_periode: periode.length,
        assistance_ouvertes: 0, expirations_proches: 0,
      }],
    };
  }
  if (q.startsWith("SELECT 1 FROM codes_promo")) {
    const trouve = codesPromo.some((c) => normaliserCodePromo(c.code) === params[0]);
    return { rows: trouve ? [{ "?column?": 1 }] : [] };
  }
  if (q.startsWith("INSERT INTO codes_promo_historique")) return { rows: [], rowCount: 1 };
  if (q.includes("FROM codes_promo_historique")) return { rows: [] };
  if (q.includes("FROM codes_promo_utilisations")) return { rows: [{ total: 0 }] };
  if (q.includes("WITH RECURSIVE ancetres")) return { rows: [{ id: params[0], name: "Église", code: "ESC-1" }] };
  if (q.startsWith("INSERT INTO codes_promo")) {
    if (codesPromo.some((c) => c.code === params[0])) {
      const erreur = new Error("doublon");
      erreur.code = "23505";
      throw erreur;
    }
    const ligne = {
      id: `promo-${codesPromo.length + 1}`, code: params[0],
      type_reduction: params[1], valeur: params[2], date_debut: params[3],
      date_fin: params[4], debut_at: params[5], fin_at: params[6],
      actif: true, archive_at: null, utilisations: 0,
      utilisations_max: params[7], plans_cibles: params[8],
      cible_eglises: params[9], eglises_cibles: params[10],
      utilisations_max_par_eglise: params[11],
      repetition_annuelle: params[12], notification_active: params[13],
      notification_avant_jours: params[14], created_at: new Date().toISOString(),
    };
    codesPromo.push(ligne);
    return { rows: [ligne] };
  }
  if (q.includes("FROM codes_promo ORDER BY")) return { rows: [...codesPromo] };
  if (q.includes("FROM codes_promo")) {
    const trouve = codesPromo.find(
      (c) => normaliserCodePromo(c.code) === params[0] && c.actif,
    );
    return { rows: trouve ? [trouve] : [] };
  }
  throw new Error(`Requête mock non prévue : ${q.slice(0, 120)}`);
}

const db = {
  query: fausseRequete,
  connect: async () => ({ query: fausseRequete, release: () => {} }),
};
const app = Fastify();
registerPlateformeRoutes(app, db);
registerAbonnementsRoutes(app, db);
await app.ready();

const jetonSuper = jwt.sign(
  { sub: "super", churchId: "eglise-1", role: "super_admin", v: 0 },
  process.env.JWT_SECRET,
);
const jetonAdmin = jwt.sign(
  { sub: "admin", churchId: "eglise-1", role: "admin_eglise", v: 0 },
  process.env.JWT_SECRET,
);
async function appel(methode, url, jeton, corps) {
  const r = await app.inject({
    method: methode, url,
    headers: { authorization: `Bearer ${jeton}` },
    payload: corps,
  });
  return { statut: r.statusCode, corps: JSON.parse(r.body || "{}") };
}

// Normalisation unitaire.
verifier("NOËL devient NOEL", normaliserCodePromo("NOËL") === "NOEL");
verifier("Noël devient NOEL", normaliserCodePromo(" Noël ") === "NOEL");
verifier("Œuvre devient OEUVRE", normaliserCodePromo("Œuvre") === "OEUVRE");

// Création accentuée, stockée normalisée.
let r = await appel("POST", "/plateforme/codes-promo", jetonSuper, {
  code: "NOËL", type_reduction: "pourcentage", valeur: 20,
  date_fin: dateFuture, utilisations_max: 100,
});
verifier("création NOËL acceptée", r.statut === 201, JSON.stringify(r));
verifier("code rendu NOEL", r.corps.code === "NOEL", JSON.stringify(r.corps));
verifier("code stocké NOEL", codesPromo[0]?.code === "NOEL");

// Doublons, toutes formes du même code.
for (const forme of ["NOEL", "noël", "Noel"]) {
  r = await appel("POST", "/plateforme/codes-promo", jetonSuper, {
    code: forme, type_reduction: "pourcentage", valeur: 10, date_fin: dateFuture,
  });
  verifier(
    `doublon ${forme} refusé champ code`,
    r.statut === 409 && r.corps.champ === "code" && r.corps.erreurs?.code,
    JSON.stringify(r),
  );
}

// Erreurs précises par champ.
const casErreurs = [
  ["code", { code: "!!", type_reduction: "pourcentage", valeur: 10, date_fin: dateFuture }],
  ["code", { code: "AB", type_reduction: "pourcentage", valeur: 10, date_fin: dateFuture }],
  ["valeur", { code: "VALEUR150", type_reduction: "pourcentage", valeur: 150, date_fin: dateFuture }],
  ["valeur", { code: "VALEUR0", type_reduction: "montant", valeur: 0, date_fin: dateFuture }],
  ["date_fin", { code: "DATEPAST", type_reduction: "montant", valeur: 1000, date_fin: "2020-01-01" }],
  ["date_fin", { code: "DATEFAUSSE", type_reduction: "montant", valeur: 1000, date_fin: "2027-02-30" }],
  ["date_fin", { code: "DATESANS", type_reduction: "montant", valeur: 1000 }],
  ["utilisations_max", { code: "UTIL0", type_reduction: "montant", valeur: 1000, date_fin: dateFuture, utilisations_max: 0 }],
  ["utilisations_max", { code: "UTILFRAC", type_reduction: "montant", valeur: 1000, date_fin: dateFuture, utilisations_max: 1.5 }],
];
for (const [champ, corps] of casErreurs) {
  r = await appel("POST", "/plateforme/codes-promo", jetonSuper, corps);
  verifier(
    `erreur précise champ ${champ} (${corps.code})`,
    r.statut === 400 && r.corps.champ === champ
      && typeof r.corps.erreurs?.[champ] === "string"
      && r.corps.message === r.corps.erreurs[champ],
    JSON.stringify(r),
  );
}
r = await appel("POST", "/plateforme/codes-promo", jetonSuper, {
  code: "!!", type_reduction: "pourcentage", valeur: 150,
  date_fin: "2020-01-01", utilisations_max: 0,
});
verifier(
  "erreurs multiples toutes rendues",
  r.statut === 400 && ["code", "valeur", "date_fin", "utilisations_max"]
    .every((c) => typeof r.corps.erreurs?.[c] === "string"),
  JSON.stringify(r.corps),
);

// Validation et paiement : forme accentuée acceptée, code NOEL rendu.
const promo = await validerCodePromoAbonnement(db, "noël", 1, "base");
verifier(
  "validation noël, réduction appliquée",
  promo?.code === "NOEL" && promo.total_avant === 200000 && promo.total_apres === 160000,
  JSON.stringify(promo),
);
r = await appel("POST", "/moi/abonnement/code-promo", jetonAdmin, {
  code: "NOËL", duree_annees: 1, plan_code: "base",
});
verifier(
  "endpoint validation NOËL",
  r.statut === 200 && r.corps.valide === true && r.corps.code === "NOEL",
  JSON.stringify(r),
);
// Ancienne ligne accentuée en base, retrouvée sans accent.
codesPromo.push({
  id: "promo-ancien", code: "PÂQUES", type_reduction: "montant", valeur: 5000,
  date_debut: null, date_fin: dateFuture, debut_at: null, fin_at: null, actif: true, archive_at: null, plans_cibles: [], cible_eglises: 'toutes', eglises_cibles: [], utilisations: 0, utilisations_max: null, utilisations_max_par_eglise: null, repetition_annuelle: false, notification_active: false, notification_avant_jours: 0,
});
const ancienne = await validerCodePromoAbonnement(db, "paques", 1, "base");
verifier("ancienne ligne PÂQUES retrouvée", ancienne?.code === "PAQUES", JSON.stringify(ancienne));
r = await appel("POST", "/plateforme/codes-promo", jetonSuper, {
  code: "PAQUES", type_reduction: "montant", valeur: 1000, date_fin: dateFuture,
});
verifier("doublon contre ancienne ligne accentuée", r.statut === 409, JSON.stringify(r));

// Chiffres, défaut 12 mois inchangé.
r = await appel("GET", "/plateforme/chiffres", jetonSuper);
verifier(
  "chiffres défaut 12 mois",
  r.statut === 200 && r.corps.chiffres.revenus_12_mois_fcfa === 250000
    && r.corps.chiffres.revenus_periode_fcfa === 250000
    && r.corps.chiffres.factures_periode === 4
    && r.corps.chiffres.periode_debut === null,
  JSON.stringify(r.corps),
);
verifier(
  "SQL défaut sans paramètre, interval 365 jours",
  derniereRequeteChiffres.params.length === 0
    && derniereRequeteChiffres.q.includes("interval '365 days'")
    && derniereRequeteChiffres.q.includes("coalesce(payee_at, created_at)"),
  JSON.stringify(derniereRequeteChiffres),
);

// Chiffres, période bornée, jour de fin entier inclus.
r = await appel(
  "GET", `/plateforme/chiffres?debut=${jour(-10)}&fin=${jour(-1)}`, jetonSuper,
);
verifier(
  "chiffres période revenus et factures",
  r.statut === 200 && r.corps.chiffres.revenus_periode_fcfa === 180000
    && r.corps.chiffres.factures_periode === 3
    && r.corps.chiffres.factures_total_periode === 4
    && r.corps.chiffres.revenus_12_mois_fcfa === 250000
    && r.corps.periode.debut === jour(-10) && r.corps.periode.fin === jour(-1),
  JSON.stringify(r.corps),
);
verifier(
  "bornes SQL payee_at created_at, fin exclue lendemain",
  derniereRequeteChiffres.params[0] === `${jour(-10)}T00:00:00.000Z`
    && derniereRequeteChiffres.params[1] === `${jour(0)}T00:00:00.000Z`
    && derniereRequeteChiffres.q.includes("coalesce(payee_at, created_at) >= $1::timestamptz")
    && derniereRequeteChiffres.q.includes("coalesce(payee_at, created_at) < $2::timestamptz"),
  JSON.stringify(derniereRequeteChiffres),
);

// Une seule borne, date-heure ISO acceptée.
r = await appel("GET", `/plateforme/chiffres?debut=${jour(-5)}T00:00:00Z`, jetonSuper);
verifier(
  "chiffres debut seul ISO date-heure",
  r.statut === 200 && r.corps.chiffres.revenus_periode_fcfa === 250000,
  JSON.stringify(r.corps),
);

// Dates invalides, erreur par champ.
const casDates = [
  ["debut", "/plateforme/chiffres?debut=2026-02-30"],
  ["debut", "/plateforme/chiffres?debut=demain"],
  ["fin", "/plateforme/chiffres?fin=31-12-2026"],
  ["fin", `/plateforme/chiffres?debut=${jour(0)}&fin=${jour(-10)}`],
];
for (const [champ, url] of casDates) {
  r = await appel("GET", url, jetonSuper);
  verifier(
    `date invalide champ ${champ} (${url})`,
    r.statut === 400 && r.corps.champ === champ
      && typeof r.corps.erreurs?.[champ] === "string",
    JSON.stringify(r),
  );
}
verifier(
  "analyse période unitaire",
  "periode" in analyserPeriodeChiffres({ debut: "2026-12-01", fin: "2026-12-31" })
    && "erreurs" in analyserPeriodeChiffres({ debut: "2026-13-01" }),
);

await app.close();
console.log(echecs === 0 ? "\nPlateforme smart : tout passe." : `\nPlateforme smart : ${echecs} échec(s).`);
process.exit(echecs === 0 ? 0 : 1);
