-- Migration 101, code visible de réinitialisation par courriel.
-- Code 6 chiffres, hash SHA-256 salé par utilisateur seulement.
-- Aucun code en clair en base ni dans les journaux.
-- Expiration jeton 1 heure, usage unique, tentatives comptées.
ALTER TABLE auth_tokens ADD COLUMN IF NOT EXISTS code_hash TEXT;
ALTER TABLE auth_tokens ADD COLUMN IF NOT EXISTS code_attempts INT NOT NULL DEFAULT 0;
