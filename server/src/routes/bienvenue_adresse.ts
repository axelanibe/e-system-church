import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import {
  distanceMetres,
  lienWhatsappVisite,
  lireLienMap,
  nomNormalise,
  normaliserWhatsapp,
  qualiteAdresse,
} from "../bienvenue_adresse.js";
import {
  emettreQrCarteBienvenue,
  empreinteJtiCarte,
  filtrerRayonCarte,
  trierEglisesCarte,
  verifierQrCarteBienvenue,
  vueEgliseCarte,
  type EgliseCarteBrute,
} from "../carte_eglises.js";
import { invalidInput } from "../crud.js";
import {
  adresseInverse,
  detailAdresse,
  ErreurGeocodage,
  suggestionsAdresse,
} from "../geocodage_adresse.js";
import { synchroniserParametresIdentite } from "../identite.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Bienvenue église lot 1, adresse consentement revendication qualité.
 * GET   /bienvenue-adresse, réglage propre église, admin seulement.
 * PATCH /bienvenue-adresse, propre église seulement, tutelle autonome.
 * POST  /bienvenue-adresse/import-apercu, lien lu, rien publié.
 * POST  /bienvenue-adresse/revendiquer, attestation et pare-feu doublons.
 * GET   /bienvenue-adresse/annexes, mère voit, lecture seule.
 * GET   /bienvenue-adresse/annuaire, églises consenties seulement.
 * GET   /public/bienvenue-adresse/annuaire, visiteur, consenties seulement.
 * POST  /bienvenue-adresse/visites, Je visite anti-doublon.
 * POST  /bienvenue-adresse/geofence/entree, entrée locale validée.
 * POST  /bienvenue-adresse/carte-qr, QR temporaire signé.
 * POST  /bienvenue-adresse/carte-qr/verifier, scan accueil seulement.
 * Position membre transitoire, jamais stockée ni journalisée.
 */

const patchSchema = z.object({
  bienvenue_active: z.boolean().optional(),
  rayon_metres: z.number().int().min(50).max(500).optional(),
  adresse: z.string().max(300).nullable().optional(),
  ville: z.string().max(120).nullable().optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
  adresse_source: z.enum([
    "manuel", "localise_moi", "lien_map", "google_places", "google_geocoding",
  ]).nullable().optional(),
  adresse_precision_metres: z.number().int().min(1).max(100000).nullable().optional(),
  adresse_place_id: z.string().trim().min(8).max(300).nullable().optional(),
  adresse_fournisseur: z.enum([
    "google_places", "google_geocoding", "openstreetmap", "manuel",
  ]).nullable().optional(),
  adresse_confiance: z.enum(["exact", "probable", "secteur"]).nullable().optional(),
  adresse_precision_gps_metres: z.number().int().min(1).max(100000).nullable().optional(),
  adresse_precision_fournisseur_metres: z.number().int().min(1).max(100000).nullable().optional(),
  epingle_confirmee: z.boolean().optional(),
  visibilite: z.enum(["masque", "approximatif", "exact"]).optional(),
  whatsapp_numero: z.string().max(30).nullable().optional(),
  whatsapp_consentement: z.boolean().optional(),
}).strict();

const lienSchema = z.object({
  lien_map: z.string().trim().min(8).max(2000),
}).strict();

const revendicationSchema = lienSchema.extend({
  attestation_propriete: z.boolean(),
  adresse: z.string().max(300).nullable().optional(),
  ville: z.string().max(120).nullable().optional(),
}).strict();

const annuaireSchema = z.object({
  q: z.string().trim().max(120).optional(),
  latitude: z.coerce.number().min(-90).max(90).optional(),
  longitude: z.coerce.number().min(-180).max(180).optional(),
  rayon_km: z.coerce.number().min(1).max(500).default(10),
}).strict().refine(
  (v) => (v.latitude === undefined) === (v.longitude === undefined),
  { message: "Latitude et longitude ensemble." },
);

const visiteSchema = z.object({
  eglise_id: z.string().uuid(),
}).strict();

const geofenceSchema = visiteSchema.extend({
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
  precision_metres: z.number().min(1).max(100),
  horodatage: z.string().datetime(),
}).strict();

const suggestionsSchema = z.object({
  requete: z.string().trim().min(3).max(220),
  session_token: z.string().uuid(),
  ville: z.string().trim().max(120).nullable().optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
}).strict().refine(
  (v) => (v.latitude == null) === (v.longitude == null),
  { message: "Latitude et longitude ensemble." },
);

const detailAdresseSchema = z.object({
  place_id: z.string().trim().min(8).max(300),
  session_token: z.string().uuid(),
}).strict();

const inverseSchema = z.object({
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
}).strict();

const zonesSchema = z.object({
  latitude: z.coerce.number().min(-90).max(90).optional(),
  longitude: z.coerce.number().min(-180).max(180).optional(),
}).strict().refine(
  (v) => (v.latitude === undefined) === (v.longitude === undefined),
  { message: "Latitude et longitude ensemble." },
);

const verifierQrSchema = z.object({
  jeton: z.string().trim().min(20).max(2000),
}).strict();

