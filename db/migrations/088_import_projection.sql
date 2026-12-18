-- 087 — Import projection : paroles de chants et versions bibliques.
-- Isolation stricte par church_id. Une annexe lit ses propres contenus
-- et ceux de ses ancêtres seulement quand partage_annexes est vrai.
-- cle_client rend chaque import idempotent dans une église. lot_id
-- permet d'annuler les lignes créées ou copiées par un lot propre.

CREATE TABLE IF NOT EXISTS recueils_projection (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom             TEXT NOT NULL CHECK (char_length(btrim(nom)) BETWEEN 1 AND 300),
    description     TEXT CHECK (description IS NULL OR char_length(description) <= 2000),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    source          TEXT CHECK (source IS NULL OR char_length(source) <= 500),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_recueils_projection_church
    ON recueils_projection (church_id, partage_annexes, nom);
CREATE INDEX IF NOT EXISTS idx_recueils_projection_lot
    ON recueils_projection (church_id, lot_id);

CREATE TABLE IF NOT EXISTS chants_projection (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    recueil_id      UUID REFERENCES recueils_projection (id) ON DELETE SET NULL,
    recueil         TEXT CHECK (recueil IS NULL OR char_length(recueil) <= 300),
    titre           TEXT NOT NULL CHECK (char_length(btrim(titre)) BETWEEN 1 AND 300),
    paroles         TEXT NOT NULL CHECK (char_length(btrim(paroles)) BETWEEN 1 AND 200000),
    auteur          TEXT CHECK (auteur IS NULL OR char_length(auteur) <= 300),
    copyright       TEXT CHECK (copyright IS NULL OR char_length(copyright) <= 1000),
    ccli            TEXT CHECK (ccli IS NULL OR char_length(ccli) <= 100),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    tonalite        TEXT CHECK (tonalite IS NULL OR char_length(tonalite) <= 40),
    source          TEXT CHECK (source IS NULL OR char_length(source) <= 500),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_chants_projection_church
    ON chants_projection (church_id, partage_annexes, titre);
CREATE INDEX IF NOT EXISTS idx_chants_projection_lot
    ON chants_projection (church_id, lot_id);
CREATE INDEX IF NOT EXISTS idx_chants_projection_recueil
    ON chants_projection (recueil_id);

CREATE TABLE IF NOT EXISTS versions_bible_importees (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    code            TEXT NOT NULL CHECK (char_length(btrim(code)) BETWEEN 1 AND 60),
    nom             TEXT NOT NULL CHECK (char_length(btrim(nom)) BETWEEN 1 AND 300),
    langue          TEXT CHECK (langue IS NULL OR char_length(langue) <= 40),
    licence         TEXT CHECK (licence IS NULL OR char_length(licence) <= 2000),
    partage_annexes BOOLEAN NOT NULL DEFAULT FALSE,
    cle_client      TEXT NOT NULL CHECK (char_length(cle_client) BETWEEN 1 AND 300),
    lot_id          TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, cle_client)
);
CREATE INDEX IF NOT EXISTS idx_versions_bible_importees_church
    ON versions_bible_importees (church_id, partage_annexes, code);
CREATE INDEX IF NOT EXISTS idx_versions_bible_importees_lot
    ON versions_bible_importees (church_id, lot_id);

CREATE TABLE IF NOT EXISTS versets_bible_importes (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    version_id UUID NOT NULL REFERENCES versions_bible_importees (id) ON DELETE CASCADE,
    livre      TEXT NOT NULL CHECK (char_length(btrim(livre)) BETWEEN 1 AND 100),
    chapitre   INT NOT NULL CHECK (chapitre BETWEEN 1 AND 200),
    verset     INT NOT NULL CHECK (verset BETWEEN 1 AND 500),
    texte      TEXT NOT NULL CHECK (char_length(btrim(texte)) BETWEEN 1 AND 10000),
    lot_id     TEXT CHECK (lot_id IS NULL OR char_length(lot_id) BETWEEN 1 AND 128),
    created_by UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (version_id, livre, chapitre, verset)
);
CREATE INDEX IF NOT EXISTS idx_versets_bible_importes_version
    ON versets_bible_importes (version_id, livre, chapitre, verset);
CREATE INDEX IF NOT EXISTS idx_versets_bible_importes_lot
    ON versets_bible_importes (church_id, lot_id);
