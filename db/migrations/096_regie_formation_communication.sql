-- Migration 096, régie, formation, communication ciblée, 19 décembre 2026.
-- Base main 892f9bb, dernière migration 095.
-- Routes manquantes seulement, prédication préparation, louange
-- setlist et répétitions, campagnes ciblées, certificats formation.
-- Périmètre église strict, audit par les routes, aucune donnée réelle.
-- Idempotente. Miroir dans db/schema.sql.

CREATE TABLE IF NOT EXISTS preparations_predication (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id            UUID REFERENCES cultes (id) ON DELETE SET NULL,
    titre               TEXT NOT NULL,
    reference_biblique  TEXT,
    versets             TEXT,
    notes               TEXT,
    date_culte          DATE,
    statut              TEXT NOT NULL DEFAULT 'brouillon'
                        CHECK (statut IN ('brouillon','pret','projete','archive')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_preparations_predication_church
    ON preparations_predication (church_id, statut, date_culte);

CREATE TABLE IF NOT EXISTS programmes_louange (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    culte_id        UUID REFERENCES cultes (id) ON DELETE SET NULL,
    titre           TEXT NOT NULL,
    date_service    DATE,
    repetition_le   TIMESTAMPTZ,
    chants          TEXT,
    statut          TEXT NOT NULL DEFAULT 'brouillon'
                    CHECK (statut IN ('brouillon','repetition','pret','projete','archive')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_programmes_louange_church
    ON programmes_louange (church_id, statut, date_service);

CREATE TABLE IF NOT EXISTS campagnes_communication (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id           UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    titre               TEXT NOT NULL,
    message             TEXT NOT NULL,
    cible               TEXT NOT NULL DEFAULT 'tous'
                        CHECK (cible IN ('tous','membres','visiteurs','cellule','departement','annexes')),
    cible_detail        TEXT,
    canal               TEXT NOT NULL DEFAULT 'application'
                        CHECK (canal IN ('application','courriel','sms','whatsapp')),
    consentement_requis BOOLEAN NOT NULL DEFAULT TRUE,
    programmee_le       TIMESTAMPTZ,
    statut              TEXT NOT NULL DEFAULT 'brouillon'
                        CHECK (statut IN ('brouillon','programme','envoyee','annulee')),
    destinataires       INTEGER NOT NULL DEFAULT 0 CHECK (destinataires >= 0),
    lectures            INTEGER NOT NULL DEFAULT 0 CHECK (lectures >= 0),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_campagnes_communication_church
    ON campagnes_communication (church_id, statut, programmee_le);

CREATE TABLE IF NOT EXISTS certificats_formation (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cours_id        UUID REFERENCES cours_ecole (id) ON DELETE SET NULL,
    member_id       UUID NOT NULL REFERENCES members (id) ON DELETE CASCADE,
    titre           TEXT NOT NULL,
    reference       TEXT,
    date_emission   DATE NOT NULL DEFAULT CURRENT_DATE,
    statut          TEXT NOT NULL DEFAULT 'emis'
                    CHECK (statut IN ('emis','archive','revoque')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, reference)
);
CREATE INDEX IF NOT EXISTS idx_certificats_formation_church
    ON certificats_formation (church_id, member_id, statut);
