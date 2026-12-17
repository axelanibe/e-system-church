import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/a_propos_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// À propos, même écran paramètres communs, mère, tutelle,
/// fidèle, Plateforme. Texte fourni par Axel, corrections
/// approuvées, logo fond blanc, aucun placeholder.
class _Etat extends AppState {
  _Etat(
    this._api, {
    this.tutelle = false,
    this.fidele = false,
    this.superAdmin = false,
  });

  final ApiService _api;
  final bool tutelle;
  final bool fidele;
  final bool superAdmin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => Church(
    id: tutelle ? 'tutelle-exemple' : 'mere-exemple',
    code: 'ESC-0001',
    name: 'Église EXEMPLE',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
    parentChurchId: tutelle ? 'mere-exemple' : null,
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-exemple',
    fullName: 'Awa EXEMPLE',
    email: 'awa@exemple.ci',
  );

  @override
  bool get isAdmin => !fidele && !superAdmin;

  @override
  bool get isMembre => fidele;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  bool get isPlateforme => superAdmin;

  @override
  String? get role =>
      superAdmin ? 'super_admin' : (fidele ? 'membre' : 'admin');
}

Future<FauxApiService> _api(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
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
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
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
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _ouvrirAPropos(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('À propos'),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text('À propos'));
  await tester.pumpAndSettle();
  expect(find.byType(AProposScreen), findsOneWidget);
}

Future<void> _verifierEcran(WidgetTester tester, String golden) async {
  final image = tester.widget<Image>(find.byType(Image).first);
  expect((image.image as AssetImage).assetName, 'assets/logo-e-system-pro.png');
  final entete = tester.widget<Container>(
    find.byKey(const Key('a-propos-entete-blanche')),
  );
  expect((entete.decoration! as BoxDecoration).color, Colors.white);
  expect(find.text('À propos d’E-SYSTEM CHURCH'), findsOneWidget);
  expect(
    find.text('L’Église sans frontières, la gestion sans limites.'),
    findsOneWidget,
  );
  expect(find.textContaining('Contact à ajouter'), findsNothing);
  expect(find.text('Fondateur'), findsNothing);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await expectLater(find.byType(AProposScreen), matchesGoldenFile(golden));

  for (final texte in [
    'Une seule plateforme pour toutes les églises',
    'Le transfert du fidèle est possible après acceptation de l’église destination.',
    'Une gestion complète et centralisée',
    'Les membres : inscriptions, profils, dossiers et cartes de membre.',
    'Les départements et responsables : organisation des services et coordination des équipes.',
    'Accessible partout, sur tous les appareils',
    'Le logiciel ordinateur administratif utilise le même compte et les mêmes données.',
    'Notre vision',
    'E-SYSTEM CHURCH — Une seule plateforme. Notre ambition : des milliers d’églises. Une foi sans frontières.',
  ]) {
    await tester.scrollUntilVisible(
      find.textContaining(texte).first,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining(texte), findsWidgets, reason: texte);
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('à propos mère 390, paramètres communs', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const SettingsScreen(), _Etat(api));
    await _ouvrirAPropos(tester);
    await _verifierEcran(tester, 'goldens/a_propos_mere_390.png');
  });

  testWidgets('à propos tutelle 390, même écran', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const SettingsScreen(), _Etat(api, tutelle: true));
    await _ouvrirAPropos(tester);
    await _verifierEcran(tester, 'goldens/a_propos_tutelle_390.png');
  });

  testWidgets('à propos fidèle 390, même écran complet', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const ParametresFideleScreen(),
      _Etat(api, fidele: true),
    );
    await _ouvrirAPropos(tester);
    await _verifierEcran(tester, 'goldens/a_propos_fidele_390.png');
  });

  testWidgets('à propos Plateforme 390, paramètres', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const PlateformeScreen(),
      _Etat(api, superAdmin: true),
    );
    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
      find.text('Paramètres'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    await _ouvrirAPropos(tester);
    await _verifierEcran(tester, 'goldens/a_propos_plateforme_390.png');
  });
}
