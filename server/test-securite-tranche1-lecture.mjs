/* Test local tranche sécurité 1 (20/12/2026) — lecture et isolation.
 * Base PostgreSQL 16 de test seulement, jamais Render.
 * Usage : DATABASE_URL=<redacted>
 *   node test-securite-tranche1-lecture.mjs
 * La base doit être créée vide ; le script applique db/schema.sql puis les
 * migrations, démarre l'API (PORT 3107) et exerce les routes.
 */
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3107";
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
for (const f of readdirSync("../db/migrations").sort()) {
  if (f.endsWith(".sql")) await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
}
const hash = await argon2.hash("Test1234!");
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const churchA = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-SEC1-A','ESC-F-SEC1A','Église Sec A','active') RETURNING id`))[0].id;
const churchB = (await q(`INSERT INTO churches (code,code_fidele,name,status) VALUES ('ESC-SEC1-B','ESC-F-SEC1B','Église Sec B','active') RETURNING id`))[0].id;

async function user(email, church, role, memberId = null) {
  const u = (await q(
    `INSERT INTO users (email,password_hash,full_name,member_id) VALUES ($1,$2,$3,$4) RETURNING id`,
    [email, hash, email, memberId],
  ))[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [u, church, role]);
  return u;
}
async function member(church, matricule, nom, extra = {}) {
  return (await q(
    `INSERT INTO members (church_id,matricule,full_name,status,phone,email,birth_date)
     VALUES ($1,$2,$3,'actif',$4,$5,$6) RETURNING id`,
    [church, matricule, nom, extra.phone ?? null, extra.email ?? null, extra.birth ?? null],
  ))[0].id;
}

const ficheMembre = await member(churchA, "M-AA-010190-01", "MEMBRE SIMPLE", { phone: "+2250700000001", email: "membre@test.ci", birth: "1990-01-01" });
const ficheAutre = await member(churchA, "M-BB-020292-01", "AUTRE FIDELE", { phone: "+2250700000002", email: "autre@test.ci", birth: "1992-02-02" });
const parentA = await member(churchA, "P-SEC1", "PARENT SEC");
const enfantA = await member(churchA, "E-SEC1", "ENFANT SEC");
await q(`INSERT INTO liens_parent_enfant (church_id,parent_member_id,enfant_member_id,lien,statut) VALUES ($1,$2,$3,'pere','valide')`, [churchA, parentA, enfantA]);

const adminA = await user("admin-sec@test.ci", churchA, "admin_eglise");
await user("tresorier-sec@test.ci", churchA, "tresorier");
await user("responsable-sec@test.ci", churchA, "responsable_culte");
const membreA = await user("membre-sec@test.ci", churchA, "membre", ficheMembre);
await user("admin-secb@test.ci", churchB, "admin_eglise");

