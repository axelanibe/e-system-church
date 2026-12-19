import type { FastifyInstance, FastifyRequest } from "fastify";
import jwt from "jsonwebtoken";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog, getJwtSecret } from "../auth.js";
import { WRITE_STD, invalidInput } from "../crud.js";
import { bearerToken, dbError, requireAuth, requireRole } from "../middleware.js";
import { matriculeDepuisQrCarte } from "../qr_carte.js";
import {
  emettreJetonSession,
  emettreTicketVisiteur,
  empreinteVisiteurQr,
  extraireJetonQrPresence,
  verifierJetonQr,
  type ChargeQrPresence,
} from "../qr_presence.js";

/**
 * QR intelligent de présence, maquette validée.
 *
 * Bureau : session par culte, QR signé renouvelé 30 secondes,
 * pause, renouvellement forcé, réglages zone et visiteurs,
 * borne USB HID (clavier, code de carte puis Entrée), recherche
 * accueil sans téléphone, arrivées et doublons en direct.
 * Téléphone membre connecté : scan, compte reconnu, présence
 * pointée, doublon refusé. Nouveau sans compte : même QR,
 * formulaire court, consentement présence requis, suivi et
 * compte facultatifs séparés, aucun compte créé sans accord.
 * Zone église : invitation seulement, jamais pointage automatique.
 * GPS et balise Bluetooth, lot C migration 094. Position membre
 * calculée sur le téléphone, jamais envoyée ici. Le QR signé reste
 * la seule preuve de présence. Lecture invitation sans écriture.
 * Écodim hors QR public, aucun enfant pointé ici.
 */

const uuid = z.string().uuid();

const reglagesSchema = z.object({
  invitation_zone: z.boolean().optional(),
  rayon_metres: z.number().int().min(50).max(500).optional(),
  visiteurs_qr: z.boolean().optional(),
  balise_entree: z.boolean().optional(),
  ouverture_minutes_avant: z.number().int().min(0).max(240).optional(),
  fermeture_minutes_apres: z.number().int().min(0).max(240).optional(),
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
  balise_uuid: z.string().uuid().nullable().optional(),
  balise_majeur: z.number().int().min(0).max(65535).nullable().optional(),
  balise_seuil_rssi: z.number().int().min(-100).max(-30).optional(),
});

// Réglages église, coordonnées et balise, hors session.
const reglagesEgliseSchema = z.object({
  latitude: z.number().min(-90).max(90).nullable().optional(),
  longitude: z.number().min(-180).max(180).nullable().optional(),
  balise_uuid: z.string().uuid().nullable().optional(),
  balise_majeur: z.number().int().min(0).max(65535).nullable().optional(),
  balise_seuil_rssi: z.number().int().min(-100).max(-30).optional(),
});

type ReglagesEglise = z.infer<typeof reglagesEgliseSchema>;

/**
 * Écrit les seuls champs église fournis, périmètre session.
 * Null efface vraiment, aucun COALESCE qui garderait l'ancien.
 */
async function reglerEglise(
  db: Pool,
  churchId: string,
  champs: ReglagesEglise,
): Promise<void> {
  const colonnes = [
    "latitude", "longitude", "balise_uuid", "balise_majeur",
    "balise_seuil_rssi",
  ] as const;
  const sets: string[] = [];
  const valeurs: unknown[] = [];
  for (const colonne of colonnes) {
    const valeur = champs[colonne];
    if (valeur !== undefined) {
      valeurs.push(
        colonne === "balise_uuid" && typeof valeur === "string"
          ? valeur.toLowerCase()
          : valeur,
      );
      sets.push(`${colonne} = $${valeurs.length}`);
    }
  }
  if (sets.length === 0) return;
  valeurs.push(churchId);
  await db.query(
    `UPDATE churches SET ${sets.join(", ")} WHERE id = $${valeurs.length}`,
    valeurs,
  );
}

interface SessionQr {
  id: string;
  church_id: string;
  culte_id: string;
  statut: string;
  generation: number;
  invitation_zone: boolean;
  rayon_metres: number;
  visiteurs_qr: boolean;
  balise_entree: boolean;
  ouverture_minutes_avant: number;
  fermeture_minutes_apres: number;
  ouverte_at: string;
  fermee_at: string | null;
  culte_titre: string;
  culte_date_heure: string;
  culte_date_heure_fin: string | null;
  eglise_nom: string;
  latitude: number | null;
  longitude: number | null;
  balise_uuid: string | null;
  balise_majeur: number | null;
  balise_seuil_rssi: number;
}

const SELECT_SESSION = `
  SELECT s.*, c.titre AS culte_titre, c.date_heure AS culte_date_heure,
         c.date_heure_fin AS culte_date_heure_fin,
         e.name AS eglise_nom, e.latitude, e.longitude,
         e.balise_uuid, e.balise_majeur, e.balise_seuil_rssi
    FROM sessions_qr_presence s
    JOIN cultes c ON c.id = s.culte_id
    JOIN churches e ON e.id = s.church_id`;

// Limite douce des routes publiques, par adresse, mémoire du
// processus. Assez contre le martelage, jamais contre une file
// d'arrivée réelle derrière une même connexion partagée.
const tentativesPubliques = new Map<string, { debut: number; nombre: number }>();
function limitePublique(req: FastifyRequest, cle: string, max: number): boolean {
  const maintenant = Date.now();
  const id = `${cle}:${req.ip}`;
  const entree = tentativesPubliques.get(id);
  if (!entree || maintenant - entree.debut > 60_000) {
    tentativesPubliques.set(id, { debut: maintenant, nombre: 1 });
    return true;
  }
  entree.nombre += 1;
  return entree.nombre <= max;
}

