-- Migration 090 — Personnel et paie (pasteurs déclarés et payés),
-- 18 décembre 2026. Idempotente.
-- Base main 6e3f728, dernière migration 089 (import général).
-- Aucun taux, aucune retenue, aucun calcul légal inventé : avantages
-- et retenues sont des lignes déclarées par l'église, le net est la
-- seule arithmétique (brut + avantages - retenues déclarées).
-- Accès confidentiel côté routes : admin_eglise et tresorier, membre
-- limité à ses propres bulletins. Aucune donnée réelle modifiée.

CREATE TABLE IF NOT EXISTS personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id       UUID REFERENCES members (id) ON DELETE SET NULL,
    nom             TEXT NOT NULL,
    fonction        TEXT NOT NULL DEFAULT 'Pasteur',
    statut_contrat  TEXT NOT NULL DEFAULT 'employe'
                    CHECK (statut_contrat IN ('employe','prestataire','benevole')),
    pays            TEXT,
    identifiant_declaration TEXT,
    date_entree     DATE,
    date_sortie     DATE,
    actif           BOOLEAN NOT NULL DEFAULT TRUE,
    notes           TEXT,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (date_sortie IS NULL OR date_entree IS NULL OR date_sortie >= date_entree)
);
CREATE INDEX IF NOT EXISTS idx_personnel_church
    ON personnel (church_id, actif, nom);
CREATE UNIQUE INDEX IF NOT EXISTS idx_personnel_membre_unique
    ON personnel (church_id, member_id) WHERE member_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS contrats_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id    UUID NOT NULL REFERENCES personnel (id) ON DELETE CASCADE,
    type_contrat    TEXT NOT NULL DEFAULT 'cdi'
                    CHECK (type_contrat IN ('cdi','cdd','prestation','benevolat','autre')),
    date_debut      DATE NOT NULL,
    date_fin        DATE,
    salaire_brut_fcfa INTEGER NOT NULL DEFAULT 0 CHECK (salaire_brut_fcfa >= 0),
    devise          TEXT NOT NULL DEFAULT 'FCFA',
    periodicite     TEXT NOT NULL DEFAULT 'mensuelle'
                    CHECK (periodicite IN ('mensuelle','hebdomadaire','ponctuelle')),
    -- Lignes déclarées par l'église : [{"libelle":"Logement","montant":50000}]
    avantages       JSONB NOT NULL DEFAULT '[]'::jsonb,
    retenues        JSONB NOT NULL DEFAULT '[]'::jsonb,
    statut          TEXT NOT NULL DEFAULT 'actif'
                    CHECK (statut IN ('actif','suspendu','termine')),
    notes           TEXT,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (date_fin IS NULL OR date_fin >= date_debut)
);
CREATE INDEX IF NOT EXISTS idx_contrats_personnel
    ON contrats_personnel (church_id, personnel_id, statut);
-- Un seul contrat actif par personne : terminer l'ancien avant le nouveau.
CREATE UNIQUE INDEX IF NOT EXISTS idx_contrats_actif_unique
    ON contrats_personnel (personnel_id) WHERE statut = 'actif';

CREATE TABLE IF NOT EXISTS paies_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id    UUID NOT NULL REFERENCES personnel (id) ON DELETE CASCADE,
    contrat_id      UUID REFERENCES contrats_personnel (id) ON DELETE SET NULL,
    periode         TEXT NOT NULL CHECK (periode ~ '^[0-9]{4}-[0-9]{2}$'),
    date_paiement   DATE,
    salaire_brut_fcfa INTEGER NOT NULL DEFAULT 0 CHECK (salaire_brut_fcfa >= 0),
    total_avantages_fcfa INTEGER NOT NULL DEFAULT 0 CHECK (total_avantages_fcfa >= 0),
    total_retenues_fcfa  INTEGER NOT NULL DEFAULT 0 CHECK (total_retenues_fcfa >= 0),
    net_a_payer_fcfa     INTEGER NOT NULL DEFAULT 0 CHECK (net_a_payer_fcfa >= 0),
    devise          TEXT NOT NULL DEFAULT 'FCFA',
    -- Instantané des lignes au moment de la paie, jamais recalculé après.
    lignes          JSONB NOT NULL DEFAULT '{"avantages":[],"retenues":[]}'::jsonb,
    mode_paiement   TEXT CHECK (mode_paiement IS NULL OR mode_paiement IN
                    ('especes','wave','orange_money','mtn_momo','virement','cheque')),
    statut          TEXT NOT NULL DEFAULT 'brouillon'
                    CHECK (statut IN ('brouillon','validee','payee','annulee')),
    bulletin_numero TEXT,
    depense_id      UUID REFERENCES depenses (id) ON DELETE SET NULL,
    valide_par      UUID REFERENCES users (id) ON DELETE SET NULL,
    paye_par        UUID REFERENCES users (id) ON DELETE SET NULL,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_paies_personnel
    ON paies_personnel (church_id, periode, statut);
-- Une paie vivante par personne et par période, doublon refusé.
CREATE UNIQUE INDEX IF NOT EXISTS idx_paies_periode_unique
    ON paies_personnel (church_id, personnel_id, periode)
    WHERE statut <> 'annulee';
CREATE UNIQUE INDEX IF NOT EXISTS idx_paies_bulletin_unique
    ON paies_personnel (church_id, bulletin_numero)
    WHERE bulletin_numero IS NOT NULL;

CREATE TABLE IF NOT EXISTS declarations_personnel (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id       UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    periode         TEXT NOT NULL CHECK (periode ~ '^[0-9]{4}(-[0-9]{2})?$'),
    pays            TEXT NOT NULL,
    -- Libellé libre choisi par l'église selon son pays, aucun organisme
    -- ni taux imposé par la plateforme.
    type_declaration TEXT NOT NULL,
    statut          TEXT NOT NULL DEFAULT 'a_preparer'
                    CHECK (statut IN ('a_preparer','preparee','deposee')),
    date_limite     DATE,
    date_depot      DATE,
    reference       TEXT,
    -- Instantané des totaux de la période au moment de la préparation.
    totaux          JSONB NOT NULL DEFAULT '{}'::jsonb,
    notes           TEXT,
    created_by      UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, periode, type_declaration)
);
CREATE INDEX IF NOT EXISTS idx_declarations_personnel
    ON declarations_personnel (church_id, periode, statut);
