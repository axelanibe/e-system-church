/// Lecture locale d'un reçu, modèle et extraction des champs.
/// L'image ne quitte jamais l'appareil. Aucun envoi serveur,
/// aucune écriture en base. Les champs lus restent modifiables
/// et la confirmation humaine décide seule de l'écriture.
class ChampsRecuLus {
  const ChampsRecuLus({this.montant, this.dateIso, this.reference});

  /// Montant entier en FCFA, null si non lu.
  final int? montant;

  /// Date au format AAAA-MM-JJ, null si non lue.
  final String? dateIso;

  /// Référence du reçu ou de la transaction, null si non lue.
  final String? reference;

  bool get vide => montant == null && dateIso == null && reference == null;
}

/// Résultat d'une lecture locale d'image.
class ResultatOcrRecu {
  const ResultatOcrRecu({
    required this.disponible,
    this.texte = '',
    this.message,
  });

  /// Vrai quand un moteur local a réellement lu l'image.
  final bool disponible;

  /// Texte brut lu sur l'appareil, jamais envoyé.
  final String texte;

  /// Message court à montrer quand la lecture est impossible.
  final String? message;

  ChampsRecuLus get champs => extraireChampsRecu(texte);
}

/// Extrait montant, date et référence d'un texte de reçu.
/// Prudent, rien n'est inventé. Un champ absent reste null
/// et la saisie manuelle prend le relais.
ChampsRecuLus extraireChampsRecu(String texteBrut) {
  final texte = texteBrut
      .replaceAll(RegExp('[\\u00a0\\u202f\\u2009]'), ' ')
      .replaceAll('\r', '\n');
  if (texte.trim().isEmpty) return const ChampsRecuLus();
  return ChampsRecuLus(
    montant: _montant(texte),
    dateIso: _date(texte),
    reference: _reference(texte),
  );
}

const _nombre = r'\d{1,3}(?:[ .]\d{3})+|\d{3,}|\d{1,2}';

int? _versMontant(String brut) {
  final chiffres = brut.replaceAll(RegExp(r'[ .]'), '');
  final valeur = int.tryParse(chiffres);
  if (valeur == null || valeur <= 0 || valeur > 999999999) return null;
  return valeur;
}

int? _montant(String texte) {
  // Total étiqueté d'abord, c'est le montant qui compte.
  for (final etiquette in [
    r'total(?:\s+(?:à|a)\s+payer)?',
    r'montant(?:\s+(?:reçu|recu|payé|paye|net))?',
    r'net\s+(?:à|a)\s+payer',
    r'somme(?:\s+(?:reçue|recue|payée|payee))?',
    r'(?:reçu|recu|payé|paye)\s+la\s+somme\s+de',
  ]) {
    final trouve = RegExp(
      '$etiquette[^0-9]{0,24}($_nombre)(?:[.,]00)?',
      caseSensitive: false,
    ).firstMatch(texte);
    final valeur = trouve == null ? null : _versMontant(trouve.group(1)!);
    if (valeur != null) return valeur;
  }
  // Sinon le plus grand montant suivi de la devise.
  int? plusGrand;
  for (final trouve in RegExp(
    '($_nombre)(?:[.,]00)?\\s*(?:FCFA|F\\s?CFA|XOF|francs?)\\b',
    caseSensitive: false,
  ).allMatches(texte)) {
    final valeur = _versMontant(trouve.group(1)!);
    if (valeur != null && (plusGrand == null || valeur > plusGrand)) {
      plusGrand = valeur;
    }
  }
  return plusGrand;
}

String? _dateValide(int annee, int mois, int jour) {
  if (annee < 2000 || annee > 2100 || mois < 1 || mois > 12) return null;
  final date = DateTime.utc(annee, mois, jour);
  if (date.year != annee || date.month != mois || date.day != jour) {
    return null;
  }
  String deux(int v) => v.toString().padLeft(2, '0');
  return '$annee-${deux(mois)}-${deux(jour)}';
}

const _moisFrancais = <String, int>{
  'janvier': 1,
  'janv': 1,
  'fevrier': 2,
  'fevr': 2,
  'mars': 3,
  'avril': 4,
  'avr': 4,
  'mai': 5,
  'juin': 6,
  'juillet': 7,
  'juil': 7,
  'aout': 8,
  'septembre': 9,
  'sept': 9,
  'octobre': 10,
  'oct': 10,
  'novembre': 11,
  'nov': 11,
  'decembre': 12,
  'dec': 12,
};

String _sansAccents(String texte) => texte
    .replaceAll(RegExp('[àáâä]'), 'a')
    .replaceAll(RegExp('[èéêë]'), 'e')
    .replaceAll(RegExp('[ìíîï]'), 'i')
    .replaceAll(RegExp('[òóôö]'), 'o')
    .replaceAll(RegExp('[ùúûü]'), 'u')
    .replaceAll('ç', 'c');

String? _date(String texte) {
  final iso = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').firstMatch(texte);
  if (iso != null) {
    final valide = _dateValide(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
    if (valide != null) return valide;
  }
  for (final trouve in RegExp(
    r'\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})\b',
  ).allMatches(texte)) {
    var annee = int.parse(trouve.group(3)!);
    if (annee < 100) annee += 2000;
    final valide = _dateValide(
      annee,
      int.parse(trouve.group(2)!),
      int.parse(trouve.group(1)!),
    );
    if (valide != null) return valide;
  }
  final plat = _sansAccents(texte.toLowerCase());
  final longue = RegExp(
    r'\b(\d{1,2})(?:er)?\s+([a-z]+)\.?\s+(\d{4})\b',
  ).allMatches(plat);
  for (final trouve in longue) {
    final mois = _moisFrancais[trouve.group(2)!];
    if (mois == null) continue;
    final valide = _dateValide(
      int.parse(trouve.group(3)!),
      mois,
      int.parse(trouve.group(1)!),
    );
    if (valide != null) return valide;
  }
  return null;
}

String? _reference(String texte) {
  for (final etiquette in [
    r'référence|reference|réf|ref',
    r'transaction|transfert',
    r'reçu|recu',
    r'numéro|numero|n°|no',
  ]) {
    final trouve = RegExp(
      '(?:$etiquette)\\s*(?:n°|no|numéro|numero)?\\s*[:#\\-]?\\s*'
      r'([A-Za-z0-9][A-Za-z0-9\-/.]{2,})',
      caseSensitive: false,
    ).firstMatch(texte);
    if (trouve == null) continue;
    var valeur = trouve.group(1)!.replaceAll(RegExp(r'[./-]+$'), '');
    // Un mot ordinaire après reçu ne vaut pas référence.
    if (!RegExp(r'[0-9]').hasMatch(valeur) && valeur.length < 6) continue;
    if (RegExp(r'^\d{1,2}[/.-]\d{1,2}').hasMatch(valeur)) continue;
    if (valeur.toLowerCase() == 'fcfa' || valeur.toLowerCase() == 'xof') {
      continue;
    }
    return valeur;
  }
  return null;
}
