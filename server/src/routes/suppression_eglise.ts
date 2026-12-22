import { createHash, createHmac, timingSafeEqual } from "node:crypto";
import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import {
  auditLog,
  issueTokenForChurch,
  recordFailedAttempt,
  verifyPassword,
} from "../auth.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { decryptSecret } from "../paiements_crypto.js";
import { verifierCodeTOTP } from "../totp.js";
import { appUrlPublique, sendMail } from "../mailer.js";

/**
 * Cycle de vie église type Facebook, maquette validée Axel 20 déc. 2026.
 * Désactivation réversible. Suppression masquée immédiatement, grâce
 * 30 jours, annulation admin, purge définitive jour 31 idempotente.
 * Tutelle autonome, mère notifiée seulement, jamais suppression tutelle
 * par mère. Annexes détachées par défaut, transfert avec accord
 * destination, suppression séparée décidée par chaque annexe.
 * Plateforme urgence fraude, motif audit contestation, suspension
 * avant définitive sauf danger prouvé.
 * Factures légales anonymisées conservées 10 ans.
 * Comptes personnels membres jamais supprimés avec église.
 */

type Eglise = {
  id: string;
  name: string;
  code: string;
  parent_church_id: string | null;
  status: string;
  cycle_etat: string;
  cycle_statut_avant: string | null;
  cycle_desactivation_duree: string | null;
};

type Demande = {
  id: string;
  church_id: string;
  eglise_nom: string;
  eglise_code: string;
  parent_church_id: string | null;
  origine: string;
  statut: string;
  raison: string | null;
  motif_plateforme: string | null;
  danger_prouve: boolean;
  demande_par: string | null;
  demandee_le: string;
  effective_le: string | null;
  decisions_annexes: unknown;
  contestation_motif: string | null;
  contestation_decision: string | null;
  parcours?: string;
  destination_rattachement_id?: string | null;
};

const uuid = z.string().uuid();
const credentials = {
  mot_de_passe: z.string().min(1).max(256),
  code_2fa: z.string().regex(/^\d{6}$/).optional(),
};
const desactiverSchema = z.object({
  ...credentials,
  duree: z.enum(["7_jours", "30_jours", "sans_date"]).default("30_jours"),
});
const suppressionSchema = z.object({
  ...credentials,
  confirmation: z.literal(true),
  nom_exact: z.string().min(1).max(200),
  raison: z.string().trim().max(1000).optional(),
  export_fait: z.boolean().default(false),
  annexes: z
    .array(
      z.object({
        id: uuid,
        action: z.enum(["detacher", "transferer", "supprimer_separement"]),
        destination_id: uuid.optional(),
      }),
    )
    .max(500)
    .default([]),
});
const annulerSchema = z.object({ ...credentials });
const contestationSchema = z.object({
  motif: z.string().trim().min(10).max(2000),
});
const plateformeSchema = z.object({
  ...credentials,
  motif: z.string().trim().min(10).max(2000),
  type_cas: z
    .enum([
      "fraude_suspectee",
      "usurpation_identite",
      "abus_grave",
      "ordre_legal",
    ])
    .default("fraude_suspectee"),
  danger_prouve: z.boolean().default(false),
  nom_exact: z.string().min(1).max(200).optional(),
});
const suppressionDefinitivePlateformeSchema = z.object({
  ...credentials,
  confirmation: z.literal(true),
  code_exact: z.string().trim().min(1).max(80),
  destination_rattachement_id: uuid.optional(),
  motif: z.string().trim().max(2000).optional(),
});
const decisionContestationSchema = z.object({
  decision: z.enum(["acceptee", "refusee"]),
  motif: z.string().trim().min(10).max(2000),
});
const decisionTransfertSchema = z.object({
  accepter: z.boolean(),
});

function erreur(reply: FastifyReply, code: number, error: string, message: string) {
  return reply.code(code).send({ error, message });
}

async function lireEglise(
  db: Pool | PoolClient,
  id: string,
  verrou = false,
): Promise<Eglise | null> {
  const { rows } = await db.query<Eglise>(
    `SELECT id, name, code, parent_church_id, status::text AS status,
            cycle_etat, cycle_statut_avant::text AS cycle_statut_avant,
            cycle_desactivation_duree
       FROM churches WHERE id = $1 ${verrou ? "FOR UPDATE" : ""}`,
    [id],
  );
  return rows[0] ?? null;
}

async function demandeActive(
  db: Pool | PoolClient,
  churchId: string,
): Promise<Demande | null> {
  const { rows } = await db.query<Demande>(
    `SELECT * FROM demandes_suppression_eglise
      WHERE church_id = $1 AND statut IN ('proposee','en_grace','contestee')
      ORDER BY demandee_le DESC LIMIT 1`,
    [churchId],
  );
  return rows[0] ?? null;
}

async function verifierIdentite(
  db: Pool,
  req: FastifyRequest,
  reply: FastifyReply,
  motDePasse: string,
  code2fa?: string,
): Promise<boolean> {
  const { rows } = await db.query<{
    password_hash: string | null;
    failed_logins: number;
    locked_until: Date | null;
  }>(
    `SELECT password_hash, failed_logins, locked_until FROM users WHERE id = $1`,
    [req.session.userId],
  );
  const user = rows[0];
  if (!user) {
    erreur(reply, 404, "not_found", "Compte introuvable.");
    return false;
  }
  if (user.locked_until && new Date(user.locked_until) > new Date()) {
    erreur(reply, 423, "locked", "Compte verrouillé 15 minutes après 5 échecs.");
    return false;
  }
  if (!user.password_hash || !(await verifyPassword(user.password_hash, motDePasse))) {
    await recordFailedAttempt(db, {
      id: req.session.userId,
      failed_logins: user.failed_logins,
    });
    erreur(reply, 401, "invalid_password", "Mot de passe incorrect. Réessayez.");
    return false;
  }
  const deuxFa = await db.query<{
    secret_chiffre: string;
    secret_iv: string;
    secret_tag: string;
  }>(
    `SELECT secret_chiffre, secret_iv, secret_tag
       FROM auth_2fa WHERE user_id = $1 AND actif = TRUE`,
    [req.session.userId],
  );
  if (deuxFa.rows.length > 0) {
    let ok = false;
    if (code2fa) {
      try {
        const secret = decryptSecret({
          valeur_chiffree: deuxFa.rows[0].secret_chiffre,
          iv: deuxFa.rows[0].secret_iv,
          tag: deuxFa.rows[0].secret_tag,
        });
        ok = verifierCodeTOTP(secret, code2fa);
      } catch {
        ok = false;
      }
    }
    if (!ok) {
      await recordFailedAttempt(db, {
        id: req.session.userId,
        failed_logins: user.failed_logins,
      });
      erreur(
        reply,
        401,
        "code_2fa_invalide",
        "Code de double authentification incorrect.",
      );
      return false;
    }
  }
  await db.query(
    `UPDATE users SET failed_logins = 0, locked_until = NULL WHERE id = $1`,
    [req.session.userId],
  );
  return true;
}

async function deuxFaActive(db: Pool, userId: string): Promise<boolean> {
  const { rows } = await db.query(
    `SELECT 1 FROM auth_2fa WHERE user_id = $1 AND actif = TRUE`,
    [userId],
  );
  return rows.length > 0;
}

async function notifier(
  client: PoolClient,
  entree: {
    churchId: string;
    type: string;
    referenceId: string;
    titre: string;
    message: string;
    adminsSeulement?: boolean;
    cle?: string;
  },
): Promise<void> {
  await client.query(
    `INSERT INTO notifications
       (church_id, user_id, canal, titre, message, statut, type,
        reference_id, cle_dedoublonnage)
     SELECT $1, cu.user_id, 'application', $2, $3, 'en_attente', $4, $5, $6
       FROM church_users cu
      WHERE cu.church_id = $1
        AND ($7::boolean = FALSE OR cu.role = 'admin_eglise')
     ON CONFLICT DO NOTHING`,
    [
      entree.churchId,
      entree.titre,
      entree.message,
      entree.type,
      entree.referenceId,
      entree.cle ?? `${entree.type}:${entree.referenceId}:${entree.churchId}`,
      entree.adminsSeulement === true,
    ],
  );
}

async function tablesEglise(client: Pool | PoolClient): Promise<string[]> {
  const { rows } = await client.query<{ table_name: string }>(
    `SELECT table_name FROM information_schema.columns
      WHERE table_schema = 'public' AND column_name = 'church_id'
      ORDER BY table_name`,
  );
  return rows.map((r) => r.table_name);
}

const TABLES_SECRETES = new Set([
  "eglise_paiement_secrets",
  "auth_2fa",
  "refresh_tokens",
  "auth_tokens",
  "sauvegardes",
  "cles_api",
  "eglise_paiements",
]);
const COLONNE_SECRETE =
  /(secret|password|mot_de_passe|token|hash|cle|key|iv$|tag$|chiffre|credential|webhook)/i;

async function comptesEglise(
  client: Pool | PoolClient,
  churchId: string,
): Promise<Record<string, number>> {
  const comptes: Record<string, number> = {};
  for (const table of await tablesEglise(client)) {
    if (!/^[a-z0-9_]+$/.test(table)) continue;
    const { rows } = await client.query<{ n: number }>(
      `SELECT count(*)::int AS n FROM ${table} WHERE church_id = $1`,
      [churchId],
    );
    if (rows[0].n > 0) comptes[table] = rows[0].n;
  }
  return comptes;
}

