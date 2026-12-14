-- Annulation abonnement église mère, accès jusqu'à fin de période.
-- Données gardées, lecture seule après expiration plus grâce 30 jours.
ALTER TABLE abonnements
  ADD COLUMN IF NOT EXISTS annulation_demandee_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS annulation_motif TEXT;
ALTER TABLE abonnements DROP CONSTRAINT IF EXISTS abonnements_statut_check;
ALTER TABLE abonnements
  ADD CONSTRAINT abonnements_statut_check
  CHECK (statut IN ('essai','actif','grace','expire','annule'));
CREATE TABLE IF NOT EXISTS demandes_support_abonnement (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id UUID REFERENCES users (id) ON DELETE SET NULL,
    sujet TEXT NOT NULL,
    message TEXT NOT NULL,
    statut TEXT NOT NULL DEFAULT 'ouverte' CHECK (statut IN ('ouverte','fermee')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_support_abonnement_church
    ON demandes_support_abonnement (church_id, created_at DESC);
