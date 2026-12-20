-- Contenu projection tablette durable en base, survit redéploiements Render.
ALTER TABLE projection_tablette_demandes
  ADD COLUMN IF NOT EXISTS contenu BYTEA;