async function apercuCycle(
  db: Pool | PoolClient,
  eglise: Eglise,
  userId?: string,
) {
  const annexes = await db.query<{
    id: string;
    name: string;
    code: string;
    cycle_etat: string;
  }>(
    `SELECT id, name, code, cycle_etat FROM churches
      WHERE parent_church_id = $1 ORDER BY lower(name), id`,
    [eglise.id],
  );
  const chiffres = await db.query<{
    membres: number;
    factures: number;
    finances_fcfa: string;
    admins: number;
  }>(
    `SELECT
       (SELECT count(*)::int FROM members WHERE church_id = $1) AS membres,
       (SELECT count(*)::int FROM factures_abonnement WHERE church_id = $1) AS factures,
       (SELECT coalesce(sum(amount_fcfa),0)::bigint FROM contributions
         WHERE church_id = $1 AND status = 'confirme') AS finances_fcfa,
       (SELECT count(*)::int FROM church_users
         WHERE church_id = $1 AND role = 'admin_eglise') AS admins`,
    [eglise.id],
  ).catch(async () => {
    const repli = await db.query<{
      membres: number;
      factures: number;
      finances_fcfa: string;
      admins: number;
    }>(
      `SELECT
         (SELECT count(*)::int FROM members WHERE church_id = $1) AS membres,
         0 AS factures,
         (SELECT coalesce(sum(amount_fcfa),0)::bigint FROM contributions
           WHERE church_id = $1 AND status = 'confirme') AS finances_fcfa,
         (SELECT count(*)::int FROM church_users
           WHERE church_id = $1 AND role = 'admin_eglise') AS admins`,
      [eglise.id],
    );
    return repli;
  });
  const abonnement = await db.query<{
    plan_code: string | null;
    statut: string;
    date_expiration: string | null;
  }>(
    `SELECT plan_code, statut, date_expiration::text AS date_expiration
       FROM abonnements WHERE church_id = $1`,
    [eglise.id],
  ).catch(() => ({ rows: [] as never[] }));
  const demande = await demandeActive(db, eglise.id);
  const comptes = await comptesEglise(db, eglise.id);
  return {
    eglise: {
      id: eglise.id,
      nom: eglise.name,
      code: eglise.code,
      parent_church_id: eglise.parent_church_id,
      statut: eglise.status,
      cycle_etat: eglise.cycle_etat,
      desactivation_duree: eglise.cycle_desactivation_duree,
    },
    chiffres: {
      membres: chiffres.rows[0]?.membres ?? 0,
      annexes: annexes.rows.length,
      factures_legales: chiffres.rows[0]?.factures ?? 0,
      finances_fcfa: Number(chiffres.rows[0]?.finances_fcfa ?? 0),
      admins: chiffres.rows[0]?.admins ?? 0,
      delai_grace_jours: 30,
    },
    annexes: annexes.rows.map((a) => ({
      id: a.id,
      nom: a.name,
      code: a.code,
      cycle_etat: a.cycle_etat,
    })),
    abonnement: abonnement.rows[0] ?? null,
    comptes,
    total: Object.values(comptes).reduce((a, b) => a + b, 0) + 1,
    utilisateurs_supprimes: 0,
    demande_suppression: demande
      ? {
          id: demande.id,
          statut: demande.statut,
          origine: demande.origine,
          demandee_le: demande.demandee_le,
          effective_le: demande.effective_le,
          contestation_decision: demande.contestation_decision,
        }
      : null,
    double_authentification_active: userId
      ? await deuxFaActive(db as Pool, userId)
      : false,
  };
}

async function masquerEglise(
  client: PoolClient,
  eglise: Eglise,
  etat: string,
  userId: string,
  duree?: string | null,
): Promise<void> {
  await client.query(
    `UPDATE churches
        SET cycle_statut_avant = CASE
              WHEN cycle_etat = 'active' THEN status
              ELSE cycle_statut_avant END,
            cycle_etat = $2,
            cycle_desactivation_duree = $3,
            cycle_maj_le = now(),
            cycle_maj_par = $4,
            status = 'suspendue',
            updated_at = now()
      WHERE id = $1`,
    [eglise.id, etat, duree ?? null, userId],
  );
}

async function restaurerEglise(
  client: PoolClient,
  eglise: Eglise,
  userId: string,
): Promise<void> {
  await client.query(
    `UPDATE churches
        SET status = coalesce(cycle_statut_avant, 'active'::church_status),
            cycle_etat = 'active',
            cycle_statut_avant = NULL,
            cycle_desactivation_duree = NULL,
            cycle_maj_le = now(),
            cycle_maj_par = $2,
            updated_at = now()
      WHERE id = $1`,
    [eglise.id, userId],
  );
}

async function annulerAbonnementFinPeriode(
  client: PoolClient,
  churchId: string,
  motif: string,
): Promise<void> {
  await client.query(
    `UPDATE abonnements
        SET statut = 'annule',
            annulation_demandee_at = coalesce(annulation_demandee_at, now()),
            annulation_motif = $2,
            updated_at = now()
      WHERE church_id = $1`,
    [churchId, motif],
  ).catch(() => undefined);
}

async function appliquerDecisionsAnnexes(
  client: PoolClient,
  eglise: Eglise,
  decisions: Array<{
    id: string;
    action: "detacher" | "transferer" | "supprimer_separement";
    destination_id?: string;
  }>,
  acteurId: string,
  demandeId: string,
): Promise<Array<Record<string, unknown>>> {
  const { rows: annexes } = await client.query<Eglise>(
    `SELECT id, name, code, parent_church_id, status::text AS status,
            cycle_etat, cycle_statut_avant::text AS cycle_statut_avant,
            cycle_desactivation_duree
       FROM churches WHERE parent_church_id = $1 FOR UPDATE`,
    [eglise.id],
  );
  const parId = new Map(decisions.map((d) => [d.id, d]));
  const resultat: Array<Record<string, unknown>> = [];
  for (const annexe of annexes) {
    const decision = parId.get(annexe.id) ?? {
      id: annexe.id,
      action: "detacher" as const,
    };
    if (decision.action === "transferer") {
      if (!decision.destination_id) {
        throw new Error("destination_transfert_requise");
      }
      const destination = await lireEglise(client, decision.destination_id, true);
      if (
        !destination ||
        destination.id === eglise.id ||
        destination.id === annexe.id ||
        destination.parent_church_id !== null ||
        destination.cycle_etat !== "active" ||
        destination.status !== "active"
      ) {
        throw new Error("destination_transfert_invalide");
      }
      const transfert = await client.query<{ id: string }>(
        `INSERT INTO demandes_transfert_annexe
           (annexe_id, ancienne_mere_id, destination_id, demande_par)
         VALUES ($1,$2,$3,$4)
         ON CONFLICT (annexe_id) WHERE statut = 'en_attente'
         DO UPDATE SET destination_id = EXCLUDED.destination_id,
                       ancienne_mere_id = EXCLUDED.ancienne_mere_id,
                       demande_par = EXCLUDED.demande_par,
                       demandee_le = now()
         RETURNING id`,
        [annexe.id, eglise.id, destination.id, acteurId],
      );
      // Détachée pendant l'attente, jamais sous une mère masquée.
      await client.query(
        `UPDATE churches SET parent_church_id = NULL, updated_at = now()
          WHERE id = $1`,
        [annexe.id],
      );
      await notifier(client, {
        churchId: destination.id,
        type: "transfert_annexe_demande",
        referenceId: transfert.rows[0].id,
        titre: "Transfert annexe demandé",
        message: `${annexe.name} demande votre tutelle. Accord requis.`,
        adminsSeulement: true,
      });
      await notifier(client, {
        churchId: annexe.id,
        type: "transfert_annexe_demande",
        referenceId: transfert.rows[0].id,
        titre: "Transfert annexe demandé",
        message: `Transfert vers ${destination.name} en attente d’accord.`,
        adminsSeulement: true,
      });
      resultat.push({
        id: annexe.id,
        action: decision.action,
        destination_id: destination.id,
        transfert_id: transfert.rows[0].id,
        statut: "accord_destination_requis",
      });
    } else if (decision.action === "supprimer_separement") {
      await client.query(
        `UPDATE churches SET parent_church_id = NULL, updated_at = now()
          WHERE id = $1`,
        [annexe.id],
      );
      const proposition = await client.query<{ id: string }>(
        `INSERT INTO demandes_suppression_eglise
           (church_id, eglise_nom, eglise_code, parent_church_id, origine,
            statut, raison, demande_par, effective_le, decisions_annexes)
         VALUES ($1,$2,$3,$4,'eglise','proposee',
                 'Suppression séparée proposée par ancienne mère',$5,NULL,'[]'::jsonb)
         ON CONFLICT (church_id)
           WHERE statut IN ('proposee','en_grace','contestee')
         DO NOTHING
         RETURNING id`,
        [annexe.id, annexe.name, annexe.code, eglise.id, acteurId],
      );
      const reference = proposition.rows[0]?.id ?? demandeId;
      await notifier(client, {
        churchId: annexe.id,
        type: "suppression_annexe_proposee",
        referenceId: reference,
        titre: "Suppression séparée proposée",
        message:
          "Votre ancienne mère propose une suppression séparée. Votre admin décide seul.",
        adminsSeulement: true,
      });
      resultat.push({
        id: annexe.id,
        action: decision.action,
        statut: "decision_admin_annexe_requise",
      });
    } else {
      await client.query(
        `UPDATE churches SET parent_church_id = NULL, updated_at = now()
          WHERE id = $1`,
        [annexe.id],
      );
      await notifier(client, {
        churchId: annexe.id,
        type: "annexe_detachee",
        referenceId: demandeId,
        titre: "Église devenue autonome",
        message: `${eglise.name} vous a détachée. Aucune donnée perdue.`,
      });
      resultat.push({ id: annexe.id, action: "detacher", statut: "autonome" });
    }
  }
  return resultat;
}

