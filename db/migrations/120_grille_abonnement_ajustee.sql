-- Grille ajustée validée par Axel le 26 décembre 2026.
-- Nouveaux prix seulement, abonnements et factures existants intacts.
-- Transition, renouvellement au nouveau prix, aucun remboursement
-- automatique, aucun changement rétroactif.
UPDATE plans_abonnement SET prix_annuel_fcfa = CASE code
  WHEN 'gratuit' THEN 0
  WHEN 'mission' THEN 60000
  WHEN 'base' THEN 150000
  WHEN 'croissance' THEN 300000
  WHEN 'grande' THEN 600000
  WHEN 'reseau' THEN 1200000
  WHEN 'sur_mesure' THEN 2500000
  ELSE prix_annuel_fcfa END
WHERE code IN ('gratuit','mission','base','croissance','grande','reseau','sur_mesure');

-- Réglages legacy alignés seulement si anciens défauts intacts,
-- personnalisation Plateforme éventuelle préservée.
UPDATE reglages_plateforme
   SET offre_1_an_fcfa = 150000,
       offre_3_ans_fcfa = 405000,
       offre_10_ans_fcfa = 1200000
 WHERE id = 1
   AND offre_1_an_fcfa = 200000
   AND offre_3_ans_fcfa = 540000
   AND offre_10_ans_fcfa = 1600000;
