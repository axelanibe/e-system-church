-- Migration 095, durcissement réinitialisation par courriel.
-- Limites persistantes par courriel et par adresse IP.
-- Seules des empreintes SHA-256 sont conservées.
-- Aucun courriel, aucune adresse IP et aucun jeton en clair.
-- Purge applicative après 24 heures. Idempotente.

CREATE TABLE IF NOT EXISTS password_reset_requests (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email_hash   TEXT NOT NULL,
    ip_hash      TEXT NOT NULL,
    requested_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_password_reset_requests_email_time
    ON password_reset_requests (email_hash, requested_at DESC);
CREATE INDEX IF NOT EXISTS idx_password_reset_requests_ip_time
    ON password_reset_requests (ip_hash, requested_at DESC);
CREATE INDEX IF NOT EXISTS idx_password_reset_requests_time
    ON password_reset_requests (requested_at);
