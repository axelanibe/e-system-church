/* Test Centre Accueil culte migration 099, base éphémère CI. */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3199";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0;
let ko = 0;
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
async function eglise(code, nom) {
  return (await q(
    `INSERT INTO churches (code,code_fidele,name,city,status)
     VALUES ($1,$2,$3,'Abidjan','active') RETURNING id`,
    [code, `F-${code}`, nom],
  ))[0].id;
}
const e1 = await eglise("ESC-ACC01", "Église Accueil Un");
const e2 = await eglise("ESC-ACC02", "Église Accueil Deux");
async function compte(email, nom, churchId, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, nom],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, churchId, role]);
  return u;
}
await compte("admin@acc.example.ci", "Admin", e1, "admin_eglise");
const respId = await compte("resp@acc.example.ci", "Responsable", e1, "responsable_culte");
await compte("accueil@acc.example.ci", "Accueil", e1, "accueil_culte");
await compte("regie@acc.example.ci", "Régie", e1, "regie_culte");
await compte("membre@acc.example.ci", "Membre", e1, "membre");
await compte("admin2@acc.example.ci", "Admin Deux", e2, "admin_eglise");
await compte("super@acc.example.ci", "Super Admin", e1, "super_admin");
await q(`UPDATE churches SET parent_church_id=$1 WHERE id=$2`, [e1, e2]);

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3199", DATABASE_URL: DB, JWT_SECRET: "test-secret-centre-accueil-32-caracteres" },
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
      headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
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
  const admin = await login("admin@acc.example.ci");
  const resp = await login("resp@acc.example.ci");
  const accueil = await login("accueil@acc.example.ci");
  const regie = await login("regie@acc.example.ci");
  const membre = await login("membre@acc.example.ci");
  const autre = await login("admin2@acc.example.ci");

  let r = await appel("GET", "/centre-accueil", membre);
  check("membre refusé", r.status === 403, r.texte);

  r = await appel("POST", "/centre-accueil/demandes", accueil, {
    type: "temoignage", nom: "Marie Exemple", source: "main_levee",
    motif: "Guérison reçue", afficher_nom_tv: false,
    partager_contact: true, telephone: "0700000001",
    client_uuid: "centre-test-marie",
  });
  check("témoignage créé nom masqué défaut", r.status === 201 && r.json.afficher_nom_tv === false, r.texte);
  const marie = r.json.id;
  const rejeu = await appel("POST", "/centre-accueil/demandes", accueil, {
    type: "temoignage", nom: "Marie Exemple", source: "main_levee",
    motif: "Guérison reçue", partager_contact: true,
    telephone: "0700000001", client_uuid: "centre-test-marie",
  });
  check("client_uuid idempotent", rejeu.json.id === marie, rejeu.texte);

  r = await appel("POST", "/centre-accueil/demandes", accueil, {
    type: "nouvelle_personne", nom: "Jean Exemple", source: "accueil",
    partager_contact: true, telephone: "0700000002",
  });
  check("nouvelle personne visiteur lié", r.status === 201 && !!r.json.visiteur_id, r.texte);
  const jean = r.json.id;
  check("visiteur existant réutilisé",
    (await q(`SELECT id FROM visiteurs WHERE church_id=$1 AND nom='Jean Exemple'`, [e1])).length === 1);

  r = await appel("POST", "/centre-accueil/demandes", accueil, {
    type: "urgence_discrete", nom: "Famille Exemple", source: "accueil",
    motif: "Sortie discrète", afficher_nom_tv: true,
  });
  check("urgence jamais TV", r.status === 201 && r.json.afficher_nom_tv === false, r.texte);
  const urgence = r.json.id;

  r = await appel("GET", "/centre-accueil", regie);
  check("régie aveugle avant validation urgence incluse",
    r.status === 200 && r.json.demandes.length === 0, r.texte);
  r = await appel("GET", "/centre-accueil", resp);
  const vueResp = r.json.demandes.find((d) => d.id === marie);
  check("responsable motif sans téléphone",
    vueResp.motif === "Guérison reçue" && !("telephone" in vueResp), r.texte);
  r = await appel("GET", "/centre-accueil", accueil);
  check("accueil coordonnées partagées",
    r.json.demandes.find((d) => d.id === marie).telephone === "0700000001", r.texte);
  check("urgence première", r.json.demandes[0].id === urgence, r.texte);
  r = await appel("GET", "/centre-accueil", autre);
  check("autre église isolée", r.json.demandes.length === 0, r.texte);

  r = await appel("PATCH", `/centre-accueil/demandes/${marie}`, accueil, { statut: "validee" });
  check("accueil ne valide pas", r.status === 403, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${marie}`, resp, {
    statut: "validee", afficher_nom_tv: true,
  });
  check("responsable valide nom TV accord", r.status === 200 && r.json.afficher_nom_tv, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${urgence}`, resp, { afficher_nom_tv: true });
  check("urgence affichage refusé", r.status === 400, r.texte);
  r = await appel("GET", "/centre-accueil", regie);
  const vueRegie = r.json.demandes.find((d) => d.id === marie);
  check("régie validée sans téléphone ni motif",
    !!vueRegie && !("telephone" in vueRegie) && !("motif" in vueRegie), r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${jean}`, accueil, { statut: "ecartee" });
  check("accueil écarte refusé", r.status === 403, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${jean}`, regie, { afficher_nom_tv: true });
  check("régie nom TV refusé", r.status === 403, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${marie}`, regie, { statut: "en_cours" });
  check("régie passage en cours", r.status === 200, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${marie}`, regie, { statut: "terminee" });
  check("régie termine", r.status === 200, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${marie}`, resp, { statut: "validee" });
  check("terminée terminale", r.status === 409, r.texte);

  r = await appel("PATCH", `/centre-accueil/demandes/${jean}`, accueil, {
    saluee: true, message_envoye: true,
  });
  check("suivi nouvelle personne", r.status === 200 && r.json.saluee, r.texte);
  const visiteur = (await q(`SELECT salue,suivi,statut FROM visiteurs WHERE church_id=$1 AND nom='Jean Exemple'`, [e1]))[0];
  check("visiteur suivi synchronisé", visiteur.salue && visiteur.suivi === "message", JSON.stringify(visiteur));

  r = await appel("POST", "/centre-accueil/session-qr", accueil, {});
  check("session QR créée", r.status === 201 && r.json.chemin.includes("accueil="), r.texte);
  const jeton = r.json.jeton;
  r = await appel("GET", `/public/centre-accueil/${jeton}`, null);
  check("QR public église", r.status === 200 && r.json.eglise.includes("Accueil Un"), r.texte);
  r = await appel("POST", `/public/centre-accueil/${jeton}/demandes`, null, {
    type: "priere", nom: "Paul Exemple", motif: "Prière privée",
    afficher_nom_tv: true, partager_contact: false, telephone: "0700000003",
  });
  check("demande QR prière privée", r.status === 201, r.texte);
  const paul = (await q(`SELECT * FROM centre_accueil_demandes WHERE nom='Paul Exemple'`))[0];
  check("QR contact non partagé effacé", paul.telephone === null && paul.afficher_nom_tv === false);
  r = await appel("GET", "/public/centre-accueil/jeton-faux", null);
  check("QR faux refusé", r.status === 404, r.texte);

  r = await appel("POST", "/file-hors-ligne", accueil, {
    type_action: "centre_accueil.creer",
    cle_client: "centre-hors-ligne-1",
    charge: {
      type: "assistance", nom: "Sarah Exemple", source: "main_levee",
      motif_demande: "Chaise près sortie", afficher_nom_tv: true,
      partager_contact: false, telephone: null, culte_id: null,
      client_uuid: "centre-hors-ligne-1", eglise_id: e1,
    },
  });
  check("hors ligne création", [200, 201].includes(r.status), r.texte);
  const sarah = (await q(`SELECT * FROM centre_accueil_demandes WHERE nom='Sarah Exemple'`))[0];
  check("hors ligne assistance jamais TV", !!sarah && sarah.afficher_nom_tv === false);

  const superAdmin = await login("super@acc.example.ci", true);
  r = await appel("GET", "/centre-accueil", superAdmin);
  check("super_admin lit la file", r.status === 200 && r.json.role === "super_admin", r.texte);
  r = await appel("POST", "/centre-accueil/demandes", superAdmin, {
    type: "temoignage", nom: "Nadia Exemple", source: "accueil",
    partager_contact: true, telephone: "0700000009",
    client_uuid: "centre-super-nadia",
  });
  check("super_admin ajoute à la file", r.status === 201 && r.json.telephone === "0700000009", r.texte);
  const nadia = r.json.id;
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, superAdmin, {
    statut: "validee", afficher_nom_tv: true,
  });
  check("super_admin valide", r.status === 200 && r.json.afficher_nom_tv, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, resp, {
    assigne_a: respId, texte_tv: "Merci Seigneur",
  });
  check("assignation et texte TV relance validation",
    r.status === 200 && r.json.statut === "en_attente" &&
    r.json.assigne_a === respId && r.json.texte_tv === "Merci Seigneur" &&
    r.json.afficher_nom_tv === false, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, accueil, {
    assigne_a: respId,
  });
  check("accueil assignation refusée", r.status === 403, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, resp, {
    statut: "validee", afficher_nom_tv: true,
  });
  check("revalidation après modification", r.status === 200, r.texte);
  r = await appel("GET", "/centre-accueil", regie);
  const nadiaRegie = r.json.demandes.find((d) => d.id === nadia);
  check("régie texte TV sans note interne",
    nadiaRegie?.texte_tv === "Merci Seigneur" && !("motif" in nadiaRegie) &&
    nadiaRegie.valide_par_nom === "Responsable", r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, regie, {
    afficher_nom_tv: false,
  });
  check("régie masque le nom", r.status === 200 && r.json.afficher_nom_tv === false, r.texte);
  r = await appel("PATCH", `/centre-accueil/demandes/${nadia}`, regie, {
    afficher_nom_tv: true,
  });
  check("régie afficher refusé", r.status === 403, r.texte);
  r = await appel("POST", "/centre-accueil/session-qr", superAdmin, {});
  check("super_admin crée le QR", r.status === 201, r.texte);
  const jeton2 = r.json.jeton;

  r = await appel("POST", `/public/centre-accueil/${jeton2}/demandes`, null, {
    type: "urgence_discrete", nom: "Urgence Publique",
    client_uuid: "centre-public-urgence-1",
  });
  check("public urgence discrète acceptée", r.status === 201, r.texte);
  const urgencePublique = r.json.id;
  r = await appel("POST", `/public/centre-accueil/${jeton2}/demandes`, null, {
    type: "urgence_discrete", nom: "Urgence Publique",
    client_uuid: "centre-public-urgence-1",
  });
  check("public client_uuid idempotent", r.json.id === urgencePublique, r.texte);

  r = await appel("POST", "/centre-accueil/demandes", autre, {
    type: "temoignage", nom: "Tutelle Exemple", source: "accueil",
  });
  check("tutelle file autonome", r.status === 201, r.texte);
  r = await appel("GET", "/centre-accueil", admin);
  check("mère ne voit pas file tutelle",
    !r.json.demandes.some((d) => d.nom === "Tutelle Exemple"), r.texte);
  r = await appel("GET", "/centre-accueil", autre);
  check("tutelle ne voit pas file mère",
    r.json.demandes.length === 1 && r.json.demandes[0].nom === "Tutelle Exemple", r.texte);

  const notifs = await q(
    `SELECT user_id,type FROM notifications WHERE church_id=$1 AND type='centre_accueil'`, [e1],
  );
  check("notifications responsables accueil régie", notifs.length >= 4, JSON.stringify(notifs));
  const notifUrgenceRegie = await q(
    `SELECT n.id FROM notifications n JOIN church_users cu ON cu.user_id=n.user_id AND cu.church_id=n.church_id
      WHERE n.church_id=$1 AND n.reference_id=$2 AND cu.role='regie_culte'`, [e1, urgence]);
  check("urgence jamais notifiée régie", notifUrgenceRegie.length === 0);
  const audits = await q(
    `SELECT action FROM audit_logs WHERE church_id=$1 AND action LIKE 'centre_accueil.%'`, [e1],
  );
  check("audit centre accueil", audits.length >= 5, JSON.stringify(audits));
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nCentre Accueil : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);

/* Relance CI serveur, vérification échec transitoire. */
