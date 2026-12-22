-- 111_depot_rapport_pays.sql — Dépôt rapport modèle pays propre.
-- SYCEBNL Côte d'Ivoire seulement, Canada T3010, autres modèles nommés.
ALTER TABLE depots_sycebnl ADD COLUMN IF NOT EXISTS pays_iso TEXT;
ALTER TABLE depots_sycebnl ADD COLUMN IF NOT EXISTS modele_code TEXT;
ALTER TABLE depots_sycebnl ADD COLUMN IF NOT EXISTS fin_exercice DATE;
CREATE TABLE IF NOT EXISTS depots_rapport_historique (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  exercice INT NOT NULL,
  pays_iso TEXT,
  modele_code TEXT,
  statut TEXT NOT NULL,
  date_depot DATE,
  reference TEXT,
  fin_exercice DATE,
  auteur_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS depots_rapport_historique_eglise_idx
  ON depots_rapport_historique (church_id, exercice, created_at DESC);
