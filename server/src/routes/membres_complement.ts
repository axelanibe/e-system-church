import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import {
  READ_ALL,
  WRITE_STD,
  existsInChurch,
  invalidInput,
  memberInChurch,
  registerCrud,
} from "../crud.js";
import { dbError, requireAuth, requireRole } from "../middleware.js";
import { statutsRichesAutorises } from "./us_restantes.js";

/**
 * Module 1 — Membres (compléter) : familles, historique des statuts,
 * baptêmes, liens parent-enfant, départements, cellules, affectations.
 * Les statuts riches (sympathisant, en formation, suspendu, parti, ancien)
 * vivent dans membre_statuts ; members.status garde l'enum d'origine.
 */

const uuid = z.string().uuid();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;

/** Nouveau statut riche -> statut simple de members. */
function toMemberStatus(statut: string): "actif" | "nouveau_converti" | "inactif" {
  if (statut === "nouveau_converti") return "nouveau_converti";
  if (statut === "suspendu" || statut === "parti" || statut === "ancien") return "inactif";
  return "actif";
}

export function registerMembresComplementRoutes(app: FastifyInstance, db: Pool) {
  app.get(
    "/moi/cellule",
    {
      preHandler: [
        requireAuth(db),
        requireRole("membre", "admin_eglise", "tresorier", "responsable_culte"),
      ],
    },
    async (req, reply) => {
      try {
        const { rows: comptes } = await db.query<{
          member_id: string | null;
          cell_group: string | null;
        }>(
          `SELECT u.member_id, m.cell_group
             FROM users u
             LEFT JOIN members m
               ON m.id = u.member_id AND m.church_id = $2
            WHERE u.id = $1`,
          [req.session.userId, req.session.churchId],
        );
        const compte = comptes[0];
        if (!compte?.member_id) {
          return reply.send({ cellule: null, responsable_nom: null, membres: 0, membres_liste: [], cell_group: null });
        }
        const { rows } = await db.query(
          `SELECT c.id, c.church_id, c.nom, c.quartier,
                  c.responsable_member_id, c.jour_reunion,
                  c.heure_reunion, c.created_at,
                  r.full_name AS responsable_nom,
                  (SELECT count(*)::int FROM membre_cellules mc
                    WHERE mc.cellule_id = c.id AND mc.church_id = c.church_id) AS membres
             FROM membre_cellules mc
             JOIN cellules c
               ON c.id = mc.cellule_id AND c.church_id = mc.church_id
             LEFT JOIN members r
               ON r.id = c.responsable_member_id AND r.church_id = c.church_id
            WHERE mc.member_id = $1 AND mc.church_id = $2
            ORDER BY c.nom
            LIMIT 1`,
          [compte.member_id, req.session.churchId],
        );
        let cellule = rows[0] ?? null;
        if (!cellule && compte.cell_group?.trim()) {
          const { rows: parNom } = await db.query(
            `SELECT c.id, c.church_id, c.nom, c.quartier,
                    c.responsable_member_id, c.jour_reunion,
                    c.heure_reunion, c.created_at,
                    r.full_name AS responsable_nom,
                    (SELECT count(*)::int FROM membre_cellules mc
                      WHERE mc.cellule_id = c.id AND mc.church_id = c.church_id) AS membres
               FROM cellules c
               LEFT JOIN members r
                 ON r.id = c.responsable_member_id AND r.church_id = c.church_id
              WHERE c.church_id = $1
                AND (lower(c.nom) = lower($2) OR lower(coalesce(c.quartier, '')) = lower($2))
              ORDER BY c.nom
              LIMIT 1`,
            [req.session.churchId, compte.cell_group.trim()],
          );
          cellule = parNom[0] ?? null;
        }
        if (!cellule) {
          return reply.send({
            cellule: null,
            responsable_nom: null,
            membres: 0,
            membres_liste: [],
            cell_group: compte.cell_group,
          });
        }
        // Membres réels de SA cellule, dans SON église seulement
        // (maquette §5.4) : affectations membre_cellules, plus les
        // fiches dont cell_group nomme cette cellule (même source
        // que le repli par nom ci-dessus). Nom, fonction et photo
        // seulement : ni téléphone, ni courriel, ni naissance.
        const { rows: membresListe } = await db.query(
          `SELECT m.id, m.full_name, m.fonction, m.photo_url,
                  (m.id = $3) AS est_moi,
                  (m.id = $4) AS est_responsable
             FROM members m
            WHERE m.church_id = $2
              AND (
                EXISTS (SELECT 1 FROM membre_cellules mc
                         WHERE mc.member_id = m.id
                           AND mc.cellule_id = $1
                           AND mc.church_id = $2)
                OR (trim(coalesce(m.cell_group, '')) <> ''
                    AND lower(trim(m.cell_group)) IN (lower($5), lower($6)))
              )
            ORDER BY (m.id = $4) DESC, m.full_name`,
          [
            cellule.id,
            req.session.churchId,
            compte.member_id,
            cellule.responsable_member_id,
            cellule.nom,
            cellule.quartier?.trim() ? cellule.quartier : cellule.nom,
          ],
        );
        const { responsable_nom, membres: _compteur, ...cellulePublique } = cellule;
        return reply.send({
          cellule: cellulePublique,
          responsable_nom: responsable_nom ?? null,
          membres: membresListe.length,
          membres_liste: membresListe,
          cell_group: compte.cell_group,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  registerCrud(app, db, {
    base: "/familles",
    table: "familles",
    columns: ["nom", "chef_famille_id", "adresse", "telephone"],
    createSchema: z.object({
      nom: z.string().min(2).max(200),
      chef_famille_id: uuid.optional(),
      adresse: z.string().max(300).optional(),
      telephone: z.string().min(8).max(30).optional(),
    }),
    updateSchema: z.object({
      nom: z.string().min(2).max(200).optional(),
      chef_famille_id: uuid.nullable().optional(),
      adresse: z.string().max(300).nullable().optional(),
      telephone: z.string().min(8).max(30).nullable().optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "famille", auditAvantApres: true,
    searchColumn: "nom",
    validate: async (db2, churchId, data) => {
      if (data.chef_famille_id && !(await memberInChurch(db2, churchId, data.chef_famille_id as string))) {
        return "Le chef de famille n'appartient pas à votre église.";
      }
      return null;
    },
    validateUpdate: async (db2, churchId, _id, data) => {
      if (data.chef_famille_id && !(await memberInChurch(db2, churchId, data.chef_famille_id as string))) {
        return "Le chef de famille n'appartient pas à votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/membre-statuts",
    table: "membre_statuts",
    columns: ["member_id", "statut", "ancien_statut", "motif"],
    createSchema: z.object({
      member_id: uuid,
      statut: z.enum(["membre", "sympathisant", "nouveau_converti", "en_formation", "suspendu", "parti", "ancien"]),
      ancien_statut: z.string().max(50).optional(),
      motif: z.string().max(500).optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "membre_statut",
    filters: { member_id: "member_id" },
    orderBy: "created_at DESC",
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) {
        return "Ce membre n'appartient pas à votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/baptemes",
    table: "baptemes",
    columns: ["member_id", "date_bapteme", "lieu", "pasteur", "certificat_numero"],
    createSchema: z.object({
      member_id: uuid,
      date_bapteme: z.string().regex(dateRe, "Date au format AAAA-MM-JJ."),
      lieu: z.string().max(200).optional(),
      pasteur: z.string().max(200).optional(),
      certificat_numero: z.string().max(100).optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "bapteme",
    filters: { member_id: "member_id" },
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) {
        return "Ce membre n'appartient pas à votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/liens-parent-enfant",
    table: "liens_parent_enfant",
    columns: ["parent_member_id", "enfant_member_id", "lien", "statut"],
    createSchema: z.object({
      parent_member_id: uuid,
      enfant_member_id: uuid,
      lien: z.enum(["pere", "mere", "tuteur", "autre"]),
      statut: z.enum(["en_attente", "valide", "refuse"]).default("en_attente"),
    }),
    readRoles: WRITE_STD, // tranche sécurité 1 : liens parent-enfant, personnel seulement
    writeRoles: WRITE_STD,
    audit: "lien_parent_enfant",
    filters: { enfant_member_id: "enfant_member_id", parent_member_id: "parent_member_id", statut: "statut" },
    validate: async (db2, churchId, data) => {
      const parentOk = await memberInChurch(db2, churchId, data.parent_member_id as string);
      const enfantOk = await memberInChurch(db2, churchId, data.enfant_member_id as string);
      if (!parentOk || !enfantOk) return "Parent ou enfant hors de votre église.";
      if (data.parent_member_id === data.enfant_member_id) return "Un membre ne peut pas être son propre parent.";
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/departements",
    table: "departements",
    columns: ["nom", "description", "responsable_member_id", "archive"],
    createSchema: z.object({
      nom: z.string().min(2).max(120),
      description: z.string().max(500).optional(),
      responsable_member_id: uuid.optional(),
    }),
    updateSchema: z.object({
      nom: z.string().min(2).max(120).optional(),
      description: z.string().max(500).nullable().optional(),
      responsable_member_id: uuid.nullable().optional(),
      archive: z.boolean().optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "departement", auditAvantApres: true,
    searchColumn: "nom",
    filters: { archive: "archive" },
    validate: async (db2, churchId, data) => {
      if (data.responsable_member_id && !(await memberInChurch(db2, churchId, data.responsable_member_id as string))) {
        return "Le responsable n'appartient pas à votre église.";
      }
      return null;
    },
    validateUpdate: async (db2, churchId, _id, data) => {
      if (data.responsable_member_id && !(await memberInChurch(db2, churchId, data.responsable_member_id as string))) {
        return "Le responsable n'appartient pas à votre église.";
      }
      return null;
    },
    // Un département encore affecté à des membres ou à des serviteurs ne
    // se supprime pas : les données liées ne sont jamais effacées avec lui.
    beforeDelete: async (db2, churchId, id) => {
      const affecte = await db2.query(
        `SELECT 1 FROM membre_departements WHERE departement_id = $1 AND church_id = $2 LIMIT 1`,
        [id, churchId],
      );
      if ((affecte.rowCount ?? 0) > 0) {
        return "Ce département est encore affecté à des membres : retirez-les d'abord.";
      }
      const servi = await db2.query(
        `SELECT 1 FROM serviteurs WHERE departement_id = $1 AND church_id = $2 LIMIT 1`,
        [id, churchId],
      );
      if ((servi.rowCount ?? 0) > 0) {
        return "Ce département a encore des serviteurs : retirez-les d'abord.";
      }
      return null;
    },
  });

  // Fonctions de l'église (catalogue par église, amorcé à la création avec
  // les 11 choix de CONNEXION PROPHÉTIQUE ; le membre choisit sa fonction
  // dans ce catalogue, « Aucun » veut dire sans fonction précise).
  registerCrud(app, db, {
    base: "/fonctions",
    table: "fonctions",
    columns: ["nom"],
    createSchema: z.object({
      nom: z.string().min(2).max(120),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "fonction",
    searchColumn: "nom",
    orderBy: "nom ASC",
    // Une fonction encore portée par des membres ne se supprime pas.
    beforeDelete: async (db2, churchId, id) => {
      const { rows } = await db2.query(
        `SELECT nom FROM fonctions WHERE id = $1 AND church_id = $2`,
        [id, churchId],
      );
      if (rows.length === 0) return null;
      const porte = await db2.query(
        `SELECT 1 FROM members WHERE church_id = $1 AND fonction = $2 LIMIT 1`,
        [churchId, rows[0].nom as string],
      );
      if ((porte.rowCount ?? 0) > 0) {
        return "Cette fonction est encore portée par des membres : changez-la d'abord.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/cellules",
    table: "cellules",
    columns: ["nom", "quartier", "responsable_member_id", "jour_reunion", "heure_reunion"],
    createSchema: z.object({
      nom: z.string().min(2).max(120),
      quartier: z.string().max(120).optional(),
      responsable_member_id: uuid.optional(),
      jour_reunion: z.string().max(30).optional(),
      heure_reunion: z.string().max(10).optional(),
    }),
    updateSchema: z.object({
      nom: z.string().min(2).max(120).optional(),
      quartier: z.string().max(120).nullable().optional(),
      responsable_member_id: uuid.nullable().optional(),
      jour_reunion: z.string().max(30).nullable().optional(),
      heure_reunion: z.string().max(10).nullable().optional(),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "cellule", auditAvantApres: true,
    searchColumn: "nom",
    validate: async (db2, churchId, data) => {
      if (data.responsable_member_id && !(await memberInChurch(db2, churchId, data.responsable_member_id as string))) {
        return "Le responsable n'appartient pas à votre église.";
      }
      return null;
    },
    validateUpdate: async (db2, churchId, _id, data) => {
      if (data.responsable_member_id && !(await memberInChurch(db2, churchId, data.responsable_member_id as string))) {
        return "Le responsable n'appartient pas à votre église.";
      }
      return null;
    },
  });

  // Postes de l'église (catalogue par église, amorcé à la création avec
  // les 5 postes d'exemple du document d'architecture, §4). Fonction,
  // département et poste sont trois notions séparées, stockées séparément.
  registerCrud(app, db, {
    base: "/postes",
    table: "postes",
    columns: ["nom"],
    createSchema: z.object({
      nom: z.string().min(2).max(120),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "poste",
    searchColumn: "nom",
    orderBy: "nom ASC",
    // Un poste encore occupé par des membres ne se supprime pas.
    beforeDelete: async (db2, churchId, id) => {
      const { rows } = await db2.query(
        `SELECT nom FROM postes WHERE id = $1 AND church_id = $2`,
        [id, churchId],
      );
      if (rows.length === 0) return null;
      const occupe = await db2.query(
        `SELECT 1 FROM members WHERE church_id = $1 AND poste = $2 LIMIT 1`,
        [churchId, rows[0].nom as string],
      );
      if ((occupe.rowCount ?? 0) > 0) {
        return "Ce poste est encore occupé par des membres : changez-le d'abord.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/membre-departements",
    table: "membre_departements",
    // Une affectation : personne, département, rôle, période de validité
    // et statut. Une affectation terminée est archivée, pas effacée :
    // on la termine (PATCH statut « terminee ») au lieu de la supprimer.
    columns: ["member_id", "departement_id", "role", "date_debut", "date_fin", "statut"],
    createSchema: z.object({
      member_id: uuid,
      departement_id: uuid,
      role: z.string().min(2).max(80).default("membre"),
      date_debut: z.string().regex(dateRe, "Date au format AAAA-MM-JJ.").optional(),
      date_fin: z.string().regex(dateRe, "Date au format AAAA-MM-JJ.").optional(),
      statut: z.enum(["active", "terminee"]).default("active"),
    }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "membre_departement",
    filters: { member_id: "member_id", departement_id: "departement_id" },
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) {
        return "Ce membre n'appartient pas à votre église.";
      }
      if (!(await existsInChurch(db2, "departements", churchId, data.departement_id as string))) {
        return "Département introuvable dans votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/membre-cellules",
    table: "membre_cellules",
    columns: ["member_id", "cellule_id"],
    createSchema: z.object({ member_id: uuid, cellule_id: uuid }),
    readRoles: READ_ALL,
    writeRoles: WRITE_STD,
    audit: "membre_cellule",
    filters: { member_id: "member_id", cellule_id: "cellule_id" },
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) {
        return "Ce membre n'appartient pas à votre église.";
      }
      if (!(await existsInChurch(db2, "cellules", churchId, data.cellule_id as string))) {
        return "Cellule introuvable dans votre église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/tribus", table: "tribus",
    columns: ["nom", "responsable_member_id"],
    createSchema: z.object({ nom: z.string().min(2).max(120), responsable_member_id: uuid.optional() }),
    readRoles: READ_ALL, writeRoles: WRITE_STD, audit: "tribu", auditAvantApres: true, searchColumn: "nom",
    validate: async (db2, churchId, data) => {
      if (data.responsable_member_id && !(await memberInChurch(db2, churchId, data.responsable_member_id as string))) {
        return "Le responsable n'appartient pas à votre église.";
      }
      return null;
    },
  });
  registerCrud(app, db, {
    base: "/membre-familles", table: "membre_familles",
    columns: ["member_id", "famille_id"],
    createSchema: z.object({ member_id: uuid, famille_id: uuid }),
    readRoles: READ_ALL, writeRoles: WRITE_STD, audit: "membre_famille",
    filters: { member_id: "member_id", famille_id: "famille_id" },
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) return "Ce membre n'appartient pas à votre église.";
      if (!(await existsInChurch(db2, "familles", churchId, data.famille_id as string))) return "Famille introuvable dans votre église.";
      return null;
    },
  });
  registerCrud(app, db, {
    base: "/membre-tribus", table: "membre_tribus",
    columns: ["member_id", "tribu_id"],
    createSchema: z.object({ member_id: uuid, tribu_id: uuid }),
    readRoles: READ_ALL, writeRoles: WRITE_STD, audit: "membre_tribu",
    filters: { member_id: "member_id", tribu_id: "tribu_id" },
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) return "Ce membre n'appartient pas à votre église.";
      if (!(await existsInChurch(db2, "tribus", churchId, data.tribu_id as string))) return "Tribu introuvable dans votre église.";
      return null;
    },
  });

  // -- Changement de statut d'un membre (écrit l'historique + met à jour
  //    members.status avec le statut simple correspondant). -----------------
  const statutSchema = z.object({
    // T12 (US13) : statut libre, validé contre les statuts configurés
    // de l'église (défauts + libellés ajoutés, défauts archivés exclus).
    statut: z.string().min(2).max(120),
    motif: z.string().max(500).optional(),
  });
  app.post(
    "/membres/:id/statut",
    { preHandler: [requireAuth(db), requireRole(...WRITE_STD)] },
    async (req, reply) => {
      const parsed = statutSchema.safeParse(req.body);
      if (!parsed.success) {
        invalidInput(reply, parsed.error);
        return;
      }
      const memberId = (req.params as { id: string }).id;
      try {
        const { rows: memberRows } = await db.query(
          `SELECT id, status FROM members WHERE id = $1 AND church_id = $2`,
          [memberId, req.session.churchId],
        );
        if (memberRows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Membre introuvable." });
        }
        const ancien = memberRows[0].status as string;
        const autorises = await statutsRichesAutorises(db, req.session.churchId);
        if (!autorises.includes(parsed.data.statut)) {
          return reply.code(400).send({ error: "invalid_input", message: "Statut non configuré pour cette église." });
        }
        const simple = toMemberStatus(parsed.data.statut);
        await db.query(
          `INSERT INTO membre_statuts (church_id, member_id, statut, ancien_statut, motif, change_par)
           VALUES ($1, $2, $3, $4, $5, $6)`,
          [req.session.churchId, memberId, parsed.data.statut, ancien, parsed.data.motif ?? null, req.session.userId],
        );
        await db.query(
          `UPDATE members SET status = $3, updated_at = now() WHERE id = $1 AND church_id = $2`,
          [memberId, req.session.churchId, simple],
        );
        await auditLog(db, {
          churchId: req.session.churchId,
          userId: req.session.userId,
          action: "membre.statut_change",
          details: { membre_id: memberId, statut: parsed.data.statut },
        });
        return reply.send({ membre_id: memberId, statut: parsed.data.statut, statut_simple: simple });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );

  // -- Fiche membre enrichie : membre + historique, baptême, départements,
  //    cellules, liens parent-enfant. ----------------------------------------
  app.get(
    "/membres/:id/complet",
    { preHandler: [requireAuth(db), requireRole(...READ_ALL)] },
    async (req, reply) => {
      const memberId = (req.params as { id: string }).id;
      try {
        const { rows: memberRows } = await db.query(
          `SELECT * FROM members WHERE id = $1 AND church_id = $2`,
          [memberId, req.session.churchId],
        );
        if (memberRows.length === 0) {
          return reply.code(404).send({ error: "not_found", message: "Membre introuvable." });
        }
        const churchId = req.session.churchId;
        const [statuts, bapteme, departs, cellules, liensParents, liensEnfants] = await Promise.all([
          db.query(`SELECT * FROM membre_statuts WHERE member_id = $1 AND church_id = $2 ORDER BY created_at DESC`, [memberId, churchId]),
          db.query(`SELECT * FROM baptemes WHERE member_id = $1 AND church_id = $2`, [memberId, churchId]),
          db.query(
            `SELECT d.* FROM membre_departements md JOIN departements d ON d.id = md.departement_id
              WHERE md.member_id = $1 AND md.church_id = $2`,
            [memberId, churchId],
          ),
          db.query(
            `SELECT c.* FROM membre_cellules mc JOIN cellules c ON c.id = mc.cellule_id
              WHERE mc.member_id = $1 AND mc.church_id = $2`,
            [memberId, churchId],
          ),
          db.query(
            `SELECT l.*, m.full_name AS enfant_nom, m.matricule AS enfant_matricule
               FROM liens_parent_enfant l JOIN members m ON m.id = l.enfant_member_id
              WHERE l.parent_member_id = $1 AND l.church_id = $2`,
            [memberId, churchId],
          ),
          db.query(
            `SELECT l.*, m.full_name AS parent_nom, m.matricule AS parent_matricule
               FROM liens_parent_enfant l JOIN members m ON m.id = l.parent_member_id
              WHERE l.enfant_member_id = $1 AND l.church_id = $2`,
            [memberId, churchId],
          ),
        ]);
        return reply.send({
          membre: memberRows[0],
          historique_statuts: statuts.rows,
          bapteme: bapteme.rows[0] ?? null,
          departements: departs.rows,
          cellules: cellules.rows,
          enfants: liensParents.rows,
          parents: liensEnfants.rows,
        });
      } catch (e) {
        return dbError(reply, e);
      }
    },
  );
}
