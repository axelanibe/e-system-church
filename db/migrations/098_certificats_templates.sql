-- Migration 098, certificats templates logiciel, 19 décembre 2026.
-- Base main 95c4406, migration 097 réservée pare-feu PR 282.
-- Modèles par église, registre numéroté, QR vérification.
-- Périmètre église strict, audit par les routes.
-- Idempotente. Miroir dans db/schema.sql.

CREATE TABLE IF NOT EXISTS certificats_modeles (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    usage           TEXT NOT NULL
                    CHECK (usage IN ('bapteme','anniversaire','mariage','diplome','promotion')),
    nom             TEXT NOT NULL,
    template        TEXT NOT NULL,
    configuration   JSONB NOT NULL DEFAULT '{}'::jsonb,
    defaut_usage    TEXT
                    CHECK (defaut_usage IS NULL OR defaut_usage = usage),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_certificats_modeles_church
    ON certificats_modeles (church_id, usage, updated_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_certificats_modele_defaut_unique
    ON certificats_modeles (church_id, defaut_usage)
    WHERE defaut_usage IS NOT NULL;

CREATE TABLE IF NOT EXISTS certificats_registre (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    modele_id       UUID REFERENCES certificats_modeles (id) ON DELETE SET NULL,
    member_id       UUID REFERENCES members (id) ON DELETE SET NULL,
    lot_id          UUID NOT NULL,
    usage           TEXT NOT NULL
                    CHECK (usage IN ('bapteme','anniversaire','mariage','diplome','promotion')),
    template        TEXT NOT NULL,
    numero          TEXT NOT NULL,
    jeton_verification UUID NOT NULL DEFAULT gen_random_uuid(),
    nom             TEXT NOT NULL,
    source          TEXT NOT NULL DEFAULT 'manuel'
                    CHECK (source IN ('compte','manuel','promotion')),
    promotion       TEXT,
    statut          TEXT NOT NULL DEFAULT 'emis'
                    CHECK (statut IN ('emis','imprime','remis','archive','revoque')),
    date_emission   DATE NOT NULL DEFAULT CURRENT_DATE,
    contenu         JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (numero),
    UNIQUE (jeton_verification)
);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_church
    ON certificats_registre (church_id, usage, statut, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_lot
    ON certificats_registre (church_id, lot_id);
CREATE INDEX IF NOT EXISTS idx_certificats_registre_numero
    ON certificats_registre (numero);

CREATE TABLE IF NOT EXISTS certificats_idempotence (
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    cle             TEXT NOT NULL,
    empreinte       TEXT NOT NULL,
    reponse         JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (church_id, cle)
);
