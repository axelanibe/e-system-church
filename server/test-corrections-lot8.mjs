// Lot 8, correction des erreurs par l'église, test ciblé sans base.
// Les règles pures sont exécutées. Les routes sont vérifiées en
// statique, motif, confirmation, admin et isolation par église.
// Limite dite : sans PostgreSQL local, aucune route n'est appelée
// contre une vraie base dans ce test.
//
// Usage, depuis server/ : node test-corrections-lot8.mjs
import assert from "node:assert/strict";
import { readFileSync, existsSync } from "node:fs";

const commun = await import("./dist/corrections_commun.js");
const { ENTITES_CORRECTION, motifCorrectionValide, diffCorrection, normaliserHistorique } =
  commun;

// Entités demandées par l'église, toutes présentes.
assert.deepEqual([...ENTITES_CORRECTION], [
  "membre",
  "contribution",
  "depense",
  "presence",
  "acte",
  "activite",
  "departement",
  "famille",
  "cellule",
]);

// Motif obligatoire.
assert.equal(motifCorrectionValide(""), false);
assert.equal(motifCorrectionValide("x"), false);
assert.equal(motifCorrectionValide("  "), false);
assert.equal(motifCorrectionValide(null), false);
assert.equal(motifCorrectionValide("Erreur de saisie"), true);
assert.equal(motifCorrectionValide("a".repeat(501)), false);

// Avant après, seuls les champs changés.
assert.deepEqual(
  diffCorrection(
    { full_name: "Avant EXEMPLE", phone: "0102030405" },
    { full_name: "Après EXEMPLE", phone: "0102030405" },
  ),
  {
    avant: { full_name: "Avant EXEMPLE" },
    apres: { full_name: "Après EXEMPLE" },
  },
);
assert.deepEqual(diffCorrection({ statut: "present" }, { statut: "present" }), {
  avant: {},
  apres: {},
});
assert.deepEqual(diffCorrection({ note: "x" }, { note: null }), {
  avant: { note: "x" },
  apres: { note: null },
});

// Historique normalisé, motif, avant, après, auteur, date.
assert.deepEqual(
  normaliserHistorique({
    id: "audit-1",
    action: "contribution.corrige",
    details: {
      motif: "Montant mal saisi",
      avant: { amount_fcfa: 5000 },
      apres: { amount_fcfa: 15000 },
    },
    user_nom: "Admin EXEMPLE",
    created_at: "2026-12-13T15:30:00.000Z",
  }),
  {
    id: "audit-1",
    action: "contribution.corrige",
    motif: "Montant mal saisi",
    avant: { amount_fcfa: 5000 },
    apres: { amount_fcfa: 15000 },
    auteur: "Admin EXEMPLE",
    date: "2026-12-13T15:30:00.000Z",
  },
);

// Routes, statique.
const routes = readFileSync("src/routes/corrections.ts", "utf8");
for (const chemin of [
  "/corrections/:entite/:id/corriger",
  "/corrections/:entite/:id/supprimer",
  "/corrections/:entite/:id/historique",
]) {
  assert.ok(routes.includes(chemin), `route manquante ${chemin}`);
}
// Confirmation de suppression obligatoire côté serveur.
assert.ok(routes.includes("confirmation: z.literal(true,"));
// Historique admin seulement.
assert.ok(routes.includes('requireRole("admin_eglise")'));
// Isolation par église de la session sur lecture, correction,
// suppression et historique.
const isolations = routes.match(/church_id = \$[12]/g) ?? [];
assert.ok(isolations.length >= 5, `isolation church_id trop faible ${isolations.length}`);
assert.ok(routes.includes("req.session.churchId"));
// Avant après et motif dans l'audit.
assert.ok(routes.includes("avant,"));
assert.ok(routes.includes("apres,"));
assert.ok(routes.includes("motif: corps.data.motif"));
// Caisse ajustée et période clôturée refusée.
assert.ok(routes.includes("UPDATE caisse_mouvements SET montant_fcfa"));
assert.ok(routes.includes("periode_cloturee"));
// Acte jamais supprimé physiquement.
assert.ok(routes.includes("UPDATE attestations SET statut = 'annulee'"));

// Migration 059 locale, index seulement, code sans dépendance.
const migration = "../db/migrations/064_corrections_historique.sql";
assert.ok(existsSync(migration), "migration 064 absente");
const sql = readFileSync(migration, "utf8");
assert.ok(sql.includes("Non appliquée"));
assert.ok(sql.includes("CREATE INDEX IF NOT EXISTS"));

console.log("test-corrections-lot8 : OK");
