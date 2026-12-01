-- 044_groupes_temporaires_bapteme.sql — Groupes permanents / temporaires
-- et groupe automatique du cours de baptême (tranche T1, maquette admin
-- ESC, 30 novembre 2026).
--
-- (1) conversations : un groupe peut être permanent (défaut, sans fin)
-- ou temporaire, avec une date de fin calculée par le serveur à la
-- création (création + durée en mois). Un groupe expiré est masqué à
-- la lecture par les routes (filtre date_fin) et supprimé, avec ses
-- messages, par le balayage horaire de la sauvegarde auto
-- (confiance.ts) : aucune écriture en base lors d'une lecture.
-- cours_ecole_id relie le groupe automatique d'un cours de baptême à
-- son cours (recherche du groupe existant à l'inscription) ; sans
-- index unique, pour qu'une nouvelle inscription après expiration
-- puisse créer un groupe frais alors que l'ancien, expiré, existe
-- encore en base avant le balayage.
-- (2) cours_ecole : un cours peut être marqué cours de baptême
-- (est_bapteme), avec la durée du groupe créé à chaque inscription
-- (permanent, ou temporaire de groupe_duree_mois mois, 3 par défaut).
--
-- Idempotente (IF NOT EXISTS, gardes DO). Miroir : aucune, le schéma
-- initial ne reflète pas les migrations (voir db/migrations/README.md).

ALTER TABLE IF EXISTS conversations
    ADD COLUMN IF NOT EXISTS duree_type TEXT NOT NULL DEFAULT 'permanent'
        CHECK (duree_type IN ('permanent', 'temporaire'));
ALTER TABLE IF EXISTS conversations
    ADD COLUMN IF NOT EXISTS date_fin TIMESTAMPTZ;
ALTER TABLE IF EXISTS conversations
    ADD COLUMN IF NOT EXISTS cours_ecole_id UUID
        REFERENCES cours_ecole (id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_conversations_date_fin
    ON conversations (date_fin) WHERE date_fin IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_conversations_cours_ecole
    ON conversations (cours_ecole_id) WHERE cours_ecole_id IS NOT NULL;

ALTER TABLE IF EXISTS cours_ecole
    ADD COLUMN IF NOT EXISTS est_bapteme BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE IF EXISTS cours_ecole
    ADD COLUMN IF NOT EXISTS groupe_duree_type TEXT NOT NULL DEFAULT 'temporaire'
        CHECK (groupe_duree_type IN ('permanent', 'temporaire'));
ALTER TABLE IF EXISTS cours_ecole
    ADD COLUMN IF NOT EXISTS groupe_duree_mois INT NOT NULL DEFAULT 3
        CHECK (groupe_duree_mois BETWEEN 1 AND 24);
