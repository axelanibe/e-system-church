/// ISO depuis un nom de pays déjà stocké, correspondance exacte
/// seulement. Aucune ville devinée, aucun pays inventé.
String? isoDepuisNomPays(String? nom) {
  if (nom == null) return null;
  var n = nom.trim().toLowerCase().replaceAll('’', "'");
  const accents = {'à':'a','á':'a','â':'a','ä':'a','ç':'c','è':'e','é':'e','ê':'e','ë':'e','î':'i','ï':'i','ô':'o','ö':'o','ù':'u','û':'u','ü':'u','ÿ':'y'};
  accents.forEach((k, v) => n = n.replaceAll(k, v));
  n = n.replaceAll(RegExp(r'\s+'), ' ');
  return const {
    "cote d'ivoire": 'CI', 'cote divoire': 'CI', 'ivory coast': 'CI',
    'canada': 'CA', 'france': 'FR', 'royaume-uni': 'GB',
    'royaume uni': 'GB', 'etats-unis': 'US', 'etats unis': 'US',
    'senegal': 'SN', 'mali': 'ML', 'burkina faso': 'BF', 'niger': 'NE',
    'togo': 'TG', 'benin': 'BJ', 'guinee-bissau': 'GW',
    'cameroun': 'CM', 'gabon': 'GA', 'congo': 'CG',
    'republique democratique du congo': 'CD', 'tchad': 'TD',
    'guinee': 'GN', 'ghana': 'GH', 'nigeria': 'NG', 'maroc': 'MA',
    'algerie': 'DZ', 'tunisie': 'TN', 'madagascar': 'MG', 'haiti': 'HT',
    'belgique': 'BE', 'suisse': 'CH', 'allemagne': 'DE', 'espagne': 'ES',
    'italie': 'IT', 'portugal': 'PT', 'pays-bas': 'NL',
  }[n];
}

/// Repli ordonné du pays de rapport : ISO stocké, pays de
/// facturation, nom country déjà prouvé. Null si rien de prouvé.
String? paysRapportIsoResolu({
  String? paysIso,
  String? paysFacturationIso,
  String? country,
  String? modeleFinancier,
}) {
  for (final v in [paysIso, paysFacturationIso]) {
    final iso = (v ?? '').trim().toUpperCase();
    if (RegExp(r'^[A-Z]{2}$').hasMatch(iso)) return iso;
    final depuisNom = isoDepuisNomPays(v);
    if (depuisNom != null) return depuisNom;
  }
  final depuisCountry = isoDepuisNomPays(country);
  if (depuisCountry != null) return depuisCountry;
  // Modèle stocké seul, pays perdu dans une ancienne réponse.
  // SYCEBNL couvre plusieurs pays, aucun ISO inventé ici.
  return switch ((modeleFinancier ?? '').trim()) {
    'canada_t3010' => 'CA',
    'france_comptes' => 'FR',
    'royaume_uni_annual_return' => 'GB',
    'etats_unis_eglise' => 'US',
    _ => null,
  };
}
