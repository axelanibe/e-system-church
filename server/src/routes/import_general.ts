import { randomBytes } from "node:crypto";
import type { FastifyInstance } from "fastify";
import type { Pool, PoolClient } from "pg";
import { z } from "zod";
import { auditLog } from "../auth.js";
import { dbError, refuserSiTutelle, requireAuth, requireRole } from "../middleware.js";
import { gardeFouBloque, incrementerUsageJour } from "../garde_fous.js";
import {
  envoyerCourrielsQuota,
  lireQuotaAbonnement,
  messageQuotaMere,
  quotaJson,
  quotaPlein,
  reponseQuotaActeur,
  verifierQuotaAvantAjout,
} from "../quota_abonnement.js";
import { verifierEgliseRacine } from "../tutelle.js";

/**
 * Import général — groupes, finances, reçus, cultes, annexes.
 * L'import membres garde ses routes existantes (/import/*), sans
 * régression. Même principe partout : modèle CSV (XLSX construit par
 * le client), correspondance des colonnes, aperçu sans aucune écriture
 * (erreurs, doublons, totaux), confirmation en transaction, rapport
 * créé/ignoré/erreur, historique, annulation du lot limitée aux lignes
 * créées par ce lot (import_lignes_creees).
 * Isolation : tout est filtré par l'église de la session.
 * Aucun compte utilisateur n'est créé, jamais.
 * Annexes : créées en_attente sous l'église de la session, la mère
 * valide ou refuse ensuite (routes /annexes/en-attente).
 * Reçus : fichier PDF ou image lu côté client, champs relus champ par
 * champ, empreinte SHA-256 anti-doublon, rattacher / créer / ignorer.
 */

const ADMIN = ["admin_eglise"] as const;
const MAX_LIGNES = 2000;
const MAX_APERCU = 100;

type TypeImport = "groupes" | "finances" | "cultes" | "annexes";

interface ChampDef {
  champ: string;
  libelle: string;
  obligatoire?: boolean;
  entetes: string[];
  exemple: string;
}

const DEFINITIONS: Record<TypeImport, { titre: string; champs: ChampDef[] }> = {
  groupes: {
    titre: "Groupes",
    champs: [
      { champ: "type_groupe", libelle: "Type (departement, famille, cellule, tribu)", obligatoire: true, entetes: ["type_groupe", "type", "categorie"], exemple: "departement" },
      { champ: "nom", libelle: "Nom", obligatoire: true, entetes: ["nom", "name", "libelle"], exemple: "Louange" },
      { champ: "description", libelle: "Description", entetes: ["description"], exemple: "Équipe de louange" },
      { champ: "responsable", libelle: "Responsable (nom du membre)", entetes: ["responsable", "chef", "leader"], exemple: "" },
      { champ: "quartier", libelle: "Quartier", entetes: ["quartier", "zone"], exemple: "" },
      { champ: "jour_reunion", libelle: "Jour de réunion", entetes: ["jour_reunion", "jour"], exemple: "" },
      { champ: "heure_reunion", libelle: "Heure de réunion", entetes: ["heure_reunion", "heure"], exemple: "" },
      { champ: "adresse", libelle: "Adresse", entetes: ["adresse", "address"], exemple: "" },
      { champ: "telephone", libelle: "Téléphone", entetes: ["telephone", "tel", "phone"], exemple: "" },
      { champ: "membres", libelle: "Membres (noms séparés par |)", entetes: ["membres", "members"], exemple: "" },
    ],
  },
  finances: {
    titre: "Finances",
    champs: [
      { champ: "sens", libelle: "Sens (recette, depense, solde_ouverture)", obligatoire: true, entetes: ["sens", "type"], exemple: "recette" },
      { champ: "date", libelle: "Date (AAAA-MM-JJ)", obligatoire: true, entetes: ["date", "date_operation"], exemple: "2026-01-05" },
      { champ: "montant", libelle: "Montant FCFA", obligatoire: true, entetes: ["montant", "montant_fcfa", "amount"], exemple: "25000" },
      { champ: "categorie", libelle: "Catégorie (dime, offrande, don, cotisation…)", entetes: ["categorie", "category", "poste"], exemple: "offrande" },
      { champ: "membre", libelle: "Membre (nom)", entetes: ["membre", "member", "donateur", "beneficiaire"], exemple: "" },
      { champ: "mode_paiement", libelle: "Mode (especes, wave, orange_money, mtn_momo, virement, cheque)", entetes: ["mode_paiement", "mode", "canal"], exemple: "especes" },
      { champ: "reference", libelle: "Référence", entetes: ["reference", "ref", "numero"], exemple: "" },
      { champ: "motif", libelle: "Motif / note", entetes: ["motif", "note", "libelle", "description"], exemple: "Culte du dimanche" },
    ],
  },
  cultes: {
    titre: "Cultes et présences",
    champs: [
      { champ: "titre", libelle: "Titre", obligatoire: true, entetes: ["titre", "title", "nom"], exemple: "Culte du dimanche" },
      { champ: "date", libelle: "Date (AAAA-MM-JJ)", obligatoire: true, entetes: ["date"], exemple: "2026-01-04" },
      { champ: "heure_debut", libelle: "Heure début (HH:MM)", entetes: ["heure_debut", "heure", "debut"], exemple: "09:00" },
      { champ: "heure_fin", libelle: "Heure fin (HH:MM)", entetes: ["heure_fin", "fin"], exemple: "11:30" },
      { champ: "lieu", libelle: "Lieu", entetes: ["lieu", "location"], exemple: "Temple principal" },
      { champ: "orateur", libelle: "Orateur", entetes: ["orateur", "predication", "speaker"], exemple: "" },
      { champ: "theme", libelle: "Thème", entetes: ["theme"], exemple: "" },
      { champ: "presents", libelle: "Présents (noms séparés par |)", entetes: ["presents", "presences", "membres"], exemple: "" },
    ],
  },
  annexes: {
    titre: "Annexes",
    champs: [
      { champ: "nom", libelle: "Nom du temple annexe", obligatoire: true, entetes: ["nom", "name", "temple"], exemple: "Temple annexe Exemple" },
      { champ: "ville", libelle: "Ville", entetes: ["ville", "city"], exemple: "Abidjan" },
      { champ: "pays", libelle: "Pays", entetes: ["pays", "country"], exemple: "Côte d’Ivoire" },
      { champ: "adresse", libelle: "Adresse", entetes: ["adresse", "address"], exemple: "" },
      { champ: "telephone", libelle: "Téléphone", entetes: ["telephone", "tel", "phone"], exemple: "" },
      { champ: "email", libelle: "E-mail", entetes: ["email", "courriel"], exemple: "" },
      { champ: "responsable", libelle: "Responsable (nom, sans compte créé)", entetes: ["responsable", "pasteur"], exemple: "" },
    ],
  },
};

