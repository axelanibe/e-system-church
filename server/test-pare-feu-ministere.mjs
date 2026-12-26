/* Test local pare-feu intelligent ministère (migration 097) — base
 * PostgreSQL de test seulement, jamais Render.
 * Usage : DATABASE_URL=postgresql://.../base_test_vide
 *   node test-pare-feu-ministere.mjs
 * La base doit être créée vide ; le script applique db/schema.sql puis
 * les migrations, démarre l'API (tsx src/index.ts, PORT 3197) et
 * exerce inscription, demandes et décision Plateforme. Il ne supprime
 * pas la base : la supprimer après, à la main.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3197";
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

// Mère racine active de référence, une annexe existante, ensemble
// de 5 membres actuels (2 mère + 3 annexe), plafond gratuit 50.
const mere = (await q(
  `INSERT INTO churches (code,code_fidele,name,nom_ministere,nom_temple,city,country,address,phone,email,status,affiliation_declaree)
   VALUES ('ESC-PF0001','ESC-F-PF0001','Ministère Alpha','Ministère Alpha','Temple Alpha Centre','Abidjan','Côte d’Ivoire','Rue des Jardins Plateau','+2250701020304','contact@alpha.example.ci','active','independante')
   RETURNING id`))[0].id;
const annexeExistante = (await q(
  `INSERT INTO churches (code,code_fidele,name,city,parent_church_id,status)
   VALUES ('ESC-PF0002','ESC-F-PF0002','Alpha Yopougon','Abidjan',$1,'active') RETURNING id`,
  [mere]))[0].id;
async function compte(email, nom, egliseId, role, phone = null) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name,phone) VALUES ($1,$2,$3,$4) RETURNING id`,
    [email, hash, nom, phone]))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, egliseId, role]);
  return u;
}
const pasteurMere = await compte("pasteur@alpha.example.ci", "Jean Alpha", mere, "admin_eglise", "+2250701020304");
await compte("super@plateforme.example.ci", "Super Admin", mere, "super_admin");
const aide = await compte("aide@plateforme.example.ci", "Aide Assistance", mere, "aide_plateforme");
await q(`INSERT INTO acces_plateforme (user_id,droits) VALUES ($1,ARRAY['assistance'])`, [aide]);
const aideChiffres = await compte("chiffres@plateforme.example.ci", "Aide Chiffres", mere, "aide_plateforme");
await q(`INSERT INTO acces_plateforme (user_id,droits) VALUES ($1,ARRAY['chiffres'])`, [aideChiffres]);
await compte("admin-autre@example.ci", "Admin Autre", annexeExistante, "admin_eglise");
await q(
  `INSERT INTO members (church_id,user_id,matricule,full_name,phone,email,fonction,status)
   VALUES ($1,$2,'M-PF-0001','Jean Alpha','+2250701020304','pasteur@alpha.example.ci','Pasteur Principal','actif')`,
  [mere, pasteurMere]);
await q(
  `INSERT INTO members (church_id,matricule,full_name,status) VALUES
     ($1,'M-PF-0002','Membre Mère','actif'),
     ($2,'M-PF-0003','Membre Annexe 1','actif'),
     ($2,'M-PF-0004','Membre Annexe 2','actif'),
     ($2,'M-PF-0005','Membre Annexe 3','actif')`,
  [mere, annexeExistante]);

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3197", DATABASE_URL: DB, JWT_SECRET: "test-secret-pare-feu-32-caracteres-min" },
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
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: corps === undefined ? undefined : JSON.stringify(corps),
    });
    const texte = await r.text();
    let json = null;
    try { json = JSON.parse(texte); } catch {}
    return { status: r.status, json, texte };
  };
  async function login(email, plateforme = false) {
    const r = await appel("POST", "/auth/login", null, {
      email, password: "Test1234!", ...(plateforme ? { plateforme: true } : {}),
    });
    if (r.status !== 200) throw new Error(`login ${email}: ${r.texte}`);
    return r.json.token;
  }
  const tokSuper = await login("super@plateforme.example.ci", true);
  const tokAide = await login("aide@plateforme.example.ci", true);
  const tokChiffres = await login("chiffres@plateforme.example.ci", true);
  const tokAdmin = await login("admin-autre@example.ci");
  const inscription = (eglise, admin) => ({ eglise, admin, channel: "web", confirmation_13_ans_plus: true });
  const compteExiste = async (email) =>
    (await q(`SELECT id FROM users WHERE lower(email)=lower($1)`, [email])).length > 0;

  console.log("Exact, variantes accents ponctuation espaces majuscules :");
  let r = await appel("POST", "/auth/register", null, inscription(
    { name: "  MINISTERE   ALPHA !! ", city: "Bouaké", affiliation: "independante" },
    { full_name: "Fraudeur Exact", email: "exact@example.ci", password: "Test1234!" },
  ));
  check("409 pare_feu_ministere niveau exact",
    r.status === 409 && r.json?.error === "pare_feu_ministere" &&
    r.json?.pare_feu?.niveau === "exact" &&
    r.json?.pare_feu?.signaux?.includes("nom_exact"),
    r.texte);
  check("ministère id nom ville pays et choix",
    r.json?.pare_feu?.ministere?.id === mere &&
    r.json?.pare_feu?.ministere?.ville === "Abidjan" &&
    typeof r.json?.pare_feu?.ministere?.pays === "string" &&
    JSON.stringify(r.json?.pare_feu?.choix) === JSON.stringify(["annexe", "distincte"]),
    r.texte);
  check("aucun compte ni église créés",
    !(await compteExiste("exact@example.ci")) &&
    (await q(`SELECT id FROM churches WHERE name LIKE '%ALPHA !!%'`)).length === 0);

  console.log("Ancien client évalué sur le nom d'église :");
  r = await appel("POST", "/auth/register", null, inscription(
    { name: "Ministere Alpha", city: "Abidjan" },
    { full_name: "Ancien Client", email: "ancien@example.ci", password: "Test1234!" },
  ));
  check("409 exact sans affiliation ni nom_ministere",
    r.status === 409 && r.json?.pare_feu?.niveau === "exact", r.texte);

  console.log("Semblable fort avec signaux :");
  r = await appel("POST", "/auth/register", null, inscription(
    { name: "Église Alpha", city: "Abidjan", phone: "07 01 02 03 04", affiliation: "independante" },
    { full_name: "Alpha Jean", email: "fort@example.ci", phone: "+2250506070809", password: "Test1234!" },
  ));
  check("409 niveau fort, téléphone pasteur ville",
    r.status === 409 && r.json?.pare_feu?.niveau === "fort" &&
    r.json?.pare_feu?.signaux?.includes("telephone") &&
    r.json?.pare_feu?.signaux?.includes("pasteur") &&
    r.json?.pare_feu?.signaux?.includes("ville"),
    r.texte);
  check("aucun compte créé", !(await compteExiste("fort@example.ci")));

  console.log("Trois signaux, nom différent :");
  r = await appel("POST", "/auth/register", null, inscription(
    { name: "Ministère Oméga", city: "Abidjan", email: "contact@alpha.example.ci",
      adresse: "rue des jardins, plateau", affiliation: "independante" },
    { full_name: "Jean Alpha", email: "signaux@example.ci", password: "Test1234!" },
  ));
  check("409 fort courriel pasteur adresse ville",
    r.status === 409 && r.json?.pare_feu?.niveau === "fort" &&
    r.json?.pare_feu?.signaux?.length >= 3, r.texte);

  console.log("Semblable faible, passe :");
  r = await appel("POST", "/auth/register", null, inscription(
    { name: "Ministère Alpha International", nom_ministere: "Ministère Alpha International",
      nom_temple: "Temple de Bouaké", city: "Bouaké", affiliation: "independante",
      adresse: "Quartier Commerce Bouaké" },
    { full_name: "Pasteur Faible", email: "faible@example.ci", phone: "+2250506070810", password: "Test1234!" },
  ));
  check("201 inscription semblable sans signaux", r.status === 201, r.texte);
  const faible = (await q(
    `SELECT affiliation_declaree, nom_ministere, nom_temple, address FROM churches WHERE id=$1`,
    [r.json?.church?.id]))[0];
  check("déclaration affiliation et noms stockés",
    faible?.affiliation_declaree === "independante" &&
    faible?.nom_ministere === "Ministère Alpha International" &&
    faible?.nom_temple === "Temple de Bouaké" &&
    faible?.address === "Quartier Commerce Bouaké",
    JSON.stringify(faible));

  console.log("Demande annexe :");
  const payloadAnnexe = {
    ...inscription(
      { name: "Ministère Alpha", nom_ministere: "Ministère Alpha",
        nom_temple: "Temple Alpha Yopougon", city: "Abidjan", affiliation: "annexe" },
      { full_name: "Pasteur Annexe", email: "annexe-demande@example.ci",
        phone: "+2250506070811", password: "Test1234!" },
    ),
    type: "annexe",
    mere_id: mere,
    membres_estimes: 20,
    preuves: ["Lettre de la mère", "Statuts du ministère"],
    document: { nom: "lettre-mere.pdf", base64: Buffer.from("preuve annexe").toString("base64") },
  };
  r = await appel("POST", "/auth/pare-feu/demandes", null, payloadAnnexe);
  check("201 demande en_attente type annexe délai 48 h",
    r.status === 201 && r.json?.demande?.statut === "en_attente" &&
    r.json?.demande?.type === "annexe" && r.json?.demande?.delai_heures === 48,
    r.texte);
  const demandeAnnexe = r.json?.demande?.id;
  check("aucun compte ni église avant décision",
    !(await compteExiste("annexe-demande@example.ci")) &&
    (await q(`SELECT id FROM churches WHERE nom_temple='Temple Alpha Yopougon'`)).length === 0);
  r = await appel("POST", "/auth/pare-feu/demandes", null, payloadAnnexe);
  check("doublon demande même courriel 409",
    r.status === 409 && r.json?.error === "doublon_demande", r.texte);
  r = await appel("POST", "/auth/pare-feu/demandes", null, {
    ...payloadAnnexe,
    admin: { ...payloadAnnexe.admin, email: "pasteur@alpha.example.ci" },
  });
  check("courriel déjà compte 409 email_taken",
    r.status === 409 && r.json?.error === "email_taken", r.texte);
  r = await appel("POST", "/auth/pare-feu/demandes", null, {
    ...payloadAnnexe,
    admin: { ...payloadAnnexe.admin, email: "gros-doc@example.ci" },
    document: { nom: "gros.pdf", base64: Buffer.alloc(2 * 1024 * 1024 + 1).toString("base64") },
  });
  check("document plus de 2 Mo refusé 400", r.status === 400, String(r.status));

  console.log("Lecture Plateforme et isolation :");
  r = await appel("GET", "/plateforme/pare-feu", tokAdmin);
  check("admin église refusé 403", r.status === 403, String(r.status));
  r = await appel("GET", "/plateforme/pare-feu", tokChiffres);
  check("aide sans assistance refusée 403", r.status === 403, String(r.status));
  r = await appel("GET", "/plateforme/pare-feu?statut=en_attente", tokAide);
  check("aide assistance liste la demande",
    r.status === 200 && r.json?.items?.some((d) => d.id === demandeAnnexe), r.texte);
  r = await appel("GET", `/plateforme/pare-feu/${demandeAnnexe}`, tokSuper);
  const detail = r.json?.demande;
  check("détail signaux preuves document_nom",
    r.status === 200 && detail?.signaux?.includes("nom_exact") &&
    detail?.preuves?.length === 2 && detail?.document_nom === "lettre-mere.pdf",
    r.texte);
  check("compteur mère annexes ensemble estimés total plafond 50",
    detail?.compteur?.annexes === 1 &&
    detail?.compteur?.membres_actuels === 5 &&
    detail?.compteur?.membres_estimes === 20 &&
    detail?.compteur?.total_estime === 25 &&
    detail?.compteur?.plafond === 50,
    JSON.stringify(detail?.compteur));
  check("jamais empreinte ni contenu document",
    !r.texte.includes("mot_de_passe_hash") &&
    !r.texte.includes("document_base64") &&
    !r.texte.includes("document_contenu") &&
    !r.texte.includes("$argon2"));

  console.log("Décision annexe acceptée :");
  r = await appel("POST", `/plateforme/pare-feu/${demandeAnnexe}/decision`, tokAide,
    { decision: "accepter" });
  check("aide ne décide pas, 403", r.status === 403, String(r.status));
  r = await appel("POST", `/plateforme/pare-feu/${demandeAnnexe}/decision`, tokSuper,
    { decision: "accepter" });
  check("super_admin accepte 200", r.status === 200 && r.json?.demande?.statut === "acceptee", r.texte);
  const egliseAnnexe = r.json?.eglise?.id;
  check("annexe parent mère",
    r.json?.eglise?.parent_church_id === mere, r.texte);
  check("aucun essai propre, compteur commun",
    (await q(`SELECT id FROM abonnements WHERE church_id=$1`, [egliseAnnexe])).length === 0);
  const fondateur = (await q(
    `SELECT cu.role, m.fonction, m.status FROM church_users cu
       JOIN users u ON u.id=cu.user_id
       LEFT JOIN members m ON m.id=u.member_id
      WHERE cu.church_id=$1 AND u.email='annexe-demande@example.ci'`,
    [egliseAnnexe]))[0];
  check("user admin membre fondateur Pasteur Principal",
    fondateur?.role === "admin_eglise" &&
    fondateur?.fonction === "Pasteur Principal" &&
    fondateur?.status === "actif",
    JSON.stringify(fondateur));
  check("catalogues amorcés",
    (await q(`SELECT id FROM departements WHERE church_id=$1`, [egliseAnnexe])).length > 0);
  r = await appel("GET", `/plateforme/pare-feu/${demandeAnnexe}`, tokSuper);
  check("compteur ensemble inclut le fondateur annexe",
    r.json?.demande?.compteur?.annexes === 2 &&
    r.json?.demande?.compteur?.membres_actuels === 6,
    JSON.stringify(r.json?.demande?.compteur));
  r = await appel("POST", `/plateforme/pare-feu/${demandeAnnexe}/decision`, tokSuper,
    { decision: "accepter" });
  check("statut final rejoué 409, pas de doublon",
    r.status === 409 &&
    (await q(`SELECT id FROM churches WHERE nom_temple='Temple Alpha Yopougon'`)).length === 1,
    r.texte);
  check("audit décision acceptée",
    (await q(`SELECT id FROM audit_logs WHERE action='pare_feu.demande_acceptee'`)).length === 1);

  console.log("Demande distincte refusée :");
  const payloadDistincte = {
    ...inscription(
      { name: "Ministère Alpha", nom_ministere: "Ministère Alpha",
        nom_temple: "Temple Alpha Refusé", city: "Abidjan", affiliation: "independante" },
      { full_name: "Pasteur Refusé", email: "distincte-refusee@example.ci",
        phone: "+2250506070812", password: "Test1234!" },
    ),
    type: "distincte",
    mere_id: mere,
    membres_estimes: 10,
    preuves: ["Récépissé association"],
  };
  r = await appel("POST", "/auth/pare-feu/demandes", null, payloadDistincte);
  check("201 demande distincte en_attente", r.status === 201, r.texte);
  const demandeRefusee = r.json?.demande?.id;
  r = await appel("POST", `/plateforme/pare-feu/${demandeRefusee}/decision`, tokSuper,
    { decision: "refuser" });
  check("refus sans motif 400", r.status === 400 && r.json?.error === "motif_requis", r.texte);
  r = await appel("POST", `/plateforme/pare-feu/${demandeRefusee}/decision`, tokSuper,
    { decision: "refuser", motif: "Preuves insuffisantes" });
  check("refus 200 motif gardé",
    r.status === 200 && r.json?.demande?.statut === "refusee" &&
    r.json?.demande?.motif_refus === "Preuves insuffisantes",
    r.texte);
  check("refus aucun compte ni église",
    !(await compteExiste("distincte-refusee@example.ci")) &&
    (await q(`SELECT id FROM churches WHERE nom_temple='Temple Alpha Refusé'`)).length === 0);
  r = await appel("POST", `/plateforme/pare-feu/${demandeRefusee}/decision`, tokSuper,
    { decision: "refuser", motif: "Encore" });
  check("refus final rejoué 409", r.status === 409, String(r.status));

  console.log("Demande distincte acceptée, essai gratuit :");
  r = await appel("POST", "/auth/pare-feu/demandes", null, {
    ...payloadDistincte,
    eglise: { ...payloadDistincte.eglise, nom_temple: "Temple Alpha Distinct" },
    admin: { ...payloadDistincte.admin, email: "distincte-acceptee@example.ci",
             phone: "+2250506070813" },
  });
  check("201 demande distincte", r.status === 201, r.texte);
  const demandeDistincte = r.json?.demande?.id;
  r = await appel("POST", `/plateforme/pare-feu/${demandeDistincte}/decision`, tokSuper,
    { decision: "accepter" });
  check("distincte acceptée sans parent",
    r.status === 200 && r.json?.eglise?.parent_church_id === null, r.texte);
  const essai = (await q(
    `SELECT statut, plan_code, membres_max FROM abonnements WHERE church_id=$1`,
    [r.json?.eglise?.id]))[0];
  check("essai gratuit plafond 50",
    essai?.statut === "gratuit" && essai?.plan_code === "gratuit" &&
    Number(essai?.membres_max) === 50,
    JSON.stringify(essai));

  console.log(`\n${ok} OK, ${ko} KO`);
  process.exitCode = ko === 0 ? 0 : 1;
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch { server.kill(); }
  await db.end();
}
