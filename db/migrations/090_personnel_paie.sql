-- Migration 090 — Personnel et paie (pasteurs, employés,
-- prestataires, bénévoles), 18 décembre 2026. Idempotente.
-- Base main 377ee99, dernière migration 089 (import général).
-- Salaires confidentiels : accès serveur admin_eglise, super_admin,
-- tresorier seulement. Aucun taux inventé : retenues et règles du
-- pays saisies par l'église, rien calculé sans règle validée.
-- Paie validée : une seule écriture Finances (depenses), caisse
-- écrite une seule fois quand toutes les lignes sont payées.
-- Aucune donnée réelle modifiée par cette migration.

CREATE TABLE IF NOT EXISTS personnel_paie (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id        UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    member_id        UUID REFERENCES members (id) ON DELETE SET NULL,
    nom              TEXT NOT NULL,
    type             TEXT NOT NULL
                     CHECK (type IN ('pasteur','employe','prestataire','benevole')),
    fonction         TEXT NOT NULL DEFAULT '',
    email            TEXT,
    telephone        TEXT,
    contrat_type     TEXT NOT NULL DEFAULT '',
    contrat_statut   TEXT NOT NULL DEFAULT 'a_signer'
                     CHECK (contrat_statut IN ('a_signer','signe','a_renouveler','facture_recue','termine')),
    contrat_debut    DATE,
    contrat_fin      DATE,
    temps            TEXT NOT NULL DEFAULT '',
    lieu             TEXT NOT NULL DEFAULT '',
    declaration      TEXT NOT NULL DEFAULT '',
    mode_paiement    TEXT
                     CHECK (mode_paiement IS NULL OR mode_paiement IN
                       ('especes','wave','orange_money','mtn_momo','virement','cheque')),
    base_fcfa        INTEGER NOT NULL DEFAULT 0 CHECK (base_fcfa >= 0),
    avantages_fcfa   INTEGER NOT NULL DEFAULT 0 CHECK (avantages_fcfa >= 0),
    retenues_fcfa    INTEGER NOT NULL DEFAULT 0 CHECK (retenues_fcfa >= 0),
    avantages        JSONB NOT NULL DEFAULT '[]'::jsonb,
    documents        JSONB NOT NULL DEFAULT '[]'::jsonb,
    conges_restants  INTEGER NOT NULL DEFAULT 0 CHECK (conges_restants >= 0),
    actif            BOOLEAN NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (retenues_fcfa <= base_fcfa + avantages_fcfa),
    CHECK (type <> 'benevole' OR base_fcfa = 0)
);
CREATE INDEX IF NOT EXISTS idx_personnel_paie_church
    ON personnel_paie (church_id, actif, type, nom);

CREATE TABLE IF NOT EXISTS paies_mensuelles (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    annee          INTEGER NOT NULL CHECK (annee BETWEEN 2000 AND 2100),
    mois           INTEGER NOT NULL CHECK (mois BETWEEN 1 AND 12),
    statut         TEXT NOT NULL DEFAULT 'brouillon'
                   CHECK (statut IN ('brouillon','validee')),
    date_paie      DATE,
    depense_id     UUID REFERENCES depenses (id) ON DELETE SET NULL,
    validee_par    UUID REFERENCES users (id) ON DELETE SET NULL,
    validee_le     TIMESTAMPTZ,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, annee, mois)
);
CREATE INDEX IF NOT EXISTS idx_paies_mensuelles_church
    ON paies_mensuelles (church_id, annee DESC, mois DESC);
-- Une paie, une seule écriture Finances, jamais partagée.
CREATE UNIQUE INDEX IF NOT EXISTS idx_paies_mensuelles_depense_unique
    ON paies_mensuelles (depense_id) WHERE depense_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS paie_lignes (
    id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    paie_id        UUID NOT NULL REFERENCES paies_mensuelles (id) ON DELETE CASCADE,
    church_id      UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id   UUID NOT NULL REFERENCES personnel_paie (id) ON DELETE RESTRICT,
    nom            TEXT NOT NULL,
    type           TEXT NOT NULL
                   CHECK (type IN ('pasteur','employe','prestataire','benevole')),
    fonction       TEXT NOT NULL DEFAULT '',
    mode_paiement  TEXT
                   CHECK (mode_paiement IS NULL OR mode_paiement IN
                     ('especes','wave','orange_money','mtn_momo','virement','cheque')),
    base_fcfa      INTEGER NOT NULL DEFAULT 0 CHECK (base_fcfa >= 0),
    avantages_fcfa INTEGER NOT NULL DEFAULT 0 CHECK (avantages_fcfa >= 0),
    retenues_fcfa  INTEGER NOT NULL DEFAULT 0 CHECK (retenues_fcfa >= 0),
    net_fcfa       INTEGER NOT NULL DEFAULT 0 CHECK (net_fcfa >= 0),
    paye           BOOLEAN NOT NULL DEFAULT FALSE,
    paye_le        TIMESTAMPTZ,
    bulletin_envoye_le TIMESTAMPTZ,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (paie_id, personnel_id),
    CHECK (net_fcfa = base_fcfa + avantages_fcfa - retenues_fcfa)
);
CREATE INDEX IF NOT EXISTS idx_paie_lignes_paie
    ON paie_lignes (paie_id, nom);
CREATE INDEX IF NOT EXISTS idx_paie_lignes_personnel
    ON paie_lignes (personnel_id, created_at DESC);

CREATE TABLE IF NOT EXISTS paie_conges (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id    UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    personnel_id UUID NOT NULL REFERENCES personnel_paie (id) ON DELETE CASCADE,
    debut        DATE NOT NULL,
    fin          DATE NOT NULL,
    motif        TEXT NOT NULL DEFAULT '',
    statut       TEXT NOT NULL DEFAULT 'demande'
                 CHECK (statut IN ('demande','valide','refuse')),
    decide_par   UUID REFERENCES users (id) ON DELETE SET NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (fin >= debut)
);
CREATE INDEX IF NOT EXISTS idx_paie_conges_personnel
    ON paie_conges (personnel_id, debut DESC);

-- Règles du pays saisies par l'église. Aucun taux prérempli,
-- aucun organisme imposé. Validation par son comptable.
CREATE TABLE IF NOT EXISTS paie_regles_pays (
    church_id        UUID PRIMARY KEY REFERENCES churches (id) ON DELETE CASCADE,
    pays             TEXT NOT NULL DEFAULT '',
    devise           TEXT NOT NULL DEFAULT 'FCFA',
    organisme_social TEXT NOT NULL DEFAULT '',
    impot_libelle    TEXT NOT NULL DEFAULT '',
    comptable_email  TEXT,
    notes            TEXT NOT NULL DEFAULT '',
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS paie_declarations (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id  UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type       TEXT NOT NULL
               CHECK (type IN ('personnel','cotisations','impots','rapport_annuel','autre')),
    titre      TEXT NOT NULL,
    periode    TEXT NOT NULL DEFAULT '',
    statut     TEXT NOT NULL DEFAULT 'a_faire'
               CHECK (statut IN ('a_faire','fait','pret')),
    echeance   DATE,
    organisme  TEXT NOT NULL DEFAULT '',
    note       TEXT NOT NULL DEFAULT '',
    fait_le    TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_paie_declarations_church
    ON paie_declarations (church_id, statut, echeance);
