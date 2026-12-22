import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/maquette/finances_periode_maquette.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
  @override
  bool get canReadFinances => true;
  @override
  bool get canManageFinances => true;
}

Contribution _c(String id, DateTime date) => Contribution(
  id: id,
  type: 'dime',
  amountFcfa: 1000,
  paymentMethod: 'especes',
  status: 'confirme',
  createdAt: date,
);

void main() {
  test('bornes mois année, février bissextile', () {
    expect(bornesPeriodeFinancesMaquette('m2024-02').from, '2024-02-01');
    expect(bornesPeriodeFinancesMaquette('m2024-02').to, '2024-02-29');
    expect(bornesPeriodeFinancesMaquette('y2025').from, '2025-01-01');
    expect(bornesPeriodeFinancesMaquette('y2025').to, '2025-12-31');
    expect(bornesPeriodeFinancesMaquette('tous').from, isNull);
  });

  test('options mois réels seulement, aucun mois inventé', () {
    final options = optionsPeriodeFinancesMaquette(
      [_c('1', DateTime(2025, 11, 5))],
      periodesReelles: const ['2025-11', '2023-03'],
    );
    final libelles = options.map((o) => o.libelle).toList();
    expect(libelles, contains('Novembre 2025'));
    expect(libelles, contains('Mars 2023'));
    expect(libelles, isNot(contains('Janvier 2025')));
    expect(libelles, isNot(contains('Décembre 2023')));
  });

  testWidgets('390 px, mois choisi filtre liste et total', (tester) async {
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api),
          child: const FinancesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historique'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mois / Année'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'novembre 2026');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novembre 2026').first);
    await tester.pumpAndSettle();
    expect(find.text('Contributions, Novembre 2026'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/finances_mois_390.png'),
    );
    expect(find.text('Novembre 2026'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Retirer le filtre Novembre 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Contributions'), findsOneWidget);
  });
}
