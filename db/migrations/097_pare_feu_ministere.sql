-- Migration 097, pare-feu intelligent ministère, 19 décembre 2026.
-- Base b909af1, dernière migration 096.
-- Déclaration d'affiliation et nom de ministère sur l'église créée.
-- Demandes annexe ou distincte après blocage, tranchées par la
-- Plateforme. Aucun compte n'existe avant la décision d'acceptation.
-- Le mot de passe n'est gardé qu'en empreinte, jamais renvoyé.
-- Idempotente. Miroir dans db/schema.sql.

ALTER TABLE churches ADD COLUMN IF NOT EXISTS nom_ministere TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS affiliation_declaree TEXT
  CHECK (affiliation_declaree IS NULL
         OR affiliation_declaree IN ('independante', 'annexe', 'inconnu'));

CREATE INDEX IF NOT EXISTS idx_churches_racines_actives
    ON churches (status) WHERE parent_church_id IS NULL;

CREATE TABLE IF NOT EXISTS demandes_pare_feu_ministere (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    type                TEXT NOT NULL CHECK (type IN ('annexe', 'distincte')),
    statut              TEXT NOT NULL DEFAULT 'en_attente'
                        CHECK (statut IN ('en_attente', 'acceptee', 'refusee')),
    mere_id             UUID REFERENCES churches (id) ON DELETE SET NULL,
    niveau              TEXT NOT NULL CHECK (niveau IN ('exact', 'fort')),
    signaux             JSONB NOT NULL DEFAULT '[]'::jsonb,
    affiliation         TEXT NOT NULL DEFAULT 'inconnu'
                        CHECK (affiliation IN ('independante', 'annexe', 'inconnu')),
    eglise_nom          TEXT NOT NULL,
    nom_ministere       TEXT,
    nom_temple          TEXT,
    ville               TEXT NOT NULL,
    pays                TEXT,
    pays_iso            TEXT,
    adresse             TEXT,
    telephone_eglise    TEXT,
    courriel_eglise     TEXT,
    admin_nom           TEXT NOT NULL,
    admin_email         TEXT NOT NULL,
    admin_telephone     TEXT,
    mot_de_passe_hash   TEXT NOT NULL,
    membres_estimes     INTEGER CHECK (membres_estimes IS NULL OR membres_estimes >= 0),
    preuves             JSONB NOT NULL DEFAULT '[]'::jsonb,
    document_nom        TEXT,
    document_contenu    BYTEA,
    document_taille     INTEGER CHECK (document_taille IS NULL
                                       OR document_taille BETWEEN 0 AND 2097152),
    motif_refus         TEXT,
    decide_par          UUID REFERENCES users (id) ON DELETE SET NULL,
    decide_le           TIMESTAMPTZ,
    eglise_creee_id     UUID REFERENCES churches (id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_demandes_pare_feu_statut
    ON demandes_pare_feu_ministere (statut, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_demandes_pare_feu_mere
    ON demandes_pare_feu_ministere (mere_id, statut);
-- Une seule demande en attente par courriel d'admin.
CREATE UNIQUE INDEX IF NOT EXISTS idx_demandes_pare_feu_email_attente
    ON demandes_pare_feu_ministere (lower(admin_email))
    WHERE statut = 'en_attente';