type Ligne = Record<string, any>;

/**
 * Fournisseur tuiles configurable côté serveur, changement sans mise à jour
 * application. Défaut OpenStreetMap, aucune clé ni dépense imposée.
 * Une URL invalide retombe sur le défaut, jamais sur une grille silencieuse.
 */
function fournisseurCarte() {
  const defaut = {
    nom: "OpenStreetMap",
    url_tuiles: "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
    attribution: "© OpenStreetMap contributors",
    attribution_url: "https://www.openstreetmap.org/copyright",
  };
  const candidat = {
    nom: process.env.CARTE_FOURNISSEUR_NOM?.trim() || defaut.nom,
    url_tuiles: process.env.CARTE_TUILES_URL?.trim() || defaut.url_tuiles,
    attribution: process.env.CARTE_ATTRIBUTION?.trim() || defaut.attribution,
    attribution_url:
      process.env.CARTE_ATTRIBUTION_URL?.trim() || defaut.attribution_url,
  };
  try {
    const tuiles = new URL(candidat.url_tuiles);
    const attribution = new URL(candidat.attribution_url);
    const valide =
      tuiles.protocol === "https:" &&
      tuiles.hostname.length > 0 &&
      tuiles.username === "" &&
      tuiles.password === "" &&
      candidat.url_tuiles.includes("{z}") &&
      candidat.url_tuiles.includes("{x}") &&
      candidat.url_tuiles.includes("{y}") &&
      attribution.protocol === "https:" &&
      candidat.attribution.length > 0;
    return valide ? candidat : defaut;
  } catch {
    return defaut;
  }
}

const SELECT_REGLAGE = `
  SELECT c.id, c.name, c.nom_temple, c.parent_church_id, c.status,
         COALESCE(p.adresse, c.address) AS adresse,
         COALESCE(p.ville, c.city) AS ville,
         c.country, c.pays, c.phone,
         c.latitude, c.longitude,
         c.bienvenue_active, c.bienvenue_rayon_metres,
         c.annuaire_visibilite, c.annuaire_visibilite_demandee,
         c.annuaire_consentement_at, c.adresse_source,
         c.adresse_precision_metres, c.adresse_lien_map,
         c.adresse_place_id, c.adresse_fournisseur, c.adresse_confiance,
         c.adresse_precision_gps_metres,
         c.adresse_precision_fournisseur_metres,
         c.adresse_confirmee_at,
         c.adresse_revendication_statut,
         c.adresse_revendication_at,
         c.whatsapp_numero, c.whatsapp_consentement,
         c.whatsapp_consentement_at
    FROM churches c
    LEFT JOIN eglise_parametres p ON p.church_id = c.id`;

function vue(r: Ligne) {
  const nom = r.nom_temple || r.name;
  const whatsappActif = Boolean(r.whatsapp_consentement && r.whatsapp_numero);
  return {
    eglise_id: r.id,
    eglise_nom: nom,
    est_tutelle: r.parent_church_id !== null,
    bienvenue_active: Boolean(r.bienvenue_active),
    rayon_metres: r.bienvenue_rayon_metres ?? 150,
    adresse: r.adresse,
    ville: r.ville,
    pays: r.country,
    pays_iso: r.pays,
    latitude: r.latitude,
    longitude: r.longitude,
    adresse_source: r.adresse_source,
    adresse_precision_metres: r.adresse_precision_metres,
    adresse_place_id: r.adresse_place_id,
    adresse_fournisseur: r.adresse_fournisseur,
    adresse_confiance: r.adresse_confiance,
    adresse_precision_gps_metres: r.adresse_precision_gps_metres,
    adresse_precision_fournisseur_metres:
      r.adresse_precision_fournisseur_metres,
    adresse_confirmee_at: r.adresse_confirmee_at,
    geocodage_configure: Boolean(
      process.env.GOOGLE_MAPS_SERVER_KEY?.trim()
      || process.env.GOOGLE_PLACES_API_KEY?.trim()),
    visibilite: r.annuaire_visibilite ?? "masque",
    visibilite_demandee: r.annuaire_visibilite_demandee,
    consentement_at: r.annuaire_consentement_at,
    lien_map: r.adresse_lien_map,
    place_id: r.adresse_place_id,
    revendication_statut: r.adresse_revendication_statut ?? "non_demandee",
    revendication_at: r.adresse_revendication_at,
    whatsapp_numero: whatsappActif ? r.whatsapp_numero : null,
    whatsapp_consentement: whatsappActif,
    whatsapp_consentement_at: whatsappActif ? r.whatsapp_consentement_at : null,
    whatsapp_lien: whatsappActif
      ? lienWhatsappVisite(r.whatsapp_numero, nom) : null,
    qualite: qualiteAdresse({
      adresse: r.adresse,
      ville: r.ville,
      latitude: r.latitude,
      longitude: r.longitude,
      precisionMetres: r.adresse_precision_gps_metres
        ?? r.adresse_precision_fournisseur_metres
        ?? r.adresse_precision_metres,
      source: r.adresse_source,
      confiance: r.adresse_confiance,
      confirmee: Boolean(r.adresse_confirmee_at),
      revendication: r.adresse_revendication_statut,
      whatsappConsenti: whatsappActif,
    }),
  };
}

