import { config } from "dotenv";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

// Version de l’API (T4) : lue de server/package.json, jamais inventée.
// `createRequire` marche autant sous tsx que dans le build compilé
// (dist/index.js → ../package.json = server/package.json).
const { version: VERSION_API } = createRequire(import.meta.url)(
  "../package.json",
) as { version: string };

// Charge server/.env (à la racine de server/)
config({ path: join(dirname(fileURLToPath(import.meta.url)), "..", ".env") });

import Fastify from "fastify";
import cors from "@fastify/cors";
import websocket from "@fastify/websocket";
import type { Pool } from "pg";
import { getDb } from "./db.js";
import { getJwtSecret } from "./auth.js";
import { requireEcritureAutorisee } from "./lecture_seule.js";
import { refuserAchatsAndroid } from "./achats_android.js";
import { incrementerUsage } from "./garde_fous.js";
import { registerAuthRoutes } from "./routes/auth.js";
import { registerMotDePasseRoutes } from "./routes/mot_de_passe.js";
import { registerFideleRoutes } from "./routes/fidele.js";
import { registerCompteRoutes } from "./routes/compte.js";
import { registerEglisesRoutes } from "./routes/eglises.js";
import { registerRattachementsRoutes } from "./routes/rattachements.js";
import { registerMembresRoutes } from "./routes/membres.js";
import { registerPhotoMembreRoutes } from "./routes/photo_membre.js";
import { registerMembresComplementRoutes } from "./routes/membres_complement.js";
import { registerContributionsRoutes } from "./routes/contributions.js";
import { registerCorrectionsRoutes } from "./routes/corrections.js";
import { registerRapportsRoutes } from "./routes/rapports.js";
import { registerPlateformeRoutes } from "./routes/plateforme.js";
import { registerAnnoncesRoutes } from "./routes/annonces.js";
import { registerCultesRoutes } from "./routes/cultes.js";
import { registerPresencesRoutes } from "./routes/presences.js";
import { registerFinancesRoutes } from "./routes/finances.js";
import { registerComptabiliteMondialeRoutes } from "./routes/comptabilite_mondiale.js";
import { registerPrieresRoutes } from "./routes/prieres.js";
import { registerChainePriereRoutes } from "./routes/chaine_priere.js";
import { registerInvitationsGroupeRoutes } from "./routes/invitations_groupe.js";
import { registerPastoralRoutes } from "./routes/pastoral.js";
import { registerServiteursRoutes } from "./routes/serviteurs.js";
import { registerEnfantsRoutes } from "./routes/enfants.js";
import { registerMediasRoutes } from "./routes/medias.js";
import { registerEnseignementsAudioRoutes } from "./routes/enseignements_audio.js";
import { registerMessagerieRoutes } from "./routes/messagerie.js";
import { registerMessagerieModerationRoutes } from "./routes/messagerie_moderation.js";
import { registerMessagerieWs } from "./messagerie_ws.js";
import { registerNotificationsPushRoutes } from "./routes/notifications_push.js";
import { registerBibleRoutes } from "./routes/bible.js";
import { registerEcoleBibliqueRoutes } from "./routes/ecole_biblique.js";
import { registerBiensRoutes } from "./routes/biens.js";
import { registerStatsRoutes } from "./routes/stats.js";
import { registerParametresRoutes } from "./routes/parametres.js";
import { registerIdentiteRoutes } from "./routes/identite.js";
import { registerProfilEgliseRoutes } from "./routes/profil_eglise.js";
import { registerPaiementsRoutes } from "./routes/paiements.js";
import { registerWebhooksPaiementsRoutes } from "./routes/webhooks_paiements.js";
import { registerTransfertsRoutes } from "./routes/transferts.js";
import { registerCodesTutelleRoutes } from "./routes/codes_tutelle.js";
import { registerAnnexesRoutes } from "./routes/annexes.js";
import { registerCampagnesRoutes } from "./routes/campagnes.js";
import { registerAttestationsRoutes } from "./routes/attestations.js";
import { registerAbonnementsRoutes } from "./routes/abonnements.js";
import { registerPaiementsPaypalRoutes } from "./routes/paiements_paypal.js";
import { registerCartesPaiementRoutes } from "./routes/cartes_paiement.js";
import { registerRapportsAnnexeRoutes } from "./routes/rapports_annexe.js";
import { registerRapportsCulteActiviteRoutes } from "./routes/rapports_culte_activite.js";
import { registerNettoyageTestRoutes } from "./routes/nettoyage_test.js";
import { registerSuppressionEgliseRoutes } from "./routes/suppression_eglise.js";
import { registerImportMembresRoutes } from "./routes/import_membres.js";
import { registerImportGeneralRoutes } from "./routes/import_general.js";
import { registerPersonnelPaieRoutes } from "./routes/personnel_paie.js";
import { registerPersonnelComplementsRoutes } from "./routes/personnel_complements.js";
import { registerExportsPdfRoutes } from "./routes/exports_pdf.js";
import { registerDepotSycebnlRoutes } from "./routes/depot_sycebnl.js";
import { registerPlanComptableRoutes } from "./routes/plan_comptable.js";
import { registerGouvernanceRoutes } from "./routes/gouvernance.js";
import { registerSignaturesRoutes } from "./routes/signatures.js";
import { registerConfianceRoutes } from "./routes/confiance.js";
import { registerDriveRoutes } from "./routes/drive.js";
import { registerUsRestantesRoutes } from "./routes/us_restantes.js";
import { registerTemoignagesRoutes } from "./routes/temoignages.js";
import { registerVisiteurPublicRoutes } from "./routes/visiteur_public.js";
import { registerPaysRoutes } from "./routes/pays.js";
import { registerProjectionImportRoutes } from "./routes/projection_import.js";
import { registerQrPresenceRoutes } from "./routes/qr_presence.js";
import { registerRegieFormationRoutes } from "./routes/regie_formation.js";
import { registerPareFeuMinistereRoutes } from "./routes/pare_feu_ministere.js";
import { registerCertificatsRoutes } from "./routes/certificats.js";
import { registerCentreAccueilRoutes } from "./routes/centre_accueil.js";
import { registerProjectionTabletteRoutes } from "./routes/projection_tablette.js";
import { registerBienvenueAdresseRoutes } from "./routes/bienvenue_adresse.js";

