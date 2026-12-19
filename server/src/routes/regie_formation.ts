import type { FastifyInstance } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";
import {
  WRITE_STD,
  existsInChurch,
  memberInChurch,
  registerCrud,
} from "../crud.js";

/**
 * Régie, formation, communication ciblée, logiciel bureau 18.
 * Routes manquantes seulement, migration 096.
 * Prédication préparation, louange setlist et répétitions,
 * campagnes ciblées avec consentement, certificats formation.
 * Périmètre église strict par registerCrud, audit automatique
 * qui a fait quoi, lecture admin et responsable de culte.
 * Aucun envoi réel ici, campagne programmée seulement,
 * envoi par les canaux existants notifications et messagerie.
 */

const uuid = z.string().uuid();
const dateRe = /^\d{4}-\d{2}-\d{2}$/;
const LECTURE = ["admin_eglise", "responsable_culte"];

export function registerRegieFormationRoutes(app: FastifyInstance, db: Pool) {
  registerCrud(app, db, {
    base: "/preparations-predication",
    table: "preparations_predication",
    columns: [
      "culte_id",
      "titre",
      "reference_biblique",
      "versets",
      "notes",
      "date_culte",
      "statut",
    ],
    createSchema: z.object({
      culte_id: uuid.nullable().optional(),
      titre: z.string().min(1).max(300),
      reference_biblique: z.string().max(200).optional(),
      versets: z.string().max(20000).optional(),
      notes: z.string().max(20000).optional(),
      date_culte: z.string().regex(dateRe, "Date au format AAAA-MM-JJ.").optional(),
      statut: z
        .enum(["brouillon", "pret", "projete", "archive"])
        .default("brouillon"),
    }),
    readRoles: LECTURE,
    writeRoles: WRITE_STD,
    audit: "preparation_predication",
    filters: { statut: "statut" },
    searchColumn: "titre",
    validate: async (db2, churchId, data) => {
      if (data.culte_id && !(await existsInChurch(db2, "cultes", churchId, data.culte_id as string))) {
        return "Culte introuvable dans cette église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/programmes-louange",
    table: "programmes_louange",
    columns: [
      "culte_id",
      "titre",
      "date_service",
      "repetition_le",
      "chants",
      "statut",
    ],
    createSchema: z.object({
      culte_id: uuid.nullable().optional(),
      titre: z.string().min(1).max(300),
      date_service: z.string().regex(dateRe, "Date au format AAAA-MM-JJ.").optional(),
      repetition_le: z.string().datetime({ offset: true }).optional(),
      chants: z.string().max(20000).optional(),
      statut: z
        .enum(["brouillon", "repetition", "pret", "projete", "archive"])
        .default("brouillon"),
    }),
    readRoles: LECTURE,
    writeRoles: WRITE_STD,
    audit: "programme_louange",
    filters: { statut: "statut" },
    searchColumn: "titre",
    validate: async (db2, churchId, data) => {
      if (data.culte_id && !(await existsInChurch(db2, "cultes", churchId, data.culte_id as string))) {
        return "Culte introuvable dans cette église.";
      }
      return null;
    },
  });

  registerCrud(app, db, {
    base: "/campagnes-communication",
    table: "campagnes_communication",
    columns: [
      "titre",
      "message",
      "cible",
      "cible_detail",
      "canal",
      "consentement_requis",
      "programmee_le",
      "statut",
      "destinataires",
      "lectures",
    ],
    createSchema: z.object({
      titre: z.string().min(1).max(300),
      message: z.string().min(1).max(5000),
      cible: z
        .enum(["tous", "membres", "visiteurs", "cellule", "departement", "annexes"])
        .default("tous"),
      cible_detail: z.string().max(300).optional(),
      canal: z
        .enum(["application", "courriel", "sms", "whatsapp"])
        .default("application"),
      consentement_requis: z.boolean().default(true),
      programmee_le: z.string().datetime({ offset: true }).optional(),
      statut: z
        .enum(["brouillon", "programme", "envoyee", "annulee"])
        .default("brouillon"),
      destinataires: z.number().int().min(0).default(0),
      lectures: z.number().int().min(0).default(0),
    }),
    readRoles: ["admin_eglise", "responsable_culte", "tresorier"],
    writeRoles: WRITE_STD,
    audit: "campagne_communication",
    filters: { statut: "statut", canal: "canal", cible: "cible" },
    searchColumn: "titre",
  });

  registerCrud(app, db, {
    base: "/certificats-formation",
    table: "certificats_formation",
    columns: [
      "cours_id",
      "member_id",
      "titre",
      "reference",
      "date_emission",
      "statut",
    ],
    createSchema: z.object({
      cours_id: uuid.nullable().optional(),
      member_id: uuid,
      titre: z.string().min(1).max(300),
      reference: z.string().max(100).optional(),
      date_emission: z.string().regex(dateRe, "Date au format AAAA-MM-JJ.").optional(),
      statut: z.enum(["emis", "archive", "revoque"]).default("emis"),
    }),
    readRoles: LECTURE,
    writeRoles: WRITE_STD,
    audit: "certificat_formation",
    filters: { statut: "statut", member_id: "member_id" },
    searchColumn: "titre",
    validate: async (db2, churchId, data) => {
      if (!(await memberInChurch(db2, churchId, data.member_id as string))) {
        return "Membre introuvable dans cette église.";
      }
      if (data.cours_id && !(await existsInChurch(db2, "cours_ecole", churchId, data.cours_id as string))) {
        return "Cours introuvable dans cette église.";
      }
      return null;
    },
  });
}