async function journaliser(
  db: Pool,
  session: SessionQr,
  type: string,
  resultat: string,
  motif: string | null,
  memberId: string | null = null,
  visiteurCulteId: string | null = null,
): Promise<void> {
  await db.query(
    `INSERT INTO qr_presence_tentatives
       (church_id, culte_id, session_qr_id, type, resultat, motif,
        member_id, visiteur_culte_id)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
    [session.church_id, session.culte_id, session.id, type, resultat, motif,
     memberId, visiteurCulteId],
  );
}

/** Fenêtre du culte dépassée, fermeture automatique paresseuse. */
async function fermerSiExpiree(db: Pool, session: SessionQr): Promise<SessionQr> {
  if (session.statut === "fermee") return session;
  const fin = session.culte_date_heure_fin
    ? new Date(session.culte_date_heure_fin).getTime()
    : new Date(session.culte_date_heure).getTime() + 3 * 60 * 60 * 1000;
  const limite = fin + session.fermeture_minutes_apres * 60_000;
  if (Date.now() <= limite) return session;
  const { rows } = await db.query(
    `UPDATE sessions_qr_presence
        SET statut = 'fermee', fermee_at = now(), updated_at = now()
      WHERE id = $1 RETURNING statut, fermee_at`,
    [session.id],
  );
  return { ...session, statut: rows[0].statut, fermee_at: rows[0].fermee_at };
}

async function sessionParId(
  db: Pool,
  id: string,
  churchId?: string,
): Promise<SessionQr | null> {
  const { rows } = await db.query(
    `${SELECT_SESSION} WHERE s.id = $1 AND ($2::uuid IS NULL OR s.church_id = $2)`,
    [id, churchId ?? null],
  );
  if (rows.length === 0) return null;
  return fermerSiExpiree(db, rows[0] as SessionQr);
}

async function compteurs(db: Pool, session: SessionQr) {
  const { rows } = await db.query(
    `SELECT
       (SELECT count(*)::int FROM presences
         WHERE church_id = $1 AND culte_id = $2 AND statut = 'present') AS membres,
       (SELECT count(*)::int FROM visiteurs_culte
         WHERE church_id = $1 AND culte_id = $2) AS visiteurs,
       (SELECT count(*)::int FROM qr_presence_tentatives
         WHERE session_qr_id = $3 AND resultat = 'deja_pointe') AS doublons_refuses`,
    [session.church_id, session.culte_id, session.id],
  );
  const r = rows[0] as { membres: number; visiteurs: number; doublons_refuses: number };
  return { ...r, presents: r.membres + r.visiteurs };
}

async function arriveesRecentes(db: Pool, session: SessionQr) {
  const { rows } = await db.query(
    `SELECT nom, type, heure, source FROM (
       SELECT m.full_name AS nom, 'membre' AS type, p.pointe_at AS heure,
              p.mode AS source
         FROM presences p JOIN members m ON m.id = p.member_id
        WHERE p.church_id = $1 AND p.culte_id = $2 AND p.statut = 'present'
       UNION ALL
       SELECT COALESCE(v.nom, 'Visiteur') AS nom, 'visiteur' AS type,
              v.pointe_at AS heure, v.source AS source
         FROM visiteurs_culte v
        WHERE v.church_id = $1 AND v.culte_id = $2
     ) arrivees ORDER BY heure DESC LIMIT 30`,
    [session.church_id, session.culte_id],
  );
  return rows;
}

function vueSession(req: FastifyRequest, session: SessionQr) {
  const jeton = session.statut === "ouverte" ? emettreJetonSession(session) : null;
  return {
    id: session.id,
    church_id: session.church_id,
    culte_id: session.culte_id,
    statut: session.statut,
    generation: session.generation,
    invitation_zone: session.invitation_zone,
    rayon_metres: session.rayon_metres,
    visiteurs_qr: session.visiteurs_qr,
    balise_entree: session.balise_entree,
    ouverture_minutes_avant: session.ouverture_minutes_avant,
    fermeture_minutes_apres: session.fermeture_minutes_apres,
    latitude: session.latitude,
    longitude: session.longitude,
    balise_uuid: session.balise_uuid,
    balise_majeur: session.balise_majeur,
    balise_seuil_rssi: session.balise_seuil_rssi ?? -75,
    eglise_nom: session.eglise_nom,
    culte_titre: session.culte_titre,
    culte_date_heure: session.culte_date_heure,
    culte_date_heure_fin: session.culte_date_heure_fin,
    ouverte_at: session.ouverte_at,
    fermee_at: session.fermee_at,
    jeton: jeton?.jeton ?? null,
    qr_contenu: jeton
      ? `${req.protocol}://${req.hostname}/qr-presence/p?t=${jeton.jeton}`
      : null,
    jeton_expire_at: jeton?.expire_at ?? null,
    renouvelle_dans_secondes: jeton?.renouvelle_dans_secondes ?? null,
  };
}

async function vueComplete(req: FastifyRequest, db: Pool, session: SessionQr) {
  return {
    session: vueSession(req, session),
    compteurs: await compteurs(db, session),
    arrivees: await arriveesRecentes(db, session),
  };
}

