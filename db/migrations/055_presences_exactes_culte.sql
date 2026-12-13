-- Migration 055 — pointage exact par culte, règle Axel 13 décembre 2026.
-- Chaque culte son pointage séparé, un membre une fois par culte,
-- visiteurs comptés séparément, Écodim rattaché au culte.
-- Idempotente. Ne pas appliquer sans le mot d'Axel nommant la base.

CREATE TABLE IF NOT EXISTS visiteurs_culte (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id UUID NOT NULL REFERENCES cultes (id) ON DELETE CASCADE,
    nom TEXT,
    telephone TEXT,
    pointe_par UUID REFERENCES users (id) ON DELETE SET NULL,
    pointe_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_visiteurs_culte
    ON visiteurs_culte (church_id, culte_id);

ALTER TABLE checkins_enfants ADD COLUMN IF NOT EXISTS culte_id
    UUID REFERENCES cultes (id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_checkins_enfants_culte
    ON checkins_enfants (church_id, culte_id);
