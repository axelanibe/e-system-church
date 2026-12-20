import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/screens/a_propos_screen.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/screens/verrouillage_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _Etat extends AppState {
  _Etat(this._api);
  final ApiService _api;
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
  bool get isAdmin => true;
  @override
  bool get canManageMembers => true;
}

Future<FauxApiService> _api(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  api.enseignementsAudioTest.add(
    const EnseignementAudio(
      id: 'enseignement-exemple',
      titre: 'La foi EXEMPLE',
      orateur: 'Pasteur EXEMPLE',
      datePredication: '2026-12-06',
      dureeSecondes: 2520,
      statut: 'publie',
    ),
  );
  api.cataloguePacksTest = const [
    PackCatalogue(
      tailleGo: 5,
      prixMontant: 5000,
      prixDevise: 'FCFA',
      pays: 'CI',
      etat: 'configure',
    ),
    PackCatalogue(tailleGo: 10),
    PackCatalogue(tailleGo: 25),
  ];
  api.detailPoolTest = const [
    EglisePoolDetail(
      churchId: 'mere-exemple',
      nom: 'Église mère EXEMPLE',
      estMere: true,
      utiliseOctets: 100 * 1024 * 1024,
    ),
    EglisePoolDetail(
      churchId: 'annexe-exemple',
      nom: 'Annexe EXEMPLE',
      utiliseOctets: 50 * 1024 * 1024,
    ),
  ];
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
          value: VerrouillageSecurite(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  testWidgets('enseignements 390, stockage, aucun pack prix', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const EnseignementsAudioScreen(), api);
    expect(find.text('Stockage partagé'), findsNothing);
    expect(find.text('Nouvel enseignement'), findsNothing);
    expect(find.byTooltip('Nouvel enseignement'), findsOneWidget);
    expect(find.textContaining('Pack'), findsNothing);
    expect(find.textContaining('FCFA'), findsNothing);
    expect(find.byTooltip('Télécharger'), findsNothing);
    expect(find.byTooltip('Signaler'), findsNothing);
    await expectLater(
      find.byType(EnseignementsAudioScreen),
      matchesGoldenFile('goldens/enseignements_maquette_390.png'),
    );
    await tester.tap(find.byTooltip('Plus d’actions').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Télécharger'), findsOneWidget);
    expect(find.text('Signaler'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('abonnement 390, packs là seulement', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const AbonnementScreen(), api);
    expect(find.text('Abonnement'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Packs d’espace'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pack 5 Go'), findsOneWidget);
    expect(find.text('5000 FCFA'), findsOneWidget);
    expect(find.text('Choisir'), findsNWidgets(3));
    expect(find.text('Espace partagé'), findsNWidgets(3));
    final choisir5 = tester.widget<FilledButton>(
      find.byKey(const Key('choisir-pack-5')),
    );
    final choisir10 = tester.widget<FilledButton>(
      find.byKey(const Key('choisir-pack-10')),
    );
    final choisir25 = tester.widget<FilledButton>(
      find.byKey(const Key('choisir-pack-25')),
    );
    expect(choisir5.onPressed, isNotNull);
    expect(choisir10.onPressed, isNull);
    expect(choisir25.onPressed, isNull);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -520));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(AbonnementScreen),
      matchesGoldenFile('goldens/abonnement_packs_390.png'),
    );
    await tester.ensureVisible(find.byKey(const Key('choisir-pack-5')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('choisir-pack-5')));
    await tester.pump(const Duration(milliseconds: 300));
    // Sélection sans paiement séparé, durée pack alignée 1 an.
    expect(find.text('Paiement'), findsNothing);
    expect(find.text('Choisi'), findsOneWidget);
    expect(find.text('Durée du pack'), findsOneWidget);
    expect(api.appelsCommandePaypal, 0);
    await tester.scrollUntilVisible(
      find.text('Renouveler'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Abonnement, 1 an'), findsOneWidget);
    expect(find.text('Pack 5 Go, 1 an'), findsOneWidget);
    expect(find.text('205 000 FCFA'), findsWidgets);
    await tester.ensureVisible(find.text('Renouveler'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Renouveler'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('205 000 FCFA'), findsWidgets);
    expect(find.text('Total PayPal'), findsOneWidget);
    expect(find.text('468,02 CAD'), findsWidgets);
    expect(find.text('Payer 468,02 CAD'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.dernierPackTailleGo, 5);
    expect(api.dernierePackDureeAnnees, 1);
    expect(api.appelsCommandePaypal, 1);
    expect(api.appelsCapturePaypal, 1);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
      find.text('Pack 5 Go actif'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pack 5 Go actif'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('abonnement iOS, statut seulement', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final api = await _api(tester);
    await _pomper(tester, const AbonnementScreen(), api);
    expect(find.text('Factures'), findsNothing);
    expect(find.textContaining('FCFA'), findsNothing);
    expect(find.text('S’abonner'), findsNothing);
    expect(find.text('Renouveler'), findsNothing);
    expect(find.textContaining('Pack'), findsNothing);
    expect(find.text('Nous joindre'), findsOneWidget);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('paramètres 390, six entrées', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const SettingsScreen(), api);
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
    expect(find.text('Mot de passe'), findsNothing);
    expect(find.text('Outils'), findsNothing);
    await expectLater(
      find.byType(SettingsScreen),
      matchesGoldenFile('goldens/parametres_maquette_390.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('verrouillage, mot de passe dedans', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, ecranReglagesVerrouillage(null), api);
    await tester.scrollUntilVisible(
      find.text('Mot de passe'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Mot de passe'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('à propos 390, logo fond blanc', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const AProposScreen(), api);
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(
      (image.image as AssetImage).assetName,
      'assets/logo-e-system-pro.png',
    );
    await expectLater(
      find.byType(AProposScreen),
      matchesGoldenFile('goldens/a_propos_logo_blanc_390.png'),
    );
    expect(tester.takeException(), isNull);
  });
}
