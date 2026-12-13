import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Navigation de la coquille admin après le lot 7 : l'écran Modules
/// débranché est supprimé, Gouvernance et Bible restent couverts
/// par l'accueil. Aucun appel réseau.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get isAdmin => true;
}

/// Pompe HomeScreen sur un téléphone (390 x 580) : la Bible est le
/// 5e onglet de la barre du bas (maquette, 6 déc. 2026).
Future<void> _pomperAccueil(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 3));
  while (tester.takeException() != null) {}
}

/// Libellé d'onglet dans la barre du bas.
Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

void main() {
  // Lot 7 : navigation Menu, aucun tiroir, aucun hamburger.
  Future<void> ouvrirMenu(WidgetTester tester, String entree) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Menu'));
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 12 && find.text(entree).evaluate().isEmpty; i++) {
      final voirTout = find.textContaining('Voir tout');
      if (voirTout.evaluate().isNotEmpty) {
        await tester.ensureVisible(voirTout.first);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(voirTout.first);
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    // Groupe et entrée portent parfois le même nom, l'entrée
    // est la dernière occurrence.
    await tester.ensureVisible(find.text(entree).last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(entree).last);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('Gouvernance : le Menu ouvre le hub et revient', (tester) async {
    await ouvrirMenu(tester, 'Gouvernance');
    expect(find.text('Gouvernance'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_onglet('Menu'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is IconeLucide && w.nom == 'menu'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible : onglet admin, hors Menu', (tester) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Menu'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Bible'), findsNothing);
    await tester.tap(_onglet('Bible'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Bible'), findsWidgets);
    expect(find.text('Modules de l’église'), findsNothing);
    expect(_onglet('Menu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('École biblique : le Menu ouvre l’école', (tester) async {
    await ouvrirMenu(tester, 'École biblique');
    expect(find.text('École biblique'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_onglet('Menu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
