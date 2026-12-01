import 'faux_api_service.dart';
import 'faux_donnees.dart';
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

void main() {
  testWidgets('Modules : les 16 cartes s’affichent', (tester) async {
    await _pomper(tester);
    // Ordre visuel T5b (épinglés puis groupes 1, 2, 3) : le
    // défilement du test ne remonte pas, chaque titre doit
    // apparaître après le précédent.
    for (final titre in [
      'Cultes en direct',
      'Suivi pastoral',
      'Prières',
      'Départements',
      'Activités',
      'Bible et école',
      'Rapports de culte',
      'Serviteurs',
      'Témoignages',
      'Rendez-vous',
      'Gouvernance',
      'Patrimoine',
      'Attestations d’actes',
      'Rapports d’annexe',
      'Messages admin',
      'Identité institutionnelle',
    ]) {
      await _defilerJusqua(tester, find.text(titre));
    }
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

  testWidgets('Gouvernance : la carte ouvre le hub et revient',
      (tester) async {
    await _pomper(tester);
    await _defilerJusqua(tester, find.text('Gouvernance'));
    await tester.ensureVisible(find.text('Gouvernance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gouvernance'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Gouvernance'), findsWidgets);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Modules de l’église'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible et école : la carte ouvre la vraie lecture',
      (tester) async {
    await _pomper(tester);
    await _defilerJusqua(tester, find.text('Bible et école'));
    await tester.ensureVisible(find.text('Bible et école'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bible et école'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // La carte pousse la lecture habillée d'une barre « Bible et
    // école », avec le bouton vers l'école biblique et un retour.
    expect(find.byTooltip('École biblique'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.text('Modules de l’église'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Modules de l’église'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bible et école : le bouton ouvre l’école biblique',
      (tester) async {
    await _pomper(tester);
    await _defilerJusqua(tester, find.text('Bible et école'));
    await tester.ensureVisible(find.text('Bible et école'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bible et école'));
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
