/* Test cycle de vie église type Facebook.
 * Base PostgreSQL éphémère seulement, données fictives.
 * DATABASE_URL manquant fait échouer le script.
 * Usage depuis server : DATABASE_URL=<redacted> node test-cycle-eglise.mjs
 */
import { spawn, spawnSync } from "node:child_process";
import { createHmac } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { Client } from "pg";
import argon2 from "argon2";

const DB = process.env.DATABASE_URL;
const BASE = "http://127.0.0.1:3107";
if (!DB) throw new Error("DATABASE_URL manquant");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ok = 0;
let ko = 0;
function check(nom, cond, extra = "") {
  if (cond) {
    ok++;
    console.log(`  OK  ${nom}`);
  } else {
    ko++;
    console.log(`  KO  ${nom} ${extra}`);
  }
}

const db = new Client({ connectionString: DB });
await db.connect();
await db.query(readFileSync("../db/schema.sql", "utf8"));
for (const f of readdirSync("../db/migrations").sort()) {
  if (f.endsWith(".sql")) {
    await db.query(readFileSync(`../db/migrations/${f}`, "utf8"));
  }
}
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const hash = await argon2.hash("Test1234!");
const church = async (code, name, parent = null) =>
  (
    await q(
      `INSERT INTO churches (code,code_fidele,name,city,status,parent_church_id)
       VALUES ($1,$2,$3,'Bingerville','active',$4) RETURNING id`,
      [code, `ESC-F-${code.slice(4)}`, name, parent],
    )
  )[0].id;
