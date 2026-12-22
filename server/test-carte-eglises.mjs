/* Carte églises Bienvenue, annuaire consenti, visite, géofence, QR.
 * Base PostgreSQL test seulement, jamais Render.
 * Usage DATABASE_URL=<redacted>
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3199";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0, ko = 0;
function check(nom, cond, extra = "") {
  if (cond) { ok++; console.log(`  OK  ${nom}`); }
  else { ko++; console.log(`  KO  ${nom} ${extra}`); }
}

const db = new Client({ connectionString: DB });
await db.connect();
await db.query(readFileSync("../db/schema.sql", "utf8"));
for (const f of readdirSync("../db/migrations").filter((f) => f.endsWith(".sql")).sort()) {
  await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const hash = await argon2.hash("Test1234!");

async function eglise(code, nom, options = {}) {
  return (await q(
    `INSERT INTO churches
       (code,code_fidele,name,nom_temple,city,country,pays,address,
        parent_church_id,status,cycle_etat,latitude,longitude,
        annuaire_visibilite,annuaire_consentement_at,
        adresse_revendication_statut,bienvenue_active,
        bienvenue_rayon_metres,whatsapp_numero,whatsapp_consentement)
     VALUES ($1,$2,$3,$3,$4,'Côte d’Ivoire','CI',$5,$6,'active',$7,$8,$9,
             $10,CASE WHEN $10='masque' THEN NULL ELSE now() END,
             $11,$12,150,$13,$14)
     RETURNING id`,
    [code, `ESC-F-${code.slice(4)}`, nom, options.ville ?? "Bingerville",
      options.adresse ?? "Rue du Temple", options.parent ?? null,
      options.cycle ?? "active", options.latitude, options.longitude,
      options.visibilite ?? "approximatif",
      options.revendication ?? "non_demandee",
      options.bienvenue ?? true,
      options.whatsapp ?? null, Boolean(options.whatsapp)],
  ))[0].id;
}
async function compte(email, egliseId, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, email],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`,
    [u, egliseId, role]);
  return u;
}

const propre = await eglise("ESC-CARTE01", "Temple Propre", {
  latitude: 5.355123, longitude: -3.889123,
  visibilite: "exact", revendication: "verifiee",
  whatsapp: "2250704141414",
});
const soeur = await eglise("ESC-CARTE02", "Temple Sœur", {
  parent: propre, latitude: 5.361234, longitude: -3.895123,
  whatsapp: "2250700000000",
});
await q(`UPDATE churches SET whatsapp_consentement=false WHERE id=$1`, [soeur]);
const masquee = await eglise("ESC-CARTE03", "Temple Masqué", {
  latitude: 5.356, longitude: -3.890, visibilite: "masque",
});
const loin = await eglise("ESC-CARTE04", "Temple Loin", {
  ville: "Bouaké", latitude: 7.690, longitude: -5.030,
  visibilite: "exact", revendication: "verifiee",
});
await eglise("ESC-CARTE05", "Temple Désactivé", {
  latitude: 5.357, longitude: -3.891, cycle: "desactivee",
});
await q(
  `INSERT INTO cultes (church_id,titre,date_heure)
   VALUES ($1,'Culte du dimanche',now() + interval '2 days')`,
  [propre],
);
await compte("fidele@carte.example.ci", propre, "membre");
await compte("accueil@carte.example.ci", propre, "accueil_culte");
await compte("super@carte.example.ci", propre, "super_admin");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3199", DATABASE_URL: DB,
    JWT_SECRET: "test-carte-eglises-secret-32-caracteres" },
  stdio: "ignore",
  detached: true,
});
try {
  for (let i = 0; i < 40; i++) {
    try { const r = await fetch(`${BASE}/sante`); if (r.ok) break; } catch {}
    await sleep(500);
  }
  const appel = async (methode, chemin, token, corps) => {
    const r = await fetch(`${BASE}${chemin}`, {
      method: methode,
      headers: { "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: corps === undefined ? undefined : JSON.stringify(corps),
    });
    const texte = await r.text();
    let json = null;
    try { json = JSON.parse(texte); } catch {}
    return { status: r.status, json, texte };
  };
  async function login(email, plateforme = false) {
    const r = await appel("POST", "/auth/login", null,
      { email, password: "Test1234!", ...(plateforme ? { plateforme: true } : {}) });
    if (r.status !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }
  const tok = await login("fidele@carte.example.ci");
  const tokAccueil = await login("accueil@carte.example.ci");
  const tokSuper = await login("super@carte.example.ci", true);

  let r = await appel(
    "GET",
    "/bienvenue-adresse/annuaire?latitude=5.355123&longitude=-3.889123&rayon_km=10",
    tok,
  );
  check("annuaire consenties seulement, masquée et désactivée exclues",
    r.status === 200 && r.json.eglises.length === 2
      && !r.texte.includes(masquee) && !r.texte.includes("Désactivé"),
    r.texte);
  check("propre église puis même ministère, prochain culte réel",
    r.json.eglises[0].id === propre && r.json.eglises[1].id === soeur
      && r.json.eglises[0].prochain_culte.titre === "Culte du dimanche",
    r.texte);
  check("exact vérifié adresse et contact consenti",
    r.json.eglises[0].adresse === "Rue du Temple"
      && r.json.eglises[0].telephone === "+2250704141414"
      && r.json.eglises[0].whatsapp_lien.includes("api.whatsapp.com"),
    r.texte);
  check("approximatif arrondi, adresse et contact fermés",
    r.json.eglises[1].latitude === 5.36
      && r.json.eglises[1].longitude === -3.9
      && r.json.eglises[1].adresse === null
      && r.json.eglises[1].telephone === null,
    r.texte);
  check("attribution OpenStreetMap renvoyée",
    r.json.fournisseur_carte.attribution === "© OpenStreetMap contributors",
    r.texte);
  check("URL tuiles OpenStreetMap exacte renvoyée",
    r.json.fournisseur_carte.url_tuiles
      === "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
    r.texte);

  r = await appel("GET", "/bienvenue-adresse/annuaire?q=Bouaké", tok);
  check("recherche ville sans position",
    r.status === 200 && r.json.eglises.length === 1
      && r.json.eglises[0].id === loin, r.texte);
  r = await appel(
    "GET",
    "/bienvenue-adresse/annuaire?q=Bouaké&latitude=5.355&longitude=-3.889&rayon_km=10",
    tok,
  );
  check("rayon élargi automatiquement jusqu’à résultat",
    r.status === 200 && r.json.rayon_elargi === true
      && r.json.rayon_utilise_km === 500
      && r.json.eglises[0].id === loin, r.texte);
  r = await appel("GET", "/bienvenue-adresse/annuaire", tokSuper);
  check("Plateforme hors carte église", r.status === 403, r.texte);
  r = await appel(
    "GET",
    "/public/bienvenue-adresse/annuaire?latitude=5.355&longitude=-3.889&rayon_km=10",
    null,
  );
  check("annuaire public visiteur, consenties seulement, aucun propre",
    r.status === 200 && r.json.eglises.length === 2
      && !r.texte.includes(masquee)
      && r.json.eglises.every((e) => e.propre_eglise === false
        && e.meme_ministere === false && e.visite_prevue === false),
    r.texte);

  r = await appel("POST", "/bienvenue-adresse/carte-qr", tok,
    { eglise_id: soeur });
  check("QR refusé sans visite ni appartenance", r.status === 403, r.texte);
  r = await appel("POST", "/bienvenue-adresse/visites", tok,
    { eglise_id: soeur });
  check("Je visite créé", r.status === 201, r.texte);
  r = await appel("POST", "/bienvenue-adresse/visites", tok,
    { eglise_id: soeur });
  check("Je visite doublon même jour refusé en doublon",
    r.status === 200 && r.json.message === "Visite déjà prévue.", r.texte);
  r = await appel("POST", "/bienvenue-adresse/visites", tok,
    { eglise_id: masquee });
  check("visite église masquée introuvable", r.status === 404, r.texte);

  r = await appel("POST", "/bienvenue-adresse/geofence/entree", tok, {
    eglise_id: propre, latitude: 5.400, longitude: -3.950,
    precision_metres: 10, horodatage: new Date().toISOString(),
  });
  check("géofence hors zone refusée", r.status === 409, r.texte);
  r = await appel("POST", "/bienvenue-adresse/geofence/entree", tok, {
    eglise_id: propre, latitude: 5.355123, longitude: -3.889123,
    precision_metres: 120, horodatage: new Date().toISOString(),
  });
  check("précision GPS insuffisante refusée", r.status === 400, r.texte);
  r = await appel("POST", "/bienvenue-adresse/geofence/entree", tok, {
    eglise_id: propre, latitude: 5.355123, longitude: -3.889123,
    precision_metres: 10,
    horodatage: new Date(Date.now() - 10 * 60 * 1000).toISOString(),
  });
  check("position périmée refusée", r.status === 400, r.texte);
  r = await appel("POST", "/bienvenue-adresse/geofence/entree", tok, {
    eglise_id: propre, latitude: 5.355123, longitude: -3.889123,
    precision_metres: 10, horodatage: new Date().toISOString(),
  });
  check("entrée Bienvenue notification et QR temporaire",
    r.status === 200
      && r.json.message === "Bienvenue dans la maison du Seigneur."
      && r.json.carte_qr.jeton.startsWith("ESC-BIENVENUE:")
      && r.json.carte_qr.renouvelle_dans_secondes === 30,
    r.texte);
  const jeton = r.json.carte_qr.jeton;
  r = await appel("POST", "/bienvenue-adresse/geofence/entree", tok, {
    eglise_id: propre, latitude: 5.355123, longitude: -3.889123,
    precision_metres: 10, horodatage: new Date().toISOString(),
  });
  check("géofence doublon jour signalé sans deuxième événement",
    r.status === 200 && r.json.deja_signale === true, r.texte);
  const evenements = await q(
    `SELECT count(*)::int AS n FROM bienvenue_geofence_evenements
      WHERE church_id=$1`, [propre]);
  check("un seul événement géofence stocké, aucune coordonnée membre",
    evenements[0].n === 1, JSON.stringify(evenements));

  r = await appel("POST", "/bienvenue-adresse/carte-qr/verifier", tok,
    { jeton });
  check("scan QR réservé accueil", r.status === 403, r.texte);
  r = await appel("POST", "/bienvenue-adresse/carte-qr/verifier", tokAccueil,
    { jeton });
  check("scan accueil valide", r.status === 200 && r.json.valide === true, r.texte);
  r = await appel("POST", "/bienvenue-adresse/carte-qr/verifier", tokAccueil,
    { jeton });
  check("scan QR doublon refusé", r.status === 409, r.texte);
  r = await appel("POST", "/bienvenue-adresse/carte-qr/verifier", tokAccueil,
    { jeton: `${jeton}x` });
  check("QR falsifié refusé", r.status === 400, r.texte);
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nCarte églises : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
