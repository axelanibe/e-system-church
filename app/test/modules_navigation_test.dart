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
  testWidgets('Gouvernance : groupe du Menu, entrées directes', (tester) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Menu'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Gouvernance'), findsOneWidget);
    expect(find.text('Conseil'), findsOneWidget);
    expect(find.text('Mes annexes'), findsOneWidget);
    expect(find.text('Retour'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is IconeLucide && w.nom == 'menu'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Bible : onglet admin, École biblique en outil', (tester) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Menu'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Bible'), findsNothing);
    await tester.tap(_onglet('Bible'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('selecteur-livre')), findsOneWidget);
    expect(find.text('Recherche'), findsOneWidget);
    expect(find.text('Modules de l’église'), findsNothing);
    expect(_onglet('Menu'), findsOneWidget);
    for (
      var i = 0;
      i < 30 && find.byKey(const Key('selecteur-livre')).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byKey(const Key('selecteur-livre')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('outil-bible-ecole')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('outil-bible-ecole')), findsOneWidget);
    expect(find.text('École biblique'), findsOneWidget);
    await tester.tap(find.byKey(const Key('outil-bible-ecole')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('École biblique'), findsWidgets);
    expect(find.text('Retour'), findsOneWidget);
    await tester.tap(find.text('Retour').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_onglet('Menu'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.takeException(), isNull);
  });
}
