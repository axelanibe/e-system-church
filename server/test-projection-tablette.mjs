/* Test Projection tablette migration 100, base éphémère CI. */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3201";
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
const e1 = await eglise("ESC-PROJ1", "Église Accueil Un");
const e2 = await eglise("ESC-PROJ2", "Église Accueil Deux");
async function compte(email, nom, churchId, role) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name) VALUES ($1,$2,$3) RETURNING id`,
    [email, hash, nom],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, churchId, role]);
  return u;
}
await compte("admin@proj.example.ci", "Admin", e1, "admin_eglise");
await compte("resp@proj.example.ci", "Responsable", e1, "responsable_culte");
await compte("accueil@proj.example.ci", "Accueil", e1, "accueil_culte");
await compte("accueil2@proj.example.ci", "Accueil Deux", e1, "accueil_culte");
await compte("regie@proj.example.ci", "Régie", e1, "regie_culte");
await compte("membre@proj.example.ci", "Membre", e1, "membre");
await compte("admin2@proj.example.ci", "Admin Deux", e2, "admin_eglise");

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3201", DATABASE_URL: DB, JWT_SECRET: "test-secret-projection-tablette-32-car" },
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
  async function login(email) {
    const r = await appel("POST", "/auth/login", null, { email, password: "Test1234!" });
    if (r.status !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }
  const admin = await login("admin@proj.example.ci");
  const accueil = await login("accueil@proj.example.ci");
  const accueil2 = await login("accueil2@proj.example.ci");
  const regie = await login("regie@proj.example.ci");
  const membre = await login("membre@proj.example.ci");
  const autre = await login("admin2@proj.example.ci");

  let r = await appel("GET", "/projection-tablette", membre);
  check("fidèle refusé", r.status === 403, r.texte);
  r = await appel("POST", "/projection-tablette/session", accueil, {});
  check("accueil ne crée pas QR régie", r.status === 403, r.texte);

  r = await appel("POST", "/projection-tablette/session", regie, {});
  check("QR régie code six chiffres", r.status === 200 && /^\d{6}$/.test(r.json.code), r.texte);
  const codeAccueil = r.json.code;
  r = await appel("POST", "/projection-tablette/appairer", accueil, { code: codeAccueil, appareil: "Tablette accueil" });
  check("appairage accueil sans direct", r.status === 200 && r.json.direct_autorise === false, r.texte);
  const sessionAccueil = r.json.session_id;
  r = await appel("POST", "/projection-tablette/appairer", accueil, { code: codeAccueil });
  check("code usage unique", r.status === 404, r.texte);

  const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=";
  r = await appel("POST", "/projection-tablette/demandes", accueil, {
    session_id: sessionAccueil, type: "image", titre: "Annonce du dîner",
    nom_fichier: "annonce.png", mime: "image/png", taille: 100,
    place: "bas_ecran", transport: "internet", direct: true,
    client_uuid: "proj-test-annonce", contenu_base64: png,
  });
  check("accueil direct refusé, file attente", r.status === 200 && r.json.statut === "en_attente" && r.json.direct === false, r.texte);
  const annonce = r.json.id;
  const rejeu = await appel("POST", "/projection-tablette/demandes", accueil, {
    session_id: sessionAccueil, type: "image", titre: "Annonce du dîner",
    nom_fichier: "annonce.png", taille: 100, client_uuid: "proj-test-annonce",
  });
  check("client_uuid idempotent", rejeu.json.id === annonce, rejeu.texte);

  r = await appel("POST", "/projection-tablette/demandes", accueil, {
    session_id: sessionAccueil, type: "video", titre: "Trop grande",
    nom_fichier: "video.mp4", taille: 61 * 1024 * 1024,
  });
  check("limite vidéo internet", r.status === 413, r.texte);
  r = await appel("POST", "/projection-tablette/demandes", accueil, {
    session_id: sessionAccueil, type: "pdf", titre: "Mauvais format",
    nom_fichier: "programme.exe", taille: 100,
  });
  check("extension fermée", r.status === 400, r.texte);

  r = await appel("GET", "/projection-tablette", autre);
  check("autre église isolée", r.json.demandes.length === 0, r.texte);
  r = await appel("PATCH", `/projection-tablette/demandes/${annonce}`, accueil, { statut: "projetee" });
  check("accueil ne valide pas", r.status === 403, r.texte);
  r = await appel("GET", `/projection-tablette/demandes/${annonce}/contenu`, accueil);
  check("contenu envoyeur propriétaire reprise", r.status === 200 && !!r.json.contenu_base64, r.texte);
  r = await appel("GET", `/projection-tablette/demandes/${annonce}/contenu`, accueil2);
  check("contenu autre envoyeur isolé", r.status === 404, r.texte);
  r = await appel("GET", `/projection-tablette/demandes/${annonce}/contenu`, membre);
  check("contenu fidèle refusé", r.status === 403, r.texte);
  r = await appel("GET", `/projection-tablette/demandes/${annonce}/contenu`, autre);
  check("contenu autre église isolé", r.status === 404, r.texte);
  r = await appel("GET", `/projection-tablette/demandes/${annonce}/contenu`, regie);
  check("contenu régie internet secours", r.status === 200 && !!r.json.contenu_base64, r.texte);
  r = await appel("PATCH", `/projection-tablette/demandes/${annonce}`, regie, { statut: "projetee" });
  check("régie valide et projette", r.status === 200 && r.json.statut === "projetee", r.texte);
  r = await appel("PATCH", `/projection-tablette/demandes/${annonce}`, regie, { statut: "terminee" });
  check("régie reprend, termine", r.status === 200 && r.json.statut === "terminee", r.texte);
  r = await appel("PATCH", `/projection-tablette/demandes/${annonce}`, regie, { statut: "projetee" });
  check("terminal refusé", r.status === 409, r.texte);

  // Pasteur principal, compte admin, direct confirmé.
  r = await appel("POST", "/projection-tablette/session", regie, {});
  const jetonAdmin = r.json.jeton;
  r = await appel("POST", "/projection-tablette/appairer", admin, { jeton: jetonAdmin, appareil: "Tablette pasteur" });
  check("appairage pasteur direct autorisé", r.status === 200 && r.json.direct_autorise === true, r.texte);
  const sessionAdmin = r.json.session_id;
  const jpeg = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/2Q==";
  r = await appel("POST", "/projection-tablette/demandes", admin, {
    session_id: sessionAdmin, type: "photo", titre: "Baptême dimanche",
    nom_fichier: "bapteme.jpg", taille: 100, place: "plein_ecran",
    transport: "internet", direct: true, contenu_base64: jpeg,
  });
  check(
    "direct pasteur contenu mime",
    r.status === 200 && r.json.statut === "validee" && r.json.direct === true &&
      r.json.a_contenu === true && r.json.mime === "image/jpeg",
    r.texte,
  );
  const directPasteur = r.json.id;
  r = await appel("GET", `/projection-tablette/demandes/${directPasteur}/contenu`, regie);
  check(
    "direct pasteur récupérable régie",
    r.status === 200 && r.json.mime === "image/jpeg" && r.json.contenu_base64 === jpeg,
    r.texte,
  );

  // Internet binaire morceaux, parallèle, reprise, aucun base64.
  const grosPng = Buffer.alloc(1024 * 1024 + 12345);
  Buffer.from(png, "base64").copy(grosPng);
  const metaMorceaux = {
    session_id: sessionAccueil, type: "image", titre: "Grosse annonce",
    nom_fichier: "grosse.png", mime: "image/png", taille: grosPng.length,
    place: "plein_ecran", transport: "internet", direct: false,
    client_uuid: "proj-test-morceaux",
  };
  const metadata = Buffer.from(JSON.stringify(metaMorceaux)).toString("base64url");
  const envoyerMorceau = async (index) => {
    const debut = index * 1024 * 1024;
    const reponse = await fetch(`${BASE}/projection-tablette/demandes/morceaux`, {
      method: "POST",
      headers: {
        "Content-Type": "application/octet-stream",
        Authorization: `Bearer ${accueil}`,
        "x-projection-metadata": metadata,
        "x-projection-index": String(index),
        "x-projection-total": "2",
      },
      body: grosPng.subarray(debut, Math.min(debut + 1024 * 1024, grosPng.length)),
    });
    return { status: reponse.status, texte: await reponse.text() };
  };
  const morceaux = await Promise.all([envoyerMorceau(1), envoyerMorceau(0)]);
  check("morceaux binaires parallèles", morceaux.every((m) => m.status === 200), JSON.stringify(morceaux));
  r = await appel("GET", "/projection-tablette/demandes/morceaux/proj-test-morceaux", accueil);
  check("reprise morceaux reçus", JSON.stringify(r.json.recus) === "[0,1]", r.texte);
  r = await appel("POST", "/projection-tablette/demandes/morceaux/finaliser", accueil, metaMorceaux);
  check(
    "finalisation morceaux client_uuid",
    r.status === 200 && r.json.client_uuid === "proj-test-morceaux" &&
      r.json.taille === grosPng.length && r.json.statut === "en_attente",
    r.texte,
  );
  const grosseId = r.json.id;
  const binaire = await fetch(
    `${BASE}/projection-tablette/demandes/${grosseId}/contenu-binaire`,
    { headers: { Authorization: `Bearer ${regie}` } },
  );
  const octetsBinaires = Buffer.from(await binaire.arrayBuffer());
  check(
    "contenu binaire exact qualité originale",
    binaire.status === 200 && octetsBinaires.equals(grosPng),
    `${binaire.status} ${octetsBinaires.length}`,
  );
  const binaireAutre = await fetch(
    `${BASE}/projection-tablette/demandes/${grosseId}/contenu-binaire`,
    { headers: { Authorization: `Bearer ${accueil2}` } },
  );
  check("contenu binaire autre envoyeur isolé", binaireAutre.status === 404, String(binaireAutre.status));

  // Révocation direct par régie, puis session.
  r = await appel("PATCH", "/projection-tablette/reglages", regie, { direct_pasteur: false });
  check("régie révoque direct", r.status === 200 && r.json.direct_pasteur === false, r.texte);
  r = await appel("POST", "/projection-tablette/demandes", admin, {
    session_id: sessionAdmin, type: "photo", titre: "Après révocation",
    nom_fichier: "apres.jpg", taille: 100, direct: true, transport: "local",
  });
  check(
    "direct révoqué repasse file",
    r.json.statut === "en_attente" && r.json.a_contenu === false &&
      r.json.mime === "image/jpeg",
    r.texte,
  );
  r = await appel("PATCH", "/projection-tablette/reglages", admin, { direct_pasteur: true });
  check("admin réactivation directe refusée", r.status === 403, r.texte);
  r = await appel("POST", "/projection-tablette/demandes", admin, {
    session_id: sessionAdmin, type: "image", titre: "SVG actif",
    nom_fichier: "actif.svg", taille: 100, transport: "local",
  });
  check("svg refusé", r.status === 400, r.texte);
  r = await appel("POST", "/projection-tablette/demandes", admin, {
    session_id: sessionAdmin, type: "photo", titre: "Faux png",
    nom_fichier: "faux.png", taille: 4, transport: "internet",
    contenu_base64: Buffer.from("FAUX").toString("base64"),
  });
  check("signature fausse refusée", r.status === 400, r.texte);
  r = await appel("POST", "/projection-tablette/television/journal", accueil, {
    session_id: sessionAccueil, action: "envoi", type_contenu: "nom",
    protocole: "chromecast", resultat: "succes", nom: "Ne doit pas entrer",
  });
  check("journal télévision session autorisée", r.status === 200, r.texte);
  r = await appel("POST", "/projection-tablette/television/journal", accueil2, {
    session_id: sessionAccueil, action: "envoi", type_contenu: "nom",
    protocole: "chromecast", resultat: "succes",
  });
  check("journal télévision autre utilisateur refusé", r.status === 403, r.texte);
  r = await appel("POST", "/projection-tablette/television/journal", membre, {
    session_id: sessionAccueil, action: "connexion", type_contenu: "aucun",
    protocole: "chromecast", resultat: "succes",
  });
  check("journal télévision fidèle refusé", r.status === 403, r.texte);
  r = await appel("POST", "/projection-tablette/television/journal", autre, {
    session_id: sessionAccueil, action: "connexion", type_contenu: "aucun",
    protocole: "chromecast", resultat: "succes",
  });
  check("journal télévision autre église refusé", r.status === 403, r.texte);
  r = await appel("POST", "/projection-tablette/television/journal", accueil, {
    session_id: sessionAccueil, action: "source", type_contenu: "aucun",
    protocole: "dlna", resultat: "succes",
  });
  check("journal télévision protocole non prouvé refusé", r.status === 400, r.texte);

  r = await appel("POST", `/projection-tablette/sessions/${sessionAccueil}/revoquer`, accueil2, {});
  check("révocation session autre utilisateur refusée", r.status === 404, r.texte);
  r = await appel("POST", `/projection-tablette/sessions/${sessionAccueil}/revoquer`, accueil, {});
  check("révocation propre session télévision", r.status === 200, r.texte);
  r = await appel("POST", `/projection-tablette/sessions/${sessionAdmin}/revoquer`, regie, {});
  check("session révocable", r.status === 200, r.texte);
  r = await appel("POST", "/projection-tablette/demandes", admin, {
    session_id: sessionAdmin, type: "photo", titre: "Session fermée",
    nom_fichier: "ferme.jpg", taille: 100, transport: "local",
  });
  check("session révoquée refusée", r.status === 403, r.texte);

  const journal = await q(
    `SELECT action FROM projection_tablette_journal WHERE church_id=$1`, [e1],
  );
  check("journal gardé", journal.length >= 9, JSON.stringify(journal));
  const audits = await q(
    `SELECT action FROM audit_logs WHERE church_id=$1 AND action LIKE 'projection_tablette.%'`, [e1],
  );
  check("audit projection", audits.length >= 3, JSON.stringify(audits));
  const notifs = await q(
    `SELECT id FROM notifications WHERE church_id=$1 AND type='projection_tablette'`, [e1],
  );
  check("notifications régie", notifs.length >= 2, JSON.stringify(notifs));
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch {}
  await db.end();
}
console.log(`\nProjection tablette : ${ok} OK, ${ko} KO`);
process.exit(ko > 0 ? 1 : 0);
