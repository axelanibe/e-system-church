import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/tokens.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Ministère EXEMPLE',
    nomTemple: 'Temple EXEMPLE',
    city: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Axel EXEMPLE',
    email: 'axel@exemple.ci',
  );

  @override
  bool get isSuperAdmin => true;

  @override
  bool get isPlateforme => true;

  @override
  String? get role => 'super_admin';
}

class _Api extends FauxApiService {
  _Api() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-exemple',
        'nom': 'Temple Shalom EXEMPLE',
        'nom_temple': 'Temple Shalom EXEMPLE',
        'ville': 'Cocody',
        'commune': 'Cocody',
        'code': 'ESC-0001',
        'statut': 'active',
        'membres_actifs': 1,
        'abonnement_statut': 'actif',
        'abonnement_duree_annees': 3,
        'jours_restants': 22,
      },
    ];
    supportPlateformeTest = [
      {
        'id': 'demande-exemple-1',
        'sujet': 'Question abonnement',
        'message': 'Message fictif.',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'statut': 'nouvelle',
        'created_at': '2026-12-14T10:00:00Z',
      },
      {
        'id': 'demande-exemple-2',
        'sujet': 'Question facture',
        'message': 'Message fictif.',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'statut': 'repondue',
        'reponse': 'Réponse fictive.',
        'created_at': '2026-12-13T10:00:00Z',
      },
    ];
    facturesPlateforme = [
      {
        'id': 'facture-exemple',
        'numero': 'FAC-EXEMPLE',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'montant_fcfa': 200000,
        'devise': 'FCFA',
        'duree_annees': 1,
        'statut': 'payee',
        'created_at': DateTime.now().toIso8601String(),
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getCodesPromoPlateforme() async => [
    {
      'id': 'promo-exemple',
      'code': 'EXEMPLE',
      'type_reduction': 'pourcentage',
      'valeur': 10,
      'date_fin': '2027-01-31',
      'utilisations': 3,
      'utilisations_max': 50,
      'actif': true,
    },
  ];
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Api api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('connexion carte haut bouton dessous sans oeil', (tester) async {
    final api = _Api();
    await _pomper(tester, const LoginPlateformeScreen(), api);
    expect(find.text('Plateforme'), findsOneWidget);
    expect(find.byType(OeilMotDePasseEsc), findsNothing);
    final bouton = tester.getTopLeft(find.text('Se connecter')).dy;
    final champ = tester.getBottomLeft(find.text('Mot de passe').last).dy;
    expect(bouton, greaterThan(champ));
    expect(bouton, lessThan(620));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plateforme maquette écrans principaux', (tester) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    expect(find.text('Bonjour Axel'), findsOneWidget);
    expect(find.text('Églises clientes'), findsOneWidget);
    expect(find.text('Essais en cours'), findsOneWidget);
    expect(find.text('Abonnements actifs'), findsOneWidget);
    expect(find.text('Revenus, 12 mois'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Tous'), findsOneWidget);
    expect(find.text('Actif'), findsOneWidget);
    expect(find.textContaining('1 membre'), findsOneWidget);
    expect(find.textContaining('1 membres'), findsNothing);
    expect(find.text('22 j'), findsNothing);
    expect(find.text('TS'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Codes promo')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('EXEMPLE'), findsOneWidget);
    expect(find.text('Créer un code promo'), findsOneWidget);
    expect(find.text('Code promo'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Créer un code promo')).dy,
      greaterThan(tester.getBottomLeft(find.text('EXEMPLE')).dy),
    );
    await tester.tap(find.text('Créer un code promo'));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Nouveau code'), findsOneWidget);
    expect(find.text('Créer le code'), findsOneWidget);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onglet-Factures')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Abonnements et factures'), findsOneWidget);
    expect(find.text('30 jours'), findsOneWidget);
    expect(find.text('12 mois'), findsOneWidget);
    expect(find.text('Revenus'), findsOneWidget);
    expect(find.text('Factures émises'), findsOneWidget);
    expect(find.text('FAC-EXEMPLE'), findsOneWidget);
    expect(find.text('Payée'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.text('Nommer une personne'), findsOneWidget);
    expect(find.text('Nouveau'), findsOneWidget);
    expect(find.text('Répondu'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    expect(find.text('Sécurité'), findsOneWidget);
    expect(find.text('Rôles et responsables'), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor, MaquetteTokens.surface);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prolongation église fictive trois points durée confirmation', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byTooltip('Actions église'));
    await tester.pumpAndSettle();
    expect(find.text('Prolonger'), findsOneWidget);
    await tester.tap(find.text('Prolonger'));
    await tester.pumpAndSettle();
    expect(find.text('30 jours'), findsOneWidget);
    expect(find.text('1 an'), findsOneWidget);
    expect(find.text('Confirmer'), findsOneWidget);
    await tester.tap(find.text('30 jours'));
    await tester.pump();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.eglisesPlateformeTest.first['jours_restants'], 52);
    expect(find.text('Compte prolongé.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
