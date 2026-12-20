-- Migration 105 — cycle de vie église type Facebook.
-- Désactivation réversible, suppression avec grâce de 30 jours,
-- contestation Plateforme, annexes jamais supprimées en cascade,
-- factures légales anonymisées conservées 10 ans.
-- Idempotente. Aucune donnée existante supprimée.

ALTER TABLE churches
  ADD COLUMN IF NOT EXISTS cycle_etat TEXT NOT NULL DEFAULT 'active'
    CHECK (cycle_etat IN ('active','desactivee','suppression_en_cours','suspendue_plateforme')),
  ADD COLUMN IF NOT EXISTS cycle_statut_avant church_status,
  ADD COLUMN IF NOT EXISTS cycle_maj_le TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS cycle_maj_par UUID REFERENCES users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cycle_desactivation_duree TEXT
    CHECK (cycle_desactivation_duree IS NULL OR cycle_desactivation_duree IN ('7_jours','30_jours','sans_date'));

CREATE INDEX IF NOT EXISTS idx_churches_cycle_etat
  ON churches (cycle_etat);

CREATE TABLE IF NOT EXISTS demandes_suppression_eglise (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Pas de FK : la trace survit à la purge définitive.
  church_id UUID NOT NULL,
  eglise_nom TEXT NOT NULL,
  eglise_code TEXT NOT NULL,
  parent_church_id UUID,
  origine TEXT NOT NULL CHECK (origine IN ('eglise','plateforme')),
  statut TEXT NOT NULL DEFAULT 'en_grace'
    CHECK (statut IN ('proposee','en_grace','annulee','contestee','executee','refusee')),
  raison TEXT,
  motif_plateforme TEXT,
  danger_prouve BOOLEAN NOT NULL DEFAULT false,
  demande_par UUID REFERENCES users(id) ON DELETE SET NULL,
  demandee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  effective_le TIMESTAMPTZ,
  annulee_le TIMESTAMPTZ,
  annulee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  executee_le TIMESTAMPTZ,
  export_propose_le TIMESTAMPTZ,
  decisions_annexes JSONB NOT NULL DEFAULT '[]'::jsonb,
  contestation_motif TEXT,
  contestee_le TIMESTAMPTZ,
  contestee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  contestation_decision TEXT CHECK (
    contestation_decision IS NULL OR contestation_decision IN ('en_attente','acceptee','refusee')
  ),
  contestation_decidee_le TIMESTAMPTZ,
  contestation_decidee_par UUID REFERENCES users(id) ON DELETE SET NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_suppression_eglise_active_unique
  ON demandes_suppression_eglise (church_id)
  WHERE statut IN ('proposee','en_grace','contestee');

CREATE INDEX IF NOT EXISTS idx_suppression_eglise_due
  ON demandes_suppression_eglise (statut, effective_le);

CREATE TABLE IF NOT EXISTS factures_legales_archive (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  facture_id UUID NOT NULL UNIQUE,
  eglise_code_hash TEXT NOT NULL,
  numero TEXT NOT NULL,
  montant_fcfa INTEGER NOT NULL CHECK (montant_fcfa >= 0),
  montant_devise NUMERIC,
  devise TEXT,
  duree_annees INTEGER,
  statut TEXT NOT NULL,
  emise_le TIMESTAMPTZ,
  payee_le TIMESTAMPTZ,
  archivee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  conservation_jusqu_au DATE NOT NULL DEFAULT (CURRENT_DATE + INTERVAL '10 years')::date
);

CREATE INDEX IF NOT EXISTS idx_factures_legales_archive_conservation
  ON factures_legales_archive (conservation_jusqu_au);

COMMENT ON TABLE factures_legales_archive IS
  'Factures anonymisées après suppression église, conservation minimale 10 ans, aucun nom ni contact.';


CREATE TABLE IF NOT EXISTS demandes_transfert_annexe (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  annexe_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  ancienne_mere_id UUID,
  destination_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  statut TEXT NOT NULL DEFAULT 'en_attente'
    CHECK (statut IN ('en_attente','acceptee','refusee','annulee')),
  demande_par UUID REFERENCES users(id) ON DELETE SET NULL,
  decidee_par UUID REFERENCES users(id) ON DELETE SET NULL,
  demandee_le TIMESTAMPTZ NOT NULL DEFAULT now(),
  decidee_le TIMESTAMPTZ
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_transfert_annexe_attente_unique
  ON demandes_transfert_annexe (annexe_id) WHERE statut='en_attente';

-- Audit survit purge, seule référence église passe à NULL.
CREATE OR REPLACE FUNCTION audit_logs_immutable() RETURNS trigger AS $$
BEGIN
  -- Seule exception, purge définitive église : FK passe church_id
  -- à NULL, ligne audit survit, aucun autre champ ne change.
  IF TG_OP = 'UPDATE'
     AND OLD.church_id IS NOT NULL
     AND NEW.church_id IS NULL
     AND NOT EXISTS (SELECT 1 FROM churches WHERE id = OLD.church_id)
     AND (to_jsonb(NEW) - 'church_id') = (to_jsonb(OLD) - 'church_id') THEN
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'audit_immutable : le journal d''audit ne se modifie pas.';
END;
$$ LANGUAGE plpgsql;
