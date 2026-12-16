-- 073 — Préférences de conversation par participant (maquette refonte
-- 15/12, onglet Clavardage fidèle) : épingler, archiver et silence des
-- notifications, propres à chaque participant, jamais partagés.
-- Le silence (notifications_muted) coupe les notifications push de la
-- conversation pour ce participant seulement ; il ne bloque pas
-- l'envoi — c'est muted_until (modération, migration 034) qui le fait.
-- Idempotente : ADD COLUMN IF NOT EXISTS.

ALTER TABLE conversation_participants
    ADD COLUMN IF NOT EXISTS pinned_at TIMESTAMPTZ;
ALTER TABLE conversation_participants
    ADD COLUMN IF NOT EXISTS archived_at TIMESTAMPTZ;
ALTER TABLE conversation_participants
    ADD COLUMN IF NOT EXISTS notifications_muted BOOLEAN NOT NULL DEFAULT false;
