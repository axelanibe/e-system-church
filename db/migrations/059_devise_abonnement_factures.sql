-- Devise abonnement verrouillée au pays d'inscription.
-- Total figé au paiement : devise, montant converti, taux et date
-- du taux sont stockés sur la facture, jamais recalculés ensuite.
-- PayPal : montant réellement reçu en CAD stocké à part.
ALTER TABLE factures_abonnement
  ADD COLUMN IF NOT EXISTS devise text,
  ADD COLUMN IF NOT EXISTS montant_devise numeric(14,2),
  ADD COLUMN IF NOT EXISTS taux_change numeric(18,8),
  ADD COLUMN IF NOT EXISTS taux_date date,
  ADD COLUMN IF NOT EXISTS taux_source text,
  ADD COLUMN IF NOT EXISTS moyen_paiement text,
  ADD COLUMN IF NOT EXISTS montant_recu_cad numeric(14,2);
