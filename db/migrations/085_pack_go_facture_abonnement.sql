-- Migration 085, pack Go ajouté à la même facture abonnement.
-- Décision Axel, design actuel gardé, pack sélectionné dans le
-- même paiement, durée du pack indépendante de l'abonnement.
-- Une commande, une facture. Le pack lié naît en attente à la
-- commande seulement, jamais à l'aperçu. Capture vérifiée,
-- abonnement et pack activés dans la même transaction.
-- Prix pack annuel de la grille pays et devise de la mère,
-- ligne pack convertie en FCFA côté serveur puis figée ici.
-- Promo sur l'abonnement seulement, pack ajouté après promo.
-- Idempotente.

ALTER TABLE factures_abonnement
  ADD COLUMN IF NOT EXISTS montant_abonnement_fcfa INTEGER
    CHECK (montant_abonnement_fcfa IS NULL OR montant_abonnement_fcfa >= 0),
  ADD COLUMN IF NOT EXISTS montant_pack_fcfa INTEGER NOT NULL DEFAULT 0
    CHECK (montant_pack_fcfa >= 0),
  ADD COLUMN IF NOT EXISTS pack_taille_go INTEGER
    CHECK (pack_taille_go IS NULL OR pack_taille_go IN (5, 10, 25)),
  ADD COLUMN IF NOT EXISTS pack_duree_annees INTEGER
    CHECK (pack_duree_annees IS NULL OR pack_duree_annees IN (1, 3, 10)),
  ADD COLUMN IF NOT EXISTS pack_prix_annuel NUMERIC(14, 2)
    CHECK (pack_prix_annuel IS NULL OR pack_prix_annuel > 0),
  ADD COLUMN IF NOT EXISTS pack_devise TEXT,
  ADD COLUMN IF NOT EXISTS pack_pays TEXT;

-- Anciennes factures, total entier en ligne abonnement, aucun pack.
UPDATE factures_abonnement
   SET montant_abonnement_fcfa = montant_fcfa
 WHERE montant_abonnement_fcfa IS NULL;

ALTER TABLE factures_abonnement
  DROP CONSTRAINT IF EXISTS factures_abonnement_pack_coherent_check;
ALTER TABLE factures_abonnement
  ADD CONSTRAINT factures_abonnement_pack_coherent_check
  CHECK (
    (
      pack_taille_go IS NULL
      AND pack_duree_annees IS NULL
      AND pack_prix_annuel IS NULL
      AND pack_devise IS NULL
      AND pack_pays IS NULL
      AND montant_pack_fcfa = 0
    )
    OR
    (
      pack_taille_go IS NOT NULL
      AND pack_duree_annees IS NOT NULL
      AND pack_prix_annuel IS NOT NULL
      AND pack_devise IS NOT NULL
      AND pack_pays IS NOT NULL
      AND montant_pack_fcfa > 0
    )
  );

ALTER TABLE factures_abonnement
  DROP CONSTRAINT IF EXISTS factures_abonnement_total_lignes_check;
ALTER TABLE factures_abonnement
  ADD CONSTRAINT factures_abonnement_total_lignes_check
  CHECK (
    montant_abonnement_fcfa IS NULL
    OR montant_fcfa = montant_abonnement_fcfa + montant_pack_fcfa
  );

-- Durée propre du pack, défaut un an pour les packs autonomes
-- existants et les anciennes lignes. Lien unique vers la
-- facture abonnement quand le pack est vendu avec elle.
ALTER TABLE enseignements_audio_packs
  ADD COLUMN IF NOT EXISTS duree_annees INTEGER NOT NULL DEFAULT 1
    CHECK (duree_annees IN (1, 3, 10)),
  ADD COLUMN IF NOT EXISTS facture_abonnement_id UUID
    REFERENCES factures_abonnement (id) ON DELETE SET NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_packs_espace_facture_abonnement
  ON enseignements_audio_packs (facture_abonnement_id)
  WHERE facture_abonnement_id IS NOT NULL;
