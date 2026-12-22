-- Migration 112, type d'activité Publier, 21 décembre 2026.
-- Sépare activité et culte. Anciennes activités gardent Activité.
ALTER TABLE activites
    ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'Activité';