async function rattacherAnnexesApresAnnulation(
  client: PoolClient,
  eglise: Eglise,
  demande: Demande,
  acteurId: string,
): Promise<string[]> {
  if (eglise.parent_church_id) return [];
  const decisions = Array.isArray(demande.decisions_annexes)
    ? demande.decisions_annexes
    : [];
  const rattachees: string[] = [];
  for (const brute of decisions) {
    if (!brute || typeof brute !== "object") continue;
    const decision = brute as Record<string, unknown>;
    const annexeId = typeof decision.id === "string" ? decision.id : null;
    if (!annexeId) continue;
    const annexe = await lireEglise(client, annexeId, true);
    if (!annexe || annexe.parent_church_id !== null) continue;
    const enfants = await client.query(
      `SELECT 1 FROM churches WHERE parent_church_id = $1 LIMIT 1`,
      [annexe.id],
    );
    if (enfants.rows.length > 0) continue;
    const propre = await demandeActive(client, annexe.id);
    if (propre && propre.statut !== "proposee") continue;
    if (propre?.statut === "proposee") {
      await client.query(
        `UPDATE demandes_suppression_eglise SET statut = 'refusee'
          WHERE id = $1 AND parent_church_id = $2`,
        [propre.id, eglise.id],
      );
    }
    await client.query(
      `UPDATE demandes_transfert_annexe
          SET statut = 'annulee', decidee_par = $3, decidee_le = now()
        WHERE annexe_id = $1 AND ancienne_mere_id = $2
          AND statut = 'en_attente'`,
      [annexe.id, eglise.id, acteurId],
    );
    const maj = await client.query(
      `UPDATE churches SET parent_church_id = $2, updated_at = now()
        WHERE id = $1 AND parent_church_id IS NULL`,
      [annexe.id, eglise.id],
    );
    if (maj.rowCount !== 1) continue;
    rattachees.push(annexe.id);
    await notifier(client, {
      churchId: annexe.id,
      type: "annexe_rattachee_annulation",
      referenceId: demande.id,
      titre: "Rattachement restauré",
      message: `${eglise.name} a annulé sa suppression. Votre rattachement est restauré.`,
      adminsSeulement: true,
    });
  }
  return rattachees;
}

async function restaurerAbonnementApresAnnulation(
  client: PoolClient,
  churchId: string,
): Promise<void> {
  await client.query(
    `UPDATE abonnements
        SET statut = 'actif', annulation_demandee_at = NULL,
            annulation_motif = NULL, updated_at = now()
      WHERE church_id = $1 AND statut = 'annule'
        AND annulation_motif =
          'Suppression église, annulé fin de période, aucun remboursement promis.'
        AND (date_expiration IS NULL OR date_expiration >= CURRENT_DATE)`,
    [churchId],
  ).catch(() => undefined);
}

async function creerDemandeSuppression(
  client: PoolClient,
  entree: {
    eglise: Eglise;
    origine: "eglise" | "plateforme";
    acteurId: string;
    raison?: string | null;
    motifPlateforme?: string | null;
    dangerProuve?: boolean;
    exportFait?: boolean;
    decisions: Array<{
      id: string;
      action: "detacher" | "transferer" | "supprimer_separement";
      destination_id?: string;
    }>;
  },
): Promise<Demande> {
  const existante = await demandeActive(client, entree.eglise.id);
  if (existante && existante.statut !== "proposee") {
    throw new Error("suppression_deja_en_cours");
  }
  let demande: Demande;
  if (existante?.statut === "proposee") {
    const { rows } = await client.query<Demande>(
      `UPDATE demandes_suppression_eglise
          SET origine = $2, statut = 'en_grace', raison = $3,
              motif_plateforme = $4, danger_prouve = $5,
              demande_par = $6, demandee_le = now(),
              effective_le = now() + interval '30 days',
              export_propose_le = CASE WHEN $7 THEN now() ELSE export_propose_le END
        WHERE id = $1 RETURNING *`,
      [
        existante.id,
        entree.origine,
        entree.raison ?? null,
        entree.motifPlateforme ?? null,
        entree.dangerProuve === true,
        entree.acteurId,
        entree.exportFait === true,
      ],
    );
    demande = rows[0];
  } else {
    const { rows } = await client.query<Demande>(
      `INSERT INTO demandes_suppression_eglise
         (church_id, eglise_nom, eglise_code, parent_church_id, origine,
          statut, raison, motif_plateforme, danger_prouve, demande_par,
          effective_le, export_propose_le)
       VALUES ($1,$2,$3,$4,$5,'en_grace',$6,$7,$8,$9,
               now() + interval '30 days',
               CASE WHEN $10 THEN now() ELSE NULL END)
       RETURNING *`,
      [
        entree.eglise.id,
        entree.eglise.name,
        entree.eglise.code,
        entree.eglise.parent_church_id,
        entree.origine,
        entree.raison ?? null,
        entree.motifPlateforme ?? null,
        entree.dangerProuve === true,
        entree.acteurId,
        entree.exportFait === true,
      ],
    );
    demande = rows[0];
  }
  const decisions = await appliquerDecisionsAnnexes(
    client,
    entree.eglise,
    entree.decisions,
    entree.acteurId,
    demande.id,
  );
  await client.query(
    `UPDATE demandes_suppression_eglise SET decisions_annexes = $2::jsonb
      WHERE id = $1`,
    [demande.id, JSON.stringify(decisions)],
  );
  demande.decisions_annexes = decisions;
  await masquerEglise(
    client,
    entree.eglise,
    "suppression_en_cours",
    entree.acteurId,
  );
  await annulerAbonnementFinPeriode(
    client,
    entree.eglise.id,
    "Suppression église, annulé fin de période, aucun remboursement promis.",
  );
  await notifier(client, {
    churchId: entree.eglise.id,
    type: "suppression_eglise_grace",
    referenceId: demande.id,
    titre: "Suppression en cours",
    message:
      "Église masquée. Annulation possible par un admin pendant 30 jours.",
  });
  if (entree.eglise.parent_church_id) {
    await notifier(client, {
      churchId: entree.eglise.parent_church_id,
      type: "tutelle_suppression_notifiee",
      referenceId: demande.id,
      titre: "Tutelle en suppression",
      message: `${entree.eglise.name} a demandé sa suppression. Notification seulement.`,
      adminsSeulement: true,
    });
  }
  await auditLog(client, {
    churchId: entree.eglise.id,
    userId: entree.acteurId,
    action: "suppression_eglise.demandee",
    details: {
      demande_id: demande.id,
      origine: entree.origine,
      raison: entree.raison ?? null,
      motif_plateforme: entree.motifPlateforme ?? null,
      danger_prouve: entree.dangerProuve === true,
      export_fait: entree.exportFait === true,
      decisions_annexes: decisions,
      effective_le: demande.effective_le,
    },
  });
  return demande;
}

async function archiverFactures(
  client: PoolClient,
  eglise: Eglise,
): Promise<number> {
  const existe = await client.query<{ existe: boolean }>(
    `SELECT to_regclass('public.factures_abonnement') IS NOT NULL AS existe`,
  );
  if (!existe.rows[0]?.existe) return 0;
  const hash = createHash("sha256").update(eglise.code).digest("hex");
  const colonnes = await client.query<{ column_name: string }>(
    `SELECT column_name FROM information_schema.columns
      WHERE table_schema='public' AND table_name='factures_abonnement'`,
  );
  const noms = new Set(colonnes.rows.map((r) => r.column_name));
  const montantDevise = noms.has("montant_devise") ? "montant_devise" : "NULL::numeric";
  const devise = noms.has("devise") ? "devise" : "NULL::text";
  const { rowCount } = await client.query(
    `INSERT INTO factures_legales_archive
       (facture_id, eglise_code_hash, numero, montant_fcfa,
        montant_devise, devise, duree_annees, statut, emise_le, payee_le,
        conservation_jusqu_au)
     SELECT id, $2, numero, montant_fcfa, ${montantDevise}, ${devise},
            duree_annees, statut, created_at, payee_at,
            (CURRENT_DATE + INTERVAL '10 years')::date
       FROM factures_abonnement WHERE church_id = $1
     ON CONFLICT (facture_id) DO NOTHING`,
    [eglise.id, hash],
  );
  return rowCount ?? 0;
}

