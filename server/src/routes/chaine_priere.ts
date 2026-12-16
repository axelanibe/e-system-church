import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { ficheMembre } from "../messagerie_commun.js";
import { notifierMembre } from "../fcm.js";
import {
  creneauDansProgramme,
  creneauxProgramme,
  heureValide,
  jourPasse,
  joursPlage,
  normaliserHeure,
  normaliserJour,
  prenomDepuisNomComplet,
  rappelValide,
  suiviChaine,
  validerEngagement,
  validerProgramme,
  type ProgrammeChaine,
} from "../chaine_priere.js";

/**
 * Chaîne de prière. Programme admin par jour ou plage (054),
 * créneaux 30 ou 60 minutes, rappel notification (056), suivi
 * couverts et trous, calendrier. Sans programme publié, les
 * 24 heures restent ouvertes, comportement historique.
 * Isolation stricte par church_id. Prénom seul affiché.
 */
const ROLES_CHAINE = ["admin_eglise", "tresorier", "responsable_culte", "membre"];
const ROLES_PROGRAMME = ["admin_eglise", "responsable_culte"];

async function fuseauEglise(db: Pool, churchId: string): Promise<string> {
  const { rows } = await db.query<{ fuseau_horaire: string | null }>(
    `SELECT fuseau_horaire FROM churches WHERE id = $1`, [churchId]);
  return rows[0]?.fuseau_horaire ?? "Africa/Abidjan";
}
async function aujourdHuiEglise(db: Pool, churchId: string): Promise<string> {
  const fuseau = await fuseauEglise(db, churchId);
  const { rows } = await db.query<{ aujourd_hui: string }>(
    `SELECT (now() AT TIME ZONE $1)::date::text AS aujourd_hui`, [fuseau]);
  return rows[0].aujourd_hui;
}
async function monMembre(db: Pool, userId: string, churchId: string): Promise<string | null> {
  const memberId = await ficheMembre(db, userId);
  if (!memberId) return null;
  const { rows } = await db.query<{ church_id: string }>(
    `SELECT church_id FROM members WHERE id = $1`, [memberId]);
  return rows[0]?.church_id === churchId ? memberId : null;
}
async function programmeDuJour(db: Pool, churchId: string, jour: string): Promise<ProgrammeChaine | null> {
  const { rows } = await db.query(
    `SELECT id, theme, but, date_jour::text AS date_jour, heure_debut,
            heure_fin, duree_minutes, publie
       FROM chaine_priere_programmes WHERE church_id = $1 AND date_jour = $2`,
    [churchId, jour]);
  return (rows[0] as ProgrammeChaine | undefined) ?? null;
}
const estAdminProgramme = (role: string) => ROLES_PROGRAMME.includes(role);

/** Programme une notification de rappel, annule l'ancienne en attente. */
async function programmerRappel(db: Pool, args: {
  churchId: string; userId: string; creneauId: string;
  jour: string; heure: number; minute: number; rappel: number | null;
}) {
  await db.query(
    `UPDATE notifications SET statut = 'annulee'
      WHERE church_id = $1 AND type = 'chaine_priere'
        AND reference_id = $2 AND statut = 'en_attente'`,
    [args.churchId, args.creneauId]);
  if (args.rappel == null) return;
  const fuseau = await fuseauEglise(db, args.churchId);
  await db.query(
    `INSERT INTO notifications (church_id, user_id, canal, titre, message, type, reference_id, envoyer_le)
     VALUES ($1, $2, 'push', 'Chaîne de prière', $3, 'chaine_priere', $4,
       (($5::date + make_interval(hours => $6, mins => $7))::timestamp AT TIME ZONE $8)
         - make_interval(mins => $9))`,
    [args.churchId, args.userId,
     `Votre créneau de prière commence à ${args.heure} h ${String(args.minute).padStart(2, "0")}.`,
     args.creneauId, args.jour, args.heure, args.minute, fuseau, args.rappel]);
}

