-- Migration 116, planificateur sauvegarde anti doublon.
ALTER TABLE eglise_parametres
  ADD COLUMN IF NOT EXISTS sauvegarde_auto_tentative_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS sauvegarde_auto_statut TEXT,
  ADD COLUMN IF NOT EXISTS sauvegarde_auto_erreur TEXT;