export async function purgerDemandeSuppression(
  db: Pool,
  demandeId: string,
  acteurId: string | null = null,
): Promise<{ executee: boolean; raison?: string }> {
  const client = await db.connect();
  try {
    await client.query("BEGIN");
    await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
      `suppression-eglise:${demandeId}`,
    ]);
    const { rows } = await client.query<Demande>(
      `SELECT * FROM demandes_suppression_eglise WHERE id = $1 FOR UPDATE`,
      [demandeId],
    );
    const demande = rows[0];
    if (!demande) {
      await client.query("ROLLBACK");
      return { executee: false, raison: "introuvable" };
    }
    if (demande.statut === "executee") {
      await client.query("COMMIT");
      return { executee: true, raison: "deja_executee" };
    }
    if (demande.statut !== "en_grace") {
      await client.query("ROLLBACK");
      return { executee: false, raison: demande.statut };
    }
    if (
      !demande.danger_prouve &&
      (!demande.effective_le || new Date(demande.effective_le) > new Date())
    ) {
      await client.query("ROLLBACK");
      return { executee: false, raison: "grace_en_cours" };
    }
    const eglise = await lireEglise(client, demande.church_id, true);
    if (!eglise) {
      await client.query(
        `UPDATE demandes_suppression_eglise
            SET statut='executee', executee_le=coalesce(executee_le, now())
          WHERE id=$1`,
        [demande.id],
      );
      await client.query("COMMIT");
      return { executee: true, raison: "eglise_deja_absente" };
    }
    const rattachements = await client.query<{ user_id: string; role: string }>(
      `SELECT user_id, role FROM church_users
        WHERE church_id = $1 AND role IN ('super_admin', 'aide_plateforme')
        FOR UPDATE`, [eglise.id]);
    if (rattachements.rows.length > 0) {
      if (!demande.destination_rattachement_id) {
        await client.query("ROLLBACK");
        return { executee: false, raison: "compte_plateforme_attache" };
      }
      const destination = await lireEglise(client, demande.destination_rattachement_id, true);
      if (!destination || destination.id === eglise.id || destination.parent_church_id !== null ||
          destination.cycle_etat !== "active" || destination.status !== "active") {
        await client.query("ROLLBACK");
        return { executee: false, raison: "destination_rattachement_invalide" };
      }
      for (const r of rattachements.rows) {
        await client.query(
          `INSERT INTO church_users (user_id, church_id, role) VALUES ($1,$2,$3)
           ON CONFLICT (user_id, church_id) DO UPDATE SET role=EXCLUDED.role`,
          [r.user_id, destination.id, r.role]);
      }
      await client.query(
        `DELETE FROM church_users WHERE church_id=$1
          AND role IN ('super_admin','aide_plateforme')`, [eglise.id]);
    }
    // Dernière garde, annexes restantes détachées, jamais cascade.
    await appliquerDecisionsAnnexes(client, eglise, [], acteurId ?? demande.demande_par ?? eglise.id, demande.id);
    const facturesArchivees = await archiverFactures(client, eglise);
    await auditLog(client, {
      churchId: eglise.id,
      userId: acteurId,
      action: "suppression_eglise.execute",
      details: {
        demande_id: demande.id,
        nom: eglise.name,
        code: eglise.code,
        origine: demande.origine,
        factures_archivees: facturesArchivees,
        comptes_personnels_gardes: true,
      },
    });
    await client.query(
      `DELETE FROM transferts_membre
        WHERE membre_id IN (SELECT id FROM members WHERE church_id = $1)
           OR eglise_depart_id = $1 OR eglise_arrivee_id = $1`,
      [eglise.id],
    ).catch(() => undefined);
    await client.query(`DELETE FROM churches WHERE id = $1`, [eglise.id]);
    await client.query(
      `UPDATE demandes_suppression_eglise
          SET statut='executee', executee_le=now()
        WHERE id=$1`,
      [demande.id],
    );
    await client.query("COMMIT");
    return { executee: true };
  } catch (e) {
    await client.query("ROLLBACK").catch(() => undefined);
    throw e;
  } finally {
    client.release();
  }
}


function secretContestation(): string {
  const secret = process.env.JWT_SECRET?.trim();
  if (!secret || secret.length < 32) throw new Error("JWT_SECRET manquant ou trop court.");
  return secret;
}
function signerContestation(demandeId: string, effectiveLe: string): string {
  const payload = Buffer.from(JSON.stringify({
    demande_id: demandeId,
    exp: Math.floor(new Date(effectiveLe).getTime() / 1000),
  })).toString("base64url");
  const signature = createHmac("sha256", secretContestation())
    .update(`contestation-suppression:${payload}`).digest("base64url");
  return `${payload}.${signature}`;
}
function verifierContestation(token: string): { demande_id: string; exp: number } | null {
  const [payload, signature, extra] = token.split(".");
  if (!payload || !signature || extra) return null;
  const attendue = createHmac("sha256", secretContestation())
    .update(`contestation-suppression:${payload}`).digest("base64url");
  const a = Buffer.from(signature); const b = Buffer.from(attendue);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  try {
    const data = JSON.parse(Buffer.from(payload, "base64url").toString("utf8"));
    if (typeof data.demande_id !== "string" || typeof data.exp !== "number") return null;
    if (data.exp * 1000 <= Date.now()) return null;
    return data;
  } catch { return null; }
}
function lienContestation(demandeId: string, effectiveLe: string): string {
  return `${appUrlPublique()}/contester-suppression?token=${encodeURIComponent(signerContestation(demandeId, effectiveLe))}`;
}
async function destinatairesAdminClient(client: PoolClient, churchId: string) {
  return client.query<{ email: string; role: string }>(
    `SELECT DISTINCT ON (lower(u.email)) u.email, 'admin_eglise'::text AS role
       FROM church_users cu JOIN users u ON u.id = cu.user_id
      WHERE cu.church_id = $1 AND cu.role = 'admin_eglise'
        AND u.email ~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'
      ORDER BY lower(u.email)`, [churchId]);
}

export async function traiterSuppressionsEchues(db: Pool): Promise<number> {
  const { rows } = await db.query<{ id: string }>(
    `SELECT id FROM demandes_suppression_eglise
      WHERE statut='en_grace' AND effective_le <= now()
      ORDER BY effective_le LIMIT 50`,
  );
  let total = 0;
  for (const row of rows) {
    const resultat = await purgerDemandeSuppression(db, row.id);
    if (resultat.executee) total++;
  }
  // Rappels admins jours 7, 23, 29, dédupliqués par clé notification.
  const rappels = await db.query<{ id: string; church_id: string; jour: number }>(
    `SELECT id, church_id,
            floor(extract(epoch FROM (now() - demandee_le)) / 86400)::int AS jour
       FROM demandes_suppression_eglise
      WHERE statut='en_grace'
        AND floor(extract(epoch FROM (now() - demandee_le)) / 86400)::int IN (7,23,29)`,
  );
  for (const rappel of rappels.rows) {
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      await notifier(client, {
        churchId: rappel.church_id,
        type: "suppression_eglise_rappel",
        referenceId: rappel.id,
        titre: "Suppression église, rappel",
        message: `Jour ${rappel.jour}. Annulation admin encore possible avant le jour 31.`,
        adminsSeulement: true,
        cle: `suppression_eglise_rappel:${rappel.id}:${rappel.jour}`,
      });
      await client.query("COMMIT");
    } catch {
      await client.query("ROLLBACK").catch(() => undefined);
    } finally {
      client.release();
    }
  }
  const rappelsCourriel = await db.query<{
    id: string; church_id: string; eglise_nom: string; eglise_code: string;
    effective_le: string; jour: number;
  }>(
    `SELECT id, church_id, eglise_nom, eglise_code, effective_le,
            floor(extract(epoch FROM (now() - demandee_le)) / 86400)::int AS jour
       FROM demandes_suppression_eglise
      WHERE statut='en_grace' AND parcours='plateforme_ordinaire'
        AND floor(extract(epoch FROM (now() - demandee_le)) / 86400)::int IN (7,23,29)`);
  for (const rappel of rappelsCourriel.rows) {
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const destinataires = await destinatairesAdminClient(client, rappel.church_id);
      const lien = lienContestation(rappel.id, rappel.effective_le);
      for (const d of destinataires.rows) {
        await client.query(
          `INSERT INTO courriels_suppression_eglise
             (demande_id,church_id,eglise_nom,eglise_code,destinataire_email,
              destinataire_role,type_courriel,sujet,corps)
           VALUES ($1,$2,$3,$4,$5,'admin_eglise',$6,$7,$8)
           ON CONFLICT (demande_id,destinataire_email,type_courriel) DO NOTHING`,
          [rappel.id, rappel.church_id, rappel.eglise_nom, rappel.eglise_code,
           d.email, `rappel_${rappel.jour}`,
           `e-System Church : rappel suppression ${rappel.eglise_nom} (${rappel.eglise_code})`,
           `Rappel jour ${rappel.jour}. ${rappel.eglise_nom} (${rappel.eglise_code}) est masquée, données gardées.
Purge prévue le ${new Date(rappel.effective_le).toISOString()} sans contestation.
Contester : ${lien}`]);
      }
      await client.query("COMMIT");
    } catch {
      await client.query("ROLLBACK").catch(() => undefined);
    } finally { client.release(); }
  }
  if (rappelsCourriel.rows.length > 0) {
    await traiterCourrielsSuppression(db).catch(() => undefined);
  }
  return total;
}


type CourrielSuppression = {
  id: string;
  demande_id: string;
  eglise_nom: string;
  eglise_code: string;
  destinataire_email: string;
  destinataire_role: string;
  sujet: string;
  corps: string;
  statut: string;
  tentatives: number;
};

