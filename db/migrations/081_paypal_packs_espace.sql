-- Packs d'espace payés par carte hébergée PayPal.
-- Prix grille gardé dans prix_montant et prix_devise.
-- FCFA et CAD figés avant la feuille Paiement, avant Payer.
-- Capture vérifiée contre montant_cad, activation ensuite.
ALTER TABLE enseignements_audio_packs
  ADD COLUMN IF NOT EXISTS montant_fcfa NUMERIC(14, 2)
    CHECK (montant_fcfa IS NULL OR montant_fcfa >= 0),
  ADD COLUMN IF NOT EXISTS montant_cad NUMERIC(14, 2)
    CHECK (montant_cad IS NULL OR montant_cad >= 0),
  ADD COLUMN IF NOT EXISTS montant_recu_cad NUMERIC(14, 2)
    CHECK (montant_recu_cad IS NULL OR montant_recu_cad >= 0),
  ADD COLUMN IF NOT EXISTS taux_date DATE,
  ADD COLUMN IF NOT EXISTS taux_source TEXT,
  ADD COLUMN IF NOT EXISTS moyen_paiement TEXT,
  ADD COLUMN IF NOT EXISTS paypal_order_id TEXT,
  ADD COLUMN IF NOT EXISTS paypal_capture_id TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS idx_packs_espace_paypal_order
  ON enseignements_audio_packs (paypal_order_id)
  WHERE paypal_order_id IS NOT NULL;

-- Intention Vault commune facture abonnement ou pack espace.
-- Une seule cible, payeur et consentement figés à la commande.
ALTER TABLE intentions_vault_paypal
  ALTER COLUMN facture_abonnement_id DROP NOT NULL,
  ADD COLUMN IF NOT EXISTS pack_espace_id UUID
    REFERENCES enseignements_audio_packs (id) ON DELETE CASCADE;
CREATE UNIQUE INDEX IF NOT EXISTS idx_intentions_vault_paypal_pack
  ON intentions_vault_paypal (pack_espace_id)
  WHERE pack_espace_id IS NOT NULL;
ALTER TABLE intentions_vault_paypal
  DROP CONSTRAINT IF EXISTS intentions_vault_paypal_cible_check;
ALTER TABLE intentions_vault_paypal
  ADD CONSTRAINT intentions_vault_paypal_cible_check
  CHECK (
    (facture_abonnement_id IS NOT NULL AND pack_espace_id IS NULL)
    OR
    (facture_abonnement_id IS NULL AND pack_espace_id IS NOT NULL)
  );