let rappelPlanificateurDemarre = false;
/** Envoie les rappels échus, réclamation atomique par ligne. */
export async function envoyerRappelsChaine(db: Pool): Promise<number> {
  let envoyes = 0;
  for (let i = 0; i < 50; i++) {
    const { rows } = await db.query<{ id: string; church_id: string; user_id: string; titre: string; message: string }>(
      `UPDATE notifications SET statut = 'en_cours'
        WHERE id = (SELECT id FROM notifications
                     WHERE type = 'chaine_priere' AND statut = 'en_attente'
                       AND envoyer_le <= now()
                     ORDER BY envoyer_le LIMIT 1 FOR UPDATE SKIP LOCKED)
        RETURNING id, church_id, user_id, titre, message`);
    if (!rows[0]) break;
    const n = rows[0];
    const memberId = await monMembre(db, n.user_id, n.church_id);
    const r = memberId
      ? await notifierMembre(db, { churchId: n.church_id, memberId, titre: n.titre, corps: n.message, type: "chaine_priere" })
      : { envoye: 0, jetons: 0, desactive: false };
    await db.query(
      `UPDATE notifications SET statut = $2, envoyee_at = CASE WHEN $2 = 'envoyee' THEN now() ELSE envoyee_at END WHERE id = $1`,
      [n.id, r.envoye > 0 ? "envoyee" : r.desactive ? "non_configurée" : "echouee"]);
    if (r.envoye > 0) envoyes++;
  }
  return envoyes;
}
function demarrerRappels(db: Pool) {
  if (rappelPlanificateurDemarre || process.env.RAPPELS_CHAINE === "off") return;
  rappelPlanificateurDemarre = true;
  const timer = setInterval(() => { void envoyerRappelsChaine(db).catch(() => undefined); }, 60_000);
  timer.unref();
}

