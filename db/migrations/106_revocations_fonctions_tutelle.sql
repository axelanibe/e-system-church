-- Migration 106, révocation mère fonctions tutelle, 20 décembre 2026.
-- Motif, confirmation forte, urgence, contestation, historique.
-- Autonomie quotidienne tutelle préservée, aucune nomination mère.

CREATE TABLE IF NOT EXISTS revocations_fonctions_tutelle (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    mere_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
    tutelle_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES members(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    decide_par UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    mode TEXT NOT NULL CHECK (mode IN ('definitive', 'urgence')),
    statut TEXT NOT NULL DEFAULT 'active'
        CHECK (statut IN ('active', 'contestee', 'maintenue', 'annulee')),
    motif TEXT NOT NULL CHECK (char_length(motif) BETWEEN 3 AND 500),
    role_avant TEXT,
    fonction_avant TEXT,
    responsables_retires INT NOT NULL DEFAULT 0,
    acces_personnel_revoques INT NOT NULL DEFAULT 0,
    sessions_projection_revoquees INT NOT NULL DEFAULT 0,
    instantane JSONB NOT NULL DEFAULT '{}'::jsonb,
    contestation_motif TEXT,
    contestee_par UUID REFERENCES users(id) ON DELETE SET NULL,
    contestee_le TIMESTAMPTZ,
    decision_motif TEXT,
    decidee_le TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_revocations_tutelle_historique
    ON revocations_fonctions_tutelle (tutelle_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_revocations_mere_historique
    ON revocations_fonctions_tutelle (mere_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_revocations_statut
    ON revocations_fonctions_tutelle (statut, created_at DESC);
