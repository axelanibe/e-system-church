import 'dart:convert';

/// Lecture tolérante des réponses serveur anciennes ou incomplètes.
/// Les champs facultatifs mal formés sont ignorés ou convertis sans
/// inventer de donnée. Les champs d'identité restent obligatoires.

Map<String, dynamic>? mapJson(Object? valeur) {
  if (valeur is Map) {
    return valeur.map((cle, v) => MapEntry(cle.toString(), v));
  }
  if (valeur is String && valeur.trim().isNotEmpty) {
    try {
      final decode = jsonDecode(valeur);
      if (decode is Map) {
        return decode.map((cle, v) => MapEntry(cle.toString(), v));
      }
    } on FormatException {
      return null;
    }
  }
  return null;
}

Map<String, dynamic> mapJsonRequis(Object? valeur, String champ) {
  final map = mapJson(valeur);
  if (map == null) {
    throw FormatException('Champ $champ absent ou illisible.');
  }
  return map;
}

String texteRequis(Object? valeur, String champ) {
  final texte = texteJson(valeur);
  if (texte.trim().isEmpty) {
    throw FormatException('Champ $champ absent ou illisible.');
  }
  return texte;
}

String texteJson(Object? valeur, {String defaut = ''}) {
  if (valeur is String) return valeur;
  if (valeur is num) return valeur.toString();
  return defaut;
}

String? texteOptionnelJson(Object? valeur) {
  if (valeur is String) return valeur;
  if (valeur is num) return valeur.toString();
  return null;
}

bool boolJson(Object? valeur) {
  if (valeur is bool) return valeur;
  if (valeur is num) return valeur != 0;
  if (valeur is String) {
    final texte = valeur.trim().toLowerCase();
    return texte == 'true' || texte == '1' || texte == 't' || texte == 'oui';
  }
  return false;
}

int entierJson(Object? valeur, {int defaut = 0}) {
  if (valeur is int) return valeur;
  if (valeur is num) return valeur.toInt();
  if (valeur is String) return int.tryParse(valeur.trim()) ?? defaut;
  return defaut;
}

List<dynamic> listeJson(Object? valeur) {
  if (valeur is List) return valeur;
  if (valeur is Map) return [valeur];
  if (valeur is String && valeur.trim().isNotEmpty) {
    try {
      final decode = jsonDecode(valeur);
      if (decode is List) return decode;
      if (decode is Map) return [decode];
    } on FormatException {
      return const [];
    }
  }
  return const [];
}

List<Map<String, dynamic>> listeMapsJson(Object? valeur) {
  return listeJson(valeur)
      .map(mapJson)
      .whereType<Map<String, dynamic>>()
      .toList();
}
