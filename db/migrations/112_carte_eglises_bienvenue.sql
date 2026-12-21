-- Migration 112, carte églises Bienvenue, 21 décembre 2026.
-- Annuaire consenti seulement. Visite prévue, entrée géofence et
-- scan accueil anti-doublon. Aucune coordonnée membre stockée.

CREATE TABLE IF NOT EXISTS bienvenue_visites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    visite_date DATE NOT NULL DEFAULT CURRENT_DATE,
    statut TEXT NOT NULL DEFAULT 'prevue'
        CHECK (statut IN ('prevue', 'arrivee', 'annulee')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, church_id, visite_date)
);
CREATE INDEX IF NOT EXISTS idx_bienvenue_visites_church_date
    ON bienvenue_visites (church_id, visite_date);

CREATE TABLE IF NOT EXISTS bienvenue_geofence_evenements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    evenement_date DATE NOT NULL DEFAULT CURRENT_DATE,
    type TEXT NOT NULL DEFAULT 'entree' CHECK (type IN ('entree')),
    distance_metres INTEGER NOT NULL CHECK (distance_metres >= 0),
    precision_metres INTEGER NOT NULL
        CHECK (precision_metres BETWEEN 1 AND 100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, church_id, evenement_date, type)
);
CREATE INDEX IF NOT EXISTS idx_bienvenue_geofence_church_date
    ON bienvenue_geofence_evenements (church_id, evenement_date);

CREATE TABLE IF NOT EXISTS bienvenue_qr_scans (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    jti_hash TEXT NOT NULL UNIQUE,
    user_id UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    scanne_par UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_bienvenue_qr_scans_church
    ON bienvenue_qr_scans (church_id, created_at DESC);
