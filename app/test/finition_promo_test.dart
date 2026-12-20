import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

void main() {
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  testWidgets('promo créée, appliquée, réduction et retrait à 390px', (
    tester,
  ) async {
    final api = FauxApiService();
    await tester.runAsync(
      () =>
          api.login(identifiant: DemoAccounts.adminEmail, password: 'demo1234'),
    );
    final fin = DateTime.now().add(const Duration(days: 30));
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await tester.runAsync(
      () => api.creerCodePromoPlateforme(
        code: 'LANCEMENT',
        typeReduction: 'pourcentage',
        valeur: 10,
        dateFin: iso(fin),
        utilisationsMax: 5,
      ),
    );
    final codes = await tester.runAsync(() => api.getCodesPromoPlateforme());
    expect(codes!.single['code'], 'LANCEMENT');
    expect(codes.single['actif'], true);

    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _EtatFaux(api),
        child: const MaterialApp(home: AbonnementScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(
      find.widgetWithText(TextField, 'Code promo'),
      'LANCEMENT',
    );
    await tester.tap(find.text('Appliquer'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('LANCEMENT,'), findsOneWidget);
    await tester.tap(find.byKey(const Key('retirer-promo')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('LANCEMENT,'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
