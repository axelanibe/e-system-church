-- PayPal abonnement e-System Church, lot du 16 décembre 2026.
-- Architecture partagée CP et e-System, données séparées.
-- Voir docs/adr-paiement-partage-paypal.md.
-- La facture porte déjà devise CAD, montant converti figé, taux,
-- date, source et montant reçu CAD, migrations 059 et 060.
-- Ici, références PayPal de la commande et de la capture, et
-- journal des webhooks PayPal dans evenements_paiement.
ALTER TABLE factures_abonnement
  ADD COLUMN IF NOT EXISTS paypal_order_id TEXT,
  ADD COLUMN IF NOT EXISTS paypal_capture_id TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS idx_factures_abonnement_paypal_order
    ON factures_abonnement (paypal_order_id)
    WHERE paypal_order_id IS NOT NULL;

ALTER TABLE evenements_paiement
  ADD COLUMN IF NOT EXISTS facture_abonnement_id UUID
    REFERENCES factures_abonnement (id) ON DELETE SET NULL;
ALTER TABLE evenements_paiement
  DROP CONSTRAINT IF EXISTS evenements_paiement_fournisseur_check;
ALTER TABLE evenements_paiement
  ADD CONSTRAINT evenements_paiement_fournisseur_check
  CHECK (fournisseur IN ('wave', 'orange_money', 'mtn_momo', 'paypal'));
CREATE INDEX IF NOT EXISTS idx_evenements_paiement_facture
    ON evenements_paiement (facture_abonnement_id);
