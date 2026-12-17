-- Migration 076, stockage partagé smart.
ALTER TABLE enseignements_audio_limites
  ADD COLUMN IF NOT EXISTS reserve_octets BIGINT NOT NULL DEFAULT 0
  CHECK (reserve_octets >= 0 AND reserve_octets <= limite_octets);
CREATE TABLE IF NOT EXISTS enseignements_audio_demandes_espace (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  mere_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  demande_octets BIGINT NOT NULL CHECK (demande_octets > 0),
  statut TEXT NOT NULL DEFAULT 'en_attente'
    CHECK (statut IN ('en_attente','acceptee','refusee')),
  demande_par UUID REFERENCES users(id) ON DELETE SET NULL,
  repondu_par UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_demandes_espace_mere
  ON enseignements_audio_demandes_espace(mere_id, statut, created_at DESC);
