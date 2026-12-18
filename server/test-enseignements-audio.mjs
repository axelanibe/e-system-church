/* Test local lot 9, enseignements audio : validation pure des
 * formats, quota, modération, clé de stockage, configuration R2
 * absente honnête, signature SigV4 et dépôt avec fetch factice.
 * Sans base de données, sans réseau, aucun vrai jeton.
 * Usage (depuis server/) : npm run build && node test-enseignements-audio.mjs
 */
import {
  ESPACE_BASE_OCTETS,
  OCTETS_PAR_GO,
  QUOTA_AUDIO_DEFAUT_OCTETS,
  TAILLES_PACKS_GO,
  alerteEspace80,
  alerteExpirationPack,
  repartitionValide,
  etatPrixPack,
  quotaPoolOctets,
  taillePackValide,
  changementPackExigeNouveauPaiement,
  tientDansPoolEtLimite,
  totalFigePaiement,
  TAILLE_MAX_ENSEIGNEMENT_AUDIO_OCTETS,
  cleStockageEnseignement,
  decoderEnseignementAudio,
  etatQuotaAudio,
  mimeAudioDepuisOctets,
  statutPublicationAudio,
  tientDansQuota,
  visiblePourRole,
} from "./dist/enseignements_audio.js";
import {
  ErreurStockageAudio,
  StockageAudioIndisponible,
  StockageR2,
  configR2DepuisEnv,
} from "./dist/stockage_audio.js";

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

const mp3 = Buffer.concat([Buffer.from("ID3"), Buffer.alloc(64)]);
const m4a = Buffer.concat([
  Buffer.from([0, 0, 0, 24]),
  Buffer.from("ftypM4A "),
  Buffer.alloc(32),
]);
const ogg = Buffer.concat([Buffer.from("OggS"), Buffer.alloc(64)]);
const wav = Buffer.concat([
  Buffer.from("RIFF"),
  Buffer.alloc(4),
  Buffer.from("WAVE"),
  Buffer.alloc(32),
]);
const faux = Buffer.from("ceci nest pas un audio du tout, vraiment pas");

check("MP3 reconnu", mimeAudioDepuisOctets(mp3) === "audio/mpeg");
check("M4A reconnu", mimeAudioDepuisOctets(m4a) === "audio/x-m4a");
check("OGG reconnu", mimeAudioDepuisOctets(ogg) === "audio/ogg");
check("WAV reconnu", mimeAudioDepuisOctets(wav) === "audio/wav");
check("faux audio refusé", mimeAudioDepuisOctets(faux) === null);

const decodeOk = decoderEnseignementAudio(mp3.toString("base64"));
check("décodage MP3 accepté", !("erreur" in decodeOk) && decodeOk.mime === "audio/mpeg");
const decodeFaux = decoderEnseignementAudio(faux.toString("base64"));
check("décodage faux refusé", "erreur" in decodeFaux);
check("audio absent refusé", "erreur" in decoderEnseignementAudio(""));
check(
  "limite 50 Mo",
  TAILLE_MAX_ENSEIGNEMENT_AUDIO_OCTETS === 50 * 1024 * 1024,
);

check(
  "clé de stockage isolée par église",
  cleStockageEnseignement("eglise-1", "abc", "audio/mpeg") ===
    "enseignements-audio/eglise-1/abc.mp3",
);

const etat = etatQuotaAudio(3 * 1024 * 1024 * 1024, QUOTA_AUDIO_DEFAUT_OCTETS);
check("somme limites contrôlée", repartitionValide({quotaOctets:100,limitesOctets:[60,40],reservesOctets:[20,20]}));
check("somme limites dépassée refusée", !repartitionValide({quotaOctets:100,limitesOctets:[60,50],reservesOctets:[]}));
check("somme réserves dépassée refusée", !repartitionValide({quotaOctets:100,limitesOctets:[60,40],reservesOctets:[60,50]}));
check("réserve autre église protégée", !tientDansPoolEtLimite({utilisePoolOctets:70,quotaPoolOctets:100,utiliseEgliseOctets:70,limiteEgliseOctets:null,tailleFichierOctets:20,reserveInutiliseeAutresOctets:20}));
check("expiration pack 30 jours", alerteExpirationPack("2027-01-10",new Date("2026-12-20T00:00:00Z")));
check("restant jamais négatif", etat.restantOctets === 0);
check("tient dans le quota", tientDansQuota(100, 1000, 900));
check("dépassement refusé", !tientDansQuota(100, 1000, 901));

check("admin publie directement", statutPublicationAudio("admin_eglise") === "publie");
check(
  "responsable dépose en attente",
  statutPublicationAudio("responsable_culte") === "en_attente",
);
check("membre voit le publié", visiblePourRole("publie", "membre"));
check("membre ne voit pas l'attente", !visiblePourRole("en_attente", "membre"));
check("membre ne voit pas le retiré", !visiblePourRole("retire", "membre"));
check("admin voit l'attente", visiblePourRole("en_attente", "admin_eglise"));

check("config R2 absente, null", configR2DepuisEnv({}) === null);
check(
  "config R2 partielle, null",
  configR2DepuisEnv({ R2_BUCKET: "b" }) === null,
);
check(
  "config R2 complète acceptée",
  configR2DepuisEnv({
    R2_ENDPOINT: "https://compte.r2.cloudflarestorage.com",
    R2_BUCKET: "audios",
    R2_ACCESS_KEY_ID: "id-test",
    R2_SECRET_ACCESS_KEY: "secret-test",
  })?.bucket === "audios",
);

