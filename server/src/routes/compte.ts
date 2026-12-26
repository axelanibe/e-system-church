import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { readdir, unlink } from "node:fs/promises";
import { basename, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { creerSauvegarde } from "./confiance.js";
import { auditLog, normalizePhone, verifyPassword } from "../auth.js";
import { dbError, requireAuth } from "../middleware.js";

/**
 * Lot 7, refonte : mon compte.
 *
 * PATCH /moi/profil : le fidèle comme l'admin modifie son nom, son
 * e-mail ou son téléphone. Unicité vérifiée comme à l'inscription
 * (e-mail en minuscules, téléphone normalisé par normalizePhone).
 * La fiche membre liée suit, pour que la carte et les listes
 * montrent le même nom et le même contact. La photo n'est pas
 * modifiable ici : aucun stockage durable n'existe côté serveur
 * (les logos vivent sur le disque local, fragile au redéploiement),
 * on ne stocke donc pas de photo de profil sur disque.
 *
 * DELETE /moi/compte : suppression du compte dans l'application,
 * confirmation par mot de passe. Prières, notes, présences, liens
 * enfant, personnel, imports, fichiers, médias, messages, sessions
 * et accès personnels sont supprimés ou anonymisés. Comptabilité,
 * paie et audit légal restent seulement sous forme anonymisée.
 * Les anciennes sauvegardes locales des organisations concernées
 * sont remplacées après suppression par une sauvegarde propre.
 * Refusé au super administrateur et à l'aide Plateforme, et à
 * l'admin unique d'une église, même sans autre compte : il
 * transmet d'abord l'administration ou supprime l'église.
 */

const profilSchema = z
  .object({
    full_name: z.string().trim().min(2).max(120).optional(),
    // Chaîne vide : retirer le contact, si l'autre reste présent.
    email: z.string().trim().max(254).optional(),
    phone: z.string().trim().max(30).optional(),
    birth_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).nullable().optional(),
    annee_naissance_visible: z.boolean().optional(),
  })
  .refine(
    (d) =>
      d.full_name !== undefined || d.email !== undefined || d.phone !== undefined || d.birth_date !== undefined || d.annee_naissance_visible !== undefined,
    { message: "Rien à modifier." },
  );

const suppressionSchema = z.object({
  mot_de_passe: z.string().min(1).max(256),
});

