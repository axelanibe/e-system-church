-- Migration 059, lot 8, correction des erreurs par l'église.
-- Locale seulement dans ce lot. Non appliquée. Ne pas appliquer sans
-- le mot d'Axel nommant la base et le contrôle.
--
-- Le code du lot 8 ne dépend pas de cette migration. L'historique des
-- corrections vit déjà dans audit_logs.details, en JSONB, avec motif,
-- avant et après. Cette migration ajoute seulement un index pour la
-- lecture de l'historique par entité et par identifiant.
-- Idempotente.

CREATE INDEX IF NOT EXISTS idx_audit_corrections_entite
    ON audit_logs (church_id, (details->>'entite'), (details->>'entite_id'), seq DESC)
    WHERE details ? 'entite_id';