/** Session ouverte exigée par un jeton, génération comprise. */
async function sessionDepuisCharge(
  db: Pool,
  charge: ChargeQrPresence,
  verifierGeneration: boolean,
): Promise<{ session: SessionQr } | { erreur: string; message: string; statut: number }> {
  const session = await sessionParId(db, charge.sid);
  if (!session || session.church_id !== charge.cid || session.culte_id !== charge.culte) {
    return { erreur: "qr_invalide", message: "QR invalide. Scannez le code affiché.", statut: 400 };
  }
  if (verifierGeneration && charge.gen !== session.generation) {
    return {
      erreur: "qr_expire",
      message: "Code renouvelé. Scannez le QR affiché maintenant.",
      statut: 410,
    };
  }
  if (session.statut === "pause") {
    return {
      erreur: "session_pause",
      message: "Présence en pause. Voyez l'accueil.",
      statut: 409,
    };
  }
  if (session.statut !== "ouverte") {
    return {
      erreur: "session_fermee",
      message: "Session fermée pour ce culte. Voyez l'accueil.",
      statut: 409,
    };
  }
  return { session };
}

/**
 * Pointage membre partagé, scan téléphone, borne USB, recherche
 * accueil. Unicité base, un membre une fois par culte, premier
 * pointage jamais écrasé.
 */
async function pointerMembreQr(
  db: Pool,
  session: SessionQr,
  memberId: string,
  membreNom: string,
  mode: string,
  typeJournal: string,
  pointePar: string | null,
): Promise<{ deja: boolean; presence: Record<string, unknown> | null }> {
  const { rows } = await db.query(
    `INSERT INTO presences
       (church_id, culte_id, member_id, statut, mode, pointe_par, session_qr_id)
     VALUES ($1,$2,$3,'present',$4,$5,$6)
     ON CONFLICT (member_id, culte_id) WHERE culte_id IS NOT NULL DO NOTHING
     RETURNING *`,
    [session.church_id, session.culte_id, memberId, mode, pointePar, session.id],
  );
  if (rows.length === 0) {
    await journaliser(db, session, typeJournal, "deja_pointe", "doublon", memberId);
    return { deja: true, presence: null };
  }
  await journaliser(db, session, typeJournal, "pointe", null, memberId);
  await auditLog(db, {
    churchId: session.church_id,
    userId: pointePar,
    action: "presence.qr_pointee",
    details: { membre_id: memberId, culte_id: session.culte_id, mode },
  });
  return { deja: false, presence: { ...rows[0], membre_nom: membreNom } };
}

