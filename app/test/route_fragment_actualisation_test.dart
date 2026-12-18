import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/route_fragment.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _PontFaux implements PontRouteFragment {
  _PontFaux(String initial) : _historique = [initial], _position = 0;

  _PontFaux.historique(this._historique) : _position = _historique.length - 1;

  final List<String> _historique;
  final Set<void Function(String)> _ecouteurs = {};
  int _position;

  @override
  String lire() => _historique[_position];

  @override
  void ecrire(RouteFragment route, {bool remplacer = false}) {
    if (lire() == route.fragment) return;
    if (remplacer) {
      _historique[_position] = route.fragment;
      return;
    }
    _historique.removeRange(_position + 1, _historique.length);
    _historique.add(route.fragment);
    _position++;
  }

  @override
  void effacer() {
    _historique[_position] = '';
  }

  @override
  void Function() ecouter(void Function(String fragment) surChangement) {
    _ecouteurs.add(surChangement);
    return () => _ecouteurs.remove(surChangement);
  }

  void retour() {
    if (_position == 0) return;
    _position--;
    for (final ecouteur in [..._ecouteurs]) {
      ecouteur(lire());
    }
  }

  void avancer() {
    if (_position >= _historique.length - 1) return;
    _position++;
    for (final ecouteur in [..._ecouteurs]) {
      ecouteur(lire());
    }
  }
}

/// Pont navigateur en panne, écriture URL impossible.
/// La navigation Menu doit rester fonctionnelle.
class _PontEnPanne extends _PontFaux {
  _PontEnPanne(super.initial);

  @override
  void ecrire(RouteFragment route, {bool remplacer = false}) {
    throw StateError('pushState impossible');
  }

  @override
  void effacer() {
    throw StateError('replaceState impossible');
  }
}

class _Etat extends AppState {
  _Etat(this._api, {required this.admin, this.superAdmin = false});

  final ApiService _api;
  final bool admin;
  final bool superAdmin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné',
    email: 'awa@test.ci',
  );

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin && !superAdmin;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => admin;

  @override
  bool get canManageMembers => admin;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  bool get isPlateforme => superAdmin;

  @override
  String? get role =>
      superAdmin ? 'super_admin' : (admin ? 'admin_eglise' : 'membre');
}

Future<FauxApiService> _api(WidgetTester tester, String email) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Etat etat) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
        ChangeNotifierProvider<VerrouillageSecurite>.value(
          value: VerrouillageSecurite(),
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

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$nom.png'),
  );
}

void main() {
  test('routes fragment liste blanche sans donnée sensible', () {
    expect(
      RouteFragment.analyser('#/membres/familles')?.fragment,
      '#/membres/familles',
    );
    expect(
      RouteFragment.analyser('#/fidele/clavardage')?.role,
      RoleRouteFragment.fidele,
    );
    expect(
      RouteFragment.analyser('#/plateforme/menu/parametres/roles')?.ecranMenu,
      'parametres/roles',
    );
    expect(RouteFragment.analyser('#/membres/identifiant-libre'), isNull);
    expect(RouteFragment.analyser('#/menu/parametres?token=x'), isNull);
    expect(RouteFragment.analyser('#/inconnu'), isNull);
  });

  testWidgets('église actualisation segment retour navigateur', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontFaux('#/finances/rapports');
    await _pomper(tester, HomeScreen(pontRoute: pont), _Etat(api, admin: true));
    expect(find.text('Finances'), findsWidgets);
    expect(find.text('Rapports'), findsWidgets);
    await _capture(tester, 'refresh_eglise_finances_390');

    await tester.tap(find.byKey(const ValueKey('onglet-Membres')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/membres');
    await tester.tap(find.text('Familles').first);
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/membres/familles');

    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/membres');
    expect(find.text('Membres'), findsWidgets);
    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/finances/rapports');
    expect(find.text('Finances'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('église Menu Paramètres actualisation retour avance', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontFaux.historique(['#/menu', '#/menu/parametres']);
    await _pomper(tester, HomeScreen(pontRoute: pont), _Etat(api, admin: true));
    expect(find.text('Paramètres'), findsWidgets);
    expect(find.text('Verrouillage de sécurité'), findsOneWidget);

    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Menu'), findsWidgets);
    pont.avancer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Verrouillage de sécurité'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('fidèle actualisation Clavardage Menu retour', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    final pont = _PontFaux('#/fidele/clavardage');
    await _pomper(
      tester,
      FideleShell(pontRoute: pont),
      _Etat(api, admin: false),
    );
    expect(find.text('Clavardage'), findsWidgets);
    await _capture(tester, 'refresh_fidele_clavardage_390');

    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/fidele/menu');
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Paramètres').last);
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/fidele/menu/parametres');
    expect(find.text('Paramètres'), findsWidgets);

    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/fidele/menu');
    expect(find.text('Mon église'), findsWidgets);
    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/fidele/clavardage');
    expect(find.text('Clavardage'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Plateforme actualisation Églises Menu Sécurité retour', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontFaux('#/plateforme/eglises');
    await _pomper(
      tester,
      PlateformeScreen(pontRoute: pont),
      _Etat(api, admin: true, superAdmin: true),
    );
    expect(find.text('Statut'), findsOneWidget);
    await _capture(tester, 'refresh_plateforme_eglises_390');

    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/menu');
    await tester.tap(find.text('Paramètres').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/menu/parametres');
    await tester.tap(find.text('Sécurité').first);
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/menu/parametres/securite');

    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/menu/parametres');
    expect(find.text('Rôles et responsables'), findsOneWidget);
    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/menu');
    expect(find.text('Menu'), findsWidgets);
    pont.retour();
    await tester.pump(const Duration(milliseconds: 700));
    expect(pont.lire(), '#/plateforme/eglises');
    expect(find.text('Statut'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('rôle incompatible retour accueil du rôle réel', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontFaux('#/plateforme/eglises');
    await _pomper(tester, HomeScreen(pontRoute: pont), _Etat(api, admin: true));
    expect(find.text('Statut'), findsNothing);
    expect(find.text('Temple Shalom'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('église porte Menu ouvre malgré pont en panne', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontEnPanne('#/menu');
    await _pomper(tester, HomeScreen(pontRoute: pont), _Etat(api, admin: true));
    await tester.tap(find.text('Calendrier').last);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Assistant'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('fidèle porte Menu ouvre malgré pont en panne', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    final pont = _PontEnPanne('#/fidele/menu');
    await _pomper(
      tester,
      FideleShell(pontRoute: pont),
      _Etat(api, admin: false),
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Paramètres').last);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Paramètres'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Plateforme porte Menu ouvre malgré pont en panne', (
    tester,
  ) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    final pont = _PontEnPanne('#/plateforme/menu');
    await _pomper(
      tester,
      PlateformeScreen(pontRoute: pont),
      _Etat(api, admin: true, superAdmin: true),
    );
    await tester.tap(find.text('Paramètres').last);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Rôles et responsables'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
