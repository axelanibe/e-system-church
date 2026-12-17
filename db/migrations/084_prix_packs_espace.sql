-- Migration 084, prix annuels des packs d'espace, décision Axel
-- déléguée le 17 décembre 2026. Grille Côte d'Ivoire en FCFA.
-- Les prix restent modifiables dans Plateforme, Réglages.
INSERT INTO enseignements_audio_grille_prix
  (pays, devise, taille_go, montant, actif, updated_at)
VALUES
  ('CI', 'FCFA', 5, 10000, true, now()),
  ('CI', 'FCFA', 10, 18000, true, now()),
  ('CI', 'FCFA', 25, 40000, true, now())
ON CONFLICT (pays, devise, taille_go) DO UPDATE
SET montant = EXCLUDED.montant,
    actif = true,
    updated_at = now();