export function registerQrPresenceRoutes(app: FastifyInstance, db: Pool) {
  const bureau = { preHandler: [requireAuth(db), requireRole(...WRITE_STD)] };

  // -- Bureau et paramètres, coordonnées église et balise entrée. --
  //    Mère et tutelle même interface, périmètre session seul.
  app.get("/qr-presence/reglages", bureau, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT name AS eglise_nom, latitude, longitude, balise_uuid,
                balise_majeur, balise_seuil_rssi
           FROM churches WHERE id = $1`,
        [req.session.churchId],
      );
      if (rows.length === 0) {
        return reply.code(404).send({
          error: "not_found", message: "Église introuvable.",
        });
      }
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });

  app.patch("/qr-presence/reglages", bureau, async (req, reply) => {
    const parsed = reglagesEgliseSchema.safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      await reglerEglise(db, req.session.churchId, parsed.data);
      await auditLog(db, {
        churchId: req.session.churchId,
        userId: req.session.userId,
        action: "qr_presence.reglages_invitation",
        details: { champs: Object.keys(parsed.data) },
      });
      const { rows } = await db.query(
        `SELECT name AS eglise_nom, latitude, longitude, balise_uuid,
                balise_majeur, balise_seuil_rssi
           FROM churches WHERE id = $1`,
        [req.session.churchId],
      );
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });

  // -- Membre connecté, invitation GPS et Bluetooth du culte. -----
  //    Lecture seule, aucune écriture, aucun jeton QR livré ici.
  //    Coordonnées église et balise seulement, distance calculée
  //    sur le téléphone, position membre jamais reçue ici.
  app.get(
    "/qr-presence/invitation",
    { preHandler: [requireAuth(db)] },
    async (req, reply) => {
      const parsed = z.object({ culte_id: uuid }).safeParse(req.query);
      if (!parsed.success) { invalidInput(reply, parsed.error); return; }
      try {
        const { rows } = await db.query(
          `SELECT c.titre AS culte_titre, c.date_heure,
                  c.date_heure_fin,
                  e.name AS eglise_nom, e.latitude, e.longitude,
                  e.balise_uuid, e.balise_majeur, e.balise_seuil_rssi,
                  s.statut AS session_statut,
                  s.invitation_zone, s.rayon_metres, s.balise_entree,
                  s.fermeture_minutes_apres
             FROM cultes c
             JOIN churches e ON e.id = c.church_id
             LEFT JOIN sessions_qr_presence s
               ON s.culte_id = c.id AND s.church_id = c.church_id
              AND s.statut IN ('ouverte', 'pause')
            WHERE c.id = $1 AND c.church_id = $2`,
          [parsed.data.culte_id, req.session.churchId],
        );
        if (rows.length === 0) {
          return reply.code(404).send({
            error: "not_found",
            message: "Culte introuvable dans votre église.",
          });
        }
        const r = rows[0];
        // Expiration calculée en lecture, session non modifiée ici.
        const fin = r.date_heure_fin
          ? new Date(r.date_heure_fin).getTime()
          : new Date(r.date_heure).getTime() + 3 * 60 * 60 * 1000;
        const limite = fin + (r.fermeture_minutes_apres ?? 30) * 60_000;
        const sessionOuverte =
          r.session_statut === "ouverte" && Date.now() <= limite;
        return reply.send({
          culte_id: parsed.data.culte_id,
          culte_titre: r.culte_titre,
          eglise_nom: r.eglise_nom,
          session_ouverte: sessionOuverte,
          invitation_zone: r.invitation_zone ?? true,
          rayon_metres: r.rayon_metres ?? 150,
          balise_entree: r.balise_entree ?? false,
          latitude: r.latitude,
          longitude: r.longitude,
          balise_uuid: r.balise_uuid,
          balise_majeur: r.balise_majeur,
          balise_seuil_rssi: r.balise_seuil_rssi ?? -75,
        });
      } catch (e) { return dbError(reply, e); }
    },
  );

  // -- Bureau, ouvrir ou reprendre la session du culte. ----------
  app.post("/qr-presence/sessions", bureau, async (req, reply) => {
    const parsed = z
      .object({ culte_id: uuid })
      .merge(reglagesSchema)
      .safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const { culte_id, latitude, longitude, balise_uuid, balise_majeur,
      balise_seuil_rssi, ...reglages } = parsed.data;
    try {
      const culte = await db.query(
        `SELECT id FROM cultes WHERE id = $1 AND church_id = $2`,
        [culte_id, req.session.churchId],
      );
      if (culte.rows.length === 0) {
        return reply.code(404).send({
          error: "not_found", message: "Culte introuvable dans votre église.",
        });
      }
      await reglerEglise(db, req.session.churchId, {
        latitude, longitude, balise_uuid, balise_majeur, balise_seuil_rssi,
      });
      const existante = await db.query(
        `${SELECT_SESSION}
          WHERE s.culte_id = $1 AND s.church_id = $2
            AND s.statut IN ('ouverte', 'pause')`,
        [culte_id, req.session.churchId],
      );
      let session: SessionQr;
      if (existante.rows.length > 0) {
        session = await fermerSiExpiree(db, existante.rows[0] as SessionQr);
        if (session.statut === "fermee") {
          return reply.code(409).send({
            error: "session_fermee",
            message: "Fenêtre du culte terminée, session fermée.",
          });
        }
      } else {
        const { rows } = await db.query(
          `INSERT INTO sessions_qr_presence
             (church_id, culte_id, ouverte_par, invitation_zone, rayon_metres,
              visiteurs_qr, balise_entree, ouverture_minutes_avant,
              fermeture_minutes_apres)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
           ON CONFLICT (culte_id) WHERE statut IN ('ouverte', 'pause')
           DO NOTHING RETURNING id`,
          [req.session.churchId, culte_id, req.session.userId,
           reglages.invitation_zone ?? true, reglages.rayon_metres ?? 150,
           reglages.visiteurs_qr ?? true, reglages.balise_entree ?? false,
           reglages.ouverture_minutes_avant ?? 45,
           reglages.fermeture_minutes_apres ?? 30],
        );
        const id = rows[0]?.id as string | undefined;
        const relue = id
          ? await sessionParId(db, id, req.session.churchId)
          : (await db.query(
              `${SELECT_SESSION} WHERE s.culte_id = $1 AND s.church_id = $2
                 AND s.statut IN ('ouverte', 'pause')`,
              [culte_id, req.session.churchId],
            )).rows[0] as SessionQr;
        session = relue as SessionQr;
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "qr_presence.session_ouverte",
          details: { session_id: session.id, culte_id },
        });
      }
      return reply.send(await vueComplete(req, db, session));
    } catch (e) { return dbError(reply, e); }
  });

  // -- Bureau, session active d'un culte, jeton frais, compteurs. -
  app.get("/qr-presence/sessions/active", bureau, async (req, reply) => {
    const parsed = z.object({ culte_id: uuid }).safeParse(req.query);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const { rows } = await db.query(
        `${SELECT_SESSION}
          WHERE s.culte_id = $1 AND s.church_id = $2
            AND s.statut IN ('ouverte', 'pause')`,
        [parsed.data.culte_id, req.session.churchId],
      );
      if (rows.length === 0) return reply.send({ session: null });
      const session = await fermerSiExpiree(db, rows[0] as SessionQr);
      if (session.statut === "fermee") return reply.send({ session: null });
      return reply.send(await vueComplete(req, db, session));
    } catch (e) { return dbError(reply, e); }
  });

  app.get("/qr-presence/sessions/:id", bureau, async (req, reply) => {
    try {
      const session = await sessionParId(
        db, (req.params as { id: string }).id, req.session.churchId,
      );
      if (!session) {
        return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
      }
      return reply.send(await vueComplete(req, db, session));
    } catch (e) { return dbError(reply, e); }
  });

  // -- Bureau, pause, reprise, fermeture, réglages. --------------
  app.patch("/qr-presence/sessions/:id", bureau, async (req, reply) => {
    const parsed = z
      .object({ statut: z.enum(["ouverte", "pause", "fermee"]).optional() })
      .merge(reglagesSchema)
      .safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const { latitude, longitude, balise_uuid, balise_majeur,
      balise_seuil_rssi, ...champs } = parsed.data;
    try {
      const avant = await sessionParId(
        db, (req.params as { id: string }).id, req.session.churchId,
      );
      if (!avant) {
        return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
      }
      if (avant.statut === "fermee" && champs.statut && champs.statut !== "fermee") {
        return reply.code(409).send({
          error: "session_fermee",
          message: "Session fermée. Ouvrez une session sur le prochain culte.",
        });
      }
      await reglerEglise(db, req.session.churchId, {
        latitude, longitude, balise_uuid, balise_majeur, balise_seuil_rssi,
      });
      const colonnes = [
        "statut", "invitation_zone", "rayon_metres", "visiteurs_qr",
        "balise_entree", "ouverture_minutes_avant", "fermeture_minutes_apres",
      ] as const;
      const sets: string[] = [];
      const valeurs: unknown[] = [];
      for (const colonne of colonnes) {
        const valeur = champs[colonne];
        if (valeur !== undefined) {
          valeurs.push(valeur);
          sets.push(`${colonne} = $${valeurs.length}`);
        }
      }
      if (champs.statut === "fermee") sets.push("fermee_at = now()");
      if (champs.statut === "ouverte") sets.push("fermee_at = NULL");
      if (sets.length > 0) {
        valeurs.push(avant.id, req.session.churchId);
        await db.query(
          `UPDATE sessions_qr_presence SET ${sets.join(", ")}, updated_at = now()
            WHERE id = $${valeurs.length - 1} AND church_id = $${valeurs.length}`,
          valeurs,
        );
      }
      const session = await sessionParId(db, avant.id, req.session.churchId);
      return reply.send(await vueComplete(req, db, session as SessionQr));
    } catch (e) { return dbError(reply, e); }
  });

  // -- Bureau, renouvellement forcé, anciens jetons refusés. -----
  app.post("/qr-presence/sessions/:id/renouveler", bureau, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `UPDATE sessions_qr_presence
            SET generation = generation + 1, updated_at = now()
          WHERE id = $1 AND church_id = $2 AND statut = 'ouverte'
          RETURNING id`,
        [(req.params as { id: string }).id, req.session.churchId],
      );
      if (rows.length === 0) {
        return reply.code(409).send({
          error: "session_non_ouverte",
          message: "Session non ouverte, renouvellement impossible.",
        });
      }
      const session = await sessionParId(db, rows[0].id, req.session.churchId);
      return reply.send(await vueComplete(req, db, session as SessionQr));
    } catch (e) { return dbError(reply, e); }
  });

  // -- Borne USB HID, lecteur clavier, carte membre puis Entrée. -
  app.post("/qr-presence/sessions/:id/borne", bureau, async (req, reply) => {
    const parsed = z.object({ code: z.string().min(1).max(500) }).safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const session = await sessionParId(
        db, (req.params as { id: string }).id, req.session.churchId,
      );
      if (!session) {
        return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
      }
      if (session.statut !== "ouverte") {
        return reply.code(409).send({
          error: "session_non_ouverte", message: "Session non ouverte.",
        });
      }
      // Un QR de session lu par la borne ne pointe personne seul.
      if (extraireJetonQrPresence(parsed.data.code)) {
        await journaliser(db, session, "borne_usb", "refuse", "qr_session_a_la_borne");
        return reply.code(400).send({
          error: "invalid_input",
          message: "QR de session lu à la borne. Présentez la carte de membre.",
        });
      }
      let matricule: string;
      try {
        matricule = await matriculeDepuisQrCarte(
          db, req.session.churchId, parsed.data.code,
        );
      } catch (e) {
        await journaliser(db, session, "borne_usb", "refuse", "carte_refusee");
        throw e;
      }
      const membre = await db.query(
        `SELECT id, full_name FROM members WHERE matricule = $1 AND church_id = $2`,
        [matricule, req.session.churchId],
      );
      if (membre.rows.length === 0) {
        await journaliser(db, session, "borne_usb", "refuse", "membre_introuvable");
        return reply.code(404).send({
          error: "not_found", message: "Aucun membre avec cette carte.",
        });
      }
      const resultat = await pointerMembreQr(
        db, session, membre.rows[0].id, membre.rows[0].full_name,
        "borne_usb", "borne_usb", req.session.userId,
      );
      if (resultat.deja) {
        return reply.code(409).send({
          error: "deja_pointe",
          message: `Déjà pointé pour ce culte, ${membre.rows[0].full_name}.`,
          membre_nom: membre.rows[0].full_name,
        });
      }
      return reply.send({
        ok: true, type: "membre",
        membre_nom: membre.rows[0].full_name,
        presence: resultat.presence,
        compteurs: await compteurs(db, session),
      });
    } catch (e) {
      const erreur = e as { code?: string; message?: string; statut?: number };
      if (erreur.code && erreur.statut) {
        return reply.code(erreur.statut).send({
          error: erreur.code, message: erreur.message,
        });
      }
      return dbError(reply, e);
    }
  });

  // -- Recherche accueil, sans téléphone, même anti doublon. -----
  app.get("/qr-presence/sessions/:id/recherche", bureau, async (req, reply) => {
    const parsed = z.object({ q: z.string().min(2).max(120) }).safeParse(req.query);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const session = await sessionParId(
        db, (req.params as { id: string }).id, req.session.churchId,
      );
      if (!session) {
        return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
      }
      const motif = `%${parsed.data.q.trim().replace(/[%_]/g, "")}%`;
      const { rows } = await db.query(
        `SELECT m.id, m.full_name, m.matricule, m.phone,
                EXISTS (SELECT 1 FROM presences p
                         WHERE p.member_id = m.id AND p.culte_id = $3
                           AND p.statut = 'present') AS deja_pointe
           FROM members m
          WHERE m.church_id = $1
            AND (m.full_name ILIKE $2 OR m.matricule ILIKE $2
                 OR COALESCE(m.phone, '') ILIKE $2)
          ORDER BY m.full_name ASC LIMIT 20`,
        [req.session.churchId, motif, session.culte_id],
      );
      return reply.send({ total: rows.length, items: rows });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/qr-presence/sessions/:id/recherche/pointer", bureau, async (req, reply) => {
    const parsed = z.object({ member_id: uuid }).safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    try {
      const session = await sessionParId(
        db, (req.params as { id: string }).id, req.session.churchId,
      );
      if (!session) {
        return reply.code(404).send({ error: "not_found", message: "Session introuvable." });
      }
      if (session.statut !== "ouverte") {
        return reply.code(409).send({
          error: "session_non_ouverte", message: "Session non ouverte.",
        });
      }
      const membre = await db.query(
        `SELECT id, full_name FROM members WHERE id = $1 AND church_id = $2`,
        [parsed.data.member_id, req.session.churchId],
      );
      if (membre.rows.length === 0) {
        return reply.code(404).send({ error: "not_found", message: "Membre introuvable." });
      }
      const resultat = await pointerMembreQr(
        db, session, membre.rows[0].id, membre.rows[0].full_name,
        "recherche_accueil", "recherche_accueil", req.session.userId,
      );
      if (resultat.deja) {
        return reply.code(409).send({
          error: "deja_pointe",
          message: `Déjà pointé pour ce culte, ${membre.rows[0].full_name}.`,
          membre_nom: membre.rows[0].full_name,
        });
      }
      return reply.send({
        ok: true, type: "membre", membre_nom: membre.rows[0].full_name,
        presence: resultat.presence, compteurs: await compteurs(db, session),
      });
    } catch (e) { return dbError(reply, e); }
  });

  // -- Scan téléphone. Connecté, membre reconnu et pointé. -------
  //    Sans compte, ticket visiteur court, formulaire ensuite.
  app.post("/qr-presence/scan", async (req, reply) => {
    if (!limitePublique(req, "scan", 120)) {
      return reply.code(429).send({
        error: "trop_de_tentatives", message: "Trop de scans. Réessayez dans une minute.",
      });
    }
    const parsed = z.object({ jeton: z.string().min(10).max(2000) }).safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const brut = extraireJetonQrPresence(parsed.data.jeton) ?? parsed.data.jeton;
    const charge = verifierJetonQr(brut, "session");
    if (!charge) {
      return reply.code(410).send({
        error: "qr_expire",
        message: "Code expiré ou invalide. Scannez le QR affiché maintenant.",
      });
    }
    try {
      const controle = await sessionDepuisCharge(db, charge, true);
      if ("erreur" in controle) {
        return reply.code(controle.statut).send({
          error: controle.erreur, message: controle.message,
        });
      }
      const session = controle.session;
      const jetonAuth = bearerToken(req);
      if (!jetonAuth) {
        if (!session.visiteurs_qr) {
          await journaliser(db, session, "visiteur", "refuse", "visiteurs_qr_fermes");
          return reply.code(403).send({
            error: "visiteurs_qr_fermes",
            message: "Visiteurs par QR fermés. Voyez l'accueil.",
          });
        }
        const ticket = emettreTicketVisiteur(session);
        return reply.send({
          ok: true, type: "visiteur",
          eglise_nom: session.eglise_nom,
          culte_titre: session.culte_titre,
          culte_date_heure: session.culte_date_heure,
          ticket_visiteur: ticket.ticket,
          ticket_expire_at: ticket.expire_at,
        });
      }
      // Compte connecté, vérifié comme requireAuth, église du
      // jeton comparée à l'église du QR avant tout pointage.
      let contenu: { sub?: string; churchId?: string; v?: number };
      try {
        contenu = jwt.verify(jetonAuth, getJwtSecret()) as typeof contenu;
      } catch {
        return reply.code(401).send({
          error: "unauthorized", message: "Session expirée. Reconnectez-vous.",
        });
      }
      if (!contenu.sub || !contenu.churchId) {
        return reply.code(401).send({ error: "unauthorized", message: "Jeton incomplet." });
      }
      const compte = await db.query(
        `SELECT u.token_version, u.member_id,
                EXISTS (SELECT 1 FROM church_users cu
                         WHERE cu.user_id = u.id AND cu.church_id = $2) AS membre_eglise
           FROM users u WHERE u.id = $1`,
        [contenu.sub, contenu.churchId],
      );
      if (compte.rows.length === 0 ||
          (contenu.v ?? 0) !== compte.rows[0].token_version ||
          !compte.rows[0].membre_eglise) {
        return reply.code(401).send({
          error: "unauthorized", message: "Session invalide. Reconnectez-vous.",
        });
      }
      if (contenu.churchId !== session.church_id) {
        await journaliser(db, session, "membre", "refuse", "autre_eglise");
        return reply.code(403).send({
          error: "autre_eglise",
          message: "Votre compte est rattaché à une autre église. Voyez l'accueil, visiteur bienvenu.",
        });
      }
      const membre = await db.query(
        `SELECT m.id, m.full_name FROM members m
          WHERE m.church_id = $1
            AND (m.id = $2 OR m.user_id = $3)
          LIMIT 1`,
        [session.church_id, compte.rows[0].member_id ?? null, contenu.sub],
      );
      if (membre.rows.length === 0) {
        await journaliser(db, session, "membre", "refuse", "sans_fiche_membre");
        return reply.code(422).send({
          error: "sans_fiche_membre",
          message: "Aucune fiche membre liée à votre compte. Voyez l'accueil.",
        });
      }
      const resultat = await pointerMembreQr(
        db, session, membre.rows[0].id, membre.rows[0].full_name,
        "qr_intelligent", "membre", contenu.sub,
      );
      if (resultat.deja) {
        return reply.code(409).send({
          error: "deja_pointe",
          message: `Déjà pointé pour ce culte, ${membre.rows[0].full_name}. Bon culte.`,
          membre_nom: membre.rows[0].full_name,
          eglise_nom: session.eglise_nom,
          culte_titre: session.culte_titre,
        });
      }
      return reply.send({
        ok: true, type: "membre",
        membre_nom: membre.rows[0].full_name,
        eglise_nom: session.eglise_nom,
        culte_titre: session.culte_titre,
        culte_date_heure: session.culte_date_heure,
        presence: resultat.presence,
      });
    } catch (e) { return dbError(reply, e); }
  });

  // -- Nouveau sans compte, consentements séparés. ---------------
  app.post("/qr-presence/visiteur", async (req, reply) => {
    if (!limitePublique(req, "visiteur", 60)) {
      return reply.code(429).send({
        error: "trop_de_tentatives", message: "Trop d'envois. Réessayez dans une minute.",
      });
    }
    const parsed = z.object({
      ticket_visiteur: z.string().min(10).max(2000),
      nom: z.string().trim().min(2).max(200),
      contact: z.string().trim().max(200).optional(),
      lieu_habitation: z.string().trim().max(200).optional(),
      consentement_presence: z.boolean(),
      consentement_suivi: z.boolean().default(false),
      consentement_compte: z.boolean().default(false),
    }).safeParse(req.body);
    if (!parsed.success) { invalidInput(reply, parsed.error); return; }
    const donnees = parsed.data;
    if (!donnees.consentement_presence) {
      return reply.code(400).send({
        error: "consentement_requis",
        message: "Consentement présence requis. Rien n'a été enregistré.",
      });
    }
    const charge = verifierJetonQr(donnees.ticket_visiteur, "ticket_visiteur");
    if (!charge) {
      return reply.code(410).send({
        error: "ticket_expire",
        message: "Délai dépassé. Scannez de nouveau le QR affiché.",
      });
    }
    try {
      const controle = await sessionDepuisCharge(db, charge, false);
      if ("erreur" in controle) {
        return reply.code(controle.statut).send({
          error: controle.erreur, message: controle.message,
        });
      }
      const session = controle.session;
      if (!session.visiteurs_qr) {
        return reply.code(403).send({
          error: "visiteurs_qr_fermes",
          message: "Visiteurs par QR fermés. Voyez l'accueil.",
        });
      }
      const contact = donnees.contact?.trim() ? donnees.contact.trim() : null;
      const email = contact && contact.includes("@") ? contact : null;
      const telephone = contact && !email ? contact : null;
      const lieu = donnees.lieu_habitation?.trim()
        ? donnees.lieu_habitation.trim() : null;
      const empreinte = empreinteVisiteurQr(donnees.nom, contact, lieu);

      // Suivi ou compte demandés, fiche visiteur pour l'accueil.
      // Aucun compte utilisateur créé ici, jamais sans accord, et
      // l'accord compte seul ne crée pas le compte, lien plus tard.
      let visiteurId: string | null = null;
      if (donnees.consentement_suivi || donnees.consentement_compte) {
        const { rows } = await db.query(
          `INSERT INTO visiteurs
             (church_id, nom, telephone, email, lieu_habitation, suivi, culte_id)
           VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
          [session.church_id, donnees.nom, telephone, email, lieu,
           donnees.consentement_suivi ? "appel" : "aucun", session.culte_id],
        );
        visiteurId = rows[0].id as string;
      }
      const { rows } = await db.query(
        `INSERT INTO visiteurs_culte
           (church_id, culte_id, nom, telephone, email, lieu_habitation,
            consentement_presence, consentement_suivi, consentement_compte,
            source, session_qr_id, visiteur_id, empreinte_unicite)
         VALUES ($1,$2,$3,$4,$5,$6,TRUE,$7,$8,'qr_intelligent',$9,$10,$11)
         ON CONFLICT (culte_id, empreinte_unicite)
           WHERE empreinte_unicite IS NOT NULL DO NOTHING
         RETURNING *`,
        [session.church_id, session.culte_id, donnees.nom, telephone, email,
         lieu, donnees.consentement_suivi, donnees.consentement_compte,
         session.id, visiteurId, empreinte],
      );
      if (rows.length === 0) {
        if (visiteurId) {
          await db.query(`DELETE FROM visiteurs WHERE id = $1`, [visiteurId]);
        }
        await journaliser(db, session, "visiteur", "deja_pointe", "doublon");
        return reply.code(409).send({
          error: "deja_pointe",
          message: `Présence déjà enregistrée pour ce culte, ${donnees.nom}. Bienvenue.`,
        });
      }
      await journaliser(db, session, "visiteur", "pointe", null, null, rows[0].id);
      await auditLog(db, {
        churchId: session.church_id,
        userId: null,
        action: "presence.qr_visiteur",
        details: {
          culte_id: session.culte_id,
          suivi: donnees.consentement_suivi,
          compte_demande: donnees.consentement_compte,
        },
      });
      return reply.code(201).send({
        ok: true, type: "visiteur", nom: donnees.nom,
        eglise_nom: session.eglise_nom,
        culte_titre: session.culte_titre,
        suivi_demande: donnees.consentement_suivi,
        compte_cree: false,
        visiteur_culte_id: rows[0].id,
      });
    } catch (e) { return dbError(reply, e); }
  });

  // -- Page publique du QR, appareil photo du téléphone. ---------
  //    Formulaire nouveau, membre invité à ouvrir l'application.
  // Jeton en requête, pas en segment : il dépasse la limite de
  // longueur des paramètres de route de Fastify.
  app.get("/qr-presence/p", async (req, reply) => {
    const jeton = String((req.query as { t?: string }).t ?? "");
    return reply.type("text/html; charset=utf-8").send(pagePubliqueQr(jeton));
  });
}

