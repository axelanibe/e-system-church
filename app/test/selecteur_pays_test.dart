import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/widgets/selecteur_indicatif_pays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('191 pays, recherche sans accents, nom ou ISO', () {
    expect(indicatifsPays.length, 191);
    expect(filtrerPays('cote').map((p) => p.iso), contains('CI'));
    expect(filtrerPays('senegal').map((p) => p.iso), contains('SN'));
    expect(filtrerPays('CA').map((p) => p.nom), contains('Canada'));
    expect(filtrerPays('+225').map((p) => p.iso), contains('CI'));
    expect(paysParNomOuIso("Cote d'Ivoire")?.iso, 'CI');
    expect(paysParNomOuIso('ca')?.nom, 'Canada');
    expect(paysParNomOuIso('Ville inconnue'), isNull);
  });

  testWidgets('sélecteur pays 390 recherche saisie visible', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    var iso = 'CA';
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder:
                (context, setLocal) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelecteurPays(
                    libelle: 'Pays de déclaration',
                    iso: iso,
                    onChanged: (p) => setLocal(() => iso = p.iso),
                  ),
                ),
          ),
        ),
      ),
    );
    expect(find.text('Canada'), findsOneWidget);
    expect(find.text('CA'), findsOneWidget);
    await tester.tap(find.byKey(const Key('selecteur_pays')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('recherche_pays')), 'cote');
    await tester.pumpAndSettle();
    expect(find.text('cote'), findsOneWidget);
    expect(find.text('Côte d’Ivoire'), findsOneWidget);
    expect(find.textContaining('CI · +225'), findsOneWidget);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/selecteur_pays_390.png'),
    );
    await tester.tap(find.text('Côte d’Ivoire'));
    await tester.pumpAndSettle();
    expect(iso, 'CI');
    expect(find.text('Côte d’Ivoire'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