async function lire(db: Pool | PoolClient, churchId: string, verrou = false) {
  const { rows } = await db.query(
    `${SELECT_REGLAGE} WHERE c.id = $1${verrou ? " FOR UPDATE OF c" : ""}`,
    [churchId],
  );
  return rows[0] as Ligne | undefined;
}

/** Signaux doublon neutres, aucune identité autre église renvoyée. */
async function signauxDoublon(
  db: Pool | PoolClient,
  propre: Ligne,
  placeId: string | null,
  latitude: number | null,
  longitude: number | null,
): Promise<string[]> {
  const { rows } = await db.query(
    `SELECT id, name, nom_temple, phone, whatsapp_numero,
            latitude, longitude, adresse_place_id
       FROM churches
      WHERE id <> $1 AND status = 'active'`,
    [propre.id],
  );
  const signaux = new Set<string>();
  const nomPropre = nomNormalise(propre.nom_temple || propre.name || "");
  for (const autre of rows as Ligne[]) {
    if (placeId && autre.adresse_place_id === placeId) {
      signaux.add("fiche_map_deja_revendiquee");
    }
    if (latitude != null && longitude != null
        && autre.latitude != null && autre.longitude != null
        && distanceMetres(latitude, longitude, autre.latitude, autre.longitude) <= 25) {
      const nomAutre = nomNormalise(autre.nom_temple || autre.name || "");
      if (nomPropre && nomPropre === nomAutre) signaux.add("nom_et_epingle_semblables");
      const telPropre = String(propre.whatsapp_numero || propre.phone || "").replace(/\D/g, "");
      const telAutre = String(autre.whatsapp_numero || autre.phone || "").replace(/\D/g, "");
      if (telPropre && telPropre === telAutre) signaux.add("telephone_et_epingle_semblables");
    }
  }
  return [...signaux];
}

const SELECT_ANNUAIRE = `
  SELECT c.id, c.code, c.name, c.nom_temple,
         COALESCE(mere.nom_temple, mere.name, c.nom_temple, c.name)
           AS ministere_nom,
         c.parent_church_id,
         COALESCE(p.ville, c.city) AS city,
         c.country, c.pays,
         COALESCE(p.adresse, c.address) AS address,
         COALESCE(p.logo_url, c.logo_url) AS logo_url,
         c.latitude, c.longitude,
         c.annuaire_visibilite, c.adresse_revendication_statut,
         c.bienvenue_active, c.bienvenue_rayon_metres,
         c.whatsapp_numero, c.whatsapp_consentement,
         culte.titre AS prochain_culte_titre,
         culte.date_heure AS prochain_culte_at,
         COALESCE(c.id = $1::uuid, false) AS propre_eglise,
         $1::uuid IS NOT NULL AND COALESCE(c.parent_church_id, c.id) =
           COALESCE(propre.parent_church_id, propre.id) AS meme_ministere,
         $2::uuid IS NOT NULL AND EXISTS (
           SELECT 1 FROM bienvenue_visites v
            WHERE v.user_id = $2::uuid AND v.church_id = c.id
              AND v.visite_date = CURRENT_DATE AND v.statut <> 'annulee'
         ) AS visite_prevue
    FROM churches c
    LEFT JOIN churches propre ON propre.id = $1::uuid
    LEFT JOIN churches mere ON mere.id = c.parent_church_id
    LEFT JOIN eglise_parametres p ON p.church_id = c.id
    LEFT JOIN LATERAL (
      SELECT titre, date_heure FROM cultes
       WHERE church_id = c.id AND date_heure >= now() - interval '3 hours'
       ORDER BY date_heure ASC LIMIT 1
    ) culte ON TRUE
   WHERE c.status = 'active'
     AND c.cycle_etat = 'active'
     AND c.annuaire_visibilite IN ('approximatif', 'exact')
     AND c.annuaire_consentement_at IS NOT NULL
     AND c.latitude IS NOT NULL AND c.longitude IS NOT NULL`;

async function lireAnnuaire(
  db: Pool | PoolClient,
  churchId: string | null,
  userId: string | null,
  recherche: string,
): Promise<EgliseCarteBrute[]> {
  const q = recherche.trim();
  const { rows } = await db.query(
    `${SELECT_ANNUAIRE}
       AND ($3 = '' OR c.name ILIKE '%' || $3 || '%'
         OR c.nom_temple ILIKE '%' || $3 || '%'
         OR c.code ILIKE '%' || $3 || '%'
         OR COALESCE(p.ville, c.city) ILIKE '%' || $3 || '%'
         OR COALESCE(mere.name, '') ILIKE '%' || $3 || '%')
     LIMIT 300`,
    [churchId, userId, q],
  );
  return rows as EgliseCarteBrute[];
}

