/* Bienvenue lot 1, adresse consentement revendication qualité WhatsApp.
 * Base PostgreSQL test seulement, jamais Render.
 * Usage DATABASE_URL=... node test-bienvenue-adresse.mjs
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3198";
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

async function eglise(code, nom, parent = null, extra = {}) {
  return (await q(
    `INSERT INTO churches
       (code,code_fidele,name,nom_temple,city,country,pays,address,phone,
        parent_church_id,status,latitude,longitude)
     VALUES ($1,$2,$3,$3,$4,'Côte d’Ivoire','CI',$5,$6,$7,'active',$8,$9)
     RETURNING id`,
    [code, `ESC-F-${code.slice(4)}`, nom, extra.ville ?? "Abidjan",
      extra.adresse ?? "Rue des Jardins Plateau",
      extra.phone ?? null, parent,
      extra.latitude ?? null, extra.longitude ?? null],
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

const mere = await eglise("ESC-BV0001", "Temple Mère");
const tutelle = await eglise("ESC-BV0002", "Temple Tutelle", mere);
const autre = await eglise("ESC-BV0003", "Temple Tutelle", null, {
  latitude: 5.355, longitude: -3.889,
});
await compte("mere@bienvenue.example.ci", mere, "admin_eglise");
await compte("tutelle@bienvenue.example.ci", tutelle, "admin_eglise");
await compte("fidele@bienvenue.example.ci", tutelle, "membre");
await compte("super@bienvenue.example.ci", mere, "super_admin");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3198", DATABASE_URL: DB,
    JWT_SECRET: "test-secret-bienvenue-32-caracteres-min" },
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
  const tokMere = await login("mere@bienvenue.example.ci");
  const tokTutelle = await login("tutelle@bienvenue.example.ci");
  const tokFidele = await login("fidele@bienvenue.example.ci");
  const tokSuper = await login("super@bienvenue.example.ci", true);

  let r = await appel("GET", "/bienvenue-adresse", tokTutelle);
  check("tutelle masqué défaut, qualité calculée",
    r.status === 200 && r.json.visibilite === "masque"
      && r.json.est_tutelle === true && r.json.qualite.score < 80, r.texte);
  r = await appel("GET", "/bienvenue-adresse", tokFidele);
  check("fidèle refusé", r.status === 403, r.texte);
  r = await appel("PATCH", "/bienvenue-adresse", tokSuper,
    { visibilite: "exact" });
  check("super admin ne peut imposer", r.status === 403, r.texte);

  r = await appel("PATCH", "/bienvenue-adresse", tokTutelle, {
    bienvenue_active: true, rayon_metres: 150,
    adresse: "Rue des Jardins Plateau", ville: "Abidjan",
    latitude: 5.355, longitude: -3.889,
    adresse_source: "localise_moi", adresse_precision_metres: 8,
    visibilite: "exact",
    whatsapp_numero: "07 04 14 14 14", whatsapp_consentement: true,
  });
  check("exact demandé gardé masqué avant vérification",
    r.status === 200 && r.json.visibilite === "masque"
      && r.json.visibilite_demandee === "exact", r.texte);
  check("WhatsApp CI normalisé, lien officiel encodé",
    r.json.whatsapp_numero === "2250704141414"
      && r.json.whatsapp_lien.startsWith(
        "https://api.whatsapp.com/send?phone=2250704141414&text=Bonjour%20"),
    r.texte);
  check("qualité raisons présentes",
    r.json.qualite.raisons.includes("Épingle Localise-moi"), r.texte);

  r = await appel("PATCH", "/bienvenue-adresse", tokTutelle,
    { whatsapp_numero: "123", whatsapp_consentement: true });
  check("WhatsApp invalide refusé", r.status === 400, r.texte);

  r = await appel("POST", "/bienvenue-adresse/import-apercu", tokTutelle, {
    lien_map: "https://www.google.com/maps/place/Temple/@5.355,-3.889,17z?place_id=ChIJtest123456",
  });
  check("aperçu lien lisible, rien publié, doublon signalé neutre",
    r.status === 200 && r.json.publie === false
      && r.json.latitude === 5.355 && r.json.doublon_possible === true
      && !r.texte.includes(autre), r.texte);

  r = await appel("POST", "/bienvenue-adresse/revendiquer", tokTutelle, {
    lien_map: "https://www.google.com/maps/place/Temple/@5.355,-3.889,17z?place_id=ChIJtest123456",
    attestation_propriete: true,
  });
  check("doublon bloque vérification, exact non publié",
    r.status === 200 && r.json.revendication_statut === "en_attente"
      && r.json.visibilite !== "exact", r.texte);

  // Épingle tutelle déplacée loin du doublon, revendication propre.
  await q(`UPDATE churches SET latitude=5.400, longitude=-3.950 WHERE id=$1`, [tutelle]);
  r = await appel("POST", "/bienvenue-adresse/revendiquer", tokTutelle, {
    lien_map: "https://www.google.com/maps/place/Temple/@5.400,-3.950,17z?place_id=ChIJtutelle123",
    attestation_propriete: true,
  });
  check("propriété vérifiée, exact demandé publié",
    r.status === 200 && r.json.revendication_statut === "verifiee"
      && r.json.visibilite === "exact", r.texte);

  r = await appel("GET", "/bienvenue-adresse/annexes", tokMere);
  check("mère voit tutelle lecture seule",
    r.status === 200 && r.json.annexes.length === 1
      && r.json.annexes[0].visibilite === "exact"
      && r.json.annexes[0].lecture_seule === true, r.texte);
  r = await appel("PATCH", "/bienvenue-adresse", tokMere,
    { visibilite: "masque" });
  const apresMere = await q(
    `SELECT annuaire_visibilite FROM churches WHERE id=$1`, [tutelle]);
  check("mère modifie seulement propre église, tutelle intacte",
    r.status === 200 && apresMere[0].annuaire_visibilite === "exact", r.texte);

  r = await appel("PATCH", "/bienvenue-adresse", tokTutelle,
    { whatsapp_consentement: false, visibilite: "masque" });
  check("retrait consentement WhatsApp et annuaire immédiat",
    r.status === 200 && r.json.whatsapp_lien === null
      && r.json.whatsapp_numero === null && r.json.visibilite === "masque",
    r.texte);

  const audit = await q(
    `SELECT action, details FROM audit_logs WHERE church_id=$1 ORDER BY seq`,
    [tutelle]);
  check("audit changements et revendication, numéro masqué",
    audit.some((a) => a.action === "bienvenue_adresse.modifiee")
      && audit.some((a) => a.action === "bienvenue_adresse.revendication")
      && !JSON.stringify(audit).includes("2250704141414"),
    JSON.stringify(audit));
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nBienvenue adresse : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