const indisponible = new StockageAudioIndisponible();
check("stockage absent, disponible faux", indisponible.disponible === false);
let erreur503 = null;
try {
  await indisponible.deposer("cle", mp3, "audio/mpeg");
} catch (e) {
  erreur503 = e;
}
check(
  "dépôt sans R2, erreur 503 honnête",
  erreur503 instanceof ErreurStockageAudio && erreur503.statut === 503,
);

// Dépôt R2 avec fetch factice : signature présente, aucun réseau.
let derniereRequete = null;
const fetchFactice = async (url, options) => {
  derniereRequete = { url: String(url), options };
  return new Response(null, { status: 200 });
};
const r2 = new StockageR2(
  {
    endpoint: "https://compte.r2.cloudflarestorage.com",
    bucket: "audios",
    accessKeyId: "id-test",
    secretAccessKey: "secret-test",
  },
  fetchFactice,
);
await r2.deposer("enseignements-audio/e1/abc.mp3", mp3, "audio/mpeg");
check(
  "URL R2 du compartiment et de la clé",
  derniereRequete.url ===
    "https://compte.r2.cloudflarestorage.com/audios/enseignements-audio/e1/abc.mp3",
  derniereRequete.url,
);
check(
  "signature SigV4 posée",
  String(derniereRequete.options.headers.authorization).startsWith(
    "AWS4-HMAC-SHA256 Credential=id-test/",
  ),
);
check(
  "secret jamais dans les en-têtes",
  !JSON.stringify(derniereRequete.options.headers).includes("secret-test"),
);

// Échec R2, erreur dite, aucun faux succès.
const r2EnEchec = new StockageR2(
  {
    endpoint: "https://compte.r2.cloudflarestorage.com",
    bucket: "audios",
    accessKeyId: "id-test",
    secretAccessKey: "secret-test",
  },
  async () => new Response("refus", { status: 403 }),
);
let erreurDepot = null;
try {
  await r2EnEchec.deposer("cle", mp3, "audio/mpeg");
} catch (e) {
  erreurDepot = e;
}
check("échec R2 remonté", erreurDepot instanceof ErreurStockageAudio);


// Modèle packs, pool mère et annexes, alerte 80, limite annexe.
check("base 2 Go", ESPACE_BASE_OCTETS === 2 * OCTETS_PAR_GO);
check("packs 5, 10, 25 Go", TAILLES_PACKS_GO.join(",") === "5,10,25");
check("taille pack valide", taillePackValide(10) && !taillePackValide(7));
check(
  "pool base seule",
  quotaPoolOctets([]) === ESPACE_BASE_OCTETS,
);
check(
  "pool base plus packs cumulés",
  quotaPoolOctets([5, 10]) === ESPACE_BASE_OCTETS + 15 * OCTETS_PAR_GO,
);
check(
  "pack invalide ignoré dans le pool",
  quotaPoolOctets([7]) === ESPACE_BASE_OCTETS,
);
check(
  "alerte à 80 pour cent",
  alerteEspace80(80, 100) && !alerteEspace80(79, 100),
);
check(
  "tient dans pool et limite",
  tientDansPoolEtLimite({
    utilisePoolOctets: 100,
    quotaPoolOctets: 1000,
    utiliseEgliseOctets: 50,
    limiteEgliseOctets: 200,
    tailleFichierOctets: 150,
  }),
);
check(
  "limite annexe bloque avant le pool",
  !tientDansPoolEtLimite({
    utilisePoolOctets: 100,
    quotaPoolOctets: 1000,
    utiliseEgliseOctets: 50,
    limiteEgliseOctets: 200,
    tailleFichierOctets: 151,
  }),
);
check(
  "pool plein bloque sans limite propre",
  !tientDansPoolEtLimite({
    utilisePoolOctets: 900,
    quotaPoolOctets: 1000,
    utiliseEgliseOctets: 0,
    limiteEgliseOctets: null,
    tailleFichierOctets: 101,
  }),
);
check(
  "sans limite propre, seul le pool compte",
  tientDansPoolEtLimite({
    utilisePoolOctets: 900,
    quotaPoolOctets: 1000,
    utiliseEgliseOctets: 900,
    limiteEgliseOctets: null,
    tailleFichierOctets: 100,
  }),
);
check("prix absent, à configurer", etatPrixPack(null) === "a_configurer");
check("prix présent, configuré", etatPrixPack(5000) === "configure");
check("prix zéro configuré, pas inventé", etatPrixPack(0) === "configure");


check("total figé taux 1", totalFigePaiement(5000, 1) === 5000);
check(
  "total figé avec taux de change",
  totalFigePaiement(10, 655.957) === 6559.57,
);
check(
  "pack actif, changement nouveau paiement",
  changementPackExigeNouveauPaiement("actif"),
);
check(
  "commande en attente, pas de modification directe",
  changementPackExigeNouveauPaiement("en_attente_paiement"),
);
check(
  "pack annulé, hors règle",
  !changementPackExigeNouveauPaiement("annule"),
);

console.log(`\n${ok} OK, ${ko} KO`);
process.exit(ko === 0 ? 0 : 1);
