-- Migration 068, réglages Plateforme réels.
-- Une seule ligne (id = 1) : offres d'abonnement en FCFA, durée
-- d'essai gratuit et jours de grâce avant la lecture seule.
-- Valeurs de départ validées par Axel le 12 novembre 2026.
-- Modifiées ensuite par le super_admin seulement, via
-- PUT /plateforme/reglages, avec journal d'audit.
CREATE TABLE IF NOT EXISTS reglages_plateforme (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  offre_1_an_fcfa INTEGER NOT NULL DEFAULT 200000
    CHECK (offre_1_an_fcfa BETWEEN 1000 AND 100000000),
  offre_3_ans_fcfa INTEGER NOT NULL DEFAULT 540000
    CHECK (offre_3_ans_fcfa BETWEEN 1000 AND 100000000),
  offre_10_ans_fcfa INTEGER NOT NULL DEFAULT 1600000
    CHECK (offre_10_ans_fcfa BETWEEN 1000 AND 100000000),
  essai_jours INTEGER NOT NULL DEFAULT 30
    CHECK (essai_jours BETWEEN 0 AND 365),
  grace_jours INTEGER NOT NULL DEFAULT 30
    CHECK (grace_jours BETWEEN 0 AND 365),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by UUID REFERENCES users (id) ON DELETE SET NULL
);

-- Ligne unique de départ. Rejouer la migration ne change rien,
-- les réglages déjà modifiés par le super_admin sont gardés.
INSERT INTO reglages_plateforme
  (id, offre_1_an_fcfa, offre_3_ans_fcfa, offre_10_ans_fcfa,
   essai_jours, grace_jours)
VALUES (1, 200000, 540000, 1600000, 30, 30)
ON CONFLICT (id) DO NOTHING;

-- Droits Plateforme délégables : facturation et assistance
-- s'ajoutent à chiffres (contrainte de la migration 032 élargie,
-- sinon l'attribution de ces droits à un aide serait refusée).
ALTER TABLE acces_plateforme
  DROP CONSTRAINT IF EXISTS acces_plateforme_droits_connus;
ALTER TABLE acces_plateforme
  ADD CONSTRAINT acces_plateforme_droits_connus
  CHECK (droits <@ ARRAY['chiffres', 'facturation', 'assistance']::text[]);
