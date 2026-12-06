import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/modules_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Phase finale : chaque carte Modules ouvre sa vraie fonctionnalité
/// (ou l'explique quand elle n'a pas de cible), et revient en arrière.
/// Aucun appel réseau : le faux service sert des listes vides.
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

/// Pompe ModulesScreen sur un téléphone (390 x 580) et rend l'état
/// et les onglets demandés par les cartes d'onglet.
Future<({AppState etat, List<int> onglets})> _pomper(
  WidgetTester tester,
) async {
  final api = FauxApiService();
  await tester.runAsync(() => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ));
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final etat = _EtatFaux(api);
  final onglets = <int>[];
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales()),
      ],
      child: MaterialApp(
        home: ModulesScreen(onAller: onglets.add),
      ),
    ),
  );
  await tester.pump();
  return (etat: etat, onglets: onglets);
}

/// Fait défiler la liste jusqu'à faire apparaître [cible].
Future<void> _defilerJusqua(WidgetTester tester, Finder cible) async {
  for (var i = 0; i < 10; i++) {
    if (cible.evaluate().isNotEmpty) return;
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(cible, findsWidgets);
}

/// Pompe HomeScreen sur un téléphone (390 x 580) : la Bible est le
/// 5e onglet de la barre du bas (maquette, 6 déc. 2026).
Future<void> _pomperAccueil(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(() => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ));
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales()),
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
Finder _onglet(String libelle) => find.descendant(
  of: find.byType(NavigationBar),
  matching: find.text(libelle),
);

void main() {
  testWidgets('Services : les 9 cartes s’affichent', (tester) async {
    await _pomper(tester);
    // Ordre visuel T5b (épinglés puis groupes 1, 2) : le
    // défilement du test ne remonte pas, chaque titre doit
    // apparaître après le précédent. 9 tuiles (correction
    // web27, point F) : Gouvernance, Patrimoine, Actes &
    // certificats et Messages admin ont quitté Services
    // pour le tiroir.
    for (final titre in [
      'Cultes en direct',
      'Suivi pastoral',
      'Prières',
      'Départements',
      'Activités',
      'Rapports de culte',
      'Serviteurs',
      'Témoignages',
      'Rendez-vous',
    ]) {
      await _defilerJusqua(tester, find.text(titre));
    }
    // La carte « Bible et école » a été retirée (maquette,
    // 6 déc. 2026) : la Bible est le 5e onglet de la barre du bas.
    // La carte « Identité institutionnelle » a été retirée elle
    // aussi : l’accès reste par le nom de l’église sur l’accueil.
    // La carte « Rapports d’annexe » a été retirée : les rapports
    // vivent dans Mes annexes.
    expect(find.text('Bible et école'), findsNothing);
    expect(find.text('Identité institutionnelle'), findsNothing);
    expect(find.text('Rapports d’annexe'), findsNothing);
    // La carte « Messagerie » a été retirée (design couleurs
    // messagerie, 16 nov. 2026) : la messagerie est un onglet de la
    // barre du bas, jamais un doublon dans la grille. La carte
    // « Mes annexes » a été retirée de la grille (T5b, décision
    // d'Axel, 30 nov. 2026, 14 h 40) : elle part au tiroir (T6),
    // joignable entre-temps par le tableau de bord.
    expect(find.text('Messagerie'), findsNothing);
    expect(find.text('Mes annexes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Modules : les anciennes cartes sont retirées',
      (tester) async {
    await _pomper(tester);
    for (final titre in [
      'Accueil admin',
      'Espace membre',
      'Membres et familles',
      'Cartes de membre',
      'Qualité et bascule',
      'Connexion',
    ]) {
      expect(find.text(titre), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gouvernance : l’entrée du tiroir ouvre le hub et revient',
      (tester) async {
    // Gouvernance a quitté Services pour le tiroir (correction
    // web27, point F) : on l'ouvre depuis le tiroir de l'accueil.
    await _pomperAccueil(tester);
    await tester.tap(find.byWidgetPredicate(
      (w) => w is IconeLucide && w.nom == 'menu',
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Gouvernance'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Gouvernance'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byWidgetPredicate(
        (w) => w is IconeLucide && w.nom == 'menu',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible : l’onglet ouvre la vraie lecture', (tester) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Bible'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // L’onglet Bible habille la lecture d’une barre « Bible et
    // école biblique », avec le bouton vers l’école biblique.
    expect(find.text('Bible et école biblique'), findsWidgets);
    expect(find.byTooltip('École biblique'), findsOneWidget);
    expect(find.text('Modules de l’église'), findsNothing);
    // On quitte l’accueil (le décompte Activités y tourne chaque
    // seconde) : le minuteur ne doit plus être en attente en fin
    // de test, on finit sur Services.
    await tester.tap(_onglet('Services'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bible et école biblique'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible : le bouton ouvre l’école biblique', (tester) async {
    await _pomperAccueil(tester);
    await tester.tap(_onglet('Bible'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('École biblique'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('École biblique'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('École biblique'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
