-- Migration 056 — finition chaîne de prière, 13 décembre 2026.
-- Créneaux de 30 ou 60 minutes selon le programme du jour (054),
-- rappel choisi par le fidèle, notification programmée.
-- Idempotente. Ne pas appliquer sans le mot d'Axel nommant la base.

ALTER TABLE creneaux_priere ADD COLUMN IF NOT EXISTS minute SMALLINT NOT NULL DEFAULT 0
  CHECK (minute IN (0, 30));
ALTER TABLE creneaux_priere ADD COLUMN IF NOT EXISTS rappel_minutes INTEGER
  CHECK (rappel_minutes IS NULL OR rappel_minutes IN (15, 30, 60));

-- L'unicité du créneau tient compte de la minute. L'unicité
-- membre-jour de la 042 reste, un créneau par membre et par jour.
ALTER TABLE creneaux_priere DROP CONSTRAINT IF EXISTS uq_creneaux_priere_creneau;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'uq_creneaux_priere_creneau_minute'
  ) THEN
    ALTER TABLE creneaux_priere
      ADD CONSTRAINT uq_creneaux_priere_creneau_minute
      UNIQUE (church_id, jour, heure, minute);
  END IF;
END $$;

ALTER TABLE notifications ADD COLUMN IF NOT EXISTS envoyer_le TIMESTAMPTZ;
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS type TEXT;
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS reference_id UUID;
ALTER TABLE notifications DROP CONSTRAINT IF EXISTS notifications_statut_check;
ALTER TABLE notifications ADD CONSTRAINT notifications_statut_check
  CHECK (statut IN ('en_attente', 'en_cours', 'envoyee', 'echouee', 'non_configurée', 'annulee'));
CREATE INDEX IF NOT EXISTS idx_notifications_a_envoyer
  ON notifications (envoyer_le) WHERE statut = 'en_attente';
CREATE INDEX IF NOT EXISTS idx_chaine_programmes_church_jour
  ON chaine_priere_programmes (church_id, date_jour);
