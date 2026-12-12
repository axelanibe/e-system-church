import 'package:esystem_church/config/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// Refonte complète, lot 1. PaletteAdmin et PaletteMembre sont des
/// alias historiques de l'identité unique PaletteEsc. Aucun violet,
/// aucun or, aucun vert, aucun jaune.
void main() {
  group('PaletteEsc', () {
    test('identité unique du lot 1', () {
      expect(PaletteEsc.blanc.toARGB32(), 0xFFFFFFFF);
      expect(PaletteEsc.bleu.toARGB32(), 0xFF1877F2);
      expect(PaletteEsc.texte.toARGB32(), 0xFF050505);
      expect(PaletteEsc.texteSecondaire.toARGB32(), 0xFF65676B);
      expect(PaletteEsc.surface.toARGB32(), 0xFFF0F2F5);
      expect(PaletteEsc.boutonSecondaire.toARGB32(), 0xFFE4E6EB);
      expect(PaletteEsc.bordure.toARGB32(), 0xFFCED0D4);
    });

    test('alias admin alignés', () {
      expect(PaletteAdmin.violet, PaletteEsc.texte);
      expect(PaletteAdmin.or, PaletteEsc.bleu);
      expect(PaletteAdmin.texte, PaletteEsc.texte);
      expect(PaletteAdmin.texteAttenue, PaletteEsc.texteSecondaire);
      expect(PaletteAdmin.bordure, PaletteEsc.bordure);
      expect(PaletteAdmin.surfaceDouce, PaletteEsc.surface);
      expect(PaletteAdmin.vert, PaletteEsc.bleu);
      expect(PaletteAdmin.ambre, PaletteEsc.texteSecondaire);
    });

    test('alias membre alignés', () {
      expect(PaletteMembre.violetRoyal, PaletteEsc.texte);
      expect(PaletteMembre.or, PaletteEsc.bleu);
      expect(PaletteMembre.fond, PaletteEsc.blanc);
      expect(PaletteMembre.bordure, PaletteEsc.bordure);
      expect(PaletteMembre.texte, PaletteEsc.texte);
      expect(PaletteMembre.texteSecondaire, PaletteEsc.texteSecondaire);
    });
  });
}
