// Programmation promo, mocks seulement, aucune base réelle.
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
process.env.JWT_SECRET = process.env.JWT_SECRET || "test-promo-programmation-secret-123456";
const SERVEUR = dirname(fileURLToPath(import.meta.url));
const build = spawnSync(join(SERVEUR, "node_modules", ".bin", "tsc"), [], { cwd: SERVEUR, stdio: "inherit" });
if (build.status !== 0) process.exit(1);
const Fastify = (await import("fastify")).default;
const jwt = (await import("jsonwebtoken")).default;
const { registerPlateformeRoutes } = await import("./dist/routes/plateforme.js");
const { validerCodePromoAbonnement, refusCodePromoAbonnement, normaliserCodePromo } = await import("./dist/routes/abonnements.js");
const { cycleCodePromo, etatCodePromo } = await import("./dist/codes_promo.js");
let echecs = 0;
const verifier = (nom, ok, detail = "") => { console.log(`${ok ? "  OK" : "  ECHEC"} ${nom}${ok ? "" : ` ${detail}`}`); if (!ok) echecs++; };
const jour = (n) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
const instant = (n) => `${jour(n)}T12:00:00.000Z`;
const racine = "11111111-1111-4111-8111-111111111111";
const autre = "22222222-2222-4222-8222-222222222222";
const promos = [], historique = [], usages = [], notifications = [];
async function requete(sql, params = []) {
  const q = sql.replace(/\s+/g, " ").trim();
  if (/^(BEGIN|COMMIT|ROLLBACK)/.test(q)) return { rows: [], rowCount: 0 };
  if (q.includes("to_regclass")) return { rows: [{ existe: false }] };
  if (q.includes("token_version")) return { rows: [{ token_version: 0 }] };
  if (q.startsWith("SELECT role FROM church_users")) return { rows: [{ role: "super_admin" }] };
  if (q.startsWith("SELECT 1 FROM codes_promo")) return { rows: promos.some(p => normaliserCodePromo(p.code) === params[0]) ? [{}] : [] };
  if (q.startsWith("SELECT id FROM churches")) return { rows: params[0].filter(id => [racine, autre].includes(id)).map(id => ({ id })) };
  if (q.startsWith("INSERT INTO codes_promo_historique")) { historique.unshift({ code_promo_id: params[0], action: params[1], details: params[2], created_at: new Date().toISOString() }); return { rows: [], rowCount: 1 }; }
  if (q.includes("FROM codes_promo_historique")) return { rows: historique.filter(h => h.code_promo_id === params[0]) };
  if (q.startsWith("INSERT INTO notifications")) {
    if (notifications.some(n => n.church_id === params[0] && n.user_id === params[1] && n.cle === params[5])) return { rows: [], rowCount: 0 };
    notifications.push({ church_id: params[0], user_id: params[1], message: params[2], envoyer_le: params[4], cle: params[5] });
    return { rows: [{ id: `notif-${notifications.length}` }], rowCount: 1 };
  }
  if (q.includes("JOIN church_users")) return { rows: [{ church_id: racine, user_id: "admin-1" }] };
  if (q.startsWith("INSERT INTO codes_promo (")) {
    const ligne = { id: `promo-${promos.length + 1}`, code: params[0], type_reduction: params[1], valeur: params[2],
      date_debut: params[3], date_fin: params[4], debut_at: params[5], fin_at: params[6], actif: true, archive_at: null,
      utilisations: 0, utilisations_max: params[7], plans_cibles: params[8], cible_eglises: params[9],
      eglises_cibles: params[10], utilisations_max_par_eglise: params[11], repetition_annuelle: params[12],
      notification_active: params[13], notification_avant_jours: params[14], created_at: new Date().toISOString() };
    promos.unshift(ligne); return { rows: [ligne], rowCount: 1 };
  }
  if (q.startsWith("INSERT INTO codes_promo") && q.includes("VALUES($1,$2")) {
    const ligne = { id: `promo-${promos.length + 1}`, code: params[0], type_reduction: params[1], valeur: params[2],
      date_debut: params[3], date_fin: params[4], debut_at: params[5], fin_at: params[6], actif: true, archive_at: null,
      utilisations: 0, utilisations_max: params[7], plans_cibles: params[8], cible_eglises: params[9],
      eglises_cibles: params[10], utilisations_max_par_eglise: params[11], repetition_annuelle: params[12],
      notification_active: params[13], notification_avant_jours: params[14], created_at: new Date().toISOString() };
    promos.unshift(ligne); return { rows: [ligne], rowCount: 1 };
  }
  if (q.includes("FROM codes_promo p ORDER BY")) return { rows: promos.map(p => ({ ...p, utilisations_cycle: usages.filter(u => u.code_promo_id === p.id).length })) };
  if (q.includes("FROM codes_promo_utilisations")) {
    let liste = usages.filter(u => u.code_promo_id === params[0]);
    if (q.includes("church_id=$")) liste = liste.filter(u => u.church_id === params[params.length - 1]);
    return { rows: [{ total: liste.length }] };
  }
  if (q.includes("FROM churches c LEFT JOIN abonnements")) return { rows: [{ ok: params[0] === racine }] };
  if (q.startsWith("SELECT * FROM codes_promo WHERE id=$1")) return { rows: promos.filter(p => p.id === params[0]) };
  if (q.startsWith("UPDATE codes_promo SET actif=CASE")) {
    const p = promos.find(x => x.id === params[0]);
    p.actif = params[1] === "reprendre"; if (params[1] === "archiver") p.archive_at = new Date().toISOString();
    return { rows: [p], rowCount: 1 };
  }
  if (q.startsWith("UPDATE codes_promo SET actif=$2")) { const p = promos.find(x => x.id === params[0]); p.actif = params[1]; return { rows: [p], rowCount: 1 }; }
  if (q.includes("FROM codes_promo WHERE")) return { rows: promos.filter(p => normaliserCodePromo(p.code) === params[0]) };
  throw new Error(`Mock non prévu ${q.slice(0, 140)}`);
}
const db = { query: requete, connect: async () => ({ query: requete, release() {} }) };
const app = Fastify(); registerPlateformeRoutes(app, db); await app.ready();
const jeton = jwt.sign({ sub: "super", churchId: racine, role: "super_admin", v: 0 }, process.env.JWT_SECRET);
const appel = async (method, url, payload) => { const r = await app.inject({ method, url, headers: { authorization: `Bearer ${jeton}` }, payload }); return { statut: r.statusCode, corps: JSON.parse(r.body || "{}") }; };
let r = await appel("POST", "/plateforme/codes-promo", { code: "NOËL", type_reduction: "pourcentage", valeur: 10,
  date_debut: jour(7), date_fin: jour(14), debut_at: instant(7), fin_at: instant(14), utilisations_max: 50,
  plans_cibles: ["mission", "base"], cible_eglises: "choisir", eglises_cibles: [racine],
  utilisations_max_par_eglise: 1, repetition_annuelle: true, notification_active: true, notification_avant_jours: 3 });
