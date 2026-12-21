-- Migration 111, logo église durable.
-- Le disque Render est éphémère. Le logo compressé, 512 px maximum,
-- vit en base et survit aux redéploiements. L'URL publique reste
-- /logos/<fichier>, nom unique à chaque changement, cache immuable.

CREATE TABLE IF NOT EXISTS eglise_logos (
  fichier TEXT PRIMARY KEY
    CHECK (fichier ~ '^[A-Za-z0-9._-]+$'),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  type_mime TEXT NOT NULL CHECK (type_mime IN ('image/png', 'image/jpeg')),
  octets BYTEA NOT NULL CHECK (octet_length(octets) BETWEEN 1 AND 3145728),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_eglise_logos_church
  ON eglise_logos (church_id, created_at DESC);
