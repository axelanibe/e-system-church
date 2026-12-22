import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/interieurs_a_maquette.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/diffuser_annonce_dialog.dart';
import 'package:esystem_church/screens/enfants_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/screens/mon_eglise_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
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
  bool get isAdmin => true;

  @override
  bool get isMembre => false;

  @override
  bool get canManageMembers => true;

  @override
  String? get role => 'admin_eglise';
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

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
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
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('Publier Activité exact puis Annonce serveur', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const PublierScreen(), api);
    expect(find.text('Culte'), findsOneWidget);
    expect(find.text('Activité'), findsOneWidget);
    expect(find.text('Annonce'), findsOneWidget);
    expect(find.text('Changer'), findsOneWidget);
    expect(find.text('Thème'), findsOneWidget);
    expect(find.text('Destinataires'), findsNothing);
    expect(find.textContaining('Durée calculée'), findsNothing);

    await tester.tap(find.text('Annonce'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Destinataires'), findsOneWidget);
    expect(find.text('Mon église'), findsOneWidget);
    expect(find.text('Thème'), findsNothing);

    final champs = find.byType(TextField);
    await tester.enterText(champs.at(0), 'Annonce test groupe A');
    await tester.enterText(champs.at(1), 'Message test groupe A');
    await tester.ensureVisible(find.text('Publier').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Publier').first);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final annonces = await tester.runAsync(() => api.getAnnonces());
    expect(
      annonces!.any((a) => a.title == 'Annonce test groupe A' && !a.broadcast),
      isTrue,
    );
  });

  testWidgets('Accueil sans écritures, chiffres compacts', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const HomeScreen(), api);
    expect(find.text('Bonjour'), findsNothing);
    expect(find.text('Actions'), findsNothing);
    expect(find.text('Activités'), findsNothing);
    expect(find.byType(CartesChiffresCompactes), findsOneWidget);
    expect(find.text('Membres'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Membres recherche filtre chiffres, aucun doublon', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(tester, const Scaffold(body: MembresScreen()), api);
    expect(find.text('Membres'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Actifs'), findsOneWidget);
    expect(find.text('À visiter'), findsOneWidget);
    expect(find.byType(BoutonSmartCompact), findsOneWidget);
    expect(find.byType(BoutonSurplusCompact), findsWidgets);
  });

  testWidgets('Cultes recherche filtre chiffres, aucune répétition', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(tester, const Scaffold(body: CultesScreen()), api);
    expect(find.text('Programme'), findsNothing);
    expect(find.text('Journée'), findsNothing);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('À venir'), findsWidgets);
    expect(find.byType(BoutonSmartCompact), findsOneWidget);
  });

  testWidgets('Présences recherche et chiffres présents absents total', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const Scaffold(body: CultesScreen(segmentInitial: 1)),
      api,
    );
    expect(find.text('Présents'), findsWidgets);
    expect(find.text('Absents'), findsWidgets);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Non pointé'), findsNothing);
    expect(find.text('Scanner'), findsOneWidget);
  });

  testWidgets('Visiteurs liste d abord, formulaire en feuille', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const Scaffold(body: CultesScreen(segmentInitial: 2)),
      api,
    );
    expect(find.text('Liste du culte'), findsNothing);
    expect(find.text('Nom du visiteur'), findsNothing);
    expect(find.text('Qui gère'), findsNothing);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('À saluer'), findsWidgets);
    expect(find.text('Visiteur'), findsOneWidget);
  });

  testWidgets('Écodim chiffres par classe, responsable en surplus', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(tester, const EnfantsScreen(), api);
    expect(find.text('Qui gère'), findsNothing);
    expect(find.text('Responsable absent'), findsNothing);
    expect(find.text('4 à 6 ans'), findsWidgets);
    expect(find.text('Présents'), findsWidgets);
    expect(find.text('Enfant'), findsOneWidget);
  });

  testWidgets('Radar recherche filtre chiffres', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const PastoralScreen(), api);
    expect(find.text('Parcours'), findsWidgets);
    expect(find.text('Alertes'), findsOneWidget);
    expect(find.text('Visites'), findsOneWidget);
    expect(find.text('Suivis'), findsOneWidget);
    expect(find.text('Non précisé'), findsNothing);
  });

  testWidgets('Identité Informations et Codes et QR compacts', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const MonEgliseScreen(), api);
    expect(find.text('Informations'), findsOneWidget);
    expect(find.text('Codes et QR'), findsOneWidget);
    expect(find.text('Nom du temple'), findsNothing);
    expect(find.text('Code fidèle'), findsOneWidget);
    expect(find.text('Invitations'), findsNothing);
    expect(find.text('Rôles'), findsNothing);
  });
}
