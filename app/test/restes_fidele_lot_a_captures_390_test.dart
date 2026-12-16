import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Captures 390 du lot A restes fidèle : accueil et Menu.
/// Données EXEMPLE du faux service seulement.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église EXEMPLE',
    nomTemple: 'Temple EXEMPLE',
    city: 'Ville EXEMPLE',
    commune: 'Commune EXEMPLE',
    country: 'Pays EXEMPLE',
    phone: '',
    email: '',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Membre EXEMPLE',
    email: 'membre@test.ci',
  );

  @override
  bool get isAdmin => false;

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

Future<FauxApiService> _apiMembre(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () =>
        api.login(identifiant: DemoAccounts.membreEmail, password: 'demo1234'),
  );
  return api;
}

Future<void> _monter(
  WidgetTester tester,
  Widget ecran,
  ApiService api, {
  PreferencesLocales? preferences,
  double hauteur = 844,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: preferences ?? PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: Scaffold(body: ecran),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/restes_lot_a_$nom.png'),
  );
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (appel) async => null,
        );
  });
  testWidgets('accueil fidèle 390', (tester) async {
    final api = await _apiMembre(tester);
    api.definirActivites(const []);
    await _monter(tester, const FideleHomeScreen(), api, hauteur: 1400);
    await _capture(tester, 'accueil_390');
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  });

  testWidgets('menu fidèle 390', (tester) async {
    final api = await _apiMembre(tester);
    // Favoris et Récents semés pour la capture : une porte
    // étoilée, trois récentes, zéro doublon dans les groupes.
    final preferences = PreferencesLocales();
    await preferences.basculerFavoriMenuFidele(PortesMenuFidele.priere);
    for (final porte in [
      PortesMenuFidele.parametres,
      PortesMenuFidele.assistant,
      PortesMenuFidele.calendrier,
    ]) {
      await preferences.enregistrerRecentMenuFidele(porte);
    }
    await _monter(
      tester,
      const MenuFideleScreen(),
      api,
      preferences: preferences,
      hauteur: 1100,
    );
    await _capture(tester, 'menu_390');
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  });
}
