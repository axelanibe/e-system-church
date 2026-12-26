-- Mission une seule annexe maximum, décision Axel 26 décembre 2026.
UPDATE plans_abonnement SET annexes_max = 1 WHERE code = 'mission';
UPDATE abonnements SET annexes_max = 1 WHERE plan_code = 'mission';
