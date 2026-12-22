import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/attestations_screen.dart';
import 'package:esystem_church/screens/comptes_screen.dart';
import 'package:esystem_church/maquette/accueil_maquette.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/gouvernance_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/patrimoine_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/menu_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Suppressions validées par Axel, notifications par la cloche
/// seulement, accès rapides admin, à 390 px. Données EXEMPLE
/// uniquement, jamais réelles.
class _Etat extends AppState {
  _Etat(this._api, {this.admin = true, this.membre = false});

  final ApiService _api;
  final bool admin;
  final bool membre;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'mere-exemple',
    code: 'ESC-0001',
    name: 'Église Exemple Mère',
    city: 'Abidjan',
    status: 'active',
  );

  @override
  AppUser? get user => membre
      ? const AppUser(
          id: 'fidele-exemple',
          fullName: 'Awa Exemple',
          email: 'awa@example.ci',
        )
      : null;

  @override
  String get roleLabel => admin ? 'Admin d’église' : 'Membre';

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => membre;

  @override
  bool get canManageMembers => admin;

  @override
  bool get canReadFinances => admin;

  @override
  bool get canManageFinances => admin;
}

Future<FauxApiService> _apiConnectee(WidgetTester tester, String email) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  AppState etat, {
  double hauteur = 1200,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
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

List<String> _titresMenu(WidgetTester tester) {
  final maquette = [
    ...tester
        .widgetList<LigneMenuExactEsc>(find.byType(LigneMenuExactEsc))
        .map((e) => e.titre),
    ...tester
        .widgetList<MaquetteLigneMenu>(find.byType(MaquetteLigneMenu))
        .map((e) => e.titre),
  ];
  if (maquette.isNotEmpty) return maquette;
  return tester
      .widgetList<GroupeMenuEsc>(find.byType(GroupeMenuEsc))
      .expand((g) => g.entrees)
      .map((e) => e.titre)
      .toList();
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  testWidgets('menu admin sans entrées supprimées, Prière unique', (
    tester,
  ) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      const Scaffold(body: MaquetteMenu()),
      _Etat(api),
      hauteur: 4200,
    );
    final titres = _titresMenu(tester);
    expect(titres, [
      'Mon église',
      'Églises près de moi',
      'Conseil',
      'Mes annexes',
      'Passer sous tutelle',
      'Patrimoine',
      'Personnel et paie',
      'Prière',
      'Témoignages',
      'Activités',
      'Projection',
      'Calendrier',
      'Enseignements',
      'Mon abonnement',
      'Assistant',
      'Paramètres',
    ], reason: '$titres');
    expect(titres.length, 16, reason: '$titres');
    for (final absent in [
      'Messages admin',
      'Serviteurs',
      'À traiter',
      'À propos',
      'Prières',
      'Bible',
      'Connexion',
      'Inscription',
    ]) {
      expect(titres, isNot(contains(absent)), reason: absent);
    }
    expect(titres, contains('Prière'));
    expect(titres, contains('Patrimoine'));
    expect(titres, contains('Personnel et paie'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu fidèle sans entrées supprimées, Prière unique', (
    tester,
  ) async {
    final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
    await _pomper(
      tester,
      const Scaffold(body: MenuFideleScreen()),
      _Etat(api, admin: false, membre: true),
      hauteur: 3000,
    );
    // Menu fidèle maquette refonte : sept portes, deux groupes.
    // Églises près de moi accueil et recherche seulement.
    // École biblique, Mes camps, Journal et Mes attestations
    // restent par la recherche globale, Se déconnecter en
    // Paramètres.
    for (final present in [
      'Mon église',
      'Ma cellule',
      'Prière',
      'Témoignages',
      'Calendrier',
      'Offrir l’abonnement',
      'Assistant',
      'Paramètres',
    ]) {
      expect(find.text(present), findsWidgets, reason: present);
    }
    for (final absent in [
      'Églises près de moi',
      'École biblique',
      'Mes camps',
      'Journal',
      'Mes attestations',
      'Enseignements',
      'Chaîne de prière',
      'Quiz biblique',
      'Ma carte',
      'Mes cotisations',
      'Rendez-vous',
      'Se déconnecter',
      'À traiter',
      'Transparence financière',
    ]) {
      expect(find.text(absent), findsNothing, reason: absent);
    }

    expect(tester.takeException(), isNull);
  });

  testWidgets('cloche fidèle ouvre Notifications', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
    await _pomper(
      tester,
      const FideleShell(),
      _Etat(api, admin: false, membre: true),
      hauteur: 900,
    );
    expect(find.text('À traiter'), findsNothing);
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ListeNotificationsScreen), findsOneWidget);
    expect(find.text('Notifications'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('accueil admin, actions concrètes sans doublon à 390 px', (
    tester,
  ) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      Scaffold(
        body: MaquetteAccueil(
          onAller: (_) {},
          onAllerCultes: (_) {},
          maintenant: DateTime(2026, 12, 14),
        ),
      ),
      _Etat(api),
      hauteur: 1600,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    for (final libelle in ['Nouveau membre', 'Publier', 'Radar', 'Actes']) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.text('Membres'), findsNWidgets(2));
    for (final absent in ['Cartes', 'Scanner les présences']) {
      expect(find.text(absent), findsNothing, reason: absent);
    }
    expect(find.text('À traiter'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finances, outils sans lignes supprimées', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      const Scaffold(body: FinancesScreen()),
      _Etat(api),
      hauteur: 2400,
    );
    expect(find.text('Voir les outils'), findsNothing);
    for (final absent in [
      'Transparence financière',
      'Finances des annexes',
      'Attestations annuelles',
      'Promesses de don',
      'Dons en nature',
      'États financiers',
    ]) {
      expect(find.text(absent), findsNothing, reason: absent);
    }
    expect(find.byTooltip('Envoyer par mail'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('patrimoine, accès salles et réservations', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const PatrimoineScreen(), _Etat(api));
    expect(find.text('Salles et réservations'), findsOneWidget);
    await tester.tap(find.text('Salles et réservations'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Salles et réservations'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('actes, accès attestations annuelles de dons', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const AttestationsScreen(), _Etat(api));
    await tester.tap(find.text('Attestations'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(
      find.text('Attestations annuelles de dons'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Attestations annuelles de dons'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('comptes, segments Bancaires et Marchands', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const ComptesScreen(), _Etat(api));
    expect(find.text('Comptes'), findsOneWidget);
    expect(find.text('Bancaires'), findsOneWidget);
    expect(find.text('Marchands'), findsOneWidget);
    await tester.tap(find.text('Marchands'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Compte Wave'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gouvernance avec Documents replacé', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const GouvernanceScreen(), _Etat(api));
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Mandats'), findsOneWidget);
    expect(find.text('Action sociale'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('réglages admin et fidèle, ligne À propos', (tester) async {
    final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const SettingsScreen(), _Etat(api), hauteur: 2400);
    await tester.ensureVisible(find.text('À propos'));
    expect(find.text('À propos'), findsOneWidget);
    expect(find.text('Biens de l’église'), findsNothing);
    expect(find.text('Listes configurables'), findsNothing);
    expect(tester.takeException(), isNull);

    final apiMembre = await _apiConnectee(tester, DemoAccounts.membreEmail);
    await _pomper(
      tester,
      const ParametresFideleScreen(),
      _Etat(apiMembre, admin: false, membre: true),
      hauteur: 2400,
    );
    await tester.ensureVisible(find.text('À propos'));
    expect(find.text('À propos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('recherche alignée et rapport de culte depuis le culte', () {
    final recherche = File('lib/screens/recherche_globale_screen.dart')
        .readAsStringSync();
    for (final absent in [
      "'À traiter'",
      "'À propos'",
      "'Transparence financière'",
      "'Attestations annuelles'",
      'ListeNotificationsScreen',
    ]) {
      expect(recherche, isNot(contains(absent)), reason: absent);
    }
    expect(recherche, contains("'Comptes'"));
    expect(recherche, contains("'Prière'"));
    final menuAdmin = File('lib/maquette/menu_maquette.dart')
        .readAsStringSync();
    final menuFidele = File('lib/screens/menu_fidele_screen.dart')
        .readAsStringSync();
    for (final menu in [menuAdmin, menuFidele]) {
      expect(menu, isNot(contains('LoginScreen')));
      expect(menu, isNot(contains('RegisterScreen')));
      expect(menu, isNot(contains('RapportsCulteActiviteScreen')));
    }
    final cultes = File('lib/screens/cultes_screen.dart').readAsStringSync();
    expect(cultes, contains("'Rapport'"));
    expect(cultes, isNot(contains('Rédiger le rapport')));
    expect(cultes, contains('NouveauRapportCulteActiviteScreen'));
  });
}
