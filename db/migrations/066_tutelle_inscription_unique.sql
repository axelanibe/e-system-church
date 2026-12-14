-- Migration 066, tutelle après inscription unique, 13 décembre 2026.
-- Une église autonome garde le même compte, ses membres, ses finances
-- et son historique. La demande reste isolée jusqu'à acceptation.
-- Migration locale seulement. Ne pas appliquer sans le mot d'Axel
-- nommant la base et le contrôle.

ALTER TYPE rattachement_status ADD VALUE IF NOT EXISTS 'annulee';

ALTER TABLE rattachements
  ADD COLUMN IF NOT EXISTS origine TEXT NOT NULL DEFAULT 'code_eglise',
  ADD COLUMN IF NOT EXISTS demandeur_user_id UUID REFERENCES users (id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS message TEXT,
  ADD COLUMN IF NOT EXISTS decision_motif TEXT,
  ADD COLUMN IF NOT EXISTS transfert_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS annulee_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conname = 'rattachements_origine_check'
  ) THEN
    ALTER TABLE rattachements
      ADD CONSTRAINT rattachements_origine_check
      CHECK (origine IN ('inscription', 'code_eglise', 'code_tutelle'));
  END IF;
END $$;

-- Un seul dossier en attente par église demanderesse.
-- Un code de tutelle ne peut porter qu'une demande en attente.
-- Si des doublons anciens existent, la création échoue avant tout
-- écrasement. Leur nettoyage demande une décision explicite.
CREATE UNIQUE INDEX IF NOT EXISTS uq_rattachements_eglise_en_attente
  ON rattachements (church_id)
  WHERE status = 'en_attente';
CREATE UNIQUE INDEX IF NOT EXISTS uq_rattachements_code_tutelle_en_attente
  ON rattachements (code_tutelle_id)
  WHERE status = 'en_attente' AND code_tutelle_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_rattachements_mere_statut
  ON rattachements (parent_church_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_rattachements_eglise_statut
  ON rattachements (church_id, status, created_at DESC);

-- Notification dans l'application, séparée de la file push et SMS.
ALTER TABLE notifications
  ADD COLUMN IF NOT EXISTS type TEXT,
  ADD COLUMN IF NOT EXISTS reference_id UUID;
ALTER TABLE notifications DROP CONSTRAINT IF EXISTS notifications_canal_check;
ALTER TABLE notifications
  ADD CONSTRAINT notifications_canal_check
  CHECK (canal IN ('push', 'sms', 'application'));
CREATE INDEX IF NOT EXISTS idx_notifications_type_reference
  ON notifications (type, reference_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_application_reference_user
  ON notifications (church_id, user_id, type, reference_id)
  WHERE canal = 'application' AND user_id IS NOT NULL AND reference_id IS NOT NULL;