export function registerChainePriereRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);
  demarrerRappels(db);

  app.get("/chaine-priere", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const query = req.query as { jour?: unknown };
    const aujourdHui = await aujourdHuiEglise(db, req.session.churchId);
    const jour = query.jour == null || query.jour === "" ? aujourdHui : normaliserJour(query.jour);
    if (!jour) return reply.code(400).send({ error: "invalid_input", message: "Jour invalide : un jour AAAA-MM-JJ." });
    try {
      const programmeBrut = await programmeDuJour(db, req.session.churchId, jour);
      const admin = estAdminProgramme(req.session.role);
      const programme = programmeBrut && (programmeBrut.publie || admin) ? programmeBrut : null;
      const { rows } = await db.query<{ heure: number; minute: number; member_id: string; nom_complet: string; rappel_minutes: number | null }>(
        `SELECT cp.heure, cp.minute, cp.member_id, m.full_name AS nom_complet, cp.rappel_minutes
           FROM creneaux_priere cp JOIN members m ON m.id = cp.member_id
          WHERE cp.church_id = $1 AND cp.jour = $2 ORDER BY cp.heure, cp.minute`,
        [req.session.churchId, jour]);
      const memberId = await monMembre(db, req.session.userId, req.session.churchId);
      const ouverts = programme && !programme.publie && !admin ? [] : creneauxProgramme(programme);
      const parCle = new Map(rows.map((r) => [`${r.heure}:${r.minute}`, r]));
      const creneaux = ouverts.map((c) => {
        const pris = parCle.get(`${c.heure}:${c.minute}`);
        return {
          heure: c.heure, minute: c.minute, duree_minutes: c.duree_minutes,
          member_id: pris?.member_id ?? null,
          prenom: pris ? prenomDepuisNomComplet(pris.nom_complet) : "",
          rappel_minutes: pris && pris.member_id === memberId ? pris.rappel_minutes : null,
        };
      });
      const suivi = suiviChaine(programme, rows);
      return reply.send({
        jour, aujourd_hui: aujourdHui,
        programme: programme
          ? { ...programme, couverts: suivi.couverts, total: suivi.total, trous: suivi.trous.length }
          : null,
        heures_couvertes: suivi.couverts, heures_totales: suivi.total,
        suivi, mon_member_id: memberId, creneaux,
      });
    } catch (e) { return dbError(reply, e); }
  });

  // Calendrier : programmes d'une plage avec couverts et trous.
  app.get("/chaine-priere/programmes", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const q = req.query as { debut?: unknown; fin?: unknown };
    const aujourdHui = await aujourdHuiEglise(db, req.session.churchId);
    const debut = normaliserJour(q.debut) ?? aujourdHui;
    const fin = normaliserJour(q.fin) ?? debut;
    if (!joursPlage(debut, fin)) return reply.code(400).send({ error: "invalid_input", message: "Plage invalide, 31 jours maximum." });
    try {
      const admin = estAdminProgramme(req.session.role);
      const { rows } = await db.query(
        `SELECT p.id, p.theme, p.but, p.date_jour::text AS date_jour, p.heure_debut,
                p.heure_fin, p.duree_minutes, p.publie,
                (SELECT count(*)::int FROM creneaux_priere cp
                  WHERE cp.church_id = p.church_id AND cp.jour = p.date_jour) AS pris
           FROM chaine_priere_programmes p
          WHERE p.church_id = $1 AND p.date_jour BETWEEN $2 AND $3
            AND ($4 OR p.publie)
          ORDER BY p.date_jour`,
        [req.session.churchId, debut, fin, admin]);
      const items = rows.map((r: Record<string, unknown>) => {
        const p = r as unknown as ProgrammeChaine;
        const total = creneauxProgramme(p).length;
        const couverts = Math.min(total, Number(r.pris ?? 0));
        return { ...r, couverts, total, trous: total - couverts };
      });
      return reply.send({ items });
    } catch (e) { return dbError(reply, e); }
  });

  app.post("/chaine-priere/programmes", { preHandler: [auth, requireRole(...ROLES_PROGRAMME)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as Record<string, unknown>;
    const refus = validerProgramme(corps);
    if (refus) return reply.code(refus.statut).send({ error: "invalid_input", message: refus.message });
    const jours = joursPlage(corps.date_debut, corps.date_fin)!;
    try {
      const items = [];
      for (const jour of jours) {
        const { rows } = await db.query(
          `INSERT INTO chaine_priere_programmes
             (church_id, theme, but, date_jour, heure_debut, heure_fin, duree_minutes, publie)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
           ON CONFLICT (church_id, date_jour) DO UPDATE SET
             theme = EXCLUDED.theme, but = EXCLUDED.but,
             heure_debut = EXCLUDED.heure_debut, heure_fin = EXCLUDED.heure_fin,
             duree_minutes = EXCLUDED.duree_minutes, publie = EXCLUDED.publie
           RETURNING id, theme, but, date_jour::text AS date_jour, heure_debut, heure_fin, duree_minutes, publie`,
          [req.session.churchId, String(corps.theme).trim(),
           typeof corps.but === "string" && corps.but.trim() ? corps.but.trim() : null,
           jour, corps.heure_debut ?? 0, corps.heure_fin ?? 24,
           corps.duree_minutes ?? 60, corps.publie ?? true]);
        items.push(rows[0]);
      }
      return reply.code(201).send({ items });
    } catch (e) { return dbError(reply, e); }
  });

  app.patch("/chaine-priere/programmes/:id", { preHandler: [auth, requireRole(...ROLES_PROGRAMME)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as { publie?: unknown };
    if (typeof corps.publie !== "boolean") return reply.code(400).send({ error: "invalid_input", message: "Publier doit être vrai ou faux." });
    try {
      const { rows } = await db.query(
        `UPDATE chaine_priere_programmes SET publie = $3
          WHERE id = $1 AND church_id = $2
          RETURNING id, theme, but, date_jour::text AS date_jour, heure_debut, heure_fin, duree_minutes, publie`,
        [(req.params as { id: string }).id, req.session.churchId, corps.publie]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Programme introuvable." });
      return reply.send(rows[0]);
    } catch (e) { return dbError(reply, e); }
  });

  app.delete("/chaine-priere/programmes/:id", { preHandler: [auth, requireRole(...ROLES_PROGRAMME)] }, async (req, reply) => {
    try {
      const { rowCount } = await db.query(
        `DELETE FROM chaine_priere_programmes WHERE id = $1 AND church_id = $2`,
        [(req.params as { id: string }).id, req.session.churchId]);
      if (!rowCount) return reply.code(404).send({ error: "not_found", message: "Programme introuvable." });
      return reply.send({ ok: true });
    } catch (e) { return dbError(reply, e); }
  });

  async function contextePrise(req: { session: { churchId: string; userId: string; role: string } }, jourBrut: unknown, heure: number, minute: number) {
    const aujourdHui = await aujourdHuiEglise(db, req.session.churchId);
    const jour = jourBrut == null || jourBrut === "" ? aujourdHui : normaliserJour(jourBrut);
    if (!jour) return { erreur: "Jour invalide : un jour AAAA-MM-JJ.", statut: 400 };
    if (jourPasse(jour, aujourdHui)) return { erreur: "Ce jour est passé : la chaîne de prière est en lecture seule.", statut: 400 };
    if (!heureValide(heure) || ![0, 30].includes(minute)) return { erreur: "Créneau invalide.", statut: 400 };
    const programme = await programmeDuJour(db, req.session.churchId, jour);
    if (programme && !programme.publie && !estAdminProgramme(req.session.role)) {
      return { erreur: "La chaîne de ce jour n'est pas encore publiée.", statut: 403 };
    }
    if (!creneauDansProgramme(programme, heure, minute)) {
      return { erreur: "Ce créneau n'est pas ouvert par le programme du jour.", statut: 400 };
    }
    const memberId = await monMembre(db, req.session.userId, req.session.churchId);
    if (!memberId) return { erreur: "Votre compte n'est pas lié à une fiche membre.", statut: 403 };
    return { jour, memberId, programme };
  }

  app.post("/chaine-priere", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as { heure?: unknown; minute?: unknown; jour?: unknown; rappel_minutes?: unknown };
    const refus = validerEngagement(corps);
    if (refus) return reply.code(refus.statut).send({ error: "invalid_input", message: refus.message });
    if (!rappelValide(corps.rappel_minutes ?? null)) return reply.code(400).send({ error: "invalid_input", message: "Rappel invalide, 15, 30 ou 60 minutes." });
    const heure = normaliserHeure(corps.heure)!;
    const minute = normaliserHeure(corps.minute ?? 0) ?? -1;
    const ctx = await contextePrise(req, corps.jour, heure, minute);
    if ("erreur" in ctx) return reply.code(ctx.statut ?? 400).send({ error: "invalid_input", message: ctx.erreur });
    try {
      const { rows } = await db.query<{ id: string }>(
        `INSERT INTO creneaux_priere (church_id, member_id, jour, heure, minute, rappel_minutes)
         VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
        [req.session.churchId, ctx.memberId, ctx.jour, heure, minute, corps.rappel_minutes ?? null]);
      await programmerRappel(db, { churchId: req.session.churchId, userId: req.session.userId, creneauId: rows[0].id, jour: ctx.jour, heure, minute, rappel: (corps.rappel_minutes as number | null) ?? null });
      return reply.code(201).send({ id: rows[0].id, jour: ctx.jour, heure, minute, member_id: ctx.memberId });
    } catch (e) {
      const err = e as { code?: string; constraint?: string };
      if (err?.code === "23505") {
        return reply.code(409).send({ error: "duplicate", message: err.constraint === "uq_creneaux_priere_membre_jour" ? "Vous avez déjà pris un créneau ce jour-là." : "Ce créneau est déjà pris par un autre membre." });
      }
      return dbError(reply, e);
    }
  });

  app.patch("/chaine-priere/deplacer", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as Record<string, unknown>;
    const heure = normaliserHeure(corps.nouvelle_heure) ?? -1;
    const minute = normaliserHeure(corps.nouvelle_minute ?? 0) ?? -1;
    const ctx = await contextePrise(req, corps.jour, heure, minute);
    if ("erreur" in ctx) return reply.code(ctx.statut ?? 400).send({ error: "invalid_input", message: ctx.erreur });
    try {
      const { rows } = await db.query<{ id: string; rappel_minutes: number | null }>(
        `UPDATE creneaux_priere SET heure = $4, minute = $5
          WHERE church_id = $1 AND member_id = $2 AND jour = $3
          RETURNING id, rappel_minutes`,
        [req.session.churchId, ctx.memberId, ctx.jour, heure, minute]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Votre créneau est introuvable." });
      await programmerRappel(db, { churchId: req.session.churchId, userId: req.session.userId, creneauId: rows[0].id, jour: ctx.jour, heure, minute, rappel: rows[0].rappel_minutes });
      return reply.send({ ok: true, jour: ctx.jour, heure, minute });
    } catch (e) {
      if ((e as { code?: string })?.code === "23505") return reply.code(409).send({ error: "duplicate", message: "Ce créneau est déjà pris par un autre membre." });
      return dbError(reply, e);
    }
  });

  app.patch("/chaine-priere/rappel", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const corps = (req.body ?? {}) as { jour?: unknown; rappel_minutes?: unknown };
    if (!rappelValide(corps.rappel_minutes ?? null)) return reply.code(400).send({ error: "invalid_input", message: "Rappel invalide, 15, 30 ou 60 minutes." });
    const aujourdHui = await aujourdHuiEglise(db, req.session.churchId);
    const jour = corps.jour == null || corps.jour === "" ? aujourdHui : normaliserJour(corps.jour);
    if (!jour || jourPasse(jour, aujourdHui)) return reply.code(400).send({ error: "invalid_input", message: "Jour invalide ou passé." });
    const memberId = await monMembre(db, req.session.userId, req.session.churchId);
    if (!memberId) return reply.code(403).send({ error: "forbidden", message: "Votre compte n'est pas lié à une fiche membre." });
    try {
      const { rows } = await db.query<{ id: string; heure: number; minute: number }>(
        `UPDATE creneaux_priere SET rappel_minutes = $4
          WHERE church_id = $1 AND member_id = $2 AND jour = $3
          RETURNING id, heure, minute`,
        [req.session.churchId, memberId, jour, corps.rappel_minutes ?? null]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Votre créneau est introuvable." });
      await programmerRappel(db, { churchId: req.session.churchId, userId: req.session.userId, creneauId: rows[0].id, jour, heure: rows[0].heure, minute: rows[0].minute, rappel: (corps.rappel_minutes as number | null) ?? null });
      return reply.send({ ok: true, rappel_minutes: corps.rappel_minutes ?? null });
    } catch (e) { return dbError(reply, e); }
  });

  app.delete("/chaine-priere/:heure", { preHandler: [auth, requireRole(...ROLES_CHAINE)] }, async (req, reply) => {
    const heure = normaliserHeure((req.params as { heure?: unknown }).heure);
    const query = req.query as { jour?: unknown; minute?: unknown };
    const minute = normaliserHeure(query.minute ?? 0) ?? -1;
    if (heure == null || !heureValide(heure) || ![0, 30].includes(minute)) {
      return reply.code(400).send({ error: "invalid_input", message: "Créneau invalide." });
    }
    const aujourdHui = await aujourdHuiEglise(db, req.session.churchId);
    const jour = query.jour == null || query.jour === "" ? aujourdHui : normaliserJour(query.jour);
    if (!jour || jourPasse(jour, aujourdHui)) return reply.code(400).send({ error: "invalid_input", message: "Jour invalide ou passé." });
    const memberId = await monMembre(db, req.session.userId, req.session.churchId);
    if (!memberId) return reply.code(403).send({ error: "forbidden", message: "Votre compte n'est pas lié à une fiche membre." });
    try {
      const { rows } = await db.query<{ id: string }>(
        `DELETE FROM creneaux_priere
          WHERE church_id = $1 AND member_id = $2 AND jour = $3 AND heure = $4 AND minute = $5
          RETURNING id`,
        [req.session.churchId, memberId, jour, heure, minute]);
      if (!rows[0]) return reply.code(404).send({ error: "not_found", message: "Créneau introuvable, ou il ne vous appartient pas." });
      await db.query(
        `UPDATE notifications SET statut = 'annulee'
          WHERE church_id = $1 AND type = 'chaine_priere' AND reference_id = $2 AND statut = 'en_attente'`,
        [req.session.churchId, rows[0].id]);
      return reply.send({ ok: true, jour, heure, minute });
    } catch (e) { return dbError(reply, e); }
  });
}
