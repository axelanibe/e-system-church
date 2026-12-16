import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/attestations_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:esystem_church/widgets/menu_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Correction aération, retour d'Axel sur la refonte en ligne.
/// Onglets icônes seules, libellé actif seulement. Menu en
/// raccourcis cartes, groupes repliables, lignes basses.
class _EtatCorrection extends AppState {
  _EtatCorrection(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
  @override
  bool get isAdmin => true;
  @override
  bool get canManageFinances => true;
  @override
  Church? get church => const Church(
    id: 'demo-plateau',
    code: 'GD-PLAT',
    name: 'Grâce Divine — Plateau',
    city: 'Abidjan',
    status: 'active',
  );
}

Future<void> _pomperEcran(WidgetTester tester, Widget ecran) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatCorrection(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('onglets, un seul libellé visible, sémantique gardée', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var choisi = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          bottomNavigationBar: BarreDuBas(
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Accueil'),
              NavigationDestination(icon: Icon(Icons.people), label: 'Membres'),
              NavigationDestination(icon: Icon(Icons.church), label: 'Cultes'),
              NavigationDestination(
                icon: Icon(Icons.wallet),
                label: 'Finances',
              ),
              NavigationDestination(icon: Icon(Icons.menu), label: 'Menu'),
            ],
            badges: const [null, null, null, null, 3],
            selectedIndex: 4,
            onDestinationSelected: (i) => choisi = i,
          ),
        ),
      ),
    );
    expect(find.text('Menu'), findsOneWidget);
    for (final libelle in ['Accueil', 'Membres', 'Cultes', 'Finances']) {
      expect(find.text(libelle), findsNothing, reason: libelle);
      expect(find.byKey(ValueKey('onglet-$libelle')), findsOneWidget);
    }
    expect(find.text('3'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Membres'), findsOneWidget);
    semantics.dispose();
    await tester.tap(find.byKey(const ValueKey('onglet-Membres')));
    expect(choisi, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu, raccourcis cartes et groupe fermé Voir tout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    EntreeMenuEsc entree(String titre, {int? compteur}) => EntreeMenuEsc(
      icone: 'church',
      titre: titre,
      sousTitre: 'Explication longue qui répète le titre',
      compteur: compteur,
      onTap: () {},
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: ListView(
            children: [
              GroupeMenuEsc(
                titre: 'Raccourcis',
                cartes: true,
                entrees: [
                  entree('À traiter', compteur: 4),
                  entree('Assistant'),
                ],
              ),
              GroupeMenuEsc(
                titre: 'Administration',
                limite: 0,
                sousTitres: false,
                entrees: [entree('Gouvernance'), entree('Patrimoine')],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('À traiter'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Gouvernance'), findsNothing);
    expect(find.text('Voir tout (2)'), findsOneWidget);
    await tester.tap(find.text('Voir tout (2)'));
    await tester.pump();
    expect(find.text('Gouvernance'), findsOneWidget);
    expect(find.text('Voir moins'), findsOneWidget);
    // Ligne basse, titre seul, aucun sous-titre explicatif en liste.
    expect(
      find.descendant(
        of: find.byType(GroupeMenuEsc).last,
        matching: find.text('Explication longue qui répète le titre'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Radar maquette, segments Parcours Visite Accompagnement', (
    tester,
  ) async {
    await _pomperEcran(tester, const PastoralScreen());
    expect(find.text('Radar'), findsWidgets);
    expect(find.text('Radar pastoral'), findsNothing);
    for (final onglet in ['Parcours', 'Visite', 'Accompagnement']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    await tester.tap(find.text('Parcours').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Accompagnement').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Visite').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('ABSENCES À VISITER'), findsNothing);
    expect(find.text('Ouvrir les rendez-vous'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('actes, trois onglets Baptêmes Naissances Mariages', (
    tester,
  ) async {
    await _pomperEcran(tester, const AttestationsScreen());
    expect(find.text('Actes'), findsOneWidget);
    expect(find.text('Actes et certificats'), findsNothing);
    for (final onglet in ['Baptêmes', 'Naissances', 'Mariages']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    await tester.tap(find.text('Mariages').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });
}
