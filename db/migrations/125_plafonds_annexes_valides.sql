-- Plafonds annexes validés par Axel le 26 décembre 2026.
-- Gratuit 0, Mission 1, Base 5, Croissance 15, Grande 50, Réseau 150.
-- Transition, annexes existantes gardées, aucune suppression.
-- Ajouts bloqués par le déclencheur existant dès le plafond atteint.
-- Factures et montants existants intacts.
UPDATE plans_abonnement SET annexes_max = CASE code
  WHEN 'gratuit' THEN 0
  WHEN 'mission' THEN 1
  WHEN 'base' THEN 5
  WHEN 'croissance' THEN 15
  WHEN 'grande' THEN 50
  WHEN 'reseau' THEN 150
  ELSE annexes_max END
WHERE code IN ('gratuit','mission','base','croissance','grande','reseau');
UPDATE abonnements SET annexes_max = CASE plan_code
  WHEN 'gratuit' THEN 0
  WHEN 'mission' THEN 1
  WHEN 'base' THEN 5
  WHEN 'croissance' THEN 15
  WHEN 'grande' THEN 50
  WHEN 'reseau' THEN 150
  ELSE annexes_max END
WHERE plan_code IN ('gratuit','mission','base','croissance','grande','reseau');
