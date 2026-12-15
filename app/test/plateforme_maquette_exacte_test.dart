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
    supportPlateformeTest = [];
    facturesPlateforme = [];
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
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Créer le code promo'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Factures')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Factures'), findsOneWidget);
    expect(find.text('Aucune facture'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Aucune facture')).dy, lessThan(300));

    await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Assistance'), findsOneWidget);
    expect(find.text('Aucune demande'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Aucune demande')).dy, lessThan(300));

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
}