export function buildApp(db: Pool) {
  // Render termine les requêtes publiques avant l'API. Faire confiance
  // à son proxy donne la vraie adresse IP du client pour les limites
  // persistantes de réinitialisation.
  const app = Fastify({
    trustProxy: true,
    bodyLimit: 2 * 1024 * 1024,
    logger: {
      redact: [
        "req.headers.authorization",
        "req.headers.cookie",
        "res.headers[\"set-cookie\"]",
      ],
      serializers: {
        req(req) {
          let url = req.url;
          try {
            const u = new URL(url, "http://local");
            for (const cle of [...u.searchParams.keys()]) {
              if (/token|code|secret|password|mot_de_passe/i.test(cle)) {
                u.searchParams.set(cle, "[redact]");
              }
            }
            url = `${u.pathname}${u.search}`;
          } catch {
            url = url.split("?")[0];
          }
          return { method: req.method, url, remoteAddress: req.ip };
        },
      },
    },
  });

  // Limites publiques par IP, fenêtre glissante mémoire instance.
  // Routes sensibles seulement, trafic authentifié normal non bridé.
  const compteursPublics = new Map<string, number[]>();
  app.addHook("onRequest", async (req, reply) => {
    const chemin = req.url.split("?")[0];
    const limite =
      chemin.startsWith("/public/")
        ? 60
        : chemin.startsWith("/webhooks/")
          ? 120
          : chemin === "/auth/login" ||
              chemin === "/auth/reinitialiser-mot-de-passe-code" ||
              chemin === "/auth/reinitialiser-mot-de-passe" ||
              chemin === "/auth/initialiser-mot-de-passe"
            ? 60
            : 0;
    if (!limite) return;
    const maintenant = Date.now();
    const cle = `${chemin}:${req.ip}`;
    const recentes = (compteursPublics.get(cle) ?? []).filter(
      (t) => maintenant - t < 60_000,
    );
    if (recentes.length >= limite) {
      return reply.code(429).send({
        error: "too_many_requests",
        message: "Trop de demandes. Réessayez dans une minute.",
      });
    }
    recentes.push(maintenant);
    compteursPublics.set(cle, recentes);
    if (compteursPublics.size > 10_000) {
      for (const [k, v] of compteursPublics) {
        if (v.every((t) => maintenant - t >= 60_000)) compteursPublics.delete(k);
      }
    }
  });

  // WebSocket (T-Msg-1) : le greffon doit être chargé avant la route
  // /messagerie/ws, sinon son gestionnaire reçoit (requête, réponse)
  // au lieu de (socket, requête). app.after attend le chargement du
  // greffon avant de déclarer la route.
  app.register(websocket);
  app.after(() => {
    registerMessagerieWs(app, db);
  });

  // CORS : le site web et l'API sont sur deux origines différentes, sans
  // ces en-têtes le navigateur bloque chaque appel, dont POST /auth/login
  // (« ClientException: Load failed »). Authentification par jeton Bearer,
  // pas de cookie, donc credentials: false. Seules les origines listées
  // ici et localhost (développement local) sont autorisées.
  const ORIGINES_AUTORISEES = new Set([
    "https://e-system-church-web.onrender.com",
  ]);
  app.register(cors, {
    origin: (origin, cb) => {
      if (origin === undefined) return cb(null, true); // curl, mobile, tests
      if (ORIGINES_AUTORISEES.has(origin)) return cb(null, true);
      try {
        const url = new URL(origin);
        if (
          (url.hostname === "localhost" || url.hostname === "127.0.0.1") &&
          (url.protocol === "http:" || url.protocol === "https:")
        ) {
          return cb(null, true);
        }
      } catch {
        // Origine invalide : refusée.
      }
      return cb(null, false);
    },
    methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    // x-esystem-platform : envoyé par le client à chaque appel (PR 248),
    // sans lui ici le navigateur bloque la requête avant son envoi.
    allowedHeaders: [
      "Content-Type",
      "Authorization",
      "x-esystem-platform",
      "x-projection-metadata",
      "x-projection-index",
      "x-projection-total",
    ],
    credentials: false,
  });

  app.get("/sante", async () => ({
    status: "ok",
    service: "e-system-church-api",
    version: VERSION_API,
    time: new Date().toISOString(),
  }));

  // Corps JSON vide toléré : certains appels POST n'ont pas de corps (ex.
  // accepter ou refuser un rattachement) ; le client envoyait
  // `Content-Type: application/json` avec un corps vide, et le parseur
  // par défaut de Fastify rejette ce cas (« Body cannot be empty when
  // content-type is set to 'application/json' »). Un corps vide vaut {}.
  // Les anciennes versions de l'application, déjà installées, envoient
  // encore ce cas : la tolérance côté serveur les répare sans mise à jour.
  app.addContentTypeParser(
    "application/json",
    { parseAs: "string" },
    (req, body, done) => {
      const text = typeof body === "string" ? body : body.toString();
      // Corps brut conservé (tranche T8) : la signature HMAC des
      // webhooks Wave se vérifie sur le corps exact, avant analyse.
      req.rawBody = text;
      if (text === "") return done(null, {});
      try {
        done(null, JSON.parse(text));
      } catch (e) {
        const err = e as Error & { statusCode?: number };
        err.statusCode = 400;
        done(err, undefined);
      }
    },
  );

  // Corps de formulaire toléré (tranche T8) : la notification Orange
  // Money arrive en application/x-www-form-urlencoded, pas en JSON.
  // Le corps brut est conservé comme pour le JSON (empreinte de
  // l'événement), et les paramètres deviennent l'objet req.body.
  app.addContentTypeParser(
    "application/x-www-form-urlencoded",
    { parseAs: "string" },
    (req, body, done) => {
      const text = typeof body === "string" ? body : body.toString();
      req.rawBody = text;
      try {
        done(null, Object.fromEntries(new URLSearchParams(text)));
      } catch (e) {
        const err = e as Error & { statusCode?: number };
        err.statusCode = 400;
        done(err, undefined);
      }
    },
  );

  // Verrouillage de l'essai et de l'abonnement (point O) : quand
  // l'église de la session (ou sa mère) est en lecture seule, le serveur
  // refuse les écritures, sauf abonnement et paiement pour débloquer.
  // Les lectures restent libres. Le secret JWT est lu à chaque requête
  // par `getJwtSecret`, pour ne pas le résoudre au démarrage.
  app.addHook("preHandler", requireEcritureAutorisee(db, getJwtSecret));
  // Android natif sans achat, décision Axel Play Store.
  app.addHook("preHandler", refuserAchatsAndroid);
  // Bande passante approximative racine, requête et réponse comptées.
  // Flux sans content-length non mesurés, limite honnête documentée.
  app.addHook("onResponse", async (req, reply) => {
    const churchId = (req as any).session?.churchId;
    const octets =
      Number(reply.getHeader("content-length") ?? 0) +
      Number(req.headers["content-length"] ?? 0);
    if (churchId && Number.isFinite(octets) && octets > 0) {
      await incrementerUsage(db, churchId, "bande_passante_octets", octets).catch(() => {});
    }
  });

  registerAuthRoutes(app, db);
  registerMotDePasseRoutes(app, db);
  registerFideleRoutes(app, db);
  registerCompteRoutes(app, db);
  registerEglisesRoutes(app, db);
  registerRattachementsRoutes(app, db);
  registerMembresRoutes(app, db);
  registerPhotoMembreRoutes(app, db);
  registerMembresComplementRoutes(app, db);
  registerContributionsRoutes(app, db);
  registerCorrectionsRoutes(app, db);
  registerRapportsRoutes(app, db);
  registerPlateformeRoutes(app, db);
  registerAnnoncesRoutes(app, db);
  registerCultesRoutes(app, db);
  registerPresencesRoutes(app, db);
  registerFinancesRoutes(app, db);
  registerComptabiliteMondialeRoutes(app, db);
  registerPrieresRoutes(app, db);
  registerChainePriereRoutes(app, db);
  registerInvitationsGroupeRoutes(app, db);
  registerPastoralRoutes(app, db);
  registerServiteursRoutes(app, db);
  registerEnfantsRoutes(app, db);
  registerMediasRoutes(app, db);
  registerEnseignementsAudioRoutes(app, db);
  registerMessagerieRoutes(app, db);
  registerMessagerieModerationRoutes(app, db);
  registerNotificationsPushRoutes(app, db);
  registerBibleRoutes(app, db);
  registerEcoleBibliqueRoutes(app, db);
  registerBiensRoutes(app, db);
  registerStatsRoutes(app, db);
  registerParametresRoutes(app, db);
  registerIdentiteRoutes(app, db);
  registerProfilEgliseRoutes(app, db);
  registerPaiementsRoutes(app, db);
  registerWebhooksPaiementsRoutes(app, db);
  registerTransfertsRoutes(app, db);
  registerCodesTutelleRoutes(app, db);
  registerAnnexesRoutes(app, db);
  registerCampagnesRoutes(app, db);
  registerAttestationsRoutes(app, db);
  registerAbonnementsRoutes(app, db);
  registerPaiementsPaypalRoutes(app, db);
  registerCartesPaiementRoutes(app, db);
  registerRapportsAnnexeRoutes(app, db);
  registerRapportsCulteActiviteRoutes(app, db);
  registerNettoyageTestRoutes(app, db);
  registerSuppressionEgliseRoutes(app, db);
  registerImportMembresRoutes(app, db);
  registerImportGeneralRoutes(app, db);
  registerPersonnelPaieRoutes(app, db);
  registerPersonnelComplementsRoutes(app, db);
  registerExportsPdfRoutes(app, db);
  registerDepotSycebnlRoutes(app, db);
  registerPlanComptableRoutes(app, db);
  registerGouvernanceRoutes(app, db);
  registerSignaturesRoutes(app, db);
  registerConfianceRoutes(app, db);
  registerDriveRoutes(app, db);
  registerUsRestantesRoutes(app, db);
  registerTemoignagesRoutes(app, db);
  registerVisiteurPublicRoutes(app, db);
  registerPaysRoutes(app);
  registerProjectionImportRoutes(app, db);
  registerQrPresenceRoutes(app, db);
  registerRegieFormationRoutes(app, db);
  registerPareFeuMinistereRoutes(app, db);
  registerCertificatsRoutes(app, db);
  registerCentreAccueilRoutes(app, db);
  registerProjectionTabletteRoutes(app, db);
  registerBienvenueAdresseRoutes(app, db);

  app.setNotFoundHandler((_req, reply) => {
    reply.code(404).send({ error: "not_found", message: "Route inconnue." });
  });

  return app;
}

// Ne démarre le serveur que si ce fichier est le point d'entrée.
const isEntryPoint =
  process.argv[1] !== undefined &&
  fileURLToPath(import.meta.url) === process.argv[1];
if (isEntryPoint) {
  const db = getDb();
  const app = buildApp(db);
  const port = Number(process.env.PORT ?? 3000);
  app.listen({ port, host: "0.0.0.0" }).catch((err) => {
    app.log.error(err);
    process.exit(1);
  });
}
