import 'package:flutter/material.dart';

/// Jetons du nouveau design system, maquette exacte.
/// Blanc pur, bleu seul accent, encre, gris, surface, ligne.
/// Rayon de carte 16. Touche 44. Icône en-tête 22.
class MaquetteTokens {
  const MaquetteTokens._();

  static const Color blanc = Color(0xFFFFFFFF);
  static const Color bleu = Color(0xFF1877F2);
  static const Color bleuFonce = Color(0xFF1463CC);
  static const Color encre = Color(0xFF050505);
  static const Color gris = Color(0xFF65676B);
  static const Color surface = Color(0xFFF0F2F5);
  static const Color ligne = Color(0xFFE4E6EB);

  static const double rayon = 16;
  static const double touche = 44;
  static const double iconeEntete = 22;
  static const double margeEcran = 16;

  static const String logoAsset = 'assets/logo-e-system-pro-transparent.png';

  static TextStyle texte({
    double taille = 15,
    FontWeight poids = FontWeight.w400,
    Color couleur = encre,
    double hauteur = 1.35,
  }) {
    return TextStyle(
      fontFamily: 'Inter',
      fontSize: taille,
      fontWeight: poids,
      color: couleur,
      height: hauteur,
      letterSpacing: -0.15,
    );
  }
}

/// Compteur de pastille. Au delà de 99, le texte vaut 99+.
String maquetteBadge(int valeur) {
  if (valeur > 99) return '99+';
  return '$valeur';
}

/// Deux lettres pour un avatar, première lettre des deux premiers mots.
String maquetteInitiales(String nom) {
  const sansAccent = <String, String>{
    'À': 'A',
    'Á': 'A',
    'Â': 'A',
    'Ä': 'A',
    'È': 'E',
    'É': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'Ì': 'I',
    'Í': 'I',
    'Î': 'I',
    'Ï': 'I',
    'Ò': 'O',
    'Ó': 'O',
    'Ô': 'O',
    'Ö': 'O',
    'Ù': 'U',
    'Ú': 'U',
    'Û': 'U',
    'Ü': 'U',
    'Ç': 'C',
    'Ÿ': 'Y',
  };
  final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
  final lettres = <String>[];
  for (final mot in mots) {
    if (lettres.length >= 2) break;
    final premiere = mot.substring(0, 1).toUpperCase();
    lettres.add(sansAccent[premiere] ?? premiere);
  }
  if (lettres.isEmpty) return '?';
  return lettres.join();
}
