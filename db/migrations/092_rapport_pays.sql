-- Rapport pays : reprise des seuls noms de pays déjà stockés et
-- exacts. Aucune ville devinée, aucun pays inventé.
UPDATE churches SET pays = CASE lower(btrim(country))
  WHEN 'côte d’ivoire' THEN 'CI' WHEN 'côte d''ivoire' THEN 'CI'
  WHEN 'canada' THEN 'CA' WHEN 'france' THEN 'FR'
  WHEN 'royaume-uni' THEN 'GB' WHEN 'états-unis' THEN 'US'
  WHEN 'sénégal' THEN 'SN' WHEN 'mali' THEN 'ML'
  WHEN 'burkina faso' THEN 'BF' WHEN 'niger' THEN 'NE'
  WHEN 'togo' THEN 'TG' WHEN 'bénin' THEN 'BJ'
  WHEN 'guinée-bissau' THEN 'GW' WHEN 'cameroun' THEN 'CM'
  WHEN 'gabon' THEN 'GA' WHEN 'congo' THEN 'CG' WHEN 'tchad' THEN 'TD'
  WHEN 'guinée' THEN 'GN' WHEN 'ghana' THEN 'GH' WHEN 'nigeria' THEN 'NG'
  WHEN 'maroc' THEN 'MA' WHEN 'algérie' THEN 'DZ' WHEN 'tunisie' THEN 'TN'
  WHEN 'madagascar' THEN 'MG' WHEN 'haïti' THEN 'HT'
  WHEN 'belgique' THEN 'BE' WHEN 'suisse' THEN 'CH'
  ELSE pays END
WHERE (pays IS NULL OR btrim(pays) = '') AND country IS NOT NULL;
UPDATE churches SET modele_financier = CASE
  WHEN upper(pays) IN ('CI','SN','ML','BF','NE','TG','BJ','GW','CM','CF','CG','GA','GQ','TD','CD','KM') THEN 'sycebnl'
  WHEN upper(pays) = 'CA' THEN 'canada_t3010'
  WHEN upper(pays) = 'FR' THEN 'france_comptes'
  WHEN upper(pays) = 'GB' THEN 'royaume_uni_annual_return'
  WHEN upper(pays) = 'US' THEN 'etats_unis_eglise'
  ELSE 'generique' END
WHERE modele_financier IS NULL AND pays IS NOT NULL AND btrim(pays) <> '';