export async function traiterCourrielsSuppression(
  db: Pool,
  options: { demandeId?: string; forcer?: boolean; acteurId?: string | null } = {},
): Promise<{ statut: string; destinataires: number; envoyes: number; echecs: number; reprise: boolean }> {
  const conditions = ["statut IN ('en_attente','echec')"];
  const params: unknown[] = [];
  if (options.demandeId) {
    params.push(options.demandeId);
    conditions.push(`demande_id = $${params.length}`);
  }
  if (!options.forcer) conditions.push("prochain_essai_at <= now()");
  const { rows } = await db.query<CourrielSuppression>(
    `SELECT * FROM courriels_suppression_eglise
      WHERE ${conditions.join(" AND ")}
      ORDER BY created_at LIMIT 100`,
    params,
  );
  let envoyes = 0;
  let echecs = 0;
  for (const courriel of rows) {
    const reserve = await db.query<CourrielSuppression>(
      `UPDATE courriels_suppression_eglise
          SET tentatives = tentatives + 1, updated_at = now(),
              prochain_essai_at = now() + interval '5 minutes'
        WHERE id = $1 AND statut IN ('en_attente','echec')
        RETURNING *`,
      [courriel.id],
    );
    const ligne = reserve.rows[0];
    if (!ligne) continue;
    let envoye = false;
    try {
      envoye = await sendMail(ligne.destinataire_email, ligne.sujet, ligne.corps);
    } catch {
      envoye = false;
    }
    if (envoye) {
      envoyes++;
      await db.query(
        `UPDATE courriels_suppression_eglise
            SET statut='envoye', envoye_le=now(), derniere_erreur=NULL, updated_at=now()
          WHERE id=$1`,
        [ligne.id],
      );
    } else {
      echecs++;
      const delai = Math.min(60, 5 * 2 ** Math.min(ligne.tentatives, 4));
      await db.query(
        `UPDATE courriels_suppression_eglise
            SET statut='echec', derniere_erreur='envoi_courriel_echoue',
                prochain_essai_at=now() + ($2::int * interval '1 minute'),
                updated_at=now()
          WHERE id=$1`,
        [ligne.id, delai],
      );
    }
    await auditLog(db, {
      churchId: null,
      userId: options.acteurId ?? null,
      action: envoye
        ? "plateforme.courriel_suppression_envoye"
        : "plateforme.courriel_suppression_echec",
      details: {
        demande_id: ligne.demande_id,
        nom: ligne.eglise_nom,
        code: ligne.eglise_code,
        destinataire_role: ligne.destinataire_role,
        tentatives: ligne.tentatives,
        reprise: !envoye,
      },
    }).catch(() => undefined);
  }
  let destinataires = rows.length;
  let dejaEnvoyes = 0;
  if (options.demandeId) {
    const total = await db.query<{ n: number; envoyes: number }>(
      `SELECT count(*)::int AS n,
              count(*) FILTER (WHERE statut='envoye')::int AS envoyes
         FROM courriels_suppression_eglise WHERE demande_id=$1`,
      [options.demandeId],
    );
    destinataires = total.rows[0]?.n ?? 0;
    dejaEnvoyes = total.rows[0]?.envoyes ?? 0;
  }
  const totalEnvoyes = options.demandeId ? dejaEnvoyes : envoyes;
  const restants = Math.max(0, destinataires - totalEnvoyes);
  return {
    statut:
      destinataires === 0
        ? "echec"
        : restants === 0
          ? "envoye"
          : totalEnvoyes > 0
            ? "partiel"
            : "echec",
    destinataires,
    envoyes: totalEnvoyes,
    echecs: restants,
    reprise: restants > 0,
  };
}

let planificateurDemarre = false;
function demarrerPlanificateur(db: Pool): void {
  if (planificateurDemarre || process.env.NODE_ENV === "test") return;
  planificateurDemarre = true;
  const lancer = () => {
    void Promise.allSettled([
      traiterSuppressionsEchues(db),
      traiterCourrielsSuppression(db),
    ]);
  };
  setTimeout(lancer, 15_000).unref?.();
  setInterval(lancer, 60 * 60 * 1000).unref?.();
}

