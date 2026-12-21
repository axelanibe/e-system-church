-- Suppression ordinaire Plateforme, grâce contestation 30 jours.
ALTER TABLE demandes_suppression_eglise
  ADD COLUMN IF NOT EXISTS parcours TEXT NOT NULL DEFAULT 'eglise'
    CHECK (parcours IN ('eglise','plateforme_ordinaire','plateforme_urgence')),
  ADD COLUMN IF NOT EXISTS destination_rattachement_id UUID;
ALTER TABLE courriels_suppression_eglise
  ADD COLUMN IF NOT EXISTS type_courriel TEXT NOT NULL DEFAULT 'suppression';
ALTER TABLE courriels_suppression_eglise
  DROP CONSTRAINT IF EXISTS courriels_suppression_eglise_demande_id_destinataire_email_key;
CREATE UNIQUE INDEX IF NOT EXISTS idx_courriels_suppression_unique_type
  ON courriels_suppression_eglise (demande_id, destinataire_email, type_courriel);
