-- Migration 069, cultes, visiteurs et Écodim, maquette validée.
-- Culte : heure de fin explicite, dirigeant, programmation
-- (récurrent ou date), libellé de type libre.
-- Visiteur : lieu d'habitation, salutation, suivi, responsable,
-- culte de venue. Enfants Écodim : liste par église, présence
-- rattachée au culte. Idempotente.

ALTER TABLE cultes ADD COLUMN IF NOT EXISTS date_heure_fin TIMESTAMPTZ;
ALTER TABLE cultes ADD COLUMN IF NOT EXISTS dirigeant TEXT;
ALTER TABLE cultes ADD COLUMN IF NOT EXISTS programmation TEXT DEFAULT 'date';
ALTER TABLE cultes ADD COLUMN IF NOT EXISTS type_libelle TEXT;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'cultes_programmation_check'
          AND conrelid = 'cultes'::regclass
    ) THEN
        ALTER TABLE cultes ADD CONSTRAINT cultes_programmation_check
            CHECK (programmation IN ('recurrent', 'date'));
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'cultes_fin_apres_debut_check'
          AND conrelid = 'cultes'::regclass
    ) THEN
        ALTER TABLE cultes ADD CONSTRAINT cultes_fin_apres_debut_check
            CHECK (date_heure_fin IS NULL OR date_heure_fin > date_heure);
    END IF;
END $$;

ALTER TABLE visiteurs ADD COLUMN IF NOT EXISTS lieu_habitation TEXT;
ALTER TABLE visiteurs ADD COLUMN IF NOT EXISTS salue BOOLEAN DEFAULT FALSE;
ALTER TABLE visiteurs ADD COLUMN IF NOT EXISTS suivi TEXT DEFAULT 'aucun';
ALTER TABLE visiteurs ADD COLUMN IF NOT EXISTS responsable_member_id
    UUID REFERENCES members (id) ON DELETE SET NULL;
ALTER TABLE visiteurs ADD COLUMN IF NOT EXISTS culte_id
    UUID REFERENCES cultes (id) ON DELETE SET NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'visiteurs_suivi_check'
          AND conrelid = 'visiteurs'::regclass
    ) THEN
        ALTER TABLE visiteurs ADD CONSTRAINT visiteurs_suivi_check
            CHECK (suivi IN ('aucun', 'appel', 'message', 'visite'));
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_visiteurs_culte
    ON visiteurs (church_id, culte_id);
CREATE INDEX IF NOT EXISTS idx_visiteurs_responsable
    ON visiteurs (church_id, responsable_member_id);

CREATE TABLE IF NOT EXISTS enfants_ecodim (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom        TEXT NOT NULL,
    classe     TEXT,
    parent_nom TEXT,
    telephone  TEXT,
    present    BOOLEAN DEFAULT FALSE,
    culte_id   UUID REFERENCES cultes (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_enfants_ecodim_church
    ON enfants_ecodim (church_id, created_at);
CREATE INDEX IF NOT EXISTS idx_enfants_ecodim_culte
    ON enfants_ecodim (church_id, culte_id);
