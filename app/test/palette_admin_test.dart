import 'package:esystem_church/config/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tranche T1, maquette admin ESC — PaletteAdmin : les jetons
/// comptés dans la maquette interactive (sha256 593b1e1c).
/// L'espace membre garde PaletteMembre, AppTheme n'est pas touché.
void main() {
  group('PaletteAdmin', () {
    test('violets et or de la maquette', () {
      expect(PaletteAdmin.violet.toARGB32(), 0xFF2D0A5E);
      expect(PaletteAdmin.violetSecondaire.toARGB32(), 0xFF3D127C);
      expect(PaletteAdmin.violetFonce.toARGB32(), 0xFF1E1035);
      expect(PaletteAdmin.or.toARGB32(), 0xFFE5A910);
    });

    test('textes, bordures et surfaces', () {
      expect(PaletteAdmin.texte.toARGB32(), 0xFF1A1423);
      expect(PaletteAdmin.texteAttenue.toARGB32(), 0xFF5E586B);
      expect(PaletteAdmin.bordure.toARGB32(), 0xFFE7E1F2);
      expect(PaletteAdmin.surfaceDouce.toARGB32(), 0xFFF3EEFA);
      expect(PaletteAdmin.fond.toARGB32(), 0xFFF8F6FC);
      expect(PaletteAdmin.orClair.toARGB32(), 0xFFFFFBEB);
    });

    test('états : vert, rouge, ambre et leurs fonds', () {
      expect(PaletteAdmin.vert.toARGB32(), 0xFF15803D);
      expect(PaletteAdmin.fondVert.toARGB32(), 0xFFECFDF3);
      expect(PaletteAdmin.rouge.toARGB32(), 0xFFB91C1C);
      expect(PaletteAdmin.fondRouge.toARGB32(), 0xFFFEF2F2);
      expect(PaletteAdmin.ambre.toARGB32(), 0xFFB45309);
    });
  });
}
