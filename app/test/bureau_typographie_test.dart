import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('échelle typographique logiciel cohérente', () {
    expect(BureauTypographie.titreEcran, 24);
    expect(BureauTypographie.titreSection, 20);
    expect(BureauTypographie.titreCarte, 18);
    expect(BureauTypographie.sousTitre, 16);
    expect(BureauTypographie.corpsFort, 14);
    expect(BureauTypographie.corps, 13);
    expect(BureauTypographie.bouton, 13);
    expect(BureauTypographie.chiffre, 20);
    expect(BureauTypographie.aide, 12);
    expect(BureauTypographie.mention, 11);
  });
}