async function lireEgliseConsentante(
  db: Pool | PoolClient,
  churchId: string,
  userId: string,
  cibleId: string,
): Promise<EgliseCarteBrute | undefined> {
  const { rows } = await db.query(
    `${SELECT_ANNUAIRE} AND c.id = $3`,
    [churchId, userId, cibleId],
  );
  return rows[0] as EgliseCarteBrute | undefined;
}

function refuserPlateforme(req: any, reply: any): boolean {
  if (req.session.role !== "super_admin"
      && req.session.role !== "aide_plateforme") return false;
  reply.code(403).send({
    error: "forbidden",
    message: "Carte réservée aux espaces église et fidèle.",
  });
  return true;
}

export function registerBienvenueAdresseRoutes(app: FastifyInstance, db: Pool) {
  const garde = {
    preHandler: [requireAuth(db), requireRole("admin_eglise")],
  };

  app.get("/bienvenue-adresse", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Réglage réservé à l’admin de l’église." });
    }
    try {
      const ligne = await lire(db, req.session.churchId);
      if (!ligne) return reply.code(404).send({ error: "not_found",
        message: "Église introuvable." });
      return reply.send(vue(ligne));
    } catch (e) { return dbError(reply, e); }
  });

  app.patch("/bienvenue-adresse", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Réglage réservé à l’admin de l’église." });
    }
    const parsed = patchSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const data = parsed.data;
    if (Object.keys(data).length === 0) {
      return reply.code(400).send({ error: "invalid_input",
        message: "Rien à modifier." });
    }
    if ((data.latitude === null) !== (data.longitude === null)
        && data.latitude !== undefined && data.longitude !== undefined) {
      return reply.code(400).send({ error: "invalid_input",
        message: "Latitude et longitude ensemble, ou les deux vides." });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const avant = await lire(client, req.session.churchId, true);
      if (!avant) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found",
          message: "Église introuvable." });
      }
      const adresse = data.adresse !== undefined ? data.adresse : avant.adresse;
      const ville = data.ville !== undefined ? data.ville : avant.ville;
      const latitude = data.latitude !== undefined ? data.latitude : avant.latitude;
      const longitude = data.longitude !== undefined ? data.longitude : avant.longitude;
      if ((latitude === null) !== (longitude === null)) {
        await client.query("ROLLBACK");
        return reply.code(400).send({ error: "invalid_input",
          message: "Latitude et longitude ensemble, ou les deux vides." });
      }

      let visibilite = avant.annuaire_visibilite ?? "masque";
      let demandee = avant.annuaire_visibilite_demandee;
      let consentementAt = avant.annuaire_consentement_at;
      let consentementPar: string | null = null;
      if (data.visibilite !== undefined) {
        demandee = data.visibilite;
        if (data.visibilite === "masque") {
          visibilite = "masque";
          consentementAt = null;
        } else {
          if (!ville?.trim() || latitude === null || longitude === null) {
            await client.query("ROLLBACK");
            return reply.code(400).send({ error: "adresse_incomplete",
              message: "Ville et épingle requises avant visibilité." });
          }
          if (data.visibilite === "exact"
              && (!adresse?.trim()
                  || avant.adresse_revendication_statut !== "verifiee")) {
            // Demande gardée, publication exacte après vérification.
            visibilite = visibilite === "exact" ? "approximatif" : visibilite;
          } else {
            visibilite = data.visibilite;
          }
          consentementAt = new Date();
          consentementPar = req.session.userId;
        }
      }

      let whatsappNumero = avant.whatsapp_numero;
      let whatsappConsentement = Boolean(avant.whatsapp_consentement);
      let whatsappAt = avant.whatsapp_consentement_at;
      let whatsappPar: string | null = null;
      if (data.whatsapp_numero !== undefined) {
        if (data.whatsapp_numero === null || !data.whatsapp_numero.trim()) {
          whatsappNumero = null;
          whatsappConsentement = false;
          whatsappAt = null;
        } else {
          const normalise = normaliserWhatsapp(data.whatsapp_numero, avant.pays);
          if (!normalise) {
            await client.query("ROLLBACK");
            return reply.code(400).send({ error: "whatsapp_invalide",
              message: "Numéro WhatsApp international invalide." });
          }
          whatsappNumero = normalise;
        }
      }
      if (data.whatsapp_consentement !== undefined) {
        whatsappConsentement = data.whatsapp_consentement;
        if (whatsappConsentement) {
          if (!whatsappNumero) {
            await client.query("ROLLBACK");
            return reply.code(400).send({ error: "whatsapp_manquant",
              message: "Numéro WhatsApp requis avant consentement." });
          }
          whatsappAt = new Date();
          whatsappPar = req.session.userId;
        } else {
          whatsappAt = null;
        }
      }
      if (!whatsappConsentement) whatsappAt = null;

      await client.query(
        `UPDATE churches SET
           bienvenue_active = $2, bienvenue_rayon_metres = $3,
           address = $4, city = $5, latitude = $6, longitude = $7,
           adresse_source = $8, adresse_precision_metres = $9,
           adresse_place_id = $18, adresse_fournisseur = $19,
           adresse_confiance = $20, adresse_precision_gps_metres = $21,
           adresse_precision_fournisseur_metres = $22,
           adresse_confirmee_at = $23,
           adresse_confirmee_par = CASE WHEN $24::uuid IS NULL
             THEN adresse_confirmee_par ELSE $24 END,
           annuaire_visibilite = $10, annuaire_visibilite_demandee = $11,
           annuaire_consentement_at = $12,
           annuaire_consentement_par = CASE WHEN $13::uuid IS NULL
             THEN annuaire_consentement_par ELSE $13 END,
           whatsapp_numero = $14, whatsapp_consentement = $15,
           whatsapp_consentement_at = $16,
           whatsapp_consentement_par = CASE WHEN $17::uuid IS NULL
             THEN whatsapp_consentement_par ELSE $17 END,
           updated_at = now()
         WHERE id = $1`,
        [
          req.session.churchId,
          data.bienvenue_active ?? avant.bienvenue_active,
          data.rayon_metres ?? avant.bienvenue_rayon_metres ?? 150,
          adresse, ville, latitude, longitude,
          data.adresse_source !== undefined ? data.adresse_source : avant.adresse_source,
          data.adresse_precision_metres !== undefined
            ? data.adresse_precision_metres : avant.adresse_precision_metres,
          visibilite, demandee, consentementAt, consentementPar,
          whatsappNumero, whatsappConsentement, whatsappAt, whatsappPar,
          data.adresse_place_id !== undefined
            ? data.adresse_place_id : avant.adresse_place_id,
          data.adresse_fournisseur !== undefined
            ? data.adresse_fournisseur : avant.adresse_fournisseur,
          data.adresse_confiance !== undefined
            ? data.adresse_confiance : avant.adresse_confiance,
          data.adresse_precision_gps_metres !== undefined
            ? data.adresse_precision_gps_metres
            : avant.adresse_precision_gps_metres,
          data.adresse_precision_fournisseur_metres !== undefined
            ? data.adresse_precision_fournisseur_metres
            : avant.adresse_precision_fournisseur_metres,
          data.epingle_confirmee === true
            ? new Date()
            : data.epingle_confirmee === false
              ? null : avant.adresse_confirmee_at,
          data.epingle_confirmee === true ? req.session.userId : null,
        ],
      );
      await synchroniserParametresIdentite(client, req.session.churchId, {
        adresse: adresse ?? undefined,
        ville: ville ?? undefined,
      });
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "bienvenue_adresse.modifiee",
        details: {
          champs: Object.keys(data),
          visibilite_avant: avant.annuaire_visibilite,
          visibilite_apres: visibilite,
          visibilite_demandee: demandee,
          whatsapp_consentement: whatsappConsentement,
          whatsapp_fin: whatsappNumero ? whatsappNumero.slice(-4) : null,
        },
      });
      const apres = await lire(client, req.session.churchId);
      await client.query("COMMIT");
      return reply.send(vue(apres!));
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally { client.release(); }
  });


  const erreurGeocodage = (reply: any, e: unknown) => {
    if (e instanceof ErreurGeocodage) {
      return reply.code(e.statut).send({ error: e.code, message: e.message });
    }
    return dbError(reply, e);
  };

  app.post("/bienvenue-adresse/suggestions", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Recherche réservée à l’admin de l’église." });
    }
    const parsed = suggestionsSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const propre = await lire(db, req.session.churchId);
      if (!propre) return reply.code(404).send({ error: "not_found",
        message: "Église introuvable." });
      const suggestions = await suggestionsAdresse({
        acteur: `${req.session.churchId}:${req.session.userId}`,
        requete: parsed.data.requete,
        sessionToken: parsed.data.session_token,
        ville: parsed.data.ville ?? propre.ville,
        paysIso: propre.pays || "CI",
        latitude: parsed.data.latitude ?? propre.latitude,
        longitude: parsed.data.longitude ?? propre.longitude,
      });
      return reply.send({ suggestions, fournisseur: "google_places" });
    } catch (e) { return erreurGeocodage(reply, e); }
  });

  app.post("/bienvenue-adresse/detail", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Recherche réservée à l’admin de l’église." });
    }
    const parsed = detailAdresseSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const detail = await detailAdresse({
        acteur: `${req.session.churchId}:${req.session.userId}`,
        placeId: parsed.data.place_id,
        sessionToken: parsed.data.session_token,
      });
      return reply.send({ detail });
    } catch (e) { return erreurGeocodage(reply, e); }
  });

  app.post("/bienvenue-adresse/inverse", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Recherche réservée à l’admin de l’église." });
    }
    const parsed = inverseSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const inverse = await adresseInverse({
        acteur: `${req.session.churchId}:${req.session.userId}`,
        latitude: parsed.data.latitude,
        longitude: parsed.data.longitude,
      });
      return reply.send({ inverse, fournisseur: "google_geocoding" });
    } catch (e) { return erreurGeocodage(reply, e); }
  });

  app.post("/bienvenue-adresse/import-apercu", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Réglage réservé à l’admin de l’église." });
    }
    const parsed = lienSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const propre = await lire(db, req.session.churchId);
      if (!propre) return reply.code(404).send({ error: "not_found",
        message: "Église introuvable." });
      const lu = lireLienMap(parsed.data.lien_map);
      const signaux = await signauxDoublon(
        db, propre, lu.placeId, lu.latitude, lu.longitude);
      return reply.send({
        publie: false,
        source: "lien_map",
        hote_reconnu: lu.hoteReconnu,
        lien_court: lu.lienCourt,
        latitude: lu.latitude,
        longitude: lu.longitude,
        place_id: lu.placeId,
        coordonnees_lisibles: lu.latitude !== null,
        doublon_possible: signaux.length > 0,
        signaux,
        message: lu.latitude === null
          ? "Coordonnées non lisibles dans ce lien. Corrigez l’épingle."
          : "Aperçu prêt, rien publié.",
        qualite: qualiteAdresse({
          adresse: propre.adresse, ville: propre.ville,
          latitude: lu.latitude, longitude: lu.longitude,
          source: "lien_map",
          revendication: propre.adresse_revendication_statut,
          whatsappConsenti: Boolean(propre.whatsapp_consentement),
        }),
      });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/bienvenue-adresse/revendiquer", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Réglage réservé à l’admin de l’église." });
    }
    const parsed = revendicationSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const lu = lireLienMap(parsed.data.lien_map);
    if (!lu.hoteReconnu) {
      return reply.code(400).send({ error: "lien_map_invalide",
        message: "Lien map non reconnu." });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const propre = await lire(client, req.session.churchId, true);
      if (!propre) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found",
          message: "Église introuvable." });
      }
      const latitude = lu.latitude ?? propre.latitude;
      const longitude = lu.longitude ?? propre.longitude;
      const signaux = await signauxDoublon(
        client, propre, lu.placeId, latitude, longitude);
      const verifiee = parsed.data.attestation_propriete
        && signaux.length === 0 && latitude !== null && longitude !== null;
      const statut = verifiee ? "verifiee" : "en_attente";
      const adresse = parsed.data.adresse !== undefined
        ? parsed.data.adresse : propre.adresse;
      const ville = parsed.data.ville !== undefined
        ? parsed.data.ville : propre.ville;
      let visibilite = propre.annuaire_visibilite ?? "masque";
      if (verifiee && propre.annuaire_visibilite_demandee === "exact"
          && adresse?.trim()) {
        visibilite = "exact";
      }
      await client.query(
        `UPDATE churches SET address = $2, city = $3,
           latitude = $4, longitude = $5,
           adresse_source = 'lien_map', adresse_lien_map = $6,
           adresse_place_id = $7, adresse_revendication_statut = $8,
           adresse_revendication_at = now(),
           adresse_revendication_par = $9,
           annuaire_visibilite = $10, updated_at = now()
         WHERE id = $1`,
        [req.session.churchId, adresse, ville, latitude, longitude,
          parsed.data.lien_map, lu.placeId, statut,
          req.session.userId, visibilite],
      );
      await synchroniserParametresIdentite(client, req.session.churchId, {
        adresse: adresse ?? undefined, ville: ville ?? undefined,
      });
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "bienvenue_adresse.revendication",
        details: { statut, signaux, place_id_present: Boolean(lu.placeId),
          attestation: parsed.data.attestation_propriete },
      });
      const apres = await lire(client, req.session.churchId);
      await client.query("COMMIT");
      return reply.send({ ...vue(apres!), doublon_possible: signaux.length > 0,
        signaux,
        message: verifiee
          ? "Fiche vérifiée. Épingle église fait foi."
          : "Revendication reçue. Vérification en cours." });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally { client.release(); }
  });

  const annuaire = async (
    req: any, reply: any,
    churchId: string | null, userId: string | null,
  ) => {
    const parsed = annuaireSchema.safeParse(req.query);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const position = parsed.data.latitude === undefined
        ? null
        : {
            latitude: parsed.data.latitude,
            longitude: parsed.data.longitude!,
          };
      const lignes = await lireAnnuaire(
        db, churchId, userId, parsed.data.q ?? "");
      const vues = trierEglisesCarte(
        lignes.map((ligne) => vueEgliseCarte(ligne, position)));
      const filtre = filtrerRayonCarte(
        vues, parsed.data.rayon_km, position !== null);
      return reply.send({
        eglises: filtre.eglises.slice(0, 100),
        rayon_demande_km: parsed.data.rayon_km,
        rayon_utilise_km: filtre.rayonUtiliseKm,
        rayon_elargi: filtre.rayonUtiliseKm !== null
          && filtre.rayonUtiliseKm > parsed.data.rayon_km,
        fournisseur_carte: fournisseurCarte(),
      });
    } catch (e) { return dbError(reply, e); }
  };


  app.get("/bienvenue-adresse/zones", {
    preHandler: [requireAuth(db)],
  }, async (req, reply) => {
    if (refuserPlateforme(req, reply)) return;
    const parsed = zonesSchema.safeParse(req.query);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const { rows } = await db.query(
        `SELECT c.id, COALESCE(c.nom_temple, c.name) AS nom,
                c.latitude, c.longitude, c.bienvenue_rayon_metres,
                COALESCE(c.id = $1::uuid, false) AS propre_eglise
           FROM churches c
           LEFT JOIN churches propre ON propre.id = $1::uuid
          WHERE c.status = 'active' AND c.cycle_etat = 'active'
            AND c.bienvenue_active = TRUE
            AND c.latitude IS NOT NULL AND c.longitude IS NOT NULL
            AND c.adresse_confirmee_at IS NOT NULL
            AND (
              (c.annuaire_visibilite = 'exact'
                AND c.annuaire_consentement_at IS NOT NULL
                AND c.adresse_revendication_statut = 'verifiee')
              OR c.id = $1::uuid
              OR COALESCE(c.parent_church_id, c.id) =
                 COALESCE(propre.parent_church_id, propre.id)
            )
          LIMIT 500`,
        [req.session.churchId],
      );
      let zones = (rows as Ligne[]).map((r) => ({
        eglise_id: r.id,
        nom: r.nom,
        latitude: r.latitude,
        longitude: r.longitude,
        rayon_metres: Math.max(100, r.bienvenue_rayon_metres ?? 150),
        propre_eglise: Boolean(r.propre_eglise),
        distance_metres: parsed.data.latitude === undefined ? null
          : Math.round(distanceMetres(
              parsed.data.latitude, parsed.data.longitude!,
              r.latitude, r.longitude)),
      }));
      zones.sort((a, b) =>
        Number(b.propre_eglise) - Number(a.propre_eglise)
        || (a.distance_metres ?? Number.MAX_SAFE_INTEGER)
          - (b.distance_metres ?? Number.MAX_SAFE_INTEGER));
      zones = zones.slice(0, 100);
      return reply.send({ zones, limite: 100 });
    } catch (e) { return dbError(reply, e); }
  });

  app.get("/bienvenue-adresse/annuaire", {
    preHandler: [requireAuth(db)],
  }, async (req, reply) => {
    if (refuserPlateforme(req, reply)) return;
    return annuaire(req, reply, req.session.churchId, req.session.userId);
  });

  app.get("/public/bienvenue-adresse/annuaire", async (req, reply) =>
    annuaire(req, reply, null, null));

  app.post("/bienvenue-adresse/visites", {
    preHandler: [requireAuth(db)],
  }, async (req, reply) => {
    if (refuserPlateforme(req, reply)) return;
    const parsed = visiteSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const cible = await lireEgliseConsentante(
        db, req.session.churchId, req.session.userId, parsed.data.eglise_id);
      if (!cible) {
        return reply.code(404).send({
          error: "eglise_non_visible",
          message: "Église non visible sur la carte.",
        });
      }
      const { rows } = await db.query(
        `INSERT INTO bienvenue_visites (user_id, church_id)
         VALUES ($1, $2)
         ON CONFLICT (user_id, church_id, visite_date)
         DO UPDATE SET statut = 'prevue', updated_at = now()
         RETURNING id, visite_date, statut, (xmax = 0) AS creee`,
        [req.session.userId, cible.id],
      );
      await auditLog(db, {
        churchId: cible.id,
        userId: req.session.userId,
        action: "bienvenue_carte.visite_prevue",
        details: { creee: rows[0].creee },
      });
      return reply.code(rows[0].creee ? 201 : 200).send({
        visite: rows[0],
        eglise: vueEgliseCarte(cible),
        message: rows[0].creee ? "Visite prévue." : "Visite déjà prévue.",
      });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/bienvenue-adresse/geofence/entree", {
    preHandler: [requireAuth(db)],
  }, async (req, reply) => {
    if (refuserPlateforme(req, reply)) return;
    const parsed = geofenceSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const ecartMs = Math.abs(Date.now() - Date.parse(parsed.data.horodatage));
    if (!Number.isFinite(ecartMs) || ecartMs > 5 * 60 * 1000) {
      return reply.code(400).send({
        error: "position_perimee",
        message: "Position trop ancienne. Réessaie sur place.",
      });
    }
    try {
      const cible = await lireEgliseConsentante(
        db, req.session.churchId, req.session.userId, parsed.data.eglise_id);
      if (!cible || !cible.bienvenue_active) {
        return reply.code(404).send({
          error: "bienvenue_inactive",
          message: "Bienvenue non active pour cette église.",
        });
      }
      const distance = Math.round(distanceMetres(
        parsed.data.latitude, parsed.data.longitude,
        cible.latitude, cible.longitude));
      const rayon = cible.bienvenue_rayon_metres ?? 150;
      const tolerance = Math.min(Math.round(parsed.data.precision_metres), 50);
      if (distance > rayon + tolerance) {
        return reply.code(409).send({
          error: "hors_zone",
          message: "Hors zone Bienvenue.",
          distance_metres: distance,
          rayon_metres: rayon,
        });
      }
      const { rows } = await db.query(
        `INSERT INTO bienvenue_geofence_evenements
           (user_id, church_id, distance_metres, precision_metres)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (user_id, church_id, evenement_date, type)
         DO NOTHING
         RETURNING id`,
        [req.session.userId, cible.id, distance,
          Math.round(parsed.data.precision_metres)],
      );
      await db.query(
        `INSERT INTO bienvenue_visites (user_id, church_id, statut)
         VALUES ($1, $2, 'arrivee')
         ON CONFLICT (user_id, church_id, visite_date)
         DO UPDATE SET statut = 'arrivee', updated_at = now()`,
        [req.session.userId, cible.id],
      );
      const dejaSignale = rows.length === 0;
      if (!dejaSignale) {
        await auditLog(db, {
          churchId: cible.id,
          userId: req.session.userId,
          action: "bienvenue_carte.geofence_entree",
          details: { distance_metres: distance, rayon_metres: rayon },
        });
      }
      return reply.send({
        message: "Bienvenue dans la maison du Seigneur.",
        deja_signale: dejaSignale,
        distance_metres: distance,
        rayon_metres: rayon,
        eglise: vueEgliseCarte(cible),
        carte_qr: emettreQrCarteBienvenue(req.session.userId, cible.id),
      });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/bienvenue-adresse/carte-qr", {
    preHandler: [requireAuth(db)],
  }, async (req, reply) => {
    if (refuserPlateforme(req, reply)) return;
    const parsed = visiteSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const cible = await lireEgliseConsentante(
        db, req.session.churchId, req.session.userId, parsed.data.eglise_id);
      if (!cible) {
        return reply.code(404).send({
          error: "eglise_non_visible",
          message: "Église non visible sur la carte.",
        });
      }
      const { rows } = await db.query(
        `SELECT EXISTS (
           SELECT 1 FROM church_users
            WHERE user_id = $1 AND church_id = $2
         ) OR EXISTS (
           SELECT 1 FROM bienvenue_visites
            WHERE user_id = $1 AND church_id = $2
              AND visite_date = CURRENT_DATE AND statut <> 'annulee'
         ) AS autorise`,
        [req.session.userId, cible.id],
      );
      if (!rows[0]?.autorise) {
        return reply.code(403).send({
          error: "visite_requise",
          message: "Choisis Je visite avant la carte QR.",
        });
      }
      return reply.send({
        eglise: vueEgliseCarte(cible),
        carte_qr: emettreQrCarteBienvenue(req.session.userId, cible.id),
      });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/bienvenue-adresse/carte-qr/verifier", {
    preHandler: [
      requireAuth(db),
      requireRole("admin_eglise", "responsable_culte", "accueil_culte"),
    ],
  }, async (req, reply) => {
    if (req.session.role === "super_admin") {
      return reply.code(403).send({
        error: "forbidden",
        message: "Scan réservé à l’accueil de l’église.",
      });
    }
    const parsed = verifierQrSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const charge = verifierQrCarteBienvenue(parsed.data.jeton);
    if (!charge || charge.cid !== req.session.churchId) {
      return reply.code(400).send({
        error: "qr_invalide",
        message: "QR Bienvenue invalide ou expiré.",
      });
    }
    try {
      const { rows } = await db.query(
        `INSERT INTO bienvenue_qr_scans
           (jti_hash, user_id, church_id, scanne_par)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (jti_hash) DO NOTHING
         RETURNING id`,
        [empreinteJtiCarte(charge.jti), charge.uid,
          charge.cid, req.session.userId],
      );
      if (rows.length === 0) {
        return reply.code(409).send({
          error: "qr_deja_scanne",
          message: "QR déjà scanné.",
        });
      }
      const personne = await db.query(
        `SELECT u.full_name, m.matricule
           FROM users u
           LEFT JOIN members m ON m.id = u.member_id
          WHERE u.id = $1`,
        [charge.uid],
      );
      await auditLog(db, {
        churchId: charge.cid,
        userId: req.session.userId,
        action: "bienvenue_carte.qr_scanne",
        details: { visiteur_user_id: charge.uid },
      });
      return reply.send({
        valide: true,
        nom: personne.rows[0]?.full_name ?? "Visiteur",
        matricule: personne.rows[0]?.matricule ?? null,
        message: "Bienvenue dans la maison du Seigneur.",
      });
    } catch (e) { return dbError(reply, e); }
  });

  // Mère voit ses tutelles directes, lecture seule, aucune imposition.
  app.get("/bienvenue-adresse/annexes", garde, async (req, reply) => {
    if (req.session.role !== "admin_eglise") {
      return reply.code(403).send({ error: "forbidden",
        message: "Lecture réservée à l’admin de l’église." });
    }
    try {
      const { rows } = await db.query(
        `${SELECT_REGLAGE} WHERE c.parent_church_id = $1 ORDER BY c.name`,
        [req.session.churchId],
      );
      return reply.send({
        annexes: (rows as Ligne[]).map((r) => {
          const v = vue(r);
          return {
            eglise_id: v.eglise_id, eglise_nom: v.eglise_nom,
            visibilite: v.visibilite,
            visibilite_demandee: v.visibilite_demandee,
            revendication_statut: v.revendication_statut,
            qualite: v.qualite, lecture_seule: true,
          };
        }),
      });
    } catch (e) { return dbError(reply, e); }
  });
}
