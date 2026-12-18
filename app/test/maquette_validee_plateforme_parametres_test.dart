import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/mon_eglise_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _Etat extends AppState {
  _Etat(this._api, {this.superAdmin = false});

  final ApiService _api;
  final bool superAdmin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Ministère Grâce Divine EXEMPLE',
    nomTemple: 'Temple Shalom EXEMPLE',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné EXEMPLE',
    email: 'awa@exemple.ci',
  );

  @override
  bool get isAdmin => false;

  @override
  bool get isMembre => !superAdmin;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  bool get isPlateforme => superAdmin;

  @override
  String? get role => superAdmin ? 'super_admin' : 'membre';
}

class _ApiPlateforme extends FauxApiService {
  _ApiPlateforme() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-exemple',
        'nom': 'Temple Shalom EXEMPLE',
        'nom_temple': 'Temple Shalom EXEMPLE',
        'ville': 'Cocody',
        'code': 'ESC-0001',
        'code_fidele': 'ESC-F-0001',
        'statut': 'active',
        'membres_actifs': 320,
        'abonnement_statut': 'actif',
        'date_expiration': '2026-12-26',
        'jours_restants': 12,
      },
      {
        'id': 'eglise-autre',
        'nom': 'Église Autre EXEMPLE',
        'ville': 'Yopougon',
        'code': 'ESC-0002',
        'code_fidele': 'ESC-F-0002',
        'statut': 'active',
        'membres_actifs': 80,
        'abonnement_statut': 'actif',
        'date_expiration': '2027-07-16',
        'jours_restants': 214,
      },
    ];
    supportPlateformeTest = [
      {
        'id': 'support-exemple',
        'church_id': 'eglise-exemple',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'eglise_code': 'ESC-0001',
        'sujet': 'Abonnement EXEMPLE',
        'message': 'Question EXEMPLE',
        'statut': 'ouverte',
        'created_at': '2026-12-14T10:00:00Z',
      },
      {
        'id': 'support-autre',
        'church_id': 'eglise-autre',
        'eglise_nom': 'Église Autre EXEMPLE',
        'eglise_code': 'ESC-0002',
        'sujet': 'Autre sujet EXEMPLE',
        'message': 'Autre question EXEMPLE',
        'statut': 'ouverte',
        'created_at': '2026-12-14T09:00:00Z',
      },
    ];
    facturesPlateforme = [
      {
        'id': 'facture-exemple',
        'numero': 'FAC-EXEMPLE-1',
        'statut': 'payee',
        'montant_fcfa': 200000,
      },
    ];
  }
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Etat etat) async {
  tester.view.physicalSize = const Size(390, 844);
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
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('cloche deux lignes, expirations filtre choisi', (tester) async {
    final api = _ApiPlateforme();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(
      tester,
      const PlateformeScreen(),
      _Etat(api, superAdmin: true),
    );
    expect(find.text('Abonnement EXEMPLE'), findsNothing);
    expect(find.text('Églises récentes'), findsOneWidget);
    expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
    expect(find.text('Expirations proches'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('cloche-plateforme')));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Assistance'), findsWidgets);
    expect(find.text('Expirations proches'), findsWidgets);
    expect(find.text('Abonnement EXEMPLE'), findsNothing);
    expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
    await tester.tap(find.text('Expirations proches').last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Expiration proche'), findsWidgets);
    expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
    expect(find.text('Église Autre EXEMPLE'), findsNothing);
    expect(find.text('12 j'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filtre badge visible', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FiltreDeroulantMaquette<String>(
            descripteur: DescripteurFiltreMaquette<String>(
              libelle: 'Expiration',
              valeur: 'toutes',
              valeurParDefaut: 'toutes',
              options: [
                OptionFiltreMaquette<String>(
                  valeur: 'toutes',
                  libelle: 'Toutes',
                  badge: 2,
                ),
                OptionFiltreMaquette<String>(
                  valeur: 'expiration_proche',
                  libelle: 'Expiration proche',
                  badge: 1,
                ),
              ],
              onChanged: _rien,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Toutes'));
    await tester.pumpAndSettle();
    expect(find.text('Expiration proche'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
  });

  testWidgets('menu fidèle ma cellule, nom touché, aucun transfert', (
    tester,
  ) async {
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.membreEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const Scaffold(body: MenuFideleScreen()), _Etat(api));
    expect(find.text('Demander un transfert'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Ma cellule'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ma cellule'), findsOneWidget);
    expect(find.text('Demander un transfert'), findsNothing);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1200));
    await tester.pumpAndSettle();
    final nom = find.textContaining('Awa').first;
    await tester.ensureVisible(nom);
    await tester.tap(nom);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Enregistrer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mon église transfert seulement, recherche sans doublon', (
    tester,
  ) async {
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.membreEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const MonEgliseScreen(), _Etat(api));
    await tester.scrollUntilVisible(
      find.text('Demander un transfert'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Demander un transfert'), findsOneWidget);
    expect(find.text('Ma cellule'), findsNothing);

    await _pomper(tester, const RechercheGlobaleScreen(), _Etat(api));
    expect(find.text('Ma cellule'), findsNothing);
    expect(find.text('Demander un transfert'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _rien(String _) {}
