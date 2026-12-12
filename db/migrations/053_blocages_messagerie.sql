-- 053 — Blocages messagerie, lot 7 refonte (12 décembre 2026).
-- La table blocks existe depuis la 034, sans routes jusqu'ici.
-- Cette migration la garantit sur toutes les bases, interdit de se
-- bloquer soi-même et indexe la lecture par membre bloqué.
-- Idempotente. Jamais appliquée en production par ce lot.

CREATE TABLE IF NOT EXISTS blocks (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    blocker_id UUID NOT NULL,
    blocked_id UUID NOT NULL,
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (blocker_id, blocked_id, church_id)
);

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'blocks_pas_soi_meme'
  ) THEN
    ALTER TABLE blocks
      ADD CONSTRAINT blocks_pas_soi_meme CHECK (blocker_id <> blocked_id);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_blocks_blocker
    ON blocks (church_id, blocker_id);
CREATE INDEX IF NOT EXISTS idx_blocks_blocked
    ON blocks (church_id, blocked_id);
