-- Migration 086, programmation des codes promo validée par Axel.
-- Période exacte, ciblage, plafonds, répétition annuelle,
-- notification programmée, actions et historique. Idempotente.

ALTER TABLE codes_promo
  ADD COLUMN IF NOT EXISTS debut_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS fin_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS archive_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS plans_cibles TEXT[] NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS cible_eglises TEXT NOT NULL DEFAULT 'toutes',
  ADD COLUMN IF NOT EXISTS eglises_cibles UUID[] NOT NULL DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS utilisations_max_par_eglise INTEGER,
  ADD COLUMN IF NOT EXISTS repetition_annuelle BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS notification_active BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS notification_avant_jours INTEGER NOT NULL DEFAULT 0;

ALTER TABLE codes_promo DROP CONSTRAINT IF EXISTS codes_promo_cible_eglises_check;
ALTER TABLE codes_promo ADD CONSTRAINT codes_promo_cible_eglises_check
  CHECK (cible_eglises IN ('toutes','nouvelles','essai','abonnees','choisir'));
ALTER TABLE codes_promo DROP CONSTRAINT IF EXISTS codes_promo_notification_avant_check;
ALTER TABLE codes_promo ADD CONSTRAINT codes_promo_notification_avant_check
  CHECK (notification_avant_jours IN (0,3,7));
ALTER TABLE codes_promo DROP CONSTRAINT IF EXISTS codes_promo_plafond_eglise_check;
ALTER TABLE codes_promo ADD CONSTRAINT codes_promo_plafond_eglise_check
  CHECK (utilisations_max_par_eglise IS NULL OR utilisations_max_par_eglise > 0);
ALTER TABLE codes_promo DROP CONSTRAINT IF EXISTS codes_promo_periode_check;
ALTER TABLE codes_promo ADD CONSTRAINT codes_promo_periode_check
  CHECK (debut_at IS NULL OR fin_at IS NULL OR fin_at > debut_at);

CREATE TABLE IF NOT EXISTS codes_promo_historique (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code_promo_id UUID NOT NULL REFERENCES codes_promo(id) ON DELETE CASCADE,
  action TEXT NOT NULL CHECK (action IN ('creation','pause','reprendre','dupliquer','archiver','utilisation','notification')),
  details TEXT NOT NULL DEFAULT '',
  acteur_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_codes_promo_historique_code
  ON codes_promo_historique(code_promo_id, created_at DESC);

CREATE TABLE IF NOT EXISTS codes_promo_utilisations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code_promo_id UUID NOT NULL REFERENCES codes_promo(id) ON DELETE CASCADE,
  church_id UUID NOT NULL REFERENCES churches(id) ON DELETE CASCADE,
  facture_abonnement_id UUID UNIQUE REFERENCES factures_abonnement(id) ON DELETE SET NULL,
  cycle_debut TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_codes_promo_utilisations_cycle
  ON codes_promo_utilisations(code_promo_id, cycle_debut, church_id);
