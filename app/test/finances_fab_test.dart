import 'faux_api_service.dart';
import 'faux_donnees.dart';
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

void main() {
  testWidgets('Finances aérées, segments courts, filtres déroulants', (
    tester,
  ) async {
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
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    for (final libelle in ['Historique', 'Caisse', 'Dépenses', 'Rapports']) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
      final rect = tester.getRect(find.text(libelle).first);
      expect(rect.right, lessThanOrEqualTo(390), reason: libelle);
    }
    await tester.tap(find.text('Historique'));
    await tester.pumpAndSettle();
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Mois / Année'), findsOneWidget);
    expect(find.text('Contributions'), findsOneWidget);
    expect(find.text('Écritures'), findsOneWidget);
    expect(find.byTooltip('Enregistrer une contribution'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.text('Type'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Rechercher un type'), findsOneWidget);
    expect(find.text('Dîme'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
