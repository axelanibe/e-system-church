-- 1 Go inclus dès Base, décision Axel 26 décembre 2026.
-- Gratuit et Mission 0 Go, packs payants supplémentaires.
UPDATE plans_abonnement SET stockage_octets = CASE
  WHEN code IN ('base','croissance','grande','reseau') THEN 1073741824
  ELSE 0 END;
UPDATE abonnements SET stockage_octets = CASE
  WHEN plan_code IN ('base','croissance','grande','reseau') THEN 1073741824
  ELSE 0 END;