// Données sensibles église A et B.
const benefA = (await q(`INSERT INTO beneficiaires (church_id,nom,telephone,adresse,besoin) VALUES ($1,'BENEF A','+2250700000010','Adresse A','Besoin medical A') RETURNING id`, [churchA]))[0].id;
await q(`INSERT INTO beneficiaires (church_id,nom,telephone,besoin) VALUES ($1,'BENEF B','+2250700000020','Besoin B')`, [churchB]);
await q(`INSERT INTO aides (church_id,beneficiaire_id,type_aide,montant_fcfa,description) VALUES ($1,$2,'medical',50000,'Aide A')`, [churchA, benefA]);
await q(`INSERT INTO documents (church_id,titre,categorie,sens) VALUES ($1,'Courrier confidentiel','courrier','entrant')`, [churchA]);
await q(`INSERT INTO proces_verbaux (church_id,contenu,statut) VALUES ($1,'PV confidentiel du conseil','brouillon')`, [churchA]);
await q(`INSERT INTO reunions_conseil (church_id,titre,date_reunion,ordre_du_jour) VALUES ($1,'Conseil secret','2026-12-20','Ordre secret')`, [churchA]);
await q(`INSERT INTO depenses (church_id,montant_fcfa,motif) VALUES ($1,75000,'Depense A')`, [churchA]);
await q(`INSERT INTO caisse_mouvements (church_id,type,montant_fcfa,motif) VALUES ($1,'entree',100000,'Caisse A')`, [churchA]);
await q(`INSERT INTO messages_internes (church_id,expediteur_id,destinataire_id,sujet,corps) VALUES ($1,$2,$3,'Pour le membre','Corps pour membre')`, [churchA, adminA, membreA]);
const msgGestion = (await q(`INSERT INTO messages_internes (church_id,expediteur_id,destinataire_id,sujet,corps) VALUES ($1,$2,NULL,'Gestion seulement','Corps gestion') RETURNING id`, [churchA, adminA]))[0].id;
const campagne = (await q(`INSERT INTO campagnes (church_id,nom,objectif_fcfa,date_debut,date_fin,statut,visible_membres) VALUES ($1,'Campagne A',1000000,'2026-12-01','2026-12-31','active',true) RETURNING id`, [churchA]))[0].id;
await q(`INSERT INTO contributions (church_id,member_id,campagne_id,type,amount_fcfa,status,payment_method) VALUES ($1,$2,$3,'don',25000,'confirme','especes')`, [churchA, ficheAutre, campagne]);
await q(`INSERT INTO enfants_ecodim (church_id,nom,parent_nom,telephone) VALUES ($1,'ENFANT ECODIM','PARENT SEC','+2250700000030')`, [churchA]);
await q(`INSERT INTO autorisations_sorties (church_id,enfant_member_id,parent_member_id,activite,date_sortie) VALUES ($1,$2,$3,'Sortie A','2026-12-25')`, [churchA, enfantA, parentA]);

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: { ...process.env, PORT: "3107", DATABASE_URL: DB, JWT_SECRET: "test-secret-tranche1-32-caracteres" },
  stdio: "ignore", detached: true,
});
try {
  for (let i = 0; i < 40; i++) { try { const r = await fetch(`${BASE}/sante`); if (r.ok) break; } catch {} await sleep(500); }
  async function login(email) {
    const r = await fetch(`${BASE}/auth/login`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password: "Test1234!" }) });
    const j = await r.json();
    if (!r.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
    return j.token;
  }
  const tokAdmin = await login("admin-sec@test.ci");
  const tokTres = await login("tresorier-sec@test.ci");
  const tokResp = await login("responsable-sec@test.ci");
  const tokMembre = await login("membre-sec@test.ci");
  const tokAdminB = await login("admin-secb@test.ci");
  const H = (t) => ({ "Content-Type": "application/json", Authorization: `Bearer ${t}` });
  const get = async (path, tok) => {
    const r = await fetch(`${BASE}${path}`, { headers: H(tok) });
    const txt = await r.text();
    let j; try { j = JSON.parse(txt); } catch { j = txt; }
    return { status: r.status, j, txt };
  };

  console.log("Gouvernance : membre refusé, gestion servie");
  for (const path of ["/beneficiaires", "/aides", "/documents", "/proces-verbaux", "/reunions-conseil", "/decisions", "/mandats"]) {
    const m = await get(path, tokMembre);
    check(`membre 403 ${path}`, m.status === 403, String(m.status));
    const a = await get(path, tokAdmin);
    check(`admin 200 ${path}`, a.status === 200, String(a.status));
  }
  check("trésorier 200 /beneficiaires", (await get("/beneficiaires", tokTres)).status === 200);
  check("trésorier 200 /aides", (await get("/aides", tokTres)).status === 200);
  check("trésorier 403 /proces-verbaux", (await get("/proces-verbaux", tokTres)).status === 403);
  check("responsable 200 /proces-verbaux", (await get("/proces-verbaux", tokResp)).status === 200);
  const benefB = await get("/beneficiaires", tokAdminB);
  check("isolation : admin B ne voit que B", benefB.status === 200 && benefB.txt.includes("BENEF B") && !benefB.txt.includes("BENEF A"), benefB.txt.slice(0, 200));

  console.log("Finances lecture : membre refusé");
  for (const path of ["/depenses", "/caisse-mouvements", "/finances/caisse", "/budgets", "/budgets-mensuels", "/plan-comptable/rapport", "/plan-comptable/suivi-mensuel"]) {
    check(`membre 403 ${path}`, (await get(path, tokMembre)).status === 403);
    check(`trésorier 200 ${path}`, (await get(path, tokTres)).status === 200);
  }

  console.log("Annuaire : coordonnées des autres masquées pour membre");
  const annuaire = await get("/membres?limit=100", tokMembre);
  const autre = annuaire.j.membres.find((m) => m.id === ficheAutre);
  const moi = annuaire.j.membres.find((m) => m.id === ficheMembre);
  check("annuaire membre 200", annuaire.status === 200);
  check("autre : phone/email/birth masqués", autre && autre.phone === null && autre.email === null && autre.birth_date === null, JSON.stringify(autre));
  check("propre fiche complète", moi && moi.phone === "+2250700000001", JSON.stringify(moi));
  const fiche = await get(`/membres/${ficheAutre}`, tokMembre);
  check("fiche autre masquée", fiche.status === 200 && fiche.j.phone === null && fiche.j.email === null);
  const ficheAdmin = await get(`/membres/${ficheAutre}`, tokAdmin);
  check("fiche admin complète", ficheAdmin.status === 200 && ficheAdmin.j.phone === "+2250700000002");

  console.log("Messages internes : bornés expéditeur/destinataire");
  const msgs = await get("/messages-internes", tokMembre);
  check("membre voit son message", msgs.status === 200 && msgs.txt.includes("Corps pour membre"), msgs.txt.slice(0, 200));
  check("membre ne voit pas le message gestion", !msgs.txt.includes("Corps gestion"));
  check("membre 404 détail message gestion", (await get(`/messages-internes/${msgGestion}`, tokMembre)).status === 404);
  const msgsAdmin = await get("/messages-internes", tokAdmin);
  check("admin voit tout", msgsAdmin.status === 200 && msgsAdmin.txt.includes("Corps gestion"));

  console.log("Campagne : donateurs nominatifs hors membre");
  const campMembre = await get(`/campagnes/${campagne}`, tokMembre);
  check("membre : agrégat sans donateurs", campMembre.status === 200 && campMembre.j.campagne.total_collecte === 25000 && campMembre.j.contributions.length === 0, campMembre.txt.slice(0, 200));
  const campAdmin = await get(`/campagnes/${campagne}`, tokAdmin);
  check("admin : donateurs nominatifs", campAdmin.status === 200 && campAdmin.j.contributions.length === 1 && campAdmin.j.contributions[0].membre_nom === "AUTRE FIDELE");

  console.log("Enfants : lecture personnel seulement");
  for (const path of ["/checkins-enfants/jour", "/ecodim/enfants", "/autorisations-sorties", "/liens-parent-enfant"]) {
    check(`membre 403 ${path}`, (await get(path, tokMembre)).status === 403);
    check(`responsable 200 ${path}`, (await get(path, tokResp)).status === 200);
  }

  console.log("Sortie enfant : secret exigé, essais verrouillés");
  let r = await fetch(`${BASE}/checkins-enfants/checkin`, {
    method: "POST", headers: H(tokResp),
    body: JSON.stringify({ enfant_member_id: enfantA, parent_member_id: parentA, code_parent: "P-SEC1", code_enfant: "KIDS-SEC1", salle: "Salle 1", allergie: "Arachides" }),
  });
  let d = await r.json();
  check("check-in 201 avec secret renvoyé une fois", r.status === 201 && typeof d.secret_sortie === "string" && !("secret_sortie_hash" in d), `${r.status} ${JSON.stringify(d)}`);
  const checkinId = d.id;
  const secret = d.secret_sortie;
  const jour = await get("/checkins-enfants/jour", tokResp);
  check("liste jour sans hachage ni secret", jour.status === 200 && !jour.txt.includes("secret_sortie"), jour.txt.slice(0, 200));
  const sortie = async (secretEssai) => {
    const rr = await fetch(`${BASE}/checkins-enfants/${checkinId}/sortie`, {
      method: "POST", headers: H(tokResp),
      body: JSON.stringify({ code_enfant: "KIDS-SEC1", code_parent: "P-SEC1", secret_sortie: secretEssai }),
    });
    return rr.status;
  };
  check("sortie sans le bon secret refusée 403", (await sortie("AAAA-AAAA")) === 403);
  check("sortie matricule seul (secret faux) refusée", (await sortie("P-SEC1")) === 403);
  await sortie("BBBB-BBBB"); await sortie("CCCC-CCCC");
  check("5e essai raté : verrou 429", (await sortie("DDDD-DDDD")) === 429);
  check("bon secret refusé pendant le verrou 429", (await sortie(secret)) === 429);
  await q(`UPDATE checkins_enfants SET verrou_sortie_jusqua = now() - interval '1 minute' WHERE id = $1`, [checkinId]);
  check("après expiration du verrou, bon secret accepté 200", (await sortie(secret)) === 200);

  console.log("Inscription libre conservée, lecture bornée");
  r = await fetch(`${BASE}/auth/inscription-par-code`, {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ nom_prenom: "NOUVEAU FIDELE", email: "nouveau-sec@test.ci", mot_de_passe: "Test1234!", eglise_id: churchA, confirmation_13_ans_plus: true }),
  });
  d = await r.json();
  check("inscription libre 201", r.status === 201 && d.lie === true, `${r.status} ${JSON.stringify(d).slice(0, 200)}`);
  const tokNouveau = d.token;
  check("nouveau membre 403 gouvernance", (await get("/beneficiaires", tokNouveau)).status === 403);
  check("nouveau membre 403 enfants jour", (await get("/checkins-enfants/jour", tokNouveau)).status === 403);
  const ann2 = await get("/membres?limit=100", tokNouveau);
  check("nouveau membre annuaire masqué", ann2.status === 200 && !ann2.txt.includes("+2250700000002"));

  console.log("Oracle public codes secrets fermé");
  const partiel = await get("/public/recherche-eglises?q=ESC-F-SEC", null);
  check("sous-chaîne code fidèle sans résultat", partiel.status === 200 && !partiel.txt.includes("ESC-SEC1-A"), partiel.txt.slice(0,200));
  const exact = await get("/public/recherche-eglises?q=ESC-F-SEC1A", null);
  check("code fidèle exact reconnu, jamais renvoyé", exact.status === 200 && exact.txt.includes("ESC-SEC1-A") && !exact.txt.includes("ESC-F-SEC1A"), exact.txt.slice(0,200));
  const ticket = await fetch(`${BASE}/auth/ticket-url`, { method: "POST", headers: H(tokAdmin) });
  const ticketJson = await ticket.json();
  check("ticket URL court émis", ticket.status === 200 && typeof ticketJson.ticket === "string" && ticketJson.expires_in === 600);
  const ticketSession = await fetch(`${BASE}/moi/eglise`, { headers: { Authorization: `Bearer ${ticketJson.ticket}` } });
  check("ticket refusé comme JWT session", ticketSession.status === 401);

  console.log(`\n${ok} OK, ${ko} KO`);
  process.exitCode = ko === 0 ? 0 : 1;
} finally {
  try { process.kill(-server.pid, "SIGTERM"); } catch { server.kill(); }
  await db.end();
}