export function registerCompteRoutes(app: FastifyInstance, db: Pool) {
  const auth = requireAuth(db);

  app.patch("/moi/profil", { preHandler: [auth] }, async (req, reply) => {
    const parsed = profilSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Nom, e-mail ou téléphone invalide.",
        details: parsed.error.issues.map((i) => i.message),
      });
    }
    const userId = req.session.userId;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        `SELECT id, full_name, email, phone, member_id FROM users
          WHERE id = $1 FOR UPDATE`,
        [userId],
      );
      const actuel = rows[0];
      if (!actuel) {
        await client.query("ROLLBACK");
        return reply
          .code(404)
          .send({ error: "not_found", message: "Compte introuvable." });
      }

      let email: string | null = actuel.email;
      if (parsed.data.email !== undefined) {
        if (parsed.data.email === "") {
          email = null;
        } else {
          const candidat = parsed.data.email.toLowerCase();
          if (!z.string().email().safeParse(candidat).success) {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Adresse e-mail invalide.",
            });
          }
          email = candidat;
        }
      }
      let phone: string | null = actuel.phone;
      if (parsed.data.phone !== undefined) {
        if (parsed.data.phone === "") {
          phone = null;
        } else {
          const normalise = normalizePhone(parsed.data.phone);
          if (!normalise) {
            await client.query("ROLLBACK");
            return reply.code(400).send({
              error: "invalid_input",
              message: "Numéro de téléphone invalide.",
            });
          }
          phone = normalise;
        }
      }
      if (!email && !phone) {
        await client.query("ROLLBACK");
        return reply.code(400).send({
          error: "invalid_input",
          message: "Gardez au moins un e-mail ou un téléphone pour vous connecter.",
        });
      }
      const fullName = parsed.data.full_name ?? actuel.full_name;

      if (email && email !== actuel.email) {
        const pris = await client.query(
          `SELECT id FROM users WHERE lower(email) = $1 AND id <> $2`,
          [email, userId],
        );
        if (pris.rowCount && pris.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "email_taken",
            message: "Cet e-mail est déjà utilisé par un autre compte.",
          });
        }
      }
      if (phone && phone !== actuel.phone) {
        const pris = await client.query(
          `SELECT id FROM users WHERE phone = $1 AND id <> $2`,
          [phone, userId],
        );
        if (pris.rowCount && pris.rowCount > 0) {
          await client.query("ROLLBACK");
          return reply.code(409).send({
            error: "phone_taken",
            message: "Ce numéro de téléphone est déjà utilisé par un autre compte.",
          });
        }
      }

      await client.query(
        `UPDATE users SET full_name = $2, email = $3, phone = $4,
                updated_at = now()
          WHERE id = $1`,
        [userId, fullName, email, phone],
      );
      if (actuel.member_id) {
        await client.query(
          `UPDATE members SET full_name = $2, email = $3, phone = $4,
                  birth_date = COALESCE($5, birth_date),
                  annee_naissance_visible = COALESCE($6, annee_naissance_visible),
                  updated_at = now()
            WHERE id = $1 AND church_id = $7`,
          [actuel.member_id, fullName, email, phone,
           parsed.data.birth_date ?? null,
           parsed.data.annee_naissance_visible ?? null,
           req.session.churchId],
        );
      }
      await auditLog(client, {
        churchId: req.session.churchId,
        userId,
        action: "compte.profil_modifie",
        details: {
          champs: [
            ...(parsed.data.full_name !== undefined ? ["nom"] : []),
            ...(parsed.data.email !== undefined ? ["email"] : []),
            ...(parsed.data.phone !== undefined ? ["telephone"] : []),
          ],
        },
      });
      await client.query("COMMIT");
      return reply.send({
        user: {
          id: userId,
          full_name: fullName,
          email,
          phone,
          member_id: actuel.member_id,
        },
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      const code = (e as { code?: string }).code;
      if (code === "23505") {
        return reply.code(409).send({
          error: "contact_taken",
          message: "Cet e-mail ou ce téléphone est déjà utilisé.",
        });
      }
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.delete("/moi/compte", { preHandler: [auth] }, async (req, reply) => {
    const parsed = suppressionSchema.safeParse(req.body);
    if (!parsed.success) {
      return reply.code(400).send({
        error: "invalid_input",
        message: "Confirmez avec votre mot de passe.",
      });
    }
    if (
      req.session.role === "super_admin" ||
      req.session.role === "aide_plateforme"
    ) {
      return reply.code(403).send({
        error: "forbidden",
        message:
          "Un compte Plateforme ne se supprime pas ici. Contactez la plateforme.",
      });
    }
    const userId = req.session.userId;
    const client = await db.connect();
    try {
      const { rows } = await client.query(
        `SELECT id, password_hash, member_id, full_name, email, phone FROM users WHERE id = $1`,
        [userId],
      );
      const compte = rows[0];
      if (!compte) {
        return reply
          .code(404)
          .send({ error: "not_found", message: "Compte introuvable." });
      }
      if (
        !compte.password_hash ||
        !(await verifyPassword(compte.password_hash, parsed.data.mot_de_passe))
      ) {
        return reply.code(401).send({
          error: "invalid_password",
          message: "Mot de passe incorrect. Le compte n'a pas été supprimé.",
        });
      }

      await client.query("BEGIN");
      // Verrouiller tous les accès des églises administrées avant le
      // contrôle. Deux suppressions simultanées sont ainsi sérialisées,
      // le second administrateur voit le premier parti et reste bloqué.
      await client.query(
        `SELECT cu.church_id, cu.user_id FROM church_users cu
          WHERE cu.church_id IN (
                  SELECT church_id FROM church_users
                   WHERE user_id = $1 AND role = 'admin_eglise'
                )
          ORDER BY cu.church_id, cu.user_id
          FOR UPDATE`,
        [userId],
      );
      const { rows: blocages } = await client.query(
        `SELECT c.name FROM church_users cu
           JOIN churches c ON c.id = cu.church_id
          WHERE cu.user_id = $1 AND cu.role = 'admin_eglise'
            AND NOT EXISTS (SELECT 1 FROM church_users autre_admin
                             WHERE autre_admin.church_id = cu.church_id
                               AND autre_admin.role = 'admin_eglise'
                               AND autre_admin.user_id <> $1)`,
        [userId],
      );
      if (blocages.length > 0) {
        await client.query("ROLLBACK");
        return reply.code(409).send({
          error: "admin_unique",
          message:
            `Vous êtes le seul administrateur de ${blocages[0].name}. ` +
            "Nommez un autre administrateur, ou supprimez l'église, " +
            "avant de supprimer votre compte.",
        });
      }

      const membres = (
        await client.query(
          `SELECT id, church_id, full_name, email, phone, photo_url
             FROM members WHERE user_id = $1 OR id = $2`,
          [userId, compte.member_id],
        )
      ).rows;
      const memberIds: string[] = membres.map((m) => m.id);
      const churchIds: string[] = [
        ...new Set<string>([
          ...membres.map((m) => m.church_id),
          ...(
            await client.query(
              `SELECT church_id FROM church_users WHERE user_id = $1`,
              [userId],
            )
          ).rows.map((r) => r.church_id),
          ...(req.session.churchId ? [req.session.churchId] : []),
        ]),
      ];
      const noms = [
        ...new Set(
          [compte.full_name, ...membres.map((m) => m.full_name)].filter(Boolean),
        ),
      ] as string[];
      const telephones = [
        ...new Set(
          [compte.phone, ...membres.map((m) => m.phone)].filter(Boolean),
        ),
      ] as string[];
      const courriels = [
        ...new Set(
          [compte.email, ...membres.map((m) => m.email)]
            .filter(Boolean)
            .map((e: string) => e.toLowerCase()),
        ),
      ] as string[];
      const photos = membres
        .map((m) => m.photo_url)
        .filter(Boolean) as string[];

      const existe = async (table: string) =>
        (
          await client.query(`SELECT to_regclass($1) AS t`, [
            `public.${table}`,
          ])
        ).rows[0].t !== null;
      const executer = async (
        table: string,
        sql: string,
        params: unknown[],
      ) => {
        if (await existe(table)) await client.query(sql, params);
      };
      const supprimerMembre = async (table: string, colonne = "member_id") => {
        if (memberIds.length === 0) return;
        await executer(
          table,
          `DELETE FROM ${table} WHERE ${colonne} = ANY($1::uuid[])`,
          [memberIds],
        );
      };
      const supprimerUtilisateur = async (
        table: string,
        colonne = "user_id",
      ) => {
        await executer(table, `DELETE FROM ${table} WHERE ${colonne} = $1`, [
          userId,
        ]);
      };
      const anonymiserActeur = async (table: string, colonne: string) => {
        await executer(
          table,
          `UPDATE ${table} SET ${colonne} = NULL WHERE ${colonne} = $1`,
          [userId],
        );
      };

      // Comptabilité et paie, montants gardés, identité retirée.
      if (memberIds.length > 0) {
        await executer(
          "contributions",
          `UPDATE contributions SET member_id = NULL, note = NULL
            WHERE member_id = ANY($1::uuid[])`,
          [memberIds],
        );
        await executer(
          "dons_nature",
          `UPDATE dons_nature SET member_id = NULL, anonyme = true,
                  description = 'Don en nature anonymisé'
            WHERE member_id = ANY($1::uuid[])`,
          [memberIds],
        );
        await executer(
          "recus_justificatifs",
          `UPDATE recus_justificatifs SET member_id = NULL, membre_nom = NULL,
                  nom_fichier = 'justificatif-anonymise'
            WHERE member_id = ANY($1::uuid[])`,
          [memberIds],
        );
      }
      for (const [table, colonne] of [
        ["contributions", "received_by"],
        ["contributions", "valide_par"],
        ["depenses", "demande_par"],
        ["depenses", "valide_par"],
        ["clotures_caisse", "cloture_par"],
        ["compta_periodes", "cloture_par"],
        ["compta_ecritures", "cree_par"],
        ["compta_releves", "cree_par"],
        ["compta_releve_lignes", "rapproche_par"],
      ] as const) {
        await anonymiserActeur(table, colonne);
      }

      // Personnel lié, identité et documents personnels supprimés,
      // contrats et paies anonymisés pour la comptabilité légale.
      let personnelIds: string[] = [];
      if (memberIds.length > 0 && (await existe("personnel"))) {
        personnelIds = (
          await client.query(
            `SELECT id FROM personnel WHERE member_id = ANY($1::uuid[])`,
            [memberIds],
          )
        ).rows.map((r) => r.id);
      }
      if (personnelIds.length > 0) {
        for (const table of ["documents_personnel", "conges_personnel"]) {
          await executer(
            table,
            `DELETE FROM ${table} WHERE personnel_id = ANY($1::uuid[])`,
            [personnelIds],
          );
        }
        await executer(
          "contrats_personnel",
          `UPDATE contrats_personnel SET notes = NULL, created_by = NULL
            WHERE personnel_id = ANY($1::uuid[])`,
          [personnelIds],
        );
        await executer(
          "paies_personnel",
          `UPDATE paies_personnel SET bulletin_numero = NULL,
                  lignes = '{"avantages":[],"retenues":[]}'::jsonb,
                  valide_par = NULL, paye_par = NULL, created_by = NULL
            WHERE personnel_id = ANY($1::uuid[])`,
          [personnelIds],
        );
        await client.query(
          `UPDATE personnel SET member_id = NULL, nom = 'Personnel supprimé',
                  identifiant_declaration = NULL, notes = NULL,
                  actif = false, created_by = NULL, updated_at = now()
            WHERE id = ANY($1::uuid[])`,
          [personnelIds],
        );
      }
      await supprimerUtilisateur("acces_personnel");

      // Prières, notes personnelles, présences et parcours.
      for (const table of [
        "demandes_priere",
        "creneaux_priere",
        "attendances",
        "presences",
        "qr_presence_tentatives",
        "messages_fidele",
        "culte_rsvp",
        "activite_rsvp",
        "annonces_lectures",
        "rendez_vous",
        "parcours_nouveaux",
        "visites_pastorales",
        "accompagnements",
        "membre_statuts",
        "baptemes",
        "attestations",
        "certificats_formation",
        "certificats_registre",
        "inscriptions_ecole",
        "prets_livres",
        "mandats",
        "serviteurs",
        "enseignants_classes",
        "membre_departements",
        "membre_cellules",
        "membre_familles",
        "membre_tribus",
        "minor_flags",
        "device_tokens",
        "promesses",
        "beneficiaires",
        "visiteurs",
        "revocations_fonctions_tutelle",
        "transferts_membre",
      ]) {
        await supprimerMembre(
          table,
          table === "transferts_membre" ? "membre_id" : "member_id",
        );
      }
      // Notes de rencontres, via les accompagnements déjà supprimés
      // en cascade. Demandes centre accueil et visiteurs du culte,
      // retrouvés par identité dans les organisations concernées.
      if (churchIds.length > 0 && (noms.length > 0 || telephones.length > 0)) {
        await executer(
          "centre_accueil_demandes",
          `DELETE FROM centre_accueil_demandes
            WHERE church_id = ANY($1::uuid[])
              AND (nom = ANY($2::text[]) OR telephone = ANY($3::text[]))`,
          [churchIds, noms, telephones],
        );
        await executer(
          "visiteurs_culte",
          `DELETE FROM visiteurs_culte
            WHERE church_id = ANY($1::uuid[])
              AND (nom = ANY($2::text[]) OR telephone = ANY($3::text[]))`,
          [churchIds, noms, telephones],
        );
        await executer(
          "demandes_priere",
          `DELETE FROM demandes_priere
            WHERE church_id = ANY($1::uuid[])
              AND demandeur_nom = ANY($2::text[])`,
          [churchIds, noms],
        );
      }

      // Enfants, liens parent et pointages supprimés, contact parent
      // retiré des fiches Écodim. La fiche enfant de l'organisation
      // n'est pas effacée par la suppression du compte parent.
      for (const [table, colonne] of [
        ["liens_parent_enfant", "parent_member_id"],
        ["checkins_enfants", "parent_member_id"],
        ["autorisations_sorties", "parent_member_id"],
      ] as const) {
        await supprimerMembre(table, colonne);
      }
      if (churchIds.length > 0) {
        await executer(
          "enfants_ecodim",
          `UPDATE enfants_ecodim SET parent_nom = NULL, telephone = NULL
            WHERE church_id = ANY($1::uuid[])
              AND (parent_nom = ANY($2::text[])
                   OR telephone = ANY($3::text[]))`,
          [churchIds, noms, telephones],
        );
      }

      // Messages, médias et conversations.
      if (memberIds.length > 0) {
        await executer(
          "message_attachments",
          `DELETE FROM message_attachments WHERE message_id IN (
             SELECT id FROM messages WHERE sender_id = ANY($1::uuid[]))`,
          [memberIds],
        );
        await executer(
          "messages",
          `DELETE FROM messages WHERE sender_id = ANY($1::uuid[])`,
          [memberIds],
        );
        await executer(
          "conversation_participants",
          `DELETE FROM conversation_participants
            WHERE member_id = ANY($1::uuid[])`,
          [memberIds],
        );
        await executer(
          "blocks",
          `DELETE FROM blocks WHERE blocker_id = ANY($1::uuid[])
              OR blocked_id = ANY($1::uuid[])`,
          [memberIds],
        );
      }
      await executer(
        "messages_internes",
        `DELETE FROM messages_internes
          WHERE expediteur_id = $1 OR destinataire_id = $1`,
        [userId],
      );
      await supprimerUtilisateur("temoignages", "auteur_user_id");
      if (memberIds.length > 0) {
        await executer(
          "temoignages",
          `DELETE FROM temoignages WHERE auteur_member_id = ANY($1::uuid[])`,
          [memberIds],
        );
      }

      // Imports, fichiers personnels et données techniques.
      for (const table of [
        "imports_membres",
        "imports_generaux",
        "notifications",
        "actions_hors_ligne",
        "consultations_sensibles",
        "bienvenue_visites",
        "bienvenue_geofence_evenements",
        "bienvenue_qr_scans",
        "drive_connexions_personnelles",
        "drive_preferences_personnelles",
        "clients_paiement_utilisateur",
        "cartes_paiement_utilisateur",
        "jetons_configuration_paypal_cartes",
        "intentions_vault_paypal",
        "auth_2fa",
        "refresh_tokens",
        "auth_tokens",
        "member_link_requests",
        "acces_plateforme",
        "church_users",
      ]) {
        await supprimerUtilisateur(table);
      }
      if (courriels.length > 0) {
        // Demandes de réinitialisation, empreintes seulement, purge
        // par âge impossible sans courriel clair. Aucune identité
        // directe n'y subsiste.
      }
      if (courriels.length > 0 || telephones.length > 0) {
        await executer(
          "demandes_pare_feu_ministere",
          `UPDATE demandes_pare_feu_ministere
              SET admin_nom = 'Compte supprimé',
                  admin_email = 'supprime-' || id::text || '@example.invalid',
                  admin_telephone = NULL, mot_de_passe_hash = '',
                  signaux = '[]'::jsonb, preuves = '[]'::jsonb,
                  document_nom = NULL, document_contenu = NULL,
                  document_taille = NULL, motif_refus = NULL
            WHERE lower(admin_email) = ANY($1::text[])
               OR admin_telephone = ANY($2::text[])`,
          [courriels, telephones],
        );
      }
      await executer(
        "signatures",
        `UPDATE signatures SET signataire_user_id = NULL,
                signataire_nom = 'Signataire supprimé',
                signataire_fonction = '', image_png = ''::bytea
          WHERE signataire_user_id = $1`,
        [userId],
      );
      const identifiants = [userId, ...memberIds];
      await executer(
        "reports",
        `UPDATE reports SET reporter_id = gen_random_uuid(),
                description = NULL, evidence_snapshot = NULL,
                evidence_hash = NULL, resolution_notes = NULL
          WHERE reporter_id = ANY($1::uuid[])`,
        [identifiants],
      );
      await executer(
        "reports",
        `UPDATE reports SET target_id = gen_random_uuid(),
                description = NULL, evidence_snapshot = NULL,
                evidence_hash = NULL
          WHERE target_id = ANY($1::uuid[])`,
        [identifiants],
      );
      await executer(
        "moderation_actions",
        `UPDATE moderation_actions SET moderator_id = gen_random_uuid(),
                notes = ''
          WHERE moderator_id = $1`,
        [userId],
      );
      await executer(
        "appeals",
        `UPDATE appeals SET appellant_id = gen_random_uuid(), reason = NULL
          WHERE appellant_id = $1`,
        [userId],
      );

      // Responsabilités organisationnelles, lien retiré seulement.
      if (memberIds.length > 0) {
        for (const [table, colonne] of [
          ["familles", "chef_famille_id"],
          ["departements", "responsable_member_id"],
          ["cellules", "responsable_member_id"],
          ["tribus", "responsable_member_id"],
          ["activites_jeunesse", "responsable_member_id"],
          ["materiel", "responsable_member_id"],
        ] as const) {
          await executer(
            table,
            `UPDATE ${table} SET ${colonne} = NULL
              WHERE ${colonne} = ANY($1::uuid[])`,
            [memberIds],
          );
        }
      }
      // Acteur organisationnel, anonymisation des références restantes.
      for (const [table, colonne] of [
        ["events", "created_by"],
        ["announcements", "created_by"],
        ["attendances", "scanned_by"],
        ["presences", "pointe_par"],
        ["visiteurs_culte", "pointe_par"],
        ["centre_accueil_demandes", "assigne_a"],
        ["centre_accueil_demandes", "cree_par"],
        ["centre_accueil_demandes", "valide_par"],
        ["projection_tablette_sessions", "cree_par"],
        ["projection_tablette_sessions", "appaire_user"],
        ["projection_tablette_demandes", "envoyeur"],
        ["projection_tablette_journal", "user_id"],
        ["demandes_support_abonnement", "user_id"],
        ["enseignements_audio_demandes_espace", "demande_par"],
        ["enseignements_audio_demandes_espace", "repondu_par"],
        ["alertes_mere", "traitee_par"],
        ["centre_accueil_sessions_qr", "cree_par"],
        ["certificats_modeles", "created_by"],
        ["chants_projection", "created_by"],
        ["codes_promo_historique", "acteur_user_id"],
        ["codes_tutelle", "created_by"],
        ["declarations_personnel", "created_by"],
        ["demandes_pare_feu_ministere", "decide_par"],
        ["demandes_suppression_eglise", "demande_par"],
        ["demandes_suppression_eglise", "annulee_par"],
        ["demandes_suppression_eglise", "contestee_par"],
        ["demandes_suppression_eglise", "contestation_decidee_par"],
        ["demandes_transfert_annexe", "demande_par"],
        ["demandes_transfert_annexe", "decidee_par"],
        ["depots_rapport_historique", "auteur_id"],
        ["factures_abonnement", "donateur_user_id"],
        ["historique_pays_facturation", "auteur_user_id"],
        ["plans_abonnement", "updated_by"],
        ["predications", "publie_par"],
        ["rapports_culte_activite", "created_by"],
        ["rattachements", "decided_by"],
        ["recueils_projection", "created_by"],
        ["reglages_plateforme", "updated_by"],
        ["regles_pays_personnel", "created_by"],
        ["revocations_fonctions_tutelle", "user_id"],
        ["revocations_fonctions_tutelle", "contestee_par"],
        ["sessions_qr_presence", "ouverte_par"],
        ["versets_bible_importes", "created_by"],
        ["versions_bible_importees", "created_by"],
      ] as const) {
        await anonymiserActeur(table, colonne);
      }

      // Audit légal, événement et date gardés, identité et détails
      // personnels retirés. Les empreintes historiques restent.
      await executer(
        "audit_logs",
        `UPDATE audit_logs SET user_id = NULL,
                details = '{"anonymise":true}'::jsonb
          WHERE user_id = $1
             OR details::text LIKE '%' || $1::text || '%'`,
        [userId],
      );
      if (memberIds.length > 0) {
        for (const memberId of memberIds) {
          await executer(
            "audit_logs",
            `UPDATE audit_logs SET details = '{"anonymise":true}'::jsonb
              WHERE details::text LIKE '%' || $1::text || '%'`,
            [memberId],
          );
        }
      }

      if (memberIds.length > 0) {
        await client.query(
          `UPDATE members SET
             full_name = 'Membre supprimé',
             matricule = 'SUP-' || substr(id::text, 1, 8),
             phone = NULL, email = NULL, birth_date = NULL, sexe = NULL,
             department = NULL, fonction = NULL, poste = NULL,
             cell_group = NULL, photo_url = NULL,
             date_mariage = NULL, date_conversion = NULL,
             status = 'inactif', user_id = NULL, updated_at = now()
           WHERE id = ANY($1::uuid[])`,
          [memberIds],
        );
        await client.query(
          `UPDATE members SET whatsapp_consentement = false,
                  sms_repli_consentement = false,
                  evenements_vie_masques = '{}',
                  activites_ne_pas_rappeler = false
            WHERE id = ANY($1::uuid[])`,
          [memberIds],
        );
      }
      await client.query(
        `UPDATE users SET
           full_name = 'Compte supprimé', email = NULL, phone = NULL,
           password_hash = NULL, totp_secret = NULL, member_id = NULL,
           failed_logins = 0, locked_until = NULL,
           token_version = token_version + 1, updated_at = now()
         WHERE id = $1`,
        [userId],
      );
      await auditLog(client, {
        churchId: req.session.churchId,
        userId: null,
        action: "compte.supprime",
        details: { anonymise: true },
      });
      await client.query("COMMIT");

      // Photo locale, suppression après commit seulement.
      const dossierPhotos = join(
        dirname(fileURLToPath(import.meta.url)),
        "..",
        "uploads",
        "photos-membres",
      );
      try {
        const fichiers = await readdir(dossierPhotos);
        const prefixes = memberIds.map((id) => `${id}-`);
        const nomsPhotos = new Set(photos.map((p) => basename(p)));
        await Promise.all(
          fichiers
            .filter(
              (f) =>
                nomsPhotos.has(f) || prefixes.some((p) => f.startsWith(p)),
            )
            .map((f) => unlink(join(dossierPhotos, f)).catch(() => undefined)),
        );
      } catch {
        // Aucun dossier local, rien à supprimer.
      }

      // Sauvegardes locales, nouvelle copie propre d'abord, anciennes
      // copies contenant la personne supprimées ensuite. Copies
      // externes Drive ou exportées, hors contrôle serveur.
      for (const churchId of churchIds) {
        try {
          const propre = await creerSauvegarde(db, churchId, null);
          await db.query(
            `DELETE FROM sauvegardes WHERE church_id = $1 AND id <> $2`,
            [churchId, propre.id],
          );
        } catch {
          // Compte déjà supprimé, ancienne sauvegarde à purger par
          // l'organisation si la copie propre échoue.
        }
      }

      return reply.send({
        supprime: true,
        message:
          "Votre compte est supprimé. Vos données personnelles sont " +
          "effacées, comptabilité et audit restent anonymisés.",
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });
}
