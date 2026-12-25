-- Migration 118, interface Culte unique, 24 décembre 2026.
-- Texte TV distinct de la note interne, assignation responsable.
-- Idempotente. Miroir dans db/schema.sql.

ALTER TABLE centre_accueil_demandes
  ADD COLUMN IF NOT EXISTS texte_tv TEXT
    CHECK (texte_tv IS NULL OR char_length(texte_tv) <= 160),
  ADD COLUMN IF NOT EXISTS assigne_a UUID
    REFERENCES users (id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_centre_accueil_assigne
    ON centre_accueil_demandes (church_id, assigne_a, statut);