verifier("création programmée NOEL", r.statut === 201 && r.corps.code === "NOEL" && r.corps.etat === "programme", JSON.stringify(r));
verifier("ciblage plafonds gardés", r.corps.plans_cibles.join() === "mission,base" && r.corps.utilisations_max_par_eglise === 1);
verifier("notification programmée 3 jours avant", notifications.length === 1 && notifications[0].envoyer_le === instant(4), JSON.stringify(notifications));
verifier("historique création notification", r.corps.historique.some(h => h.action === "creation") && historique.some(h => h.action === "notification"));
verifier("code programmé refusé avant début", await validerCodePromoAbonnement(db, "NOËL", 1, "mission", racine) === null);
const refusProgramme = await refusCodePromoAbonnement(db, "NOEL", "mission", racine);
verifier("message précis période début", refusProgramme.error === "code_programme" && refusProgramme.message.startsWith("Ce code commence le "), JSON.stringify(refusProgramme));
const refusInconnu = await refusCodePromoAbonnement(db, "K2027B", "base", racine);
verifier("message précis code inconnu", refusInconnu.error === "code_inconnu" && refusInconnu.message.includes("Vérifiez l'écriture"), JSON.stringify(refusInconnu));
promos[0].debut_at = instant(-1); promos[0].date_debut = jour(-1);
verifier("plan ciblé église choisie acceptés", (await validerCodePromoAbonnement(db, "noel", 1, "mission", racine))?.total_apres === 54000);
verifier("plan non ciblé refusé", await validerCodePromoAbonnement(db, "NOEL", 1, "croissance", racine) === null);
const refusPlan = await refusCodePromoAbonnement(db, "NOEL", "croissance", racine);
verifier("message précis plans ciblés", refusPlan.error === "code_plan_non_cible" && refusPlan.message.includes("Mission, Base"), JSON.stringify(refusPlan));
verifier("église non choisie refusée", await validerCodePromoAbonnement(db, "NOEL", 1, "mission", autre) === null);
const refusEglise = await refusCodePromoAbonnement(db, "NOEL", "mission", autre);
verifier("message précis église ciblée", refusEglise.error === "code_eglise_non_ciblee" && refusEglise.message.includes("ne vise pas cette église"), JSON.stringify(refusEglise));
usages.push({ code_promo_id: promos[0].id, church_id: racine, created_at: new Date().toISOString() });
verifier("plafond par église refusé", await validerCodePromoAbonnement(db, "NOEL", 1, "mission", racine) === null);
const refusPlafond = await refusCodePromoAbonnement(db, "NOEL", "mission", racine);
verifier("message précis plafond église", refusPlafond.error === "code_plafond_eglise", JSON.stringify(refusPlafond));
const annuel = { ...promos[0], debut_at: "2020-12-01T12:00:00.000Z", fin_at: "2020-12-31T12:00:00.000Z", repetition_annuelle: true };
const cycle = cycleCodePromo(annuel, new Date("2026-12-18T12:00:00.000Z"));
verifier("répétition cycle annuel", cycle.debut.getUTCFullYear() === 2026 && etatCodePromo(annuel, new Date("2026-12-18T12:00:00.000Z")) === "actif");
for (const [champ, corps] of [
  ["fin_at", { code: "BADPERIODE", type_reduction: "montant", valeur: 100, date_fin: jour(2), debut_at: instant(3), fin_at: instant(2) }],
  ["plans_cibles", { code: "BADPLAN", type_reduction: "montant", valeur: 100, date_fin: jour(2), plans_cibles: ["gratuit"] }],
  ["eglises_cibles", { code: "BADTARGET", type_reduction: "montant", valeur: 100, date_fin: jour(2), cible_eglises: "choisir", eglises_cibles: [] }],
  ["utilisations_max_par_eglise", { code: "BADPLAFOND", type_reduction: "montant", valeur: 100, date_fin: jour(2), utilisations_max: 2, utilisations_max_par_eglise: 3 }],
  ["notification_avant_jours", { code: "BADNOTIF", type_reduction: "montant", valeur: 100, date_fin: jour(2), notification_active: true, notification_avant_jours: 2 }],
]) { r = await appel("POST", "/plateforme/codes-promo", corps); verifier(`erreur ${champ}`, r.statut === 400 && r.corps.erreurs?.[champ], JSON.stringify(r)); }
const id = promos[0].id;
r = await appel("POST", `/plateforme/codes-promo/${id}/action`, { action: "pause" });
verifier("pause état historique", r.corps.etat === "pause" && r.corps.historique[0].action === "pause", JSON.stringify(r));
r = await appel("POST", `/plateforme/codes-promo/${id}/action`, { action: "reprendre" });
verifier("reprendre actif", r.corps.etat === "actif", JSON.stringify(r));
r = await appel("POST", `/plateforme/codes-promo/${id}/action`, { action: "dupliquer" });
verifier("dupliquer code usages remis zéro", r.corps.code === "NOEL-COPIE" && r.corps.utilisations === 0 && r.corps.historique.some(h => h.action === 'dupliquer'), JSON.stringify(r));
r = await appel("POST", `/plateforme/codes-promo/${id}/action`, { action: "archiver" });
verifier("archiver état", r.corps.etat === "archive", JSON.stringify(r));
r = await appel("POST", `/plateforme/codes-promo/${id}/action`, { action: "reprendre" });
verifier("reprendre archivé refusé", r.statut === 409, JSON.stringify(r));
r = await appel("GET", "/plateforme/codes-promo");
verifier("liste états historique", r.statut === 200 && r.corps.items.length === 2 && r.corps.items.every(x => Array.isArray(x.historique)), JSON.stringify(r));
await app.close();
console.log(echecs ? `\nPromo programmation : ${echecs} échec(s).` : "\nPromo programmation : tout passe.");
process.exit(echecs ? 1 : 0);