function normaliser(v: string): string {
  return v.normalize("NFD").replace(/[̀-ͯ]/g, "").trim().replace(/\s+/g, " ").toLowerCase();
}
function normaliserEntete(h: string): string {
  return normaliser(h).replace(/[\s-]+/g, "_");
}
function dateValide(v: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const d = new Date(`${v}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === v;
}
function montantValide(v: string): number | null {
  const n = Number(v.replace(/[\s ]/g, "").replace(",", "."));
  return Number.isInteger(n) && n > 0 ? n : null;
}

/** Parseur CSV : guillemets, séparateur ; ou , (même règle que l'import membres). */
function parseCsv(texte: string): { colonnes: string[]; lignes: Record<string, string>[] } {
  const brut = texte.replace(/^﻿/, "").split(/\r\n|\n|\r/).filter((l) => l.trim() !== "");
  if (brut.length === 0) return { colonnes: [], lignes: [] };
  const sep = brut[0].includes(";") ? ";" : ",";
  const decouper = (ligne: string): string[] => {
    const cellules: string[] = [];
    let courant = "";
    let guillemets = false;
    for (let i = 0; i < ligne.length; i++) {
      const c = ligne[i];
      if (guillemets) {
        if (c === '"') {
          if (ligne[i + 1] === '"') { courant += '"'; i++; } else guillemets = false;
        } else courant += c;
      } else if (c === '"') guillemets = true;
      else if (c === sep) { cellules.push(courant); courant = ""; }
      else courant += c;
    }
    cellules.push(courant);
    return cellules.map((c) => c.trim());
  };
  const colonnes = decouper(brut[0]);
  const lignes = brut.slice(1).map((l) => {
    const cellules = decouper(l);
    const row: Record<string, string> = {};
    colonnes.forEach((col, i) => { row[col] = cellules[i] ?? ""; });
    return row;
  });
  return { colonnes, lignes };
}

const corpsSchema = z.object({
  type: z.enum(["groupes", "finances", "cultes", "annexes"]),
  nom_fichier: z.string().min(1).max(200).optional(),
  contenu_csv: z.string().min(1).max(5_000_000).optional(),
  lignes: z.array(z.record(z.string(), z.string())).max(MAX_LIGNES).optional(),
  mapping: z.record(z.string(), z.string().max(40)).optional(),
});
type Corps = z.infer<typeof corpsSchema>;

interface Ligne {
  numero: number;
  valeurs: Record<string, string>;
  libelle: string;
  erreurs: string[];
  avertissements: string[];
  doublon: boolean;
  montant?: number;
}

interface Contexte {
  membresParNom: Map<string, string>;
  existants: Set<string>;
  references: Set<string>;
}

async function chargerContexte(db: Pool | PoolClient, churchId: string, type: TypeImport): Promise<Contexte> {
  const { rows: membres } = await db.query<{ id: string; full_name: string }>(
    `SELECT id, full_name FROM members WHERE church_id = $1`, [churchId],
  );
  const membresParNom = new Map(membres.map((m) => [normaliser(m.full_name), m.id]));
  const existants = new Set<string>();
  const references = new Set<string>();
  if (type === "groupes") {
    for (const [table, cle] of [["departements", "departement"], ["familles", "famille"], ["cellules", "cellule"], ["tribus", "tribu"]] as const) {
      const { rows } = await db.query<{ nom: string }>(
        `SELECT nom FROM ${table} WHERE church_id = $1`, [churchId],
      );
      rows.forEach((r) => existants.add(`${cle}|${normaliser(r.nom)}`));
    }
  } else if (type === "finances") {
    const { rows: c } = await db.query<{ payment_ref: string | null; recu_numero: string | null }>(
      `SELECT payment_ref, recu_numero FROM contributions WHERE church_id = $1`, [churchId],
    );
    c.forEach((r) => { if (r.payment_ref) references.add(normaliser(r.payment_ref)); if (r.recu_numero) references.add(normaliser(r.recu_numero)); });
    const { rows: d } = await db.query<{ reference: string | null }>(
      `SELECT reference FROM depenses WHERE church_id = $1`, [churchId],
    );
    d.forEach((r) => { if (r.reference) references.add(normaliser(r.reference)); });
  } else if (type === "cultes") {
    const { rows } = await db.query<{ titre: string; date_heure: Date }>(
      `SELECT titre, date_heure FROM cultes WHERE church_id = $1`, [churchId],
    );
    rows.forEach((r) => existants.add(`${normaliser(r.titre)}|${new Date(r.date_heure).toISOString()}`));
  } else if (type === "annexes") {
    const { rows } = await db.query<{ name: string }>(
      `SELECT name FROM churches WHERE parent_church_id = $1`, [churchId],
    );
    rows.forEach((r) => existants.add(normaliser(r.name)));
  }
  return { membresParNom, existants, references };
}

const MODES = ["especes", "wave", "orange_money", "mtn_momo", "virement", "cheque", "mobile_money", "en_nature"];
const TYPES_RECETTE = ["dime", "offrande", "don", "cotisation"];

function valider(type: TypeImport, valeurs: Record<string, string>, numero: number, ctx: Contexte, vus: Set<string>): Ligne {
  const erreurs: string[] = [];
  const avertissements: string[] = [];
  let doublon = false;
  let montant: number | undefined;
  const v = (c: string) => (valeurs[c] ?? "").trim();
  let libelle = v("nom") || v("titre") || `Ligne ${numero}`;

  if (type === "groupes") {
    const tg = normaliser(v("type_groupe")).replace(/s$/, "");
    valeurs.type_groupe = tg;
    if (!["departement", "famille", "cellule", "tribu"].includes(tg)) {
      erreurs.push("Type de groupe invalide (departement, famille, cellule, tribu).");
    }
    if (!v("nom")) erreurs.push("Nom obligatoire.");
    libelle = `${tg} ${v("nom")}`.trim();
    const cle = `${tg}|${normaliser(v("nom"))}`;
    if (ctx.existants.has(cle) || vus.has(cle)) doublon = true;
    vus.add(cle);
    if (v("responsable") && !ctx.membresParNom.has(normaliser(v("responsable")))) {
      avertissements.push(`Responsable « ${v("responsable")} » introuvable, groupe créé sans responsable.`);
    }
    for (const nom of v("membres").split("|").map((s) => s.trim()).filter(Boolean)) {
      if (!ctx.membresParNom.has(normaliser(nom))) avertissements.push(`Membre « ${nom} » introuvable, non rattaché.`);
    }
  } else if (type === "finances") {
    const sens = normaliser(v("sens")).replace(/[\s-]+/g, "_");
    valeurs.sens = sens;
    if (!["recette", "depense", "solde_ouverture"].includes(sens)) {
      erreurs.push("Sens invalide (recette, depense, solde_ouverture).");
    }
    if (!dateValide(v("date"))) erreurs.push("Date invalide (AAAA-MM-JJ).");
    montant = montantValide(v("montant")) ?? undefined;
    if (montant === undefined) erreurs.push("Montant invalide (entier FCFA positif).");
    const mode = normaliser(v("mode_paiement")).replace(/[\s-]+/g, "_") || "especes";
    valeurs.mode_paiement = mode;
    if (!MODES.includes(mode)) erreurs.push(`Mode de paiement invalide : « ${v("mode_paiement")} ».`);
    if (v("membre") && !ctx.membresParNom.has(normaliser(v("membre")))) {
      avertissements.push(`Membre « ${v("membre")} » introuvable, écriture sans membre.`);
    }
    libelle = `${sens} ${v("montant")} FCFA ${v("motif")}`.trim();
    if (v("reference")) {
      const cle = normaliser(v("reference"));
      if (ctx.references.has(cle) || vus.has(cle)) doublon = true;
      vus.add(cle);
    }
  } else if (type === "cultes") {
    if (!v("titre")) erreurs.push("Titre obligatoire.");
    if (!dateValide(v("date"))) erreurs.push("Date invalide (AAAA-MM-JJ).");
    const heure = v("heure_debut") || "09:00";
    if (!/^\d{2}:\d{2}$/.test(heure)) erreurs.push("Heure début invalide (HH:MM).");
    if (v("heure_fin") && !/^\d{2}:\d{2}$/.test(v("heure_fin"))) erreurs.push("Heure fin invalide (HH:MM).");
    valeurs.heure_debut = heure;
    libelle = `${v("titre")} ${v("date")}`.trim();
    if (dateValide(v("date")) && /^\d{2}:\d{2}$/.test(heure)) {
      const cle = `${normaliser(v("titre"))}|${new Date(`${v("date")}T${heure}:00Z`).toISOString()}`;
      if (ctx.existants.has(cle) || vus.has(cle)) doublon = true;
      vus.add(cle);
    }
    for (const nom of v("presents").split("|").map((s) => s.trim()).filter(Boolean)) {
      if (!ctx.membresParNom.has(normaliser(nom))) avertissements.push(`Présent « ${nom} » introuvable, présence non créée.`);
    }
  } else {
    if (!v("nom")) erreurs.push("Nom obligatoire.");
    if (v("email") && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v("email"))) erreurs.push("E-mail invalide.");
    const cle = normaliser(v("nom"));
    if (ctx.existants.has(cle) || vus.has(cle)) doublon = true;
    vus.add(cle);
  }
  return { numero, valeurs, libelle, erreurs, avertissements, doublon, montant };
}

async function preparer(db: Pool | PoolClient, churchId: string, corps: Corps) {
  const def = DEFINITIONS[corps.type];
  let colonnes: string[];
  let brutes: Record<string, string>[];
  if (corps.lignes) {
    brutes = corps.lignes;
    colonnes = [...new Set(brutes.flatMap((l) => Object.keys(l)))];
  } else if (corps.contenu_csv) {
    const parsed = parseCsv(corps.contenu_csv);
    colonnes = parsed.colonnes;
    brutes = parsed.lignes;
  } else {
    return { erreur: "Fournissez `contenu_csv` ou `lignes`." } as const;
  }
  if (brutes.length === 0) return { erreur: "Aucune ligne à importer." } as const;
  if (brutes.length > MAX_LIGNES) return { erreur: `Trop de lignes (maximum ${MAX_LIGNES}).` } as const;

  const mapping: Record<string, string> = {};
  if (corps.mapping) {
    for (const [colonne, champ] of Object.entries(corps.mapping)) {
      if (!def.champs.some((c) => c.champ === champ)) {
        return { erreur: `Champ inconnu dans la correspondance : « ${champ} ».` } as const;
      }
      mapping[colonne] = champ;
    }
  } else {
    for (const col of colonnes) {
      const n = normaliserEntete(col);
      const trouve = def.champs.find((c) => c.entetes.includes(n));
      if (trouve) mapping[col] = trouve.champ;
    }
  }
  const presents = new Set(Object.values(mapping));
  for (const c of def.champs.filter((x) => x.obligatoire)) {
    if (!presents.has(c.champ)) {
      return { erreur: `Colonne « ${c.libelle} » introuvable : vérifiez la correspondance des colonnes.` } as const;
    }
  }
  const ctx = await chargerContexte(db, churchId, corps.type);
  const vus = new Set<string>();
  const lignes = brutes.map((row, i) => {
    const valeurs: Record<string, string> = {};
    for (const [colonne, champ] of Object.entries(mapping)) valeurs[champ] = (row[colonne] ?? "").trim();
    return valider(corps.type, valeurs, i + 2, ctx, vus);
  });
  return { colonnes, mapping, lignes, ctx } as const;
}

function resume(lignes: Ligne[]) {
  const valides = lignes.filter((l) => l.erreurs.length === 0 && !l.doublon);
  const totaux: Record<string, number> = {};
  for (const l of valides) {
    if (l.montant !== undefined) {
      const sens = l.valeurs.sens || "montant";
      totaux[sens] = (totaux[sens] ?? 0) + l.montant;
    }
  }
  return {
    valides: valides.length,
    invalides: lignes.filter((l) => l.erreurs.length > 0).length,
    doublons: lignes.filter((l) => l.erreurs.length === 0 && l.doublon).length,
    totaux,
  };
}

type Enregistrer = (table: string, id: string) => Promise<void>;

async function creerLigne(
  client: PoolClient, churchId: string, userId: string, type: TypeImport,
  l: Ligne, ctx: Contexte, enregistrer: Enregistrer,
): Promise<void> {
  const v = (c: string) => (l.valeurs[c] ?? "").trim() || null;
  const membreId = (nom: string | null) => (nom ? ctx.membresParNom.get(normaliser(nom)) ?? null : null);

  if (type === "groupes") {
    const tg = l.valeurs.type_groupe;
    const responsableId = membreId(v("responsable"));
    let groupeId: string;
    let table: string;
    if (tg === "departement") {
      table = "departements";
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO departements (church_id, nom, description, responsable_member_id)
         VALUES ($1,$2,$3,$4) RETURNING id`,
        [churchId, v("nom"), v("description"), responsableId],
      );
      groupeId = rows[0].id;
    } else if (tg === "famille") {
      table = "familles";
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO familles (church_id, nom, chef_famille_id, adresse, telephone)
         VALUES ($1,$2,$3,$4,$5) RETURNING id`,
        [churchId, v("nom"), responsableId, v("adresse"), v("telephone")],
      );
      groupeId = rows[0].id;
    } else if (tg === "cellule") {
      table = "cellules";
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO cellules (church_id, nom, quartier, responsable_member_id, jour_reunion, heure_reunion)
         VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
        [churchId, v("nom"), v("quartier"), responsableId, v("jour_reunion"), v("heure_reunion")],
      );
      groupeId = rows[0].id;
    } else {
      table = "tribus";
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO tribus (church_id, nom, responsable_member_id) VALUES ($1,$2,$3) RETURNING id`,
        [churchId, v("nom"), responsableId],
      );
      groupeId = rows[0].id;
    }
    await enregistrer(table, groupeId);
    const liens: Record<string, [string, string]> = {
      departement: ["membre_departements", "departement_id"],
      famille: ["membre_familles", "famille_id"],
      cellule: ["membre_cellules", "cellule_id"],
      tribu: ["membre_tribus", "tribu_id"],
    };
    const [tableLien, colonneLien] = liens[tg];
    for (const nom of (v("membres") ?? "").split("|").map((s) => s.trim()).filter(Boolean)) {
      const mid = membreId(nom);
      if (!mid) continue;
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO ${tableLien} (church_id, member_id, ${colonneLien})
         VALUES ($1,$2,$3) ON CONFLICT DO NOTHING RETURNING id`,
        [churchId, mid, groupeId],
      );
      if (rows[0]) await enregistrer(tableLien, rows[0].id);
    }
    return;
  }

  if (type === "finances") {
    const sens = l.valeurs.sens;
    const montant = l.montant as number;
    const mode = l.valeurs.mode_paiement;
    if (sens === "solde_ouverture") {
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO caisse_mouvements (church_id, type, montant_fcfa, motif, reference, source, source_id, canal, created_at)
         VALUES ($1,'entree',$2,$3,$4,'solde_ouverture',gen_random_uuid(),$5,$6::date) RETURNING id`,
        [churchId, montant, v("motif") ?? "Solde d’ouverture importé", v("reference"), mode === "mobile_money" || mode === "en_nature" ? null : mode, v("date")],
      );
      await enregistrer("caisse_mouvements", rows[0].id);
      return;
    }
    if (sens === "recette") {
      const categorie = normaliser(v("categorie") ?? "");
      const typeContribution = TYPES_RECETTE.includes(categorie) ? categorie : "don";
      const note = [v("motif"), categorie && !TYPES_RECETTE.includes(categorie) ? `Catégorie importée : ${v("categorie")}` : null]
        .filter(Boolean).join(" — ") || null;
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO contributions
           (church_id, member_id, type, amount_fcfa, payment_method, payment_ref, status, received_by, note, date_contribution)
         VALUES ($1,$2,$3,$4,$5,$6,'confirme',$7,$8,$9::date) RETURNING id`,
        [churchId, membreId(v("membre")), typeContribution, montant, mode, v("reference"), userId, note, v("date")],
      );
      await enregistrer("contributions", rows[0].id);
      const { rows: caisse } = await client.query<{ id: string }>(
        `INSERT INTO caisse_mouvements (church_id, type, montant_fcfa, motif, reference, source, source_id, canal, created_at)
         VALUES ($1,'entree',$2,$3,$4,'contribution',$5,$6,$7::date) RETURNING id`,
        [churchId, montant, `Import finances — ${note ?? typeContribution}`, v("reference"), rows[0].id,
         ["wave", "orange_money", "mtn_momo", "especes", "virement", "cheque"].includes(mode) ? mode : null, v("date")],
      );
      await enregistrer("caisse_mouvements", caisse[0].id);
      return;
    }
    // depense
    let posteId: string | null = null;
    if (v("categorie")) {
      const { rows: postes } = await client.query<{ id: string }>(
        `SELECT id FROM postes_budgetaires WHERE church_id = $1 AND lower(nom) = lower($2)`,
        [churchId, v("categorie")],
      );
      if (postes[0]) posteId = postes[0].id;
      else {
        const { rows } = await client.query<{ id: string }>(
          `INSERT INTO postes_budgetaires (church_id, nom, categorie) VALUES ($1,$2,'depense')
           ON CONFLICT (church_id, nom) DO UPDATE SET nom = EXCLUDED.nom RETURNING id`,
          [churchId, v("categorie")],
        );
        posteId = rows[0].id;
        await enregistrer("postes_budgetaires", posteId);
      }
    }
    const modeDepense = mode === "mtn_momo" ? "mtn_money" : ["especes", "wave", "orange_money", "virement", "cheque"].includes(mode) ? mode : null;
    const { rows } = await client.query<{ id: string }>(
      `INSERT INTO depenses
         (church_id, poste_id, montant_fcfa, motif, statut, demande_par, date_depense, reference, mode_paiement, fournisseur_beneficiaire)
       VALUES ($1,$2,$3,$4,'payee',$5,$6::date,$7,$8,$9) RETURNING id`,
      [churchId, posteId, montant, v("motif") ?? v("categorie") ?? "Dépense importée", userId, v("date"), v("reference"), modeDepense, v("membre")],
    );
    await enregistrer("depenses", rows[0].id);
    const { rows: caisse } = await client.query<{ id: string }>(
      `INSERT INTO caisse_mouvements (church_id, type, montant_fcfa, motif, reference, source, source_id, canal, created_at)
       VALUES ($1,'sortie',$2,$3,$4,'depense',$5,$6,$7::date) RETURNING id`,
      [churchId, montant, `Import finances — ${v("motif") ?? "dépense"}`, v("reference"), rows[0].id,
       ["wave", "orange_money", "mtn_momo", "especes", "virement", "cheque"].includes(mode) ? mode : null, v("date")],
    );
    await enregistrer("caisse_mouvements", caisse[0].id);
    return;
  }

  if (type === "cultes") {
    const debut = `${v("date")}T${l.valeurs.heure_debut}:00Z`;
    const fin = v("heure_fin") ? `${v("date")}T${v("heure_fin")}:00Z` : null;
    const { rows } = await client.query<{ id: string }>(
      `INSERT INTO cultes (church_id, titre, date_heure, date_heure_fin, lieu, orateur, theme)
       VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
      [churchId, v("titre"), debut, fin, v("lieu"), v("orateur"), v("theme")],
    );
    await enregistrer("cultes", rows[0].id);
    for (const nom of (v("presents") ?? "").split("|").map((s) => s.trim()).filter(Boolean)) {
      const mid = membreId(nom);
      if (!mid) continue;
      const { rows: p } = await client.query<{ id: string }>(
        `INSERT INTO presences (church_id, culte_id, member_id, statut, mode, pointe_par, pointe_at)
         VALUES ($1,$2,$3,'present','liste',$4,$5) ON CONFLICT DO NOTHING RETURNING id`,
        [churchId, rows[0].id, mid, userId, debut],
      );
      if (p[0]) await enregistrer("presences", p[0].id);
    }
    return;
  }

  // annexes : en_attente, validation de la mère ensuite, aucun compte créé.
  const suffixe = () => randomBytes(3).toString("hex").toUpperCase();
  let cree: { id: string } | null = null;
  for (let essai = 0; essai < 10 && !cree; essai++) {
    try {
      const { rows } = await client.query<{ id: string }>(
        `INSERT INTO churches (code, code_fidele, name, parent_church_id, city, country, address, phone, email, status)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,'en_attente') RETURNING id`,
        [`ESC-IMP-${suffixe()}`, `ESC-F-${suffixe()}`, v("nom"), churchId, v("ville"),
         v("pays") ?? "Côte d’Ivoire", v("adresse"), v("telephone"), v("email")],
      );
      cree = rows[0];
    } catch (e) {
      if ((e as { code?: string }).code !== "23505") throw e;
    }
  }
  if (!cree) throw new Error("Code d’annexe unique impossible à générer.");
  await enregistrer("churches", cree.id);
}

