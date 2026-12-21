-- Courriel suppression définitive ordinaire, reprise après échec.
CREATE TABLE IF NOT EXISTS courriels_suppression_eglise (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  demande_id UUID NOT NULL REFERENCES demandes_suppression_eglise(id) ON DELETE CASCADE,
  church_id UUID NOT NULL,
  eglise_nom TEXT NOT NULL,
  eglise_code TEXT NOT NULL,
  destinataire_email TEXT NOT NULL,
  destinataire_role TEXT NOT NULL CHECK (destinataire_role IN ('admin_eglise','super_admin','eglise')),
  sujet TEXT NOT NULL,
  corps TEXT NOT NULL,
  statut TEXT NOT NULL DEFAULT 'en_attente' CHECK (statut IN ('en_attente','envoye','echec')),
  tentatives INTEGER NOT NULL DEFAULT 0 CHECK (tentatives >= 0),
  derniere_erreur TEXT,
  prochain_essai_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  envoye_le TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (demande_id, destinataire_email)
);
CREATE INDEX IF NOT EXISTS idx_courriels_suppression_reprise
  ON courriels_suppression_eglise (statut, prochain_essai_at)
  WHERE statut IN ('en_attente','echec');
