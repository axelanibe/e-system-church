import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bureau_projection_modele.dart';

/// Palette église régie, scènes et animations.
/// Défaut e-System bleu blanc. Logo officiel jamais recoloré.
class BureauPaletteEgliseSpec {
  const BureauPaletteEgliseSpec({
    required this.fond,
    required this.fondProfond,
    required this.accent,
    required this.accentClair,
    required this.accentDoux,
    required this.texte,
    required this.texteDoux,
  });

  final Color fond;
  final Color fondProfond;
  final Color accent;
  final Color accentClair;
  final Color accentDoux;
  final Color texte;
  final Color texteDoux;

  double get contrasteTexte => contrasteCouleurs(texte, fondProfond);
  double get contrasteAccent => contrasteCouleurs(accentClair, fondProfond);
  double get contrasteBouton => contrasteCouleurs(Colors.white, accent);
  bool get lisible =>
      contrasteTexte >= 4.5 &&
      contrasteAccent >= 4.5 &&
      contrasteBouton >= 4.5;
}

double _luminance(Color couleur) {
  double canal(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * canal(couleur.r) +
      0.7152 * canal(couleur.g) +
      0.0722 * canal(couleur.b);
}

/// Ratio WCAG, 1 à 21.
double contrasteCouleurs(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final haut = math.max(la, lb);
  final bas = math.min(la, lb);
  return (haut + 0.05) / (bas + 0.05);
}

Color _ajusterContraste(Color couleur, Color fond, {double cible = 4.5}) {
  if (contrasteCouleurs(couleur, fond) >= cible) return couleur;
  final hsl = HSLColor.fromColor(couleur);
  final fondClair = _luminance(fond) > 0.35;
  for (var i = 1; i <= 40; i++) {
    final delta = i * 0.02;
    final lightness =
        fondClair
            ? (hsl.lightness - delta).clamp(0.05, 0.95)
            : (hsl.lightness + delta).clamp(0.05, 0.95);
    final candidat = hsl.withLightness(lightness).toColor();
    if (contrasteCouleurs(candidat, fond) >= cible) return candidat;
  }
  return fondClair ? Colors.black : Colors.white;
}

BureauPaletteEgliseSpec _depuisBase(Color base) {
  final hsl = HSLColor.fromColor(base);
  final fondProfond =
      hsl
          .withSaturation(math.max(0.35, hsl.saturation))
          .withLightness(0.08)
          .toColor();
  final fond =
      hsl
          .withSaturation(math.max(0.32, hsl.saturation))
          .withLightness(0.16)
          .toColor();
  final accent = _ajusterContraste(
    hsl
        .withSaturation(math.max(0.45, hsl.saturation))
        .withLightness(0.46)
        .toColor(),
    Colors.white,
  );
  final accentClair = _ajusterContraste(
    hsl
        .withSaturation(math.max(0.45, hsl.saturation))
        .withLightness(0.72)
        .toColor(),
    fondProfond,
  );
  return BureauPaletteEgliseSpec(
    fond: fond,
    fondProfond: fondProfond,
    accent: accent,
    accentClair: accentClair,
    accentDoux: Color.alphaBlend(accent.withValues(alpha: 0.16), Colors.white),
    texte: _ajusterContraste(Colors.white, fondProfond),
    texteDoux: _ajusterContraste(
      hsl.withLightness(0.88).toColor(),
      fondProfond,
    ),
  );
}

BureauPaletteEgliseSpec paletteEglise(BureauReglagesProjection reglages) {
  return switch (reglages.palette) {
    BureauPaletteEglise.eSystem => const BureauPaletteEgliseSpec(
      fond: Color(0xFF10294D),
      fondProfond: Color(0xFF07162E),
      accent: Color(0xFF1463D8),
      accentClair: Color(0xFF7FB2FF),
      accentDoux: Color(0xFFE3EEFD),
      texte: Colors.white,
      texteDoux: Color(0xFFD7E5FF),
    ),
    BureauPaletteEglise.emeraude => _depuisBase(const Color(0xFF059669)),
    BureauPaletteEglise.rubis => _depuisBase(const Color(0xFFBE123C)),
    BureauPaletteEglise.violet => _depuisBase(const Color(0xFF7C3AED)),
    BureauPaletteEglise.ambre => _depuisBase(const Color(0xFFD97706)),
    BureauPaletteEglise.turquoise => _depuisBase(const Color(0xFF0891B2)),
    BureauPaletteEglise.personnalisee => _depuisBase(
      Color(reglages.couleurPersonnalisee),
    ),
  };
}

String hexCouleur(Color couleur) =>
    '#${(couleur.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

int? analyserHexCouleur(String saisie) {
  final propre = saisie.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(propre)) return null;
  return 0xFF000000 | int.parse(propre, radix: 16);
}