function echapperHtml(valeur: string): string {
  return valeur
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

function pagePubliqueQr(jeton: string): string {
  const jetonSur = echapperHtml(jeton);
  return `<!doctype html>
<html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Présence, e-System Church</title>
<style>
body{margin:0;background:#f0f2f5;color:#050505;font-family:system-ui,sans-serif}
main{max-width:430px;margin:auto;padding:20px 16px 40px}
.carte{background:#fff;border-radius:18px;padding:18px;margin-top:14px}
h1{font-size:26px;margin:8px 0 4px}h2{font-size:20px;margin:0 0 6px}
p{color:#65676b;line-height:1.45}
label{display:block;font-weight:700;font-size:14px;margin:14px 0 6px}
input[type=text],input[type=tel]{width:100%;box-sizing:border-box;border:1px solid #ccd0d5;border-radius:13px;padding:13px;font-size:16px}
.consent{display:flex;gap:11px;align-items:flex-start;background:#f7f9fc;border-radius:14px;padding:12px;margin-top:11px;font-weight:600}
.consent input{width:22px;height:22px;flex:none;accent-color:#1877f2}
.consent small{display:block;color:#65676b;font-weight:400;margin-top:2px}
button{width:100%;border:0;border-radius:14px;background:#1877f2;color:#fff;font-weight:800;min-height:52px;padding:13px;font-size:16px;margin-top:16px}
button:disabled{opacity:.45}
#message{font-weight:700;margin-top:14px;line-height:1.45}
.succes{text-align:center}.check{width:72px;height:72px;border-radius:50%;background:#1877f2;color:#fff;display:grid;place-items:center;font-size:40px;font-weight:900;margin:6px auto 12px}
</style></head><body><main>
<div class="carte"><h1>Bienvenue</h1>
<p id="contexte">Vérification du code en cours.</p>
<p>Membre, ouvrez e-System Church et scannez ce QR dans l'application, votre compte fera le reste.</p></div>
<form class="carte" id="formulaire" hidden>
<h2>Première visite</h2>
<p>Moins d'une minute. Aucun compte créé sans votre accord.</p>
<label for="nom">Nom complet</label>
<input id="nom" type="text" autocomplete="name" required>
<label for="contact">Téléphone ou courriel, facultatif</label>
<input id="contact" type="tel" autocomplete="tel">
<label for="lieu">Quartier ou ville, facultatif</label>
<input id="lieu" type="text" autocomplete="address-level2">
<label class="consent"><input id="cp" type="checkbox">
<span>J'accepte l'enregistrement de ma présence<small>Pour ce culte et l'accueil de l'église.</small></span></label>
<label class="consent"><input id="cs" type="checkbox">
<span>Je souhaite être recontacté<small>Facultatif, suivi seulement si coché.</small></span></label>
<label class="consent"><input id="cc" type="checkbox">
<span>Créer mon compte plus tard<small>Facultatif, lien envoyé seulement si coché.</small></span></label>
<button id="envoyer" type="submit">Je suis présent</button>
<div id="message" role="status"></div>
</form>
<div class="carte succes" id="succes" hidden>
<div class="check">✓</div><h2>Bienvenue</h2><p id="succesTexte"></p></div>
<script>
const jeton = ${JSON.stringify(jetonSur)};
let ticket = null;
const contexte = document.getElementById('contexte');
const formulaire = document.getElementById('formulaire');
const message = document.getElementById('message');
fetch('/qr-presence/scan', {method:'POST', headers:{'content-type':'application/json'},
  body: JSON.stringify({jeton})})
.then(async r => { const d = await r.json(); if (!r.ok) throw new Error(d.message || 'Code refusé.'); return d; })
.then(d => {
  ticket = d.ticket_visiteur;
  contexte.textContent = d.eglise_nom + ', ' + d.culte_titre + '.';
  formulaire.hidden = false;
})
.catch(e => { contexte.textContent = e.message + ' Scannez le QR affiché maintenant.'; });
formulaire.addEventListener('submit', async (e) => {
  e.preventDefault();
  const nom = document.getElementById('nom').value.trim();
  if (!nom || !document.getElementById('cp').checked) {
    message.textContent = 'Nom et consentement présence requis.';
    return;
  }
  const bouton = document.getElementById('envoyer');
  bouton.disabled = true;
  try {
    const r = await fetch('/qr-presence/visiteur', {method:'POST',
      headers:{'content-type':'application/json'},
      body: JSON.stringify({ticket_visiteur: ticket, nom,
        contact: document.getElementById('contact').value.trim() || undefined,
        lieu_habitation: document.getElementById('lieu').value.trim() || undefined,
        consentement_presence: true,
        consentement_suivi: document.getElementById('cs').checked,
        consentement_compte: document.getElementById('cc').checked})});
    const d = await r.json();
    if (!r.ok) throw new Error(d.message || 'Envoi refusé.');
    formulaire.hidden = true;
    document.getElementById('succesTexte').textContent =
      'Présence enregistrée, ' + d.nom + '. L’équipe d’accueil est prévenue. Bon culte.';
    document.getElementById('succes').hidden = false;
  } catch (err) {
    message.textContent = err.message;
    bouton.disabled = false;
  }
});
</script></main></body></html>`;
}
