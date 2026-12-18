-- Migration 089 — Import général (groupes, finances, reçus, cultes,
-- annexes), 18 décembre 2026. Idempotente.
-- Numéro choisi après contrôle des PR parallèles : 088 pris par la
-- PR 262 (logiciel), 087 dernier sur main 92d3a89.
-- L'import membres existant (imports_membres, migration 015) n'est pas
-- touché. Aucune donnée réelle modifiée par cette migration.

CREATE TABLE IF NOT EXISTS imports_generaux (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id      UUID REFERENCES users (id) ON DELETE SET NULL,
    type         TEXT NOT NULL
                 CHECK (type IN ('groupes','finances','recus','cultes','annexes')),
    nom_fichier  TEXT NOT NULL,
    total_lignes INTEGER NOT NULL DEFAULT 0,
    crees        INTEGER NOT NULL DEFAULT 0,
    ignores      INTEGER NOT NULL DEFAULT 0,
    erreurs      JSONB NOT NULL DEFAULT '[]'::jsonb,
    totaux       JSONB NOT NULL DEFAULT '{}'::jsonb,
    statut       TEXT NOT NULL DEFAULT 'termine'
                 CHECK (statut IN ('termine','partiel','echoue','annule')),
    annule_le    TIMESTAMPTZ,
    annule_par   UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_imports_generaux_church
    ON imports_generaux (church_id, created_at DESC);

-- Lignes réellement créées par un lot : base de l'annulation, qui ne
-- supprime que ces lignes, jamais des données préexistantes.
CREATE TABLE IF NOT EXISTS import_lignes_creees (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    import_id   UUID NOT NULL REFERENCES imports_generaux (id) ON DELETE CASCADE,
    church_id   UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    table_cible TEXT NOT NULL,
    ligne_id    UUID NOT NULL,
    ordre       INTEGER NOT NULL DEFAULT 0,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_import_lignes_import
    ON import_lignes_creees (import_id, ordre DESC);

-- Justificatifs de reçus importés (PDF ou image, champs relus).
-- Empreinte SHA-256 du fichier : un même fichier ne rentre pas deux fois
-- dans la même église.
CREATE TABLE IF NOT EXISTS recus_justificatifs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    import_id       UUID REFERENCES imports_generaux (id) ON DELETE SET NULL,
    empreinte       TEXT NOT NULL,
    nom_fichier     TEXT NOT NULL,
    reference       TEXT,
    montant_fcfa    INTEGER CHECK (montant_fcfa IS NULL OR montant_fcfa > 0),
    date_recu       DATE,
    membre_nom      TEXT,
    member_id       UUID REFERENCES members (id) ON DELETE SET NULL,
    contribution_id UUID REFERENCES contributions (id) ON DELETE SET NULL,
    depense_id      UUID REFERENCES depenses (id) ON DELETE SET NULL,
    statut          TEXT NOT NULL DEFAULT 'rattache'
                    CHECK (statut IN ('rattache','cree','ignore')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, empreinte)
);
CREATE INDEX IF NOT EXISTS idx_recus_justificatifs_church
    ON recus_justificatifs (church_id, created_at DESC);

-- Soldes d'ouverture importés : écriture de caisse dédiée, distincte
-- des saisies manuelles et des écritures automatiques existantes.
ALTER TABLE caisse_mouvements
    DROP CONSTRAINT IF EXISTS caisse_mouvements_source_check;
ALTER TABLE caisse_mouvements
    ADD CONSTRAINT caisse_mouvements_source_check
    CHECK (source IN ('manuelle','contribution','depense','solde_ouverture'));
