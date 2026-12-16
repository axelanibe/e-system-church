-- 074 — État lu des notifications ciblées du fidèle.
-- La cloche ne compte que les notifications réelles non lues.
-- lue_at est posé quand le fidèle ouvre la notification,
-- jamais à la lecture de la liste. Idempotente.

ALTER TABLE notifications
    ADD COLUMN IF NOT EXISTS lue_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_notifications_non_lues
    ON notifications (church_id, user_id)
    WHERE lue_at IS NULL;