const TABLES_ANNULABLES = new Set([
  "departements", "familles", "cellules", "tribus",
  "membre_departements", "membre_familles", "membre_cellules", "membre_tribus",
  "contributions", "depenses", "caisse_mouvements", "postes_budgetaires",
  "cultes", "presences", "churches", "recus_justificatifs",
]);

const recuSchema = z.object({
  nom_fichier: z.string().min(1).max(200),
  empreinte: z.string().regex(/^[a-f0-9]{64}$/i),
  reference: z.string().max(120).optional(),
  montant: z.number().int().positive().optional(),
  date: z.string().optional(),
  membre: z.string().max(200).optional(),
  sens: z.enum(["recette", "depense"]).default("recette"),
  categorie: z.string().max(120).optional(),
  mode_paiement: z.string().max(40).optional(),
  action: z.enum(["rattacher", "creer", "ignorer"]).optional(),
  cible_type: z.enum(["contribution", "depense"]).optional(),
  cible_id: z.string().uuid().optional(),
});

export function registerImportGeneralRoutes(app: FastifyInstance, db: Pool) {
  const garde = { preHandler: [requireAuth(db), requireRole(...ADMIN)] };

  // Définitions des types : le client construit modèles CSV et XLSX.
  app.get("/import-general/types", garde, async (req, reply) => {
    // Garde racine lot 1A, type annexes absent pour une tutelle.
    const racine = await verifierEgliseRacine(db, req.session.churchId);
    const definitions = Object.entries(DEFINITIONS).filter(
      ([type]) => type !== "annexes" || racine === null,
    );
    return reply.send({
      types: definitions.map(([type, def]) => ({
        type, titre: def.titre,
        champs: def.champs.map((c) => ({ champ: c.champ, libelle: c.libelle, obligatoire: !!c.obligatoire, exemple: c.exemple })),
      })),
    });
  });

  app.get("/import-general/modeles/:type", garde, async (req, reply) => {
    const type = (req.params as { type: string }).type as TypeImport;
    const def = DEFINITIONS[type];
    if (!def) return reply.code(404).send({ error: "not_found", message: "Type d’import inconnu." });
    if (type === "annexes") {
      const racine = await verifierEgliseRacine(db, req.session.churchId);
      if (racine) {
        return reply.code(racine.status).send({ error: racine.error, message: racine.message });
      }
    }
    const entetes = def.champs.map((c) => c.champ).join(";");
    const exemple = def.champs.map((c) => `"${c.exemple.replace(/"/g, '""')}"`).join(";");
    return reply
      .header("Content-Disposition", `attachment; filename="modele-import-${type}.csv"`)
      .type("text/csv; charset=utf-8")
      .send(`﻿${entetes}\n${exemple}`);
  });

  // Aperçu : aucune écriture.
  app.post("/import-general/apercu", { ...garde, bodyLimit: 5_242_880 }, async (req, reply) => {
    const parsed = corpsSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Données d’import invalides." });
    if (await gardeFouBloque(db, req.session.churchId, "imports")) {
      return reply.code(429).send({ error: "limite_imports", message: "Limite imports du jour atteinte. Réessayez demain." });
    }
    await incrementerUsageJour(db, req.session.churchId, "imports");
    try {
      if (parsed.data.type === "annexes") {
        const racine = await verifierEgliseRacine(db, req.session.churchId);
        if (racine) return reply.code(racine.status).send({ error: racine.error, message: racine.message });
      }
      const prep = await preparer(db, req.session.churchId, parsed.data);
      if ("erreur" in prep) return reply.code(400).send({ error: "invalid_input", message: prep.erreur });
      const r = resume(prep.lignes);
      // Avertissement quota annexes à l'aperçu, aucune écriture,
      // aucune notification à la lecture.
      let quotaAnnexes = null;
      if (parsed.data.type === "annexes") {
        const quota = await lireQuotaAbonnement(db, req.session.churchId);
        const demandes = prep.lignes.filter(
          (l) => l.erreurs.length === 0 && !l.doublon,
        ).length;
        if (quota) {
          const plein = quotaPlein(quota, "annexes", demandes);
          quotaAnnexes = req.session.churchId === quota.racine_id
            ? {
                ...quotaJson(quota),
                demandes,
                plein,
                message: plein ? messageQuotaMere(quota, "annexes") : null,
                action: plein ? "abonnement" : null,
                action_libelle: plein ? "Abonnement" : null,
              }
            : { demandes, plein, message: null, action: null };
        }
      }
      return reply.send({
        quota_annexes: quotaAnnexes,
        type: parsed.data.type,
        colonnes: prep.colonnes,
        mapping: prep.mapping,
        total_lignes: prep.lignes.length,
        ...r,
        lignes: prep.lignes.slice(0, MAX_APERCU).map((l) => ({
          ligne: l.numero, libelle: l.libelle, erreurs: l.erreurs,
          avertissements: l.avertissements, doublon: l.doublon,
          valide: l.erreurs.length === 0 && !l.doublon,
        })),
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Confirmation : transaction, rapport, historique, lignes créées tracées.
  app.post("/import-general/confirmer", { ...garde, bodyLimit: 5_242_880 }, async (req, reply) => {
    const parsed = corpsSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Données d’import invalides." });
    const client = await db.connect();
    try {
      if (parsed.data.type === "annexes") {
        const racine = await verifierEgliseRacine(client, req.session.churchId);
        if (racine) return reply.code(racine.status).send({ error: racine.error, message: racine.message });
      }
      const prep = await preparer(client, req.session.churchId, parsed.data);
      if ("erreur" in prep) return reply.code(400).send({ error: "invalid_input", message: prep.erreur });
      const r = resume(prep.lignes);
      const aCreer = prep.lignes.filter((l) => l.erreurs.length === 0 && !l.doublon);
      const erreurs = prep.lignes.filter((l) => l.erreurs.length > 0)
        .map((l) => ({ ligne: l.numero, libelle: l.libelle, erreurs: l.erreurs }));
      // Quota annexes avant import, lot entier refusé si plein.
      if (parsed.data.type === "annexes" && aCreer.length > 0) {
        const alerte = await verifierQuotaAvantAjout(
          client, req.session.churchId, "annexes", aCreer.length,
        );
        if (alerte) {
          await envoyerCourrielsQuota(alerte);
          return reply.code(409).send(reponseQuotaActeur(alerte, req.session.churchId));
        }
      }
      await client.query("BEGIN");
      try {
        if (parsed.data.type === "annexes") {
          const racine = await verifierEgliseRacine(client, req.session.churchId);
          if (racine) {
            await client.query("ROLLBACK");
            return reply.code(racine.status).send({ error: racine.error, message: racine.message });
          }
        }
        const statut = aCreer.length === 0 ? "echoue" : r.invalides > 0 || r.doublons > 0 ? "partiel" : "termine";
        const { rows: imp } = await client.query<{ id: string }>(
          `INSERT INTO imports_generaux
             (church_id, user_id, type, nom_fichier, total_lignes, crees, ignores, erreurs, totaux, statut)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) RETURNING id`,
          [req.session.churchId, req.session.userId, parsed.data.type,
           parsed.data.nom_fichier ?? `import-${parsed.data.type}.csv`,
           prep.lignes.length, aCreer.length, r.doublons,
           JSON.stringify(erreurs), JSON.stringify(r.totaux), statut],
        );
        let ordre = 0;
        const enregistrer: Enregistrer = async (table, id) => {
          ordre++;
          await client.query(
            `INSERT INTO import_lignes_creees (import_id, church_id, table_cible, ligne_id, ordre)
             VALUES ($1,$2,$3,$4,$5)`,
            [imp[0].id, req.session.churchId, table, id, ordre],
          );
        };
        for (const l of aCreer) {
          await creerLigne(client, req.session.churchId, req.session.userId, parsed.data.type, l, prep.ctx, enregistrer);
        }
        await auditLog(client, {
          churchId: req.session.churchId, userId: req.session.userId,
          action: "import_general.confirme",
          details: { import_id: imp[0].id, type: parsed.data.type, crees: aCreer.length, ignores: r.doublons, invalides: r.invalides },
        });
        await client.query("COMMIT");
        return reply.code(201).send({
          import_id: imp[0].id, type: parsed.data.type, statut,
          total_lignes: prep.lignes.length, crees: aCreer.length,
          ignores: r.doublons, invalides: r.invalides, totaux: r.totaux, erreurs,
        });
      } catch (e) {
        await client.query("ROLLBACK").catch(() => undefined);
        throw e;
      }
    } catch (e) {
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  app.get("/import-general/historique", garde, async (req, reply) => {
    try {
      const { rows } = await db.query(
        `SELECT id, type, nom_fichier, total_lignes, crees, ignores, erreurs, totaux, statut, annule_le, created_at
           FROM imports_generaux WHERE church_id = $1 ORDER BY created_at DESC LIMIT 30`,
        [req.session.churchId],
      );
      return reply.send({ imports: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // Annulation : supprime uniquement les lignes créées par ce lot.
  app.post("/import-general/:id/annuler", garde, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: imp } = await client.query<{ statut: string; type: string }>(
        `SELECT statut, type FROM imports_generaux WHERE id = $1 AND church_id = $2 FOR UPDATE`,
        [id, req.session.churchId],
      );
      if (!imp[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Import introuvable dans votre église." });
      }
      if (imp[0].statut === "annule") {
        await client.query("ROLLBACK");
        return reply.code(409).send({ error: "conflict", message: "Import déjà annulé." });
      }
      const { rows: lignes } = await client.query<{ table_cible: string; ligne_id: string }>(
        `SELECT table_cible, ligne_id FROM import_lignes_creees
          WHERE import_id = $1 AND church_id = $2 ORDER BY ordre DESC`,
        [id, req.session.churchId],
      );
      let supprimees = 0;
      const bloquees: string[] = [];
      for (const l of lignes) {
        if (!TABLES_ANNULABLES.has(l.table_cible)) continue;
        if (l.table_cible === "churches") {
          // Annexe : seulement si toujours en attente et sans aucun compte.
          const { rows: comptes } = await client.query(
            `SELECT 1 FROM church_users WHERE church_id = $1 LIMIT 1`, [l.ligne_id],
          );
          if (comptes.length > 0) { bloquees.push(l.ligne_id); continue; }
          const r = await client.query(
            `DELETE FROM churches WHERE id = $1 AND parent_church_id = $2 AND status = 'en_attente'`,
            [l.ligne_id, req.session.churchId],
          );
          supprimees += r.rowCount ?? 0;
          continue;
        }
        if (l.table_cible === "postes_budgetaires") {
          const { rows: usages } = await client.query(
            `SELECT 1 FROM depenses WHERE poste_id = $1 LIMIT 1`, [l.ligne_id],
          );
          if (usages.length > 0) continue;
        }
        const r = await client.query(
          `DELETE FROM ${l.table_cible} WHERE id = $1 AND church_id = $2`,
          [l.ligne_id, req.session.churchId],
        );
        supprimees += r.rowCount ?? 0;
      }
      await client.query(
        `UPDATE imports_generaux SET statut = 'annule', annule_le = now(), annule_par = $2 WHERE id = $1`,
        [id, req.session.userId],
      );
      await auditLog(client, {
        churchId: req.session.churchId, userId: req.session.userId,
        action: "import_general.annule",
        details: { import_id: id, type: imp[0].type, lignes_supprimees: supprimees, bloquees: bloquees.length },
      });
      await client.query("COMMIT");
      return reply.send({ import_id: id, statut: "annule", lignes_supprimees: supprimees, bloquees: bloquees.length });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // Annexes importées en attente de validation par la mère.
  app.get("/import-general/annexes/en-attente", garde, async (req, reply) => {
    try {
      if (await refuserSiTutelle(db, req.session.churchId, reply)) return reply;
      const { rows } = await db.query(
        `SELECT id, name, city, country, address, phone, email, status, created_at
           FROM churches WHERE parent_church_id = $1 AND status = 'en_attente'
          ORDER BY created_at DESC`,
        [req.session.churchId],
      );
      return reply.send({ annexes: rows });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  app.post("/import-general/annexes/:id/valider", garde, async (req, reply) => {
    const id = (req.params as { id: string }).id;
    const decision = (req.body as { decision?: string } | null)?.decision;
    if (decision !== "accepter" && decision !== "refuser") {
      return reply.code(400).send({ error: "invalid_input", message: "Décision : accepter ou refuser." });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      // Garde racine lot 1A, accepter seulement. Refuser reste
      // possible pour nettoyer une ancienne demande en attente.
      if (decision === "accepter") {
        const racine = await verifierEgliseRacine(client, req.session.churchId);
        if (racine) {
          await client.query("ROLLBACK");
          return reply.code(racine.status).send({ error: racine.error, message: racine.message });
        }
      }
      const { rows } = await client.query<{ id: string; name: string; status: string }>(
        `UPDATE churches SET status = $3, updated_at = now()
          WHERE id = $1 AND parent_church_id = $2 AND status = 'en_attente'
          RETURNING id, name, status`,
        [id, req.session.churchId, decision === "accepter" ? "active" : "suspendue"],
      );
      if (!rows[0]) {
        await client.query("ROLLBACK");
        return reply.code(404).send({ error: "not_found", message: "Annexe en attente introuvable sous votre église." });
      }
      await auditLog(client, {
        churchId: req.session.churchId, userId: req.session.userId,
        action: decision === "accepter" ? "import_general.annexe_validee" : "import_general.annexe_refusee",
        details: { annexe_id: rows[0].id, nom: rows[0].name },
      });
      await client.query("COMMIT");
      return reply.send(rows[0]);
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });

  // -- Reçus : aperçu doublon, aucune écriture. ------------------------------
  app.post("/import-general/recus/apercu", garde, async (req, reply) => {
    const parsed = recuSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: "invalid_input", message: "Champs du reçu invalides." });
    const d = parsed.data;
    try {
      const { rows: empreinte } = await db.query(
        `SELECT id, statut, created_at FROM recus_justificatifs
          WHERE church_id = $1 AND empreinte = $2`,
        [req.session.churchId, d.empreinte.toLowerCase()],
      );
      const candidats: Record<string, unknown>[] = [];
      if (d.reference || (d.montant && d.date)) {
        const { rows: c } = await db.query(
          `SELECT c.id, 'contribution' AS cible_type, c.type, c.amount_fcfa AS montant,
                  c.date_contribution AS date, c.payment_ref AS reference, m.full_name AS membre
             FROM contributions c LEFT JOIN members m ON m.id = c.member_id
            WHERE c.church_id = $1
              AND (($2::text IS NOT NULL AND (lower(c.payment_ref) = lower($2) OR lower(c.recu_numero) = lower($2)))
                   OR ($3::int IS NOT NULL AND $4::date IS NOT NULL
                       AND c.amount_fcfa = $3 AND c.date_contribution = $4::date))
            LIMIT 10`,
          [req.session.churchId, d.reference ?? null, d.montant ?? null, d.date && dateValide(d.date) ? d.date : null],
        );
        candidats.push(...c);
        const { rows: dep } = await db.query(
          `SELECT id, 'depense' AS cible_type, motif AS type, montant_fcfa AS montant,
                  date_depense AS date, reference, fournisseur_beneficiaire AS membre
             FROM depenses
            WHERE church_id = $1
              AND (($2::text IS NOT NULL AND lower(reference) = lower($2))
                   OR ($3::int IS NOT NULL AND $4::date IS NOT NULL
                       AND montant_fcfa = $3 AND date_depense = $4::date))
            LIMIT 10`,
          [req.session.churchId, d.reference ?? null, d.montant ?? null, d.date && dateValide(d.date) ? d.date : null],
        );
        candidats.push(...dep);
      }
      return reply.send({
        doublon_empreinte: empreinte.length > 0,
        justificatif_existant: empreinte[0] ?? null,
        candidats,
      });
    } catch (e) {
      return dbError(reply, e);
    }
  });

  // -- Reçus : rattacher, créer l'écriture, ou ignorer. ----------------------
  app.post("/import-general/recus/confirmer", garde, async (req, reply) => {
    const parsed = recuSchema.safeParse(req.body);
    if (!parsed.success || !parsed.data.action) {
      return reply.code(400).send({ error: "invalid_input", message: "Action requise : rattacher, creer ou ignorer." });
    }
    const d = parsed.data;
    if (d.action === "rattacher" && (!d.cible_type || !d.cible_id)) {
      return reply.code(400).send({ error: "invalid_input", message: "Écriture cible requise pour rattacher." });
    }
    if (d.action === "creer" && (!d.montant || !d.date || !dateValide(d.date))) {
      return reply.code(400).send({ error: "invalid_input", message: "Montant et date valides requis pour créer l’écriture." });
    }
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows: deja } = await client.query(
        `SELECT id FROM recus_justificatifs WHERE church_id = $1 AND empreinte = $2`,
        [req.session.churchId, d.empreinte.toLowerCase()],
      );
      if (deja.length > 0) {
        await client.query("ROLLBACK");
        return reply.code(409).send({ error: "conflict", message: "Ce fichier a déjà été importé (empreinte identique)." });
      }
      const ctx = await chargerContexte(client, req.session.churchId, "finances");
      const memberId = d.membre ? ctx.membresParNom.get(normaliser(d.membre)) ?? null : null;
      const { rows: imp } = await client.query<{ id: string }>(
        `INSERT INTO imports_generaux
           (church_id, user_id, type, nom_fichier, total_lignes, crees, ignores, erreurs, totaux, statut)
         VALUES ($1,$2,'recus',$3,1,$4,$5,'[]'::jsonb,$6,'termine') RETURNING id`,
        [req.session.churchId, req.session.userId, d.nom_fichier,
         d.action === "ignorer" ? 0 : 1, d.action === "ignorer" ? 1 : 0,
         JSON.stringify(d.montant ? { [d.sens]: d.montant } : {})],
      );
      let ordre = 0;
      const enregistrer: Enregistrer = async (table, id) => {
        ordre++;
        await client.query(
          `INSERT INTO import_lignes_creees (import_id, church_id, table_cible, ligne_id, ordre)
           VALUES ($1,$2,$3,$4,$5)`,
          [imp[0].id, req.session.churchId, table, id, ordre],
        );
      };
      let contributionId: string | null = null;
      let depenseId: string | null = null;
      if (d.action === "rattacher") {
        const table = d.cible_type === "contribution" ? "contributions" : "depenses";
        const { rows } = await client.query(
          `SELECT id FROM ${table} WHERE id = $1 AND church_id = $2`,
          [d.cible_id, req.session.churchId],
        );
        if (rows.length === 0) {
          await client.query("ROLLBACK");
          return reply.code(404).send({ error: "not_found", message: "Écriture cible introuvable dans votre église." });
        }
        if (d.cible_type === "contribution") contributionId = d.cible_id as string;
        else depenseId = d.cible_id as string;
      } else if (d.action === "creer") {
        const ligne: Ligne = {
          numero: 2, libelle: d.nom_fichier, erreurs: [], avertissements: [], doublon: false,
          montant: d.montant,
          valeurs: {
            sens: d.sens, date: d.date as string, montant: String(d.montant),
            categorie: d.categorie ?? "", membre: d.membre ?? "",
            mode_paiement: d.mode_paiement ?? "especes",
            reference: d.reference ?? "", motif: `Reçu importé ${d.nom_fichier}`,
          },
        };
        const avant: [string, string][] = [];
        await creerLigne(client, req.session.churchId, req.session.userId, "finances", ligne, ctx,
          async (table, id) => { avant.push([table, id]); await enregistrer(table, id); });
        for (const [table, id] of avant) {
          if (table === "contributions") contributionId = id;
          if (table === "depenses") depenseId = id;
        }
      }
      const { rows: justif } = await client.query<{ id: string }>(
        `INSERT INTO recus_justificatifs
           (church_id, import_id, empreinte, nom_fichier, reference, montant_fcfa, date_recu,
            membre_nom, member_id, contribution_id, depense_id, statut)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12) RETURNING id`,
        [req.session.churchId, imp[0].id, d.empreinte.toLowerCase(), d.nom_fichier,
         d.reference ?? null, d.montant ?? null, d.date && dateValide(d.date) ? d.date : null,
         d.membre ?? null, memberId, contributionId, depenseId,
         d.action === "rattacher" ? "rattache" : d.action === "creer" ? "cree" : "ignore"],
      );
      await enregistrer("recus_justificatifs", justif[0].id);
      await auditLog(client, {
        churchId: req.session.churchId, userId: req.session.userId,
        action: "import_general.recu",
        details: { import_id: imp[0].id, action: d.action, reference: d.reference ?? null, montant: d.montant ?? null },
      });
      await client.query("COMMIT");
      return reply.code(201).send({
        import_id: imp[0].id, justificatif_id: justif[0].id, action: d.action,
        contribution_id: contributionId, depense_id: depenseId,
      });
    } catch (e) {
      await client.query("ROLLBACK").catch(() => undefined);
      return dbError(reply, e);
    } finally {
      client.release();
    }
  });
}
