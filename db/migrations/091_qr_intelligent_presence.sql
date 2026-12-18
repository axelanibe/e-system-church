-- Migration 091, QR intelligent de présence, 18 décembre 2026.
-- Base main 377ee99. Numéro 091 réservé après 090, personnel paie
-- en construction parallèle. Idempotente.
-- Session par culte, jeton signé renouvelé côté serveur, membre
-- reconnu, visiteur avec consentements séparés, unicité par culte,
-- borne USB HID et recherche accueil, doublons journalisés.
-- Aucune donnée personnelle dans le QR. Aucune donnée réelle touchée.

-- Zone église, invitation seulement, jamais preuve unique.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION
    CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION
    CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180);

CREATE TABLE IF NOT EXISTS sessions_qr_presence (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id UUID NOT NULL REFERENCES cultes (id) ON DELETE CASCADE,
    statut TEXT NOT NULL DEFAULT 'ouverte'
        CHECK (statut IN ('ouverte', 'pause', 'fermee')),
    generation INTEGER NOT NULL DEFAULT 1 CHECK (generation > 0),
    invitation_zone BOOLEAN NOT NULL DEFAULT TRUE,
    rayon_metres INTEGER NOT NULL DEFAULT 150
        CHECK (rayon_metres BETWEEN 50 AND 500),
    visiteurs_qr BOOLEAN NOT NULL DEFAULT TRUE,
    balise_entree BOOLEAN NOT NULL DEFAULT FALSE,
    ouverture_minutes_avant INTEGER NOT NULL DEFAULT 45
        CHECK (ouverture_minutes_avant BETWEEN 0 AND 240),
    fermeture_minutes_apres INTEGER NOT NULL DEFAULT 30
        CHECK (fermeture_minutes_apres BETWEEN 0 AND 240),
    ouverte_par UUID REFERENCES users (id) ON DELETE SET NULL,
    ouverte_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    fermee_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Une seule session active par culte, pause comprise.
CREATE UNIQUE INDEX IF NOT EXISTS idx_sessions_qr_active_culte
    ON sessions_qr_presence (culte_id)
    WHERE statut IN ('ouverte', 'pause');
CREATE INDEX IF NOT EXISTS idx_sessions_qr_church
    ON sessions_qr_presence (church_id, culte_id, created_at DESC);

-- Modes de pointage étendus, anciens modes gardés.
ALTER TABLE presences ADD COLUMN IF NOT EXISTS session_qr_id
    UUID REFERENCES sessions_qr_presence (id) ON DELETE SET NULL;
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'presences_mode_check'
          AND conrelid = 'presences'::regclass
    ) THEN
        ALTER TABLE presences DROP CONSTRAINT presences_mode_check;
    END IF;
    ALTER TABLE presences ADD CONSTRAINT presences_mode_check
        CHECK (mode IN ('manuel', 'liste', 'scan_qr', 'qr_intelligent',
                        'borne_usb', 'recherche_accueil'));
END $$;
CREATE INDEX IF NOT EXISTS idx_presences_session_qr
    ON presences (session_qr_id, pointe_at DESC);

-- Visiteur QR, consentements séparés, unicité par culte.
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS email TEXT;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS lieu_habitation TEXT;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS consentement_presence
    BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS consentement_suivi
    BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS consentement_compte
    BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS source TEXT
    NOT NULL DEFAULT 'accueil';
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS session_qr_id
    UUID REFERENCES sessions_qr_presence (id) ON DELETE SET NULL;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS visiteur_id
    UUID REFERENCES visiteurs (id) ON DELETE SET NULL;
ALTER TABLE visiteurs_culte ADD COLUMN IF NOT EXISTS empreinte_unicite TEXT;
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'visiteurs_culte_source_check'
          AND conrelid = 'visiteurs_culte'::regclass
    ) THEN
        ALTER TABLE visiteurs_culte ADD CONSTRAINT visiteurs_culte_source_check
            CHECK (source IN ('accueil', 'qr_intelligent', 'borne_usb'));
    END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS idx_visiteurs_culte_unicite_qr
    ON visiteurs_culte (culte_id, empreinte_unicite)
    WHERE empreinte_unicite IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_visiteurs_culte_session_qr
    ON visiteurs_culte (session_qr_id, pointe_at DESC);

-- Tentatives, doublons refusés comptés au bureau, anomalies visibles.
-- Aucun jeton, aucun code de carte conservé ici.
CREATE TABLE IF NOT EXISTS qr_presence_tentatives (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id UUID REFERENCES cultes (id) ON DELETE CASCADE,
    session_qr_id UUID REFERENCES sessions_qr_presence (id) ON DELETE SET NULL,
    type TEXT NOT NULL
        CHECK (type IN ('membre', 'visiteur', 'borne_usb', 'recherche_accueil')),
    resultat TEXT NOT NULL
        CHECK (resultat IN ('pointe', 'deja_pointe', 'refuse')),
    motif TEXT,
    member_id UUID REFERENCES members (id) ON DELETE SET NULL,
    visiteur_culte_id UUID REFERENCES visiteurs_culte (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_qr_tentatives_session
    ON qr_presence_tentatives (session_qr_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_qr_tentatives_culte
    ON qr_presence_tentatives (church_id, culte_id, resultat);
