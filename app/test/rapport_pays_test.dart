import 'package:esystem_church/maquette/rapport_verrouille_maquette.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/utils/pays_nom_iso.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Church eglise({String? pays, String? facturation, String? country}) => Church(
      id: '1', code: 'ESC-0001', name: 'Église Exemple', status: 'active',
      paysIso: pays, paysFacturationIso: facturation, country: country);

void main() {
  test('repli rapport pays ordonné', () {
    expect(eglise(country: 'Côte d’Ivoire').paysRapportIso, 'CI');
    expect(eglise(facturation: 'CA', country: 'Côte d’Ivoire').paysRapportIso, 'CA');
    expect(eglise(pays: 'FR', facturation: 'CA').paysRapportIso, 'FR');
    expect(eglise(country: 'Bingerville').paysRapportIso, isNull);
    expect(isoDepuisNomPays('Canada'), 'CA');
  });
  testWidgets('Finances drapeau CI SYCEBNL 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Padding(
      padding: const EdgeInsets.all(16),
      child: RapportVerrouilleMaquette(
          paysIso: eglise(country: 'Côte d’Ivoire').paysRapportIso)))));
    expect(find.text('Côte d’Ivoire, SYCEBNL'), findsOneWidget);
    expect(find.textContaining('🇨🇮'), findsOneWidget);
    await expectLater(find.byType(RapportVerrouilleMaquette),
        matchesGoldenFile('goldens/rapport_pays_finances_390.png'));
  });
}
