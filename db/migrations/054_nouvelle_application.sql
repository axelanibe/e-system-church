-- Migration 054 — nouvelle application validée par Axel le 13 décembre 2026.
-- Identité temple, chaîne de prière programmée, invitations de groupe,
-- contributions datables et lieu de collecte, factures abonnement,
-- codes promo utilisations, équipement par département et état.
-- Idempotente. Ne pas appliquer sans le mot d'Axel nommant la base.

ALTER TABLE churches ADD COLUMN IF NOT EXISTS nom_temple TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS temple_reduit TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS abreviation TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS commune TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS pays TEXT;
ALTER TABLE churches ADD COLUMN IF NOT EXISTS prefere_temple_reduit BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE contributions ADD COLUMN IF NOT EXISTS date_contribution DATE;
ALTER TABLE contributions ADD COLUMN IF NOT EXISTS lieu_collecte TEXT
  CHECK (lieu_collecte IS NULL OR lieu_collecte IN ('culte','cellule','campagne','bureau','autre'));
ALTER TABLE contributions ADD COLUMN IF NOT EXISTS lieu_collecte_id UUID;

CREATE TABLE IF NOT EXISTS chaine_priere_programmes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    theme TEXT NOT NULL,
    but TEXT,
    date_jour DATE NOT NULL,
    heure_debut INTEGER NOT NULL DEFAULT 0 CHECK (heure_debut BETWEEN 0 AND 23),
    heure_fin INTEGER NOT NULL DEFAULT 24 CHECK (heure_fin BETWEEN 1 AND 24),
    duree_minutes INTEGER NOT NULL DEFAULT 60 CHECK (duree_minutes IN (30, 60)),
    publie BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (church_id, date_jour)
);

CREATE TABLE IF NOT EXISTS invitations_groupe (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    type_groupe TEXT NOT NULL CHECK (type_groupe IN ('departement','famille','tribu','cellule')),
    groupe_id UUID,
    nom_groupe TEXT NOT NULL,
    code TEXT NOT NULL UNIQUE,
    actif BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS factures_abonnement (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    numero TEXT NOT NULL UNIQUE,
    montant_fcfa INTEGER NOT NULL CHECK (montant_fcfa >= 0),
    duree_annees INTEGER NOT NULL CHECK (duree_annees IN (1, 3, 10)),
    statut TEXT NOT NULL DEFAULT 'emise' CHECK (statut IN ('emise','payee','annulee')),
    code_promo TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    payee_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_factures_abonnement_church
    ON factures_abonnement (church_id, created_at DESC);

ALTER TABLE codes_promo ADD COLUMN IF NOT EXISTS utilisations_max INTEGER;
ALTER TABLE codes_promo ADD COLUMN IF NOT EXISTS utilisations INTEGER NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS equipements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    church_id UUID NOT NULL REFERENCES churches (id) ON DELETE CASCADE,
    nom TEXT NOT NULL,
    departement TEXT NOT NULL,
    partie TEXT CHECK (partie IS NULL OR partie IN ('musique','chorale','son')),
    etat TEXT NOT NULL DEFAULT 'bon_etat'
      CHECK (etat IN ('bon_etat','en_reparation','inutilisable')),
    quantite INTEGER NOT NULL DEFAULT 1 CHECK (quantite >= 0),
    responsable TEXT,
    dernier_controle DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_equipements_church
    ON equipements (church_id, departement, etat);
