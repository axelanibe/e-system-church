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
import { invalidInput } from "../crud.js";
import { synchroniserParametresIdentite } from "../identite.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";

/**
 * Bienvenue église lot 1, adresse consentement revendication qualité.
 * GET   /bienvenue-adresse, réglage propre église, admin seulement.
 * PATCH /bienvenue-adresse, propre église seulement, tutelle autonome.
 * POST  /bienvenue-adresse/import-apercu, lien lu, rien publié.
 * POST  /bienvenue-adresse/revendiquer, attestation et pare-feu doublons.
 * GET   /bienvenue-adresse/annexes, mère voit, lecture seule.
 * Aucun annuaire public, aucune géofence, aucun QR nouveau ici.
 */

const patchSchema = z.object({
  bienvenue_active: z.boolean().optional(),
  rayon_metres: z.number().int().min(50).max(500).optional(),
  adresse: z.string().max(300).nullable().optional(),
  ville: z.string().max(120).nullable().optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
  adresse_source: z.enum(["manuel", "localise_moi", "lien_map"]).nullable().optional(),
  adresse_precision_metres: z.number().int().min(1).max(100000).nullable().optional(),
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

type Ligne = Record<string, any>;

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
         c.adresse_place_id, c.adresse_revendication_statut,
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
      precisionMetres: r.adresse_precision_metres,
      source: r.adresse_source,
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