async function exportEglise(db: Pool, eglise: Eglise) {
  const tables: Record<string, unknown[]> = {};
  const tronquees: string[] = [];
  const documentsReferences: Array<Record<string, unknown>> = [];
  const colonneReference =
    /(url|chemin|fichier|photo|logo|image|audio|video|document|piece_jointe)/i;
  const nettoyerReference = (valeur: string): string => {
    try {
      const url = new URL(valeur);
      url.search = "";
      url.hash = "";
      return url.toString();
    } catch {
      return valeur.split(/[?#]/, 1)[0];
    }
  };
  for (const table of await tablesEglise(db)) {
    if (TABLES_SECRETES.has(table) || !/^[a-z0-9_]+$/.test(table)) continue;
    const colonnes = await db.query<{ column_name: string }>(
      `SELECT column_name FROM information_schema.columns
        WHERE table_schema='public' AND table_name=$1
        ORDER BY ordinal_position`,
      [table],
    );
    const gardees = colonnes.rows
      .map((r) => r.column_name)
      .filter((c) => /^[a-z0-9_]+$/.test(c) && !COLONNE_SECRETE.test(c));
    if (gardees.length === 0) continue;
    const { rows } = await db.query(
      `SELECT ${gardees.join(", ")} FROM ${table}
        WHERE church_id = $1 LIMIT 100001`,
      [eglise.id],
    );
    if (rows.length > 100000) tronquees.push(table);
    const lignes = rows.slice(0, 100000) as Array<Record<string, unknown>>;
    for (const ligne of lignes) {
      for (const [colonne, valeur] of Object.entries(ligne)) {
        if (typeof valeur !== "string" || !colonneReference.test(colonne)) {
          continue;
        }
        const reference = nettoyerReference(valeur);
        ligne[colonne] = reference;
        documentsReferences.push({
          table,
          colonne,
          ligne_id: typeof ligne.id === "string" ? ligne.id : null,
          reference,
          empreinte_reference: createHash("sha256")
            .update(valeur)
            .digest("hex"),
        });
      }
    }
    tables[table] = lignes;
  }
  const comptes = await db.query(
    `SELECT cu.role, u.id, u.full_name, u.email, u.phone, cu.created_at
       FROM church_users cu JOIN users u ON u.id = cu.user_id
      WHERE cu.church_id = $1 ORDER BY cu.created_at`,
    [eglise.id],
  );
  const annexes = await db.query(
    `SELECT id, name, code, city, country, status::text AS status
       FROM churches WHERE parent_church_id = $1 ORDER BY lower(name)`,
    [eglise.id],
  );
  return {
    format: "e-system-church-export-eglise-v1",
    exporte_le: new Date().toISOString(),
    secrets_exclus: true,
    binaires_non_inclus: true,
    documents_references: documentsReferences,
    tables_tronquees: tronquees,
    eglise: {
      id: eglise.id,
      nom: eglise.name,
      code: eglise.code,
      parent_church_id: eglise.parent_church_id,
      cycle_etat: eglise.cycle_etat,
    },
    comptes_lies: comptes.rows,
    annexes: annexes.rows,
    tables,
  };
}

export function registerSuppressionEgliseRoutes(app: FastifyInstance, db: Pool) {
  demarrerPlanificateur(db);
  const authAdmin = [requireAuth(db), requireRole("admin_eglise")];
  const authSuper = [requireAuth(db), requireRole("super_admin")];

  app.get("/eglise/cycle", { preHandler: authAdmin }, async (req, reply) => {
    try {
      const eglise = await lireEglise(db, req.session.churchId);
      if (!eglise) return erreur(reply, 404, "not_found", "Église introuvable.");
      return reply.send(await apercuCycle(db, eglise, req.session.userId));
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.get(
    "/eglise/cycle/export",
    { preHandler: authAdmin },
    async (req, reply) => {
      try {
        const eglise = await lireEglise(db, req.session.churchId);
        if (!eglise) return erreur(reply, 404, "not_found", "Église introuvable.");
        const contenu = await exportEglise(db, eglise);
        await auditLog(db, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "suppression_eglise.export",
          details: { tables: Object.keys(contenu.tables).length },
        });
        reply.header(
          "Content-Disposition",
          `attachment; filename="export-eglise-${eglise.code}.json"`,
        );
        return reply.type("application/json").send(contenu);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/eglise/cycle/desactiver",
    { preHandler: authAdmin },
    async (req, reply) => {
      const parsed = desactiverSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreur(reply, 400, "invalid_input", "Mot de passe requis.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, req.session.churchId, true);
        if (!eglise) throw new Error("eglise_introuvable");
        if (eglise.cycle_etat === "suppression_en_cours") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "suppression_en_cours", "Suppression déjà en cours.");
        }
        if (eglise.cycle_etat === "suspendue_plateforme") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "suspendue_plateforme", "Église suspendue par la Plateforme.");
        }
        await masquerEglise(
          client,
          eglise,
          "desactivee",
          req.session.userId,
          parsed.data.duree,
        );
        await notifier(client, {
          churchId: eglise.id,
          type: "eglise_desactivee",
          referenceId: eglise.id,
          titre: "Église désactivée",
          message: "Église masquée temporairement. Rien détruit.",
        });
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "eglise.desactivee",
          details: { duree: parsed.data.duree },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, cycle_etat: "desactivee", duree: parsed.data.duree });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/eglise/cycle/reactiver",
    { preHandler: authAdmin },
    async (req, reply) => {
      const parsed = annulerSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreur(reply, 400, "invalid_input", "Mot de passe requis.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, req.session.churchId, true);
        if (!eglise) throw new Error("eglise_introuvable");
        if (eglise.cycle_etat !== "desactivee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "pas_desactivee", "Église non désactivée.");
        }
        await restaurerEglise(client, eglise, req.session.userId);
        await notifier(client, {
          churchId: eglise.id,
          type: "eglise_reactivee",
          referenceId: eglise.id,
          titre: "Église réactivée",
          message: "Église visible de nouveau.",
          cle: `eglise_reactivee:${eglise.id}:${Date.now()}`,
        });
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "eglise.reactivee",
          details: {},
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, cycle_etat: "active" });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/eglise/cycle/suppression",
    { preHandler: authAdmin },
    async (req, reply) => {
      const parsed = suppressionSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreur(
          reply,
          400,
          "invalid_input",
          "Confirmation, mot de passe et nom exact requis.",
        );
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, req.session.churchId, true);
        if (!eglise) throw new Error("eglise_introuvable");
        if (parsed.data.nom_exact.trim() !== eglise.name) {
          await client.query("ROLLBACK");
          return erreur(reply, 400, "nom_exact", `Nom exact attendu : ${eglise.name}.`);
        }
        if (eglise.cycle_etat === "suspendue_plateforme") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "suspendue_plateforme", "Contestation Plateforme requise.");
        }
        const demande = await creerDemandeSuppression(client, {
          eglise,
          origine: "eglise",
          acteurId: req.session.userId,
          raison: parsed.data.raison ?? null,
          exportFait: parsed.data.export_fait,
          decisions: parsed.data.annexes,
        });
        await client.query("COMMIT");
        return reply.send({
          ok: true,
          cycle_etat: "suppression_en_cours",
          demande_id: demande.id,
          effective_le: demande.effective_le,
          delai_grace_jours: 30,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        const message = (e as Error).message;
        if (message === "destination_transfert_requise") {
          return erreur(reply, 400, message, "Choisissez l’église mère destination avant de continuer.");
        }
        if (message === "destination_transfert_invalide") {
          return erreur(reply, 409, message, "Église mère destination invalide ou inactive.");
        }
        if (message === "suppression_deja_en_cours") {
          return erreur(reply, 409, message, "Suppression déjà en cours.");
        }
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/eglise/cycle/suppression/annuler",
    { preHandler: authAdmin },
    async (req, reply) => {
      const parsed = annulerSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreur(reply, 400, "invalid_input", "Mot de passe requis.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, req.session.churchId, true);
        if (!eglise) throw new Error("eglise_introuvable");
        const demande = await demandeActive(client, eglise.id);
        if (!demande || demande.statut === "proposee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "aucune_suppression", "Aucune suppression à annuler.");
        }
        if (demande.origine === "plateforme" && demande.danger_prouve) {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "danger_prouve", "Danger prouvé, annulation Plateforme requise.");
        }
        await client.query(
          `UPDATE demandes_suppression_eglise
              SET statut='annulee', annulee_le=now(), annulee_par=$2
            WHERE id=$1`,
          [demande.id, req.session.userId],
        );
        await restaurerEglise(client, eglise, req.session.userId);
          const annexesRattachees = await rattacherAnnexesApresAnnulation(
            client,
            eglise,
            demande,
            req.session.userId,
          );
        await restaurerAbonnementApresAnnulation(client, eglise.id);
        await notifier(client, {
          churchId: eglise.id,
          type: "suppression_eglise_annulee",
          referenceId: demande.id,
          titre: "Suppression annulée",
          message: "Église restaurée et visible de nouveau.",
        });
        if (eglise.parent_church_id) {
          await notifier(client, {
            churchId: eglise.parent_church_id,
            type: "tutelle_suppression_annulee",
            referenceId: demande.id,
            titre: "Suppression tutelle annulée",
            message: `${eglise.name} a annulé sa suppression.`,
            adminsSeulement: true,
          });
        }
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "suppression_eglise.annulee",
          details: {
            demande_id: demande.id,
            annexes_rattachees: annexesRattachees,
          },
        });
        await client.query("COMMIT");
        return reply.send({
          ok: true,
          cycle_etat: "active",
          annexes_rattachees: annexesRattachees,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/eglise/cycle/suppression/refuser-proposition",
    { preHandler: authAdmin },
    async (req, reply) => {
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const demande = await demandeActive(client, req.session.churchId);
        if (!demande || demande.statut !== "proposee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "aucune_proposition", "Aucune proposition à refuser.");
        }
        await client.query(
          `UPDATE demandes_suppression_eglise SET statut='refusee' WHERE id=$1`,
          [demande.id],
        );
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "suppression_eglise.proposition_refusee",
          details: { demande_id: demande.id },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/eglise/cycle/contestation",
    { preHandler: authAdmin },
    async (req, reply) => {
      const parsed = contestationSchema.safeParse(req.body);
      if (!parsed.success) {
        return erreur(reply, 400, "invalid_input", "Motif de contestation requis.");
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, req.session.churchId, true);
        if (!eglise) throw new Error("eglise_introuvable");
        let demande = await demandeActive(client, eglise.id);
        if (eglise.cycle_etat === "suspendue_plateforme" && !demande) {
          const { rows } = await client.query<Demande>(
            `INSERT INTO demandes_suppression_eglise
               (church_id, eglise_nom, eglise_code, parent_church_id,
                origine, statut, motif_plateforme, demande_par, effective_le,
                contestation_motif, contestee_le, contestee_par,
                contestation_decision)
             VALUES ($1,$2,$3,$4,'plateforme','contestee',
                     'Suspension Plateforme contestée',$5,NULL,$6,now(),$5,'en_attente')
             RETURNING *`,
            [
              eglise.id,
              eglise.name,
              eglise.code,
              eglise.parent_church_id,
              req.session.userId,
              parsed.data.motif,
            ],
          );
          demande = rows[0];
        } else if (demande?.origine === "plateforme") {
          const { rows } = await client.query<Demande>(
            `UPDATE demandes_suppression_eglise
                SET statut='contestee', contestation_motif=$2,
                    contestee_le=now(), contestee_par=$3,
                    contestation_decision='en_attente'
              WHERE id=$1 RETURNING *`,
            [demande.id, parsed.data.motif, req.session.userId],
          );
          demande = rows[0];
        } else {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "aucune_action_plateforme", "Aucune action Plateforme à contester.");
        }
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "plateforme.contestation_recue",
          details: { demande_id: demande.id, motif: parsed.data.motif },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, statut: "contestee", demande_id: demande.id });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.get(
    "/eglise/cycle/transferts-annexe",
    { preHandler: authAdmin },
    async (req, reply) => {
      try {
        const { rows } = await db.query(
          `SELECT t.id, t.annexe_id, a.name AS annexe_nom, a.code AS annexe_code,
                  t.destination_id, t.statut, t.demandee_le
             FROM demandes_transfert_annexe t
             JOIN churches a ON a.id = t.annexe_id
            WHERE t.destination_id = $1 AND t.statut = 'en_attente'
            ORDER BY t.demandee_le`,
          [req.session.churchId],
        );
        return reply.send({ transferts: rows });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/eglise/cycle/transferts-annexe/:id/decision",
    { preHandler: authAdmin },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = decisionTransfertSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Décision invalide.");
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const { rows } = await client.query<{
          id: string;
          annexe_id: string;
          destination_id: string;
          statut: string;
        }>(
          `SELECT * FROM demandes_transfert_annexe WHERE id=$1 FOR UPDATE`,
          [id.data],
        );
        const transfert = rows[0];
        if (!transfert || transfert.destination_id !== req.session.churchId) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Transfert introuvable.");
        }
        if (transfert.statut !== "en_attente") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "deja_decide", "Transfert déjà décidé.");
        }
        if (parsed.data.accepter) {
          const destination = await lireEglise(client, transfert.destination_id, true);
          const annexe = await lireEglise(client, transfert.annexe_id, true);
          if (
            !destination ||
            !annexe ||
            destination.parent_church_id !== null ||
            destination.cycle_etat !== "active" ||
            annexe.parent_church_id !== null
          ) {
            await client.query("ROLLBACK");
            return erreur(reply, 409, "transfert_invalide", "Transfert impossible maintenant.");
          }
          await client.query(
            `UPDATE churches SET parent_church_id=$2, updated_at=now() WHERE id=$1`,
            [annexe.id, destination.id],
          );
        }
        await client.query(
          `UPDATE demandes_transfert_annexe
              SET statut=$2, decidee_par=$3, decidee_le=now() WHERE id=$1`,
          [
            transfert.id,
            parsed.data.accepter ? "acceptee" : "refusee",
            req.session.userId,
          ],
        );
        await notifier(client, {
          churchId: transfert.annexe_id,
          type: "transfert_annexe_decision",
          referenceId: transfert.id,
          titre: parsed.data.accepter ? "Transfert accepté" : "Transfert refusé",
          message: parsed.data.accepter
            ? "Nouvelle tutelle acceptée."
            : "Transfert refusé, église autonome gardée.",
          adminsSeulement: true,
        });
        await auditLog(client, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: parsed.data.accepter
            ? "transfert_annexe.accepte"
            : "transfert_annexe.refuse",
          details: { transfert_id: transfert.id, annexe_id: transfert.annexe_id },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, accepte: parsed.data.accepter });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );


  app.get(
    "/plateforme/eglises/:id/suppression-definitive/apercu",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      if (!id.success) return erreur(reply, 400, "invalid_input", "Église invalide.");
      try {
        const eglise = await lireEglise(db, id.data);
        if (!eglise) return erreur(reply, 404, "not_found", "Église introuvable.");
        const apercu = await apercuCycle(db, eglise, req.session.userId);
        const rattachements = await db.query<{ n: number; propre: boolean }>(
          `SELECT count(*)::int AS n,
                  coalesce(bool_or(user_id = $2), false) AS propre
             FROM church_users
            WHERE church_id = $1
              AND role IN ('super_admin', 'aide_plateforme')`,
          [eglise.id, req.session.userId],
        );
        const destinations = await db.query<{
          id: string;
          nom: string;
          code: string;
        }>(
          `SELECT id, name AS nom, code FROM churches
            WHERE id <> $1 AND parent_church_id IS NULL
              AND parent_church_id IS DISTINCT FROM $1
              AND cycle_etat = 'active' AND status = 'active'
            ORDER BY lower(name), id`,
          [eglise.id],
        );
        return reply.send({
          ...apercu,
          chiffres: { ...apercu.chiffres, delai_grace_jours: 30 },
          suppression_definitive: {
            delai_grace_jours: 30,
            comptes_personnels_gardes: true,
            factures_legales_anonymisees: true,
            annexes_detachees: true,
            rattachements_plateforme: rattachements.rows[0]?.n ?? 0,
            propre_rattachement: rattachements.rows[0]?.propre === true,
            destinations_rattachement: destinations.rows,
          },
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/plateforme/eglises/:id/suppression-definitive",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = suppressionDefinitivePlateformeSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Confirmation et code exact requis.");
      }
      if (!(await verifierIdentite(db, req, reply, parsed.data.mot_de_passe, parsed.data.code_2fa))) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        await client.query("SELECT pg_advisory_xact_lock(hashtext($1))", [
          `suppression-ordinaire-plateforme:${id.data}`,
        ]);
        const eglise = await lireEglise(client, id.data, true);
        if (!eglise) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Église introuvable.");
        }
        if (parsed.data.code_exact !== eglise.code) {
          await client.query("ROLLBACK");
          return erreur(reply, 400, "code_exact", `Code exact attendu : ${eglise.code}.`);
        }
        const existante = await demandeActive(client, eglise.id);
        if (existante?.statut === "contestee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "contestation_en_cours", "Contestation en cours. Purge suspendue pendant examen.");
        }
        if (existante && existante.statut !== "proposee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "suppression_deja_en_cours", "Suppression déjà programmée. Compte masqué, données gardées.");
        }
        const rattachements = await client.query<{ n: number }>(
          `SELECT count(*)::int AS n FROM church_users
            WHERE church_id=$1 AND role IN ('super_admin','aide_plateforme')`,
          [eglise.id],
        );
        let destination: Eglise | null = null;
        if ((rattachements.rows[0]?.n ?? 0) > 0) {
          if (!parsed.data.destination_rattachement_id) {
            await client.query("ROLLBACK");
            return erreur(reply, 409, "destination_rattachement_requise",
              "Choisissez une église gardée pour le rattachement Plateforme avant la purge.");
          }
          destination = await lireEglise(client, parsed.data.destination_rattachement_id, true);
          if (!destination || destination.id === eglise.id ||
              destination.parent_church_id === eglise.id ||
              destination.parent_church_id !== null ||
              destination.cycle_etat !== "active" || destination.status !== "active") {
            await client.query("ROLLBACK");
            return erreur(reply, 409, "destination_rattachement_invalide", "Église gardée invalide pour le rattachement Plateforme.");
          }
        }
        const apercu = await apercuCycle(client, eglise, req.session.userId);
        const motif = parsed.data.motif ?? "Suppression ordinaire Plateforme";
        let demande: Demande;
        if (existante?.statut === "proposee") {
          const { rows } = await client.query<Demande>(
            `UPDATE demandes_suppression_eglise
                SET origine='plateforme', parcours='plateforme_ordinaire',
                    statut='en_grace', motif_plateforme=$2, danger_prouve=false,
                    demande_par=$3, demandee_le=now(),
                    effective_le=now() + interval '30 days',
                    destination_rattachement_id=$4
              WHERE id=$1 RETURNING *`,
            [existante.id, motif, req.session.userId, destination?.id ?? null],
          );
          demande = rows[0];
        } else {
          const { rows } = await client.query<Demande>(
            `INSERT INTO demandes_suppression_eglise
               (church_id,eglise_nom,eglise_code,parent_church_id,origine,parcours,
                statut,motif_plateforme,demande_par,effective_le,
                destination_rattachement_id)
             VALUES ($1,$2,$3,$4,'plateforme','plateforme_ordinaire','en_grace',
                     $5,$6,now() + interval '30 days',$7)
             RETURNING *`,
            [eglise.id, eglise.name, eglise.code, eglise.parent_church_id,
             motif, req.session.userId, destination?.id ?? null],
          );
          demande = rows[0];
        }
        await masquerEglise(client, eglise, "suppression_en_cours", req.session.userId);
        await annulerAbonnementFinPeriode(client, eglise.id,
          "Suppression église, annulé fin de période, aucun remboursement promis.");
        const destinataires = await destinatairesAdminClient(client, eglise.id);
        const effectiveLe = new Date(demande.effective_le!).toISOString();
        const lien = lienContestation(demande.id, effectiveLe);
        const sujet = `e-System Church : suppression programmée de ${eglise.name} (${eglise.code})`;
        const corps = [
          `Le compte de ${eglise.name} (${eglise.code}) est masqué immédiatement.`,
          "Les données sont gardées pendant 30 jours.",
          `Sans contestation, purge définitive le ${effectiveLe}, au jour 31.`,
          "",
          "Conséquences à la purge :",
          `- ${apercu.chiffres.membres ?? 0} membre(s) concerné(s).`,
          `- ${apercu.chiffres.annexes ?? 0} annexe(s) détachée(s), sans suppression en cascade.`,
          `- ${apercu.chiffres.factures_legales ?? 0} facture(s) légale(s) anonymisée(s) et gardée(s).`,
          "- Comptes personnels gardés.",
          "",
          `Contester avant la purge : ${lien}`,
          "La contestation suspend la purge pendant l’examen Plateforme.",
          "Aucun mot de passe ni code secret n’est inclus.",
        ].join("\n");
        for (const d of destinataires.rows) {
          await client.query(
            `INSERT INTO courriels_suppression_eglise
               (demande_id,church_id,eglise_nom,eglise_code,destinataire_email,
                destinataire_role,type_courriel,sujet,corps)
             VALUES ($1,$2,$3,$4,$5,'admin_eglise','suppression',$6,$7)
             ON CONFLICT (demande_id,destinataire_email,type_courriel) DO NOTHING`,
            [demande.id, eglise.id, eglise.name, eglise.code, d.email, sujet, corps],
          );
        }
        await notifier(client, {
          churchId: eglise.id,
          type: "suppression_ordinaire_contestation",
          referenceId: demande.id,
          titre: "Suppression programmée",
          message: "Compte masqué, données gardées 30 jours. Contestation possible.",
          adminsSeulement: true,
          cle: `suppression_ordinaire:${demande.id}`,
        });
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "plateforme.eglise_suppression_ordinaire_programmee",
          details: {
            demande_id: demande.id, nom: eglise.name, code: eglise.code,
            motif: parsed.data.motif ?? null, delai_grace_jours: 30,
            effective_le: effectiveLe, masquee: true, donnees_gardees: true,
            chiffres: apercu.chiffres,
            destination_rattachement_code: destination?.code ?? null,
          },
        });
        await client.query("COMMIT");
        const courrielSuppression = await traiterCourrielsSuppression(db, {
          demandeId: demande.id, forcer: true, acteurId: req.session.userId,
        }).catch(() => ({
          statut: "echec", destinataires: destinataires.rows.length,
          envoyes: 0, echecs: destinataires.rows.length, reprise: true,
        }));
        return reply.send({
          ok: true, executee: false, statut: "en_grace",
          demande_id: demande.id, code: eglise.code,
          delai_grace_jours: 30, effective_le: effectiveLe,
          masquee: true, donnees_gardees: true,
          destination_rattachement_code: destination?.code ?? null,
          courriel_suppression: courrielSuppression,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.get("/suppression/contestation", async (req, reply) => {
    const token = String((req.query as { token?: string }).token ?? "");
    const data = token ? verifierContestation(token) : null;
    if (!data) return erreur(reply, 400, "lien_invalide", "Lien de contestation invalide ou expiré.");
    const { rows } = await db.query<Demande>(
      `SELECT * FROM demandes_suppression_eglise
        WHERE id=$1 AND parcours='plateforme_ordinaire'`,
      [data.demande_id],
    );
    const demande = rows[0];
    if (!demande) return erreur(reply, 404, "not_found", "Suppression introuvable.");
    return reply.send({
      ok: true, nom: demande.eglise_nom, code: demande.eglise_code,
      statut: demande.statut, effective_le: demande.effective_le,
    });
  });

  app.post("/suppression/contestation", async (req, reply) => {
    const parsed = z.object({
      token: z.string().min(10).max(2000),
      motif: z.string().trim().min(10).max(2000),
    }).safeParse(req.body);
    if (!parsed.success) return erreur(reply, 400, "invalid_input", "Motif de contestation requis.");
    const data = verifierContestation(parsed.data.token);
    if (!data) return erreur(reply, 400, "lien_invalide", "Lien de contestation invalide ou expiré.");
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query<Demande>(
        `SELECT * FROM demandes_suppression_eglise
          WHERE id=$1 AND parcours='plateforme_ordinaire' FOR UPDATE`,
        [data.demande_id],
      );
      const demande = rows[0];
      if (!demande) {
        await client.query("ROLLBACK");
        return erreur(reply, 404, "not_found", "Suppression introuvable.");
      }
      if (demande.statut === "contestee") {
        await client.query("COMMIT");
        return reply.send({ ok: true, statut: "contestee", demande_id: demande.id });
      }
      if (demande.statut !== "en_grace") {
        await client.query("ROLLBACK");
        return erreur(reply, 409, "contestation_impossible", "Contestation impossible pour cette suppression.");
      }
      await client.query(
        `UPDATE demandes_suppression_eglise
            SET statut='contestee', contestation_motif=$2,
                contestee_le=now(), contestation_decision='en_attente'
          WHERE id=$1`,
        [demande.id, parsed.data.motif],
      );
      await auditLog(client, {
        churchId: demande.church_id, userId: null,
        action: "plateforme.contestation_recue",
        details: { demande_id: demande.id, motif: parsed.data.motif, source: "lien_courriel" },
      });
      await client.query("COMMIT");
      return reply.send({ ok: true, statut: "contestee", demande_id: demande.id });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally { client.release(); }
  });

  app.post(
    "/plateforme/courriels-suppression/reprendre",
    { preHandler: authSuper },
    async (req, reply) => {
      try {
        const resultat = await traiterCourrielsSuppression(db, {
          forcer: true,
          acteurId: req.session.userId,
        });
        return reply.send({ ok: true, courriel_suppression: resultat });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  app.post(
    "/plateforme/eglises/:id/cycle/suspendre",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = plateformeSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Motif trop court. Écrivez les faits avant toute action.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, id.data, true);
        if (!eglise) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Église introuvable.");
        }
        await masquerEglise(
          client,
          eglise,
          "suspendue_plateforme",
          req.session.userId,
        );
        await notifier(client, {
          churchId: eglise.id,
          type: "plateforme_suspension",
          referenceId: eglise.id,
          titre: "Église suspendue",
          message: "Suspension Plateforme. Contestation ouverte trente jours.",
          cle: `plateforme_suspension:${eglise.id}:${Date.now()}`,
        });
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "plateforme.eglise_suspendue",
          details: {
            type_cas: parsed.data.type_cas,
            motif: parsed.data.motif,
            danger_prouve: parsed.data.danger_prouve,
          },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, cycle_etat: "suspendue_plateforme" });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/plateforme/eglises/:id/cycle/suppression",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = plateformeSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Motif trop court. Écrivez les faits avant toute action.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, id.data, true);
        if (!eglise) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Église introuvable.");
        }
        if (parsed.data.nom_exact && parsed.data.nom_exact.trim() !== eglise.name) {
          await client.query("ROLLBACK");
          return erreur(reply, 400, "nom_exact", `Nom exact attendu : ${eglise.name}.`);
        }
        const existante = await demandeActive(client, eglise.id);
        if (existante?.statut === "contestee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "contestation_en_cours", "Contestation en cours. Terminez l’examen avant suppression.");
        }
        if (
          eglise.cycle_etat !== "suspendue_plateforme" &&
          !parsed.data.danger_prouve
        ) {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "suspension_requise", "Suspension préalable requise avant suppression plateforme.");
        }
        const demande = await creerDemandeSuppression(client, {
          eglise,
          origine: "plateforme",
          acteurId: req.session.userId,
          motifPlateforme: `${parsed.data.type_cas}: ${parsed.data.motif}`,
          dangerProuve: parsed.data.danger_prouve,
          decisions: [],
        });
        await client.query(
          `UPDATE demandes_suppression_eglise SET parcours='plateforme_urgence' WHERE id=$1`,
          [demande.id],
        );
        await client.query("COMMIT");
        if (parsed.data.danger_prouve) {
          await purgerDemandeSuppression(db, demande.id, req.session.userId);
          return reply.send({ ok: true, executee: true, demande_id: demande.id });
        }
        return reply.send({
          ok: true,
          executee: false,
          demande_id: demande.id,
          effective_le: demande.effective_le,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/plateforme/eglises/:id/cycle/contestation/decision",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = decisionContestationSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Décision et motif requis.");
      }
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, id.data, true);
        if (!eglise) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Église introuvable.");
        }
        const demande = await demandeActive(client, eglise.id);
        if (!demande || demande.statut !== "contestee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "aucune_contestation", "Aucune contestation en cours.");
        }
        if (parsed.data.decision === "acceptee") {
          await client.query(
            `UPDATE demandes_suppression_eglise
                SET statut='annulee', annulee_le=now(), annulee_par=$2,
                    contestation_decision='acceptee',
                    contestation_decidee_le=now(),
                    contestation_decidee_par=$2
              WHERE id=$1`,
            [demande.id, req.session.userId],
          );
          await restaurerEglise(client, eglise, req.session.userId);
        const annexesRattachees = await rattacherAnnexesApresAnnulation(
          client,
          eglise,
          demande,
          req.session.userId,
        );
        await restaurerAbonnementApresAnnulation(client, eglise.id);
        } else {
          await client.query(
            `UPDATE demandes_suppression_eglise
                SET statut='en_grace',
                    effective_le=coalesce(effective_le, now() + interval '30 days'),
                    contestation_decision='refusee',
                    contestation_decidee_le=now(),
                    contestation_decidee_par=$2
              WHERE id=$1`,
            [demande.id, req.session.userId],
          );
          await masquerEglise(
            client,
            eglise,
            "suppression_en_cours",
            req.session.userId,
          );
        }
        await notifier(client, {
          churchId: eglise.id,
          type: "plateforme_contestation_decision",
          referenceId: demande.id,
          titre: "Contestation examinée",
          message:
            parsed.data.decision === "acceptee"
              ? "Contestation acceptée. Église restaurée."
              : "Contestation refusée. Grâce de suppression en cours.",
          cle: `plateforme_contestation_decision:${demande.id}:${parsed.data.decision}`,
        });
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "plateforme.contestation_decision",
          details: {
            demande_id: demande.id,
            decision: parsed.data.decision,
            motif: parsed.data.motif,
          },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, decision: parsed.data.decision });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  app.post(
    "/plateforme/eglises/:id/cycle/reactiver",
    { preHandler: authSuper },
    async (req, reply) => {
      const id = uuid.safeParse((req.params as { id: string }).id);
      const parsed = plateformeSchema.safeParse(req.body);
      if (!id.success || !parsed.success) {
        return erreur(reply, 400, "invalid_input", "Motif requis.");
      }
      if (
        !(await verifierIdentite(
          db,
          req,
          reply,
          parsed.data.mot_de_passe,
          parsed.data.code_2fa,
        ))
      ) return;
      const client = await db.connect();
      try {
        await client.query("BEGIN");
        const eglise = await lireEglise(client, id.data, true);
        if (!eglise) {
          await client.query("ROLLBACK");
          return erreur(reply, 404, "not_found", "Église introuvable.");
        }
        const demande = await demandeActive(client, eglise.id);
        if (demande?.statut === "contestee") {
          await client.query("ROLLBACK");
          return erreur(reply, 409, "contestation_en_cours", "Décidez la contestation d’abord.");
        }
        if (demande) {
          await client.query(
            `UPDATE demandes_suppression_eglise
                SET statut='annulee', annulee_le=now(), annulee_par=$2
              WHERE id=$1`,
            [demande.id, req.session.userId],
          );
        }
        await restaurerEglise(client, eglise, req.session.userId);
        const annexesRattachees = demande
          ? await rattacherAnnexesApresAnnulation(
              client,
              eglise,
              demande,
              req.session.userId,
            )
          : [];
        await restaurerAbonnementApresAnnulation(client, eglise.id);
        await auditLog(client, {
          churchId: eglise.id,
          userId: req.session.userId,
          action: "plateforme.eglise_reactivee",
          details: { motif: parsed.data.motif },
        });
        await client.query("COMMIT");
        return reply.send({ ok: true, cycle_etat: "active" });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        return dbError(reply, e);
      } finally {
        client.release();
      }
    },
  );

  /**
   * Compatibilité ancienne route. Aperçu gardé. Confirmation ne
   * supprime plus immédiatement, elle exige le nouveau parcours.
   * Mère visant tutelle refusée. Plateforme visant église refusée ici.
   */
  app.post(
    "/admin/supprimer-eglise",
    {
      preHandler: [
        requireAuth(db),
        requireRole("admin_eglise", "super_admin"),
      ],
    },
    async (req, reply) => {
      const body = (req.body ?? {}) as {
        confirmer?: boolean;
        eglise_id?: string;
      };
      try {
        if (body.eglise_id && body.eglise_id !== req.session.churchId) {
          return erreur(
            reply,
            403,
            "suppression_autre_eglise_interdite",
            req.session.role === "super_admin"
              ? "Utilisez le parcours Plateforme urgence fraude."
              : "La mère ne supprime plus directement une tutelle.",
          );
        }
        if (req.session.role === "super_admin") {
          return erreur(
            reply,
            403,
            "parcours_plateforme_requis",
            "Utilisez le parcours Plateforme urgence fraude.",
          );
        }
        const eglise = await lireEglise(db, req.session.churchId);
        if (!eglise) return erreur(reply, 404, "not_found", "Église introuvable.");
        const apercu = await apercuCycle(db, eglise, req.session.userId);
        if (body.confirmer === true) {
          return reply.code(409).send({
            error: "parcours_cycle_requis",
            message:
              "Confirmation immédiate retirée. Utilisez Désactiver ou Supprimer avec grâce de 30 jours.",
            apercu,
          });
        }
        return reply.send(apercu);
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