async function user(email, fullName, ch, role) {
  const id = (
    await q(
      `INSERT INTO users (email,password_hash,full_name)
       VALUES ($1,$2,$3) RETURNING id`,
      [email, hash, fullName],
    )
  )[0].id;
  await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,$3)`, [
    id,
    ch,
    role,
  ]);
  return id;
}

const mere = await church("ESC-MERE01", "Église Lumière du Matin");
const tutelle = await church("ESC-TUT001", "Église Grâce Abondante", mere);
const annexeTransfert = await church("ESC-ANN002", "Annexe Transfert", mere);
const annexeSeparee = await church("ESC-ANN003", "Annexe Séparée", mere);
const destination = await church("ESC-DEST01", "Église Source de Vie");
const fraude = await church("ESC-FRA001", "Église Fraude Fictive");
const danger = await church("ESC-DAN001", "Église Danger Fictif");
const mereAnnul = await church("ESC-ANNUL1", "Église Annulation Fictive");
const ordinaire = await church("ESC-ORD001", "Église Ordinaire Fictive");
const annexeOrdinaire = await church("ESC-ORD002", "Annexe Ordinaire Fictive", ordinaire);
const annexeAnnul = await church("ESC-ANNUL2", "Annexe Annulation Fictive", mereAnnul);
const adminMere = await user("admin-mere@cycle.test", "Admin Mère", mere, "admin_eglise");
await user("membre@cycle.test", "Membre Simple", mere, "membre");
const adminTutelle = await user("admin-tutelle@cycle.test", "Admin Tutelle", tutelle, "admin_eglise");
await user("fidele-tutelle@cycle.test", "Fidèle Tutelle", tutelle, "membre");
await user("admin-transfert@cycle.test", "Admin Transfert", annexeTransfert, "admin_eglise");
await user("admin-separee@cycle.test", "Admin Séparée", annexeSeparee, "admin_eglise");
await user("admin-destination@cycle.test", "Admin Destination", destination, "admin_eglise");
await user("admin-fraude@cycle.test", "Admin Fraude", fraude, "admin_eglise");
await user("admin-danger@cycle.test", "Admin Danger", danger, "admin_eglise");
await user("admin-annul@cycle.test", "Admin Annulation", mereAnnul, "admin_eglise");
const adminOrdinaire = await user("admin-ordinaire@cycle.test", "Admin Ordinaire", ordinaire, "admin_eglise");
const superAdmin = await user("super@cycle.test", "Super Admin", mere, "super_admin");
await q(`INSERT INTO church_users (user_id,church_id,role) VALUES ($1,$2,'super_admin')`, [superAdmin, ordinaire]);

for (const [ch, nom] of [
  [mere, "Membre Mère"],
  [tutelle, "Membre Tutelle"],
  [annexeTransfert, "Membre Transfert"],
  [annexeSeparee, "Membre Séparée"],
]) {
  await q(
    `INSERT INTO members (church_id,matricule,full_name,status)
     VALUES ($1,'M-0001',$2,'actif')`,
    [ch, nom],
  );
}
const membreMere = (await q(`SELECT id FROM members WHERE church_id=$1`, [mere]))[0].id;
await q(
  `INSERT INTO contributions
     (church_id,member_id,type,amount_fcfa,payment_method,payment_ref,status)
   VALUES ($1,$2,'dime',1245000,'wave','CYCLE-001','confirme')`,
  [mere, membreMere],
);
await q(
  `INSERT INTO abonnements
     (church_id,plan,plan_code,duree_annees,montant_fcfa,statut,date_debut,date_expiration)
   VALUES ($1,'annuel','mission',1,60000,'actif',CURRENT_DATE,CURRENT_DATE+365)`,
  [mere],
);
await q(
  `INSERT INTO factures_abonnement
     (church_id,numero,montant_fcfa,duree_annees,statut,payee_at)
   VALUES ($1,'FAC-CYCLE-001',60000,1,'payee',now())`,
  [mere],
);
await q(
  `INSERT INTO factures_abonnement
     (church_id,numero,montant_fcfa,duree_annees,statut,payee_at)
   VALUES ($1,'FAC-CYCLE-DANGER',60000,1,'payee',now())`,
  [danger],
);

await q(
  `INSERT INTO abonnements
     (church_id,plan,plan_code,duree_annees,montant_fcfa,statut,date_debut,date_expiration)
   VALUES ($1,'annuel','mission',1,60000,'actif',CURRENT_DATE,CURRENT_DATE+365)`,
  [mereAnnul],
);
await q(
  `INSERT INTO factures_abonnement
     (church_id,numero,montant_fcfa,duree_annees,statut,payee_at)
   VALUES ($1,'FAC-CYCLE-ORDINAIRE',60000,1,'payee',now())`,
  [ordinaire],
);
await q(
  `INSERT INTO documents (church_id,titre,categorie,reference,fichier_url)
   VALUES ($1,'Statuts fictifs','statuts','DOC-ANNUL-1',
           'https://fichiers.example.test/statuts.pdf?signature=NE-PAS-EXPORTER')`,
  [mere],
);

// 2FA admin mère, secret fictif chiffré par helper serveur.
const cleTest = "11".repeat(32);
const chiffre = spawnSync(
  "npx",
  [
    "tsx",
    "-e",
    "import {encryptSecret} from './src/paiements_crypto.ts'; console.log(JSON.stringify(encryptSecret('JBSWY3DPEHPK3PXP')))",
  ],
  {
    cwd: process.cwd(),
    env: { ...process.env, PAYMENT_SECRETS_KEY: cleTest },
    encoding: "utf8",
  },
);
if (chiffre.status !== 0) throw new Error(chiffre.stderr);
const secret = JSON.parse(chiffre.stdout.trim());
await q(
  `INSERT INTO auth_2fa
     (user_id,church_id,secret_chiffre,secret_iv,secret_tag,actif,verified_at)
   VALUES ($1,$2,$3,$4,$5,TRUE,now())`,
  [adminMere, mere, secret.valeur_chiffree, secret.iv, secret.tag],
);
function codeTotp() {
  const compteur = Math.floor(Date.now() / 30000);
  const tampon = Buffer.alloc(8);
  tampon.writeBigUInt64BE(BigInt(compteur));
  const digest = createHmac("sha1", Buffer.from("Hello!\xde\xad\xbe\xef", "binary"))
    .update(tampon)
    .digest();
  const offset = digest[digest.length - 1] & 0x0f;
  const valeur =
    ((digest[offset] & 0x7f) << 24) |
    ((digest[offset + 1] & 0xff) << 16) |
    ((digest[offset + 2] & 0xff) << 8) |
    (digest[offset + 3] & 0xff);
  return String(valeur % 1000000).padStart(6, "0");
}

const server = spawn("npx", ["tsx", "src/index.ts"], {
  cwd: process.cwd(),
  env: {
    ...process.env,
    PORT: "3107",
    DATABASE_URL: DB,
    JWT_SECRET: "test-secret-cycle-eglise-32-caracteres",
    PAYMENT_SECRETS_KEY: cleTest,
    NODE_ENV: "test",
    MAIL_TRANSPORT: "stream",
  },
  stdio: "ignore",
  detached: true,
});

try {
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch(`${BASE}/sante`);
      if (r.ok) break;
    } catch {}
    await sleep(500);
  }
  async function login(email, churchId, plateforme = false) {
    const r = await fetch(`${BASE}/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "Test1234!", church_id: churchId, plateforme }),
    });
    let j = await r.json();
    if (!r.ok && j.error === "code_2fa_requis") {
      const r2 = await fetch(`${BASE}/auth/login`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email,
          password: "Test1234!",
          church_id: churchId,
          code_2fa: codeTotp(),
        }),
      });
      j = await r2.json();
      if (!r2.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
      return j.token;
    }
    if (!r.ok) throw new Error(`login ${email}: ${JSON.stringify(j)}`);
    return j.token;
  }
  const tokMere = await login("admin-mere@cycle.test", mere);
  const tokMembre = await login("membre@cycle.test", mere);
  const tokTutelle = await login("admin-tutelle@cycle.test", tutelle);
  const tokSeparee = await login("admin-separee@cycle.test", annexeSeparee);
  const tokDestination = await login("admin-destination@cycle.test", destination);
  const tokFraude = await login("admin-fraude@cycle.test", fraude);
  const tokAnnul = await login("admin-annul@cycle.test", mereAnnul);
  let tokSuper = await login("super@cycle.test", mere, true);
  const H = (t) => ({
    "Content-Type": "application/json",
    Authorization: `Bearer ${t}`,
  });
  const j = async (r) => {
    const t = await r.text();
    try {
      return JSON.parse(t);
    } catch {
      return t;
    }
  };
  const post = (tok, chemin, body) =>
    fetch(`${BASE}${chemin}`, {
      method: "POST",
      headers: H(tok),
      body: JSON.stringify(body),
    });
  const count = async (sql, p = []) =>
    (await q(`SELECT count(*)::int AS n FROM (${sql}) s`, p))[0].n;

  console.log("Rôles et anciennes portes :");
  let r = await fetch(`${BASE}/eglise/cycle`, { headers: H(tokMembre) });
  check("fidèle cycle refusé 403", r.status === 403, `${r.status}`);
  r = await post(tokMere, "/admin/supprimer-eglise", { eglise_id: tutelle, confirmer: true });
  check("mère ne supprime plus tutelle 403", r.status === 403, `${r.status}`);
  check("tutelle intacte après refus mère", (await count(`SELECT id FROM churches WHERE id='${tutelle}'`)) === 1);
  r = await post(tokMere, "/admin/supprimer-eglise", { confirmer: true });
  check("confirmation immédiate retirée 409", r.status === 409, `${r.status}`);
  r = await post(tokSuper, "/admin/supprimer-eglise", { eglise_id: tutelle, confirmer: true });
  check("Plateforme ancienne porte refusée 403", r.status === 403, `${r.status}`);

  console.log("Aperçu chiffres réels et export :");
  r = await fetch(`${BASE}/eglise/cycle`, { headers: H(tokMere) });
  let d = await j(r);
  check("aperçu mère 200", r.status === 200, `${r.status} ${JSON.stringify(d)}`);
  check(
    "chiffres réels membres annexes factures finances",
    d.chiffres?.membres === 1 &&
      d.chiffres?.annexes === 3 &&
      d.chiffres?.factures_legales === 1 &&
      d.chiffres?.finances_fcfa === 1245000,
    JSON.stringify(d.chiffres),
  );
  check("2FA active signalée", d.double_authentification_active === true);
  r = await fetch(`${BASE}/eglise/cycle/export`, { headers: H(tokMere) });
  const exportTexte = await r.text();
  check("export 200 complet", r.status === 200 && exportTexte.includes("Membre Mère"));
  check(
    "export sans secrets",
    !exportTexte.includes("password_hash") &&
      !exportTexte.includes("secret_chiffre") &&
      !exportTexte.includes("JBSWY3DPEHPK3PXP") &&
      !exportTexte.includes("NE-PAS-EXPORTER"),
  );
  const exportJson = JSON.parse(exportTexte);
  check(
    "export manifeste documents références expurgées",
    exportJson.binaires_non_inclus === true &&
      exportJson.documents_references?.some(
        (x) =>
          x.table === "documents" &&
          x.reference === "https://fichiers.example.test/statuts.pdf" &&
          /^[0-9a-f]{64}$/.test(x.empreinte_reference),
      ),
    JSON.stringify(exportJson.documents_references),
  );

  console.log("Désactivation tutelle :");
  r = await post(tokTutelle, "/eglise/cycle/desactiver", {
    mot_de_passe: "mauvais",
    duree: "30_jours",
  });
  check("mauvais mot de passe 401", r.status === 401, `${r.status}`);
  r = await post(tokTutelle, "/eglise/cycle/desactiver", {
    mot_de_passe: "Test1234!",
    duree: "7_jours",
  });
  check("désactivation 200", r.status === 200, `${r.status} ${await r.text()}`);
  r = await fetch(`${BASE}/public/recherche-eglises?q=${encodeURIComponent("Grâce Abondante")}`);
  d = await j(r);
  check(
    "désactivée masquée recherche publique",
    !JSON.stringify(d).includes(tutelle),
    JSON.stringify(d),
  );
  r = await post(tokTutelle, "/membres", { full_name: "Écriture Bloquée" });
  d = await j(r);
  check("écriture bloquée désactivée 403", r.status === 403 && d.error === "eglise_masquee", `${r.status} ${JSON.stringify(d)}`);
  r = await post(tokTutelle, "/eglise/cycle/reactiver", { mot_de_passe: "Test1234!" });
  check("réactivation 200", r.status === 200, `${r.status}`);

  console.log("Tutelle supprime propre église, grâce et annulation :");
  r = await post(tokTutelle, "/eglise/cycle/suppression", {
    confirmation: true,
    mot_de_passe: "Test1234!",
    nom_exact: "Mauvais nom",
    export_fait: false,
    annexes: [],
  });
  check("nom exact refusé 400", r.status === 400, `${r.status}`);
  r = await post(tokTutelle, "/eglise/cycle/suppression", {
    confirmation: true,
    mot_de_passe: "Test1234!",
    nom_exact: "Église Grâce Abondante",
    raison: "Fermeture définitive",
    export_fait: false,
    annexes: [],
  });
  d = await j(r);
  check("suppression tutelle grâce 200", r.status === 200 && d.delai_grace_jours === 30, `${r.status} ${JSON.stringify(d)}`);
  check(
    "mère notifiée seulement",
    (await count(`SELECT id FROM notifications WHERE church_id='${mere}' AND type='tutelle_suppression_notifiee'`)) === 1,
  );
  check(
    "membres tutelle notifiés",
    (await count(`SELECT id FROM notifications WHERE church_id='${tutelle}' AND type='suppression_eglise_grace'`)) >= 1,
  );
  r = await post(tokTutelle, "/eglise/cycle/suppression/annuler", {
    mot_de_passe: "Test1234!",
  });
  check("annulation grâce 200", r.status === 200, `${r.status}`);
  check(
    "tutelle restaurée active",
    (await q(`SELECT cycle_etat,status::text AS status FROM churches WHERE id=$1`, [tutelle]))[0]
      .cycle_etat === "active",
  );

  console.log("Annulation mère, annexe et abonnement restaurés :");
  r = await post(tokAnnul, "/eglise/cycle/suppression", {
    confirmation: true,
    mot_de_passe: "Test1234!",
    nom_exact: "Église Annulation Fictive",
    export_fait: true,
    annexes: [{ id: annexeAnnul, action: "detacher" }],
  });
  check("suppression mère annulation grâce 200", r.status === 200, `${r.status}`);
  check(
    "annexe détachée pendant grâce",
    (await q(`SELECT parent_church_id FROM churches WHERE id=$1`, [annexeAnnul]))[0]
      .parent_church_id === null,
  );
  r = await post(tokAnnul, "/eglise/cycle/suppression/annuler", {
    mot_de_passe: "Test1234!",
  });
  d = await j(r);
  check(
    "annulation rattache annexe",
    r.status === 200 &&
      d.annexes_rattachees?.includes(annexeAnnul) &&
      (await q(`SELECT parent_church_id FROM churches WHERE id=$1`, [annexeAnnul]))[0]
        .parent_church_id === mereAnnul,
    `${r.status} ${JSON.stringify(d)}`,
  );
  check(
    "abonnement restauré après annulation",
    (await q(`SELECT statut FROM abonnements WHERE church_id=$1`, [mereAnnul]))[0]
      .statut === "actif",
  );

  console.log("Mère, annexes détacher transférer séparément :");
  r = await post(tokMere, "/eglise/cycle/suppression", {
    confirmation: true,
    mot_de_passe: "Test1234!",
    code_2fa: "000000",
    nom_exact: "Église Lumière du Matin",
    export_fait: true,
    annexes: [],
  });
  check("2FA incorrecte 401", r.status === 401, `${r.status}`);
  r = await post(tokMere, "/eglise/cycle/suppression", {
    confirmation: true,
    mot_de_passe: "Test1234!",
    code_2fa: codeTotp(),
    nom_exact: "Église Lumière du Matin",
    raison: "Fusion avec une autre église",
    export_fait: true,
    annexes: [
      { id: tutelle, action: "detacher" },
      { id: annexeTransfert, action: "transferer", destination_id: destination },
      { id: annexeSeparee, action: "supprimer_separement" },
    ],
  });
  d = await j(r);
  check("suppression mère grâce 200", r.status === 200, `${r.status} ${JSON.stringify(d)}`);
  const demandeMere = d.demande_id;
  check(
    "annexes détachées, aucune cascade",
    (await count(`SELECT id FROM churches WHERE parent_church_id='${mere}'`)) === 0 &&
      (await count(`SELECT id FROM churches WHERE id IN ('${tutelle}','${annexeTransfert}','${annexeSeparee}')`)) === 3,
  );
  check(
    "proposition séparée créée",
    (await count(`SELECT id FROM demandes_suppression_eglise WHERE church_id='${annexeSeparee}' AND statut='proposee'`)) === 1,
  );
  r = await fetch(`${BASE}/eglise/cycle/transferts-annexe`, { headers: H(tokDestination) });
  d = await j(r);
  check("destination voit transfert", r.status === 200 && d.transferts?.length === 1, JSON.stringify(d));
  const transfertId = d.transferts[0].id;
  r = await post(tokDestination, `/eglise/cycle/transferts-annexe/${transfertId}/decision`, {
    accepter: true,
  });
  check("destination accepte transfert", r.status === 200, `${r.status}`);
  check(
    "annexe transférée après accord",
    (await q(`SELECT parent_church_id FROM churches WHERE id=$1`, [annexeTransfert]))[0]
      .parent_church_id === destination,
  );
  r = await post(tokSeparee, "/eglise/cycle/suppression/refuser-proposition", {});
  check("annexe refuse suppression séparée", r.status === 200, `${r.status}`);
  check(
    "abonnement annulé fin période",
    (await q(`SELECT statut FROM abonnements WHERE church_id=$1`, [mere]))[0].statut === "annule",
  );

  // Compte Plateforme déplacé avant purge, accès jamais perdu.
  await q(
    `UPDATE church_users SET church_id=$1
      WHERE role='super_admin' AND church_id=$2`,
    [fraude, mere],
  );
  console.log("Expiration jour 31, purge idempotente, factures audit :");
  await q(
    `UPDATE demandes_suppression_eglise
        SET demandee_le=now()-interval '31 days', effective_le=now()-interval '1 minute'
      WHERE id=$1`,
    [demandeMere],
  );
  const purge = spawnSync(
    "npx",
    [
      "tsx",
      "-e",
      `import pg from 'pg'; import {traiterSuppressionsEchues} from './src/routes/suppression_eglise.ts'; const db=new pg.Pool({connectionString:process.env.DATABASE_URL}); (async()=>{console.log(await traiterSuppressionsEchues(db)); await db.end();})();`,
    ],
    {
      cwd: process.cwd(),
      env: { ...process.env, DATABASE_URL: DB, PAYMENT_SECRETS_KEY: cleTest },
      encoding: "utf8",
    },
  );
  check("purge échue exécutée", purge.status === 0 && purge.stdout.includes("1"), purge.stderr);
  check("mère supprimée jour 31", (await count(`SELECT id FROM churches WHERE id='${mere}'`)) === 0);
  check(
    "annexes et comptes personnels gardés",
    (await count(`SELECT id FROM churches WHERE id IN ('${tutelle}','${annexeTransfert}','${annexeSeparee}')`)) === 3 &&
      (await count(`SELECT id FROM users WHERE id='${adminMere}'`)) === 1,
  );
  const archive = await q(
    `SELECT * FROM factures_legales_archive WHERE numero='FAC-CYCLE-001'`,
  );
  check(
    "facture anonymisée conservée 10 ans",
    archive.length === 1 &&
      archive[0].eglise_code_hash.length === 64 &&
      !JSON.stringify(archive[0]).includes("Lumière"),
    JSON.stringify(archive),
  );
  check(
    "audit suppression exécutée",
    (await count(`SELECT id FROM audit_logs WHERE action='suppression_eglise.execute'`)) >= 1,
  );
  const purge2 = spawnSync(
    "npx",
    [
      "tsx",
      "-e",
      `import pg from 'pg'; import {purgerDemandeSuppression} from './src/routes/suppression_eglise.ts'; const db=new pg.Pool({connectionString:process.env.DATABASE_URL}); (async()=>{console.log(JSON.stringify(await purgerDemandeSuppression(db,'${demandeMere}'))); await db.end();})();`,
    ],
    {
      cwd: process.cwd(),
      env: { ...process.env, DATABASE_URL: DB, PAYMENT_SECRETS_KEY: cleTest },
      encoding: "utf8",
    },
  );
  check("purge idempotente", purge2.status === 0 && purge2.stdout.includes("deja_executee"), purge2.stderr);

  // Session super attachée mère purgée, reconnexion Plateforme requise.
  tokSuper = await login("super@cycle.test", fraude, true);
  console.log("Plateforme fraude, suspension, contestation :");
  r = await post(tokSuper, `/plateforme/eglises/${fraude}/cycle/suspendre`, {
    mot_de_passe: "Test1234!",
    motif: "court",
  });
  check("motif plateforme court 400", r.status === 400, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${fraude}/cycle/suppression`, {
    mot_de_passe: "Test1234!",
    motif: "Fraude fictive documentée dossier CYCLE-2",
    nom_exact: "Église Fraude Fictive",
  });
  check("suppression sans suspension refusée 409", r.status === 409, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${fraude}/cycle/suspendre`, {
    mot_de_passe: "Test1234!",
    motif: "Fraude fictive documentée dossier CYCLE-2",
    type_cas: "fraude_suspectee",
  });
  check("suspension plateforme 200", r.status === 200, `${r.status}`);
  r = await post(tokFraude, "/eglise/cycle/contestation", {
    motif: "Preuves contraires fictives dossier CYCLE-2",
  });
  check("contestation église 200", r.status === 200, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${fraude}/cycle/suppression`, {
    mot_de_passe: "Test1234!",
    motif: "Fraude fictive documentée dossier CYCLE-2",
    nom_exact: "Église Fraude Fictive",
  });
  check("suppression bloquée contestation 409", r.status === 409, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${fraude}/cycle/contestation/decision`, {
    decision: "acceptee",
    motif: "Contestation fictive acceptée après examen",
  });
  check("contestation acceptée restaure", r.status === 200, `${r.status}`);
  check(
    "fraude restaurée active",
    (await q(`SELECT cycle_etat FROM churches WHERE id=$1`, [fraude]))[0].cycle_etat ===
      "active",
  );

  console.log("Plateforme danger prouvé :");
  r = await post(tokSuper, `/plateforme/eglises/${danger}/cycle/suppression`, {
    mot_de_passe: "Test1234!",
    motif: "Danger fictif prouvé dossier CYCLE-3",
    nom_exact: "Église Danger Fictif",
    danger_prouve: true,
  });
  d = await j(r);
  check("danger prouvé suppression immédiate", r.status === 200 && d.executee === true, `${r.status} ${JSON.stringify(d)}`);
  check("église danger supprimée", (await count(`SELECT id FROM churches WHERE id='${danger}'`)) === 0);
  check(
    "facture danger anonymisée",
    (await count(`SELECT facture_id FROM factures_legales_archive WHERE numero='FAC-CYCLE-DANGER'`)) === 1,
  );

  console.log("Plateforme suppression ordinaire contestation 30 jours :");
  tokSuper = await login("super@cycle.test", ordinaire, true);
  r = await fetch(
    `${BASE}/plateforme/eglises/${ordinaire}/suppression-definitive/apercu`,
    { headers: H(tokSuper) },
  );
  d = await j(r);
  check(
    "aperçu définitif chiffres destination",
    r.status === 200 &&
      d.chiffres?.delai_grace_jours === 30 &&
      d.chiffres?.annexes === 1 &&
      d.suppression_definitive?.propre_rattachement === true &&
      d.suppression_definitive?.destinations_rattachement?.some(
        (x) => x.id === destination,
      ),
    `${r.status} ${JSON.stringify(d)}`,
  );
  r = await post(tokSuper, `/plateforme/eglises/${ordinaire}/suppression-definitive`, {
    mot_de_passe: "Test1234!",
    confirmation: true,
    code_exact: "ESC-FAUX",
    destination_rattachement_id: destination,
  });
  check("code exact faux 400", r.status === 400, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${ordinaire}/suppression-definitive`, {
    mot_de_passe: "Test1234!",
    confirmation: true,
    code_exact: "ESC-ORD001",
  });
  check("destination rattachement requise 409", r.status === 409, `${r.status}`);
  r = await post(tokSuper, `/plateforme/eglises/${ordinaire}/suppression-definitive`, {
    mot_de_passe: "Test1234!",
    confirmation: true,
    code_exact: "ESC-ORD001",
    destination_rattachement_id: destination,
  });
  d = await j(r);
  check(
    "suppression ordinaire programmée 200",
    r.status === 200 && d.executee === false && d.statut === "en_grace" &&
      d.delai_grace_jours === 30 && d.masquee === true && d.donnees_gardees === true &&
      d.courriel_suppression?.statut === "envoye" &&
      d.courriel_suppression?.destinataires === 1 &&
      d.courriel_suppression?.envoyes === 1,
    `${r.status} ${JSON.stringify(d)}`,
  );
  const demandeOrdinaire = d.demande_id;
  check("église ordinaire masquée gardée", (await count(
    `SELECT id FROM churches WHERE id='${ordinaire}' AND cycle_etat='suppression_en_cours' AND status='suspendue'`,
  )) === 1);
  check(
    "annexe ordinaire encore rattachée pendant grâce",
    (await q(`SELECT parent_church_id FROM churches WHERE id=$1`, [annexeOrdinaire]))[0]
      .parent_church_id === ordinaire,
  );
  check("compte personnel admin gardé", (await count(`SELECT id FROM users WHERE id='${adminOrdinaire}'`)) === 1);
  check(
    "facture ordinaire pas encore archivée",
    (await count(`SELECT facture_id FROM factures_legales_archive WHERE numero='FAC-CYCLE-ORDINAIRE'`)) === 0,
  );
  check(
    "rattachement super gardé pendant grâce",
    (await count(
      `SELECT user_id FROM church_users WHERE user_id='${superAdmin}' AND church_id='${ordinaire}' AND role='super_admin'`,
    )) === 1,
  );
  check(
    "courriel suppression admin client seulement",
    (await count(
      `SELECT id FROM courriels_suppression_eglise
        WHERE eglise_code='ESC-ORD001' AND statut='envoye'
          AND destinataire_role = 'admin_eglise'
          AND destinataire_email = 'admin-ordinaire@cycle.test'
          AND corps LIKE '%ESC-ORD001%'
          AND corps LIKE '%contester-suppression?token=%'
          AND corps NOT LIKE '%Test1234%'`,
    )) === 1 &&
      (await count(
        `SELECT id FROM courriels_suppression_eglise
          WHERE eglise_code='ESC-ORD001'
            AND destinataire_email='super@cycle.test'`,
      )) === 0,
  );
  check(
    "audit courriels suppression envoyés",
    (await count(
      `SELECT id FROM audit_logs
        WHERE action='plateforme.courriel_suppression_envoye'
          AND details->>'code'='ESC-ORD001'`,
    )) === 1,
  );
  await q(
    `INSERT INTO courriels_suppression_eglise
       (demande_id,church_id,eglise_nom,eglise_code,destinataire_email,
        destinataire_role,sujet,corps,statut,tentatives,prochain_essai_at)
     SELECT demande_id,church_id,eglise_nom,eglise_code,
            'reprise@cycle.test','admin_eglise',sujet,corps,'echec',1,
            now() + interval '1 hour'
       FROM courriels_suppression_eglise
      WHERE eglise_code='ESC-ORD001' LIMIT 1`,
  );
  r = await post(tokSuper, "/plateforme/courriels-suppression/reprendre", {});
  d = await j(r);
  check(
    "reprise courriel suppression envoyée",
    r.status === 200 && d.courriel_suppression?.statut === "envoye" &&
      (await count(
        `SELECT id FROM courriels_suppression_eglise
          WHERE destinataire_email='reprise@cycle.test' AND statut='envoye'
            AND tentatives=2`,
      )) === 1,
    `${r.status} ${JSON.stringify(d)}`,
  );
  check(
    "audit suppression ordinaire programmée",
    (await count(
      `SELECT id FROM audit_logs WHERE action='plateforme.eglise_suppression_ordinaire_programmee' AND details->>'code'='ESC-ORD001'`,
    )) === 1,
  );
  const corpsOrdinaire = (await q(
    `SELECT corps FROM courriels_suppression_eglise
      WHERE eglise_code='ESC-ORD001' AND type_courriel='suppression' LIMIT 1`,
  ))[0].corps;
  const tokenContestation = decodeURIComponent(
    corpsOrdinaire.match(/contester-suppression\?token=([^\s]+)/)[1],
  );
  r = await fetch(
    `${BASE}/suppression/contestation?token=${encodeURIComponent(tokenContestation)}`,
  );
  d = await j(r);
  check("lien contestation aperçu", r.status === 200 && d.code === "ESC-ORD001" && d.statut === "en_grace", `${r.status} ${JSON.stringify(d)}`);
  r = await fetch(`${BASE}/suppression/contestation`, {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ token: tokenContestation, motif: "Faits précis, compte client actif, examen demandé." }),
  });
  d = await j(r);
  check("contestation lien suspend purge", r.status === 200 && d.statut === "contestee", `${r.status} ${JSON.stringify(d)}`);
  await q(
    `UPDATE demandes_suppression_eglise
        SET demandee_le=now()-interval '31 days', effective_le=now()-interval '1 minute'
      WHERE id=$1`, [demandeOrdinaire],
  );
  const purgeContestee = spawnSync("npx", ["tsx", "-e",
    `import pg from 'pg'; import {traiterSuppressionsEchues} from './src/routes/suppression_eglise.ts'; const db=new pg.Pool({connectionString:process.env.DATABASE_URL}); (async()=>{console.log(await traiterSuppressionsEchues(db)); await db.end();})();`],
    { cwd: process.cwd(), env: { ...process.env, DATABASE_URL: DB, PAYMENT_SECRETS_KEY: cleTest, JWT_SECRET: "test-secret-cycle-eglise-32-caracteres" }, encoding: "utf8" });
  check("purge contestée suspendue", purgeContestee.status === 0 &&
    (await count(`SELECT id FROM churches WHERE id='${ordinaire}'`)) === 1, purgeContestee.stderr);
  r = await post(tokSuper, `/plateforme/eglises/${ordinaire}/cycle/contestation/decision`, {
    decision: "refusee", motif: "Examen terminé, faits vérifiés, suppression maintenue.",
  });
  d = await j(r);
  check("contestation examinée refusée", r.status === 200 && d.decision === "refusee", `${r.status} ${JSON.stringify(d)}`);
  const purgeOrdinaire = spawnSync("npx", ["tsx", "-e",
    `import pg from 'pg'; import {traiterSuppressionsEchues} from './src/routes/suppression_eglise.ts'; const db=new pg.Pool({connectionString:process.env.DATABASE_URL}); (async()=>{console.log(await traiterSuppressionsEchues(db)); await db.end();})();`],
    { cwd: process.cwd(), env: { ...process.env, DATABASE_URL: DB, PAYMENT_SECRETS_KEY: cleTest, JWT_SECRET: "test-secret-cycle-eglise-32-caracteres" }, encoding: "utf8" });
  check("purge ordinaire jour 31", purgeOrdinaire.status === 0 &&
    (await count(`SELECT id FROM churches WHERE id='${ordinaire}'`)) === 0, purgeOrdinaire.stderr);
  check("annexe ordinaire détachée après purge",
    (await q(`SELECT parent_church_id FROM churches WHERE id=$1`, [annexeOrdinaire]))[0].parent_church_id === null);
  check("facture ordinaire anonymisée après purge",
    (await count(`SELECT facture_id FROM factures_legales_archive WHERE numero='FAC-CYCLE-ORDINAIRE'`)) === 1);
  check("rattachement super transféré à la purge",
    (await count(`SELECT user_id FROM church_users WHERE user_id='${superAdmin}' AND church_id='${destination}' AND role='super_admin'`)) === 1);

  console.log("Dernier admin compte personnel :");
  r = await fetch(`${BASE}/moi/compte`, {
    method: "DELETE",
    headers: H(tokTutelle),
    body: JSON.stringify({ mot_de_passe: "Test1234!" }),
  });
  check("dernier admin protégé 409", r.status === 409, `${r.status} ${await r.text()}`);
  check("compte admin tutelle gardé", (await count(`SELECT id FROM users WHERE id='${adminTutelle}'`)) === 1);
} finally {
  try {
    process.kill(-server.pid, "SIGTERM");
  } catch {}
  await db.end();
}
console.log(`\n${ok} OK, ${ko} KO`);
process.exit(ko === 0 ? 0 : 1);
