-- Fidèle annexe offre l'abonnement à son église mère.
-- Reçu donateur en attente, prolongation seulement après
-- paiement vérifié, jamais à la création du reçu.
ALTER TABLE factures_abonnement
  ADD COLUMN IF NOT EXISTS donateur_user_id UUID REFERENCES users (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS donateur_nom TEXT,
  ADD COLUMN IF NOT EXISTS eglise_donatrice_id UUID REFERENCES churches (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS prolongation_appliquee BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS date_expiration_apres DATE;
ALTER TABLE factures_abonnement DROP CONSTRAINT IF EXISTS factures_abonnement_statut_check;
ALTER TABLE factures_abonnement
  ADD CONSTRAINT factures_abonnement_statut_check
  CHECK (statut IN ('emise','en_attente','payee','annulee'));
