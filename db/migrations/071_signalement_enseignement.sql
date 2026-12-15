-- Migration 071, signalement enseignement, 15 décembre 2026.
-- Idempotente. À appliquer après 070, mot Axel requis.
ALTER TABLE reports DROP CONSTRAINT IF EXISTS reports_target_type_check;
ALTER TABLE reports ADD CONSTRAINT reports_target_type_check
  CHECK (target_type IN ('message', 'conversation', 'user', 'enseignement'));
