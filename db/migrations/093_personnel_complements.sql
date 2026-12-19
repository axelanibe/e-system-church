-- Migration 093, Personnel, contenu manquant, 19 décembre 2026.
-- Base main 5313bb8. Migration 092 réservée au rapport pays.
-- Accès nommé lecture ou gestion, congés, documents archivés,
-- règles pays déclarées par l'église. Aucun solde, aucun taux,
-- aucun organisme, aucune loi inventés par la plateforme.
-- Idempotente. Aucune donnée réelle modifiée.

-- Accès nommé au module Personnel. Une ligne par attribution.
-- Révoquer garde la ligne, historique complet conservé.
-- Un seul accès actif par personne et par église.
CREATE TABLE IF NOT EXISTS acces_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    niveau          TEXT NOT NULL CHECK (niveau IN ('lecture','gestion')),
    statut          TEXT NOT NULL DEFAULT 'actif'
                    CHECK (statut IN ('actif','revoque')),
    motif           TEXT,
    attribue_par    UUID REFERENCES users (id) ON DELETE SET NULL,
    revoque_par     UUID REFERENCES users (id) ON DELETE SET NULL,
    revoque_le      TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_acces_personnel_church
    ON acces_personnel (church_id, statut, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_acces_personnel_actif_unique
    ON acces_personnel (church_id, user_id) WHERE statut = 'actif';

-- Registre des congés. Libellé libre déclaré par l'église.
-- Aucun droit, aucun solde calculé. Chevauchement refusé côté
-- routes pour les demandes et les congés approuvés.
CREATE TABLE IF NOT EXISTS conges_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id    UUID NOT NULL REFERENCES personnel (id) ON DELETE CASCADE,
    libelle         TEXT NOT NULL,
    date_debut      DATE NOT NULL,
    date_fin        DATE NOT NULL,
    statut          TEXT NOT NULL DEFAULT 'demande'
                    CHECK (statut IN ('demande','approuve','refuse','annule')),
    motif           TEXT,
    decide_par      UUID REFERENCES users (id) ON DELETE SET NULL,
    decide_le       TIMESTAMPTZ,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (date_fin >= date_debut)
);
CREATE INDEX IF NOT EXISTS idx_conges_personnel
    ON conges_personnel (church_id, personnel_id, date_debut);
CREATE INDEX IF NOT EXISTS idx_conges_personnel_periode
    ON conges_personnel (church_id, date_debut, date_fin);

-- Documents d'une personne, registre et archivage.
-- Accès gestion seulement côté routes, lecture nommée exclue.
CREATE TABLE IF NOT EXISTS documents_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id    UUID NOT NULL REFERENCES personnel (id) ON DELETE CASCADE,
    titre           TEXT NOT NULL,
    categorie       TEXT NOT NULL DEFAULT 'Autre',
    reference       TEXT,
    date_document   DATE,
    notes           TEXT,
    archive         BOOLEAN NOT NULL DEFAULT FALSE,
    archive_par     UUID REFERENCES users (id) ON DELETE SET NULL,
    archive_le      TIMESTAMPTZ,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_documents_personnel
    ON documents_personnel (church_id, personnel_id, archive, created_at DESC);

-- Règles pays déclarées par l'église, texte libre seulement.
-- La plateforme n'ajoute ni loi, ni taux, ni organisme.
CREATE TABLE IF NOT EXISTS regles_pays_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    pays            TEXT NOT NULL,
    titre           TEXT NOT NULL,
    description     TEXT NOT NULL,
    reference_declaree TEXT,
    date_effet      DATE,
    actif           BOOLEAN NOT NULL DEFAULT TRUE,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_regles_pays_personnel
    ON regles_pays_personnel (church_id, actif, pays, titre);
