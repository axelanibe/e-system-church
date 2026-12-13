-- Migration 058 — identité temple, modèle financier par pays,
-- année de naissance masquable. 13 décembre 2026.
-- Idempotente. Ne pas appliquer sans le mot d'Axel nommant la base.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS modele_financier TEXT
  CHECK (modele_financier IS NULL OR modele_financier IN
    ('sycebnl','canada_t3010','france_comptes','royaume_uni_annual_return','etats_unis_eglise','generique'));
ALTER TABLE members ADD COLUMN IF NOT EXISTS annee_naissance_visible BOOLEAN NOT NULL DEFAULT true;
