-- Migration 067, visiteur public et support plateforme.
-- Visibilité explicite, défaut membres. Rien devient public seul.
ALTER TABLE activites
  ADD COLUMN IF NOT EXISTS visibilite TEXT NOT NULL DEFAULT 'membres'
  CHECK (visibilite IN ('membres', 'public'));
ALTER TABLE predications
  ADD COLUMN IF NOT EXISTS visibilite TEXT NOT NULL DEFAULT 'membres'
  CHECK (visibilite IN ('membres', 'public'));
CREATE INDEX IF NOT EXISTS idx_activites_public
  ON activites (church_id, visibilite, statut, date_heure);
CREATE INDEX IF NOT EXISTS idx_predications_public
  ON predications (church_id, visibilite, statut, date_predication DESC);

-- Réponse plateforme dans le même fil support.
ALTER TABLE demandes_support_abonnement
  ADD COLUMN IF NOT EXISTS reponse TEXT,
  ADD COLUMN IF NOT EXISTS repondu_par UUID REFERENCES users (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS repondu_at TIMESTAMPTZ;
ALTER TABLE demandes_support_abonnement
  DROP CONSTRAINT IF EXISTS demandes_support_abonnement_statut_check;
ALTER TABLE demandes_support_abonnement
  ADD CONSTRAINT demandes_support_abonnement_statut_check
  CHECK (statut IN ('ouverte', 'repondue', 'fermee'));
CREATE INDEX IF NOT EXISTS idx_support_abonnement_statut
  ON demandes_support_abonnement (statut, created_at DESC);
