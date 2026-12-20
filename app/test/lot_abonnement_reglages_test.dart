import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/gouvernance_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/mon_eglise_identite_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot abonnement et réglages, conformité PR194 sur c4dabeb.
/// Hero bleu, support visible, factures erreur, réglages et
/// Mon église composants maquette, fonctions uniques replacées.
class _Etat extends AppState {
  _Etat(this._api, {this.admin = true});
  final ApiService _api;
  final bool admin;
  @override
  ApiService get api => _api;
  @override
  Church? get church => const Church(
    id: 'mere-exemple',
    code: 'ESC-0001',
    name: 'Église Exemple Mère',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  @override
  AppUser? get user => const AppUser(
    id: 'admin-exemple',
    fullName: 'Awa Exemple',
    email: 'awa@example.ci',
  );
  @override
  bool get isAdmin => admin;
  @override
  bool get isMembre => !admin;
  @override
  bool get canManageMembers => admin;
  @override
  bool get canReadFinances => true;
  @override
  bool get canManageFinances => admin;
}

class _ApiFacturesErreur extends FauxApiService {
  int appels = 0;
  @override
  Future<List<Map<String, dynamic>>> getFacturesAbonnement() async {
    appels++;
    if (appels == 1) throw Exception('réseau');
    return <Map<String, dynamic>>[
      {
        'numero': 'FAC-EXEMPLE-1',
        'duree_annees': 1,
        'statut': 'payee',
        'montant_fcfa': 200000,
        'created_at': '2026-12-01T00:00:00Z',
      },
    ];
  }
}

Future<FauxApiService> _api(WidgetTester tester, [FauxApiService? api]) async {
  final a = api ?? FauxApiService();
  await tester.runAsync(
    () => a.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return a;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  AppState etat, {
  double hauteur = 1600,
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
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  testWidgets('abonnement hero bleu, support visible', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const AbonnementScreen(), _Etat(api), hauteur: 2400);
    expect(find.text('Abonnement'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Factures'), findsOneWidget);
    expect(find.text('Base'), findsNWidgets(2));
    expect(find.text('Avantages'), findsOneWidget);
    await tester.tap(find.text('Avantages'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Enseignements'), findsOneWidget);
    Navigator.of(tester.element(find.text('Enseignements'))).pop();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
      find.text('Nous joindre'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nous joindre'), findsOneWidget);
    expect(find.text('Annuler l’abonnement'), findsOneWidget);
    await tester.tap(find.text('Nous joindre'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Problème'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('factures erreur puis réessayer, détail', (tester) async {
    final api = await _api(tester, _ApiFacturesErreur());
    await _pomper(tester, const AbonnementScreen(), _Etat(api));
    await tester.tap(find.text('Factures'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Réessayer'), findsOneWidget);
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.tap(find.widgetWithText(FilledButton, 'Réessayer'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('FAC-EXEMPLE-1'), findsOneWidget);
    expect(find.text('Payée'), findsOneWidget);
    await tester.tap(find.text('FAC-EXEMPLE-1'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('Facture'), findsOneWidget);
    expect(find.text('Annexes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paramètres six entrées maquette', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const SettingsScreen(), _Etat(api), hauteur: 2400);
    expect(find.text('Paramètres'), findsOneWidget);
    for (final entree in [
      'Verrouillage de sécurité',
      'Double authentification',
      'Carte de paiement',
      'Sauvegarde',
      'À propos',
      'Supprimer mon compte',
    ]) {
      expect(find.text(entree), findsOneWidget, reason: entree);
    }
    for (final retiree in [
      'Église',
      'Rôles et responsables',
      'Outils',
      'Mot de passe',
    ]) {
      expect(find.text(retiree), findsNothing, reason: retiree);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('mon église sans segments, lignes maquette', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const MonEgliseIdentiteScreen(),
      _Etat(api),
      hauteur: 2400,
    );
    expect(find.text('Mon église'), findsOneWidget);
    expect(find.text('Présentation'), findsNothing);
    expect(find.text('Identité'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('portes finances rapports replacées', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const Scaffold(body: FinancesScreen()),
      _Etat(api),
      hauteur: 3600,
    );
    for (final porte in [
      'Promesses de don',
      'Dons en nature',
      'Alertes du réseau',
      'États financiers',
      'Bilan',
    ]) {
      expect(find.text(porte), findsNothing, reason: porte);
    }
    expect(find.byTooltip('Envoyer par mail'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('documents gouvernance, messages admin notifications', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(tester, const GouvernanceScreen(), _Etat(api));
    expect(find.text('Documents'), findsOneWidget);
    await _pomper(tester, const ListeNotificationsScreen(), _Etat(api));
    expect(find.text('Messages admin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('paramètres fidèle six entrées', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const ParametresFideleScreen(),
      _Etat(api, admin: false),
      hauteur: 2400,
    );
    expect(find.text('Paramètres'), findsWidgets);
    for (final entree in [
      'Verrouillage de sécurité',
      'Double authentification',
      'Carte de paiement',
      'Sauvegarde',
      'À propos',
      'Supprimer mon compte',
    ]) {
      expect(find.text(entree), findsOneWidget, reason: entree);
    }
    expect(find.text('Rôles et responsables'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('portes recherche et serviteurs présentes dans le code', () {
    final recherche =
        File('lib/screens/recherche_globale_screen.dart').readAsStringSync();
    for (final porte in [
      "'Rapport financier'",
      "'Promesses de don'",
      "'Dons en nature'",
      "'Alertes du réseau'",
      "'Serviteurs'",
      "'Documents'",
      "'Messages admin'",
      "'Membre'",
    ]) {
      expect(recherche, contains(porte), reason: porte);
    }
    final departements =
        File('lib/screens/departements_screen.dart').readAsStringSync();
    expect(departements, contains('ServiteursScreen'));
  });
}
