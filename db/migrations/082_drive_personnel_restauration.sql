-- 082_drive_personnel_restauration.sql
-- Drive personnel membre, état erreurs et préférences.
-- Aucune colonne church_id ici, sauvegarde église ne copie jamais personnel.

ALTER TABLE drive_connexions
  ADD COLUMN IF NOT EXISTS derniere_tentative_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS dernier_statut TEXT NOT NULL DEFAULT 'jamais',
  ADD COLUMN IF NOT EXISTS derniere_erreur TEXT;

CREATE TABLE IF NOT EXISTS drive_connexions_personnelles (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  jeton_chiffre TEXT NOT NULL,
  jeton_iv TEXT NOT NULL,
  jeton_tag TEXT NOT NULL,
  email_compte TEXT NOT NULL,
  dossier_id TEXT,
  connecte_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  derniere_synchro_at TIMESTAMPTZ,
  derniere_tentative_at TIMESTAMPTZ,
  dernier_statut TEXT NOT NULL DEFAULT 'jamais',
  derniere_erreur TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS drive_preferences_personnelles (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  sauvegarde_frequence TEXT NOT NULL DEFAULT 'jamais'
    CHECK (sauvegarde_frequence IN ('jamais', 'quotidienne', 'hebdomadaire')),
  sauvegarde_heure TEXT NOT NULL DEFAULT '06:00'
    CHECK (sauvegarde_heure ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
