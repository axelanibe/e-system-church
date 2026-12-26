import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/offrir_abonnement_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _ApiOffrir extends FauxApiService {
  @override
  Future<List<NotificationFidele>> getMesNotifications() async => const [
    NotificationFidele(
      id: 'notif-offrir',
      titre: 'Offrir l’abonnement',
      message:
          'Reçu DON-2026-TEST01, payé. Pour Église Mère Shalom, '
          '150 000 FCFA · 342,45 CAD.',
      type: 'offrir_abonnement',
      referenceId: 'facture-offrir-test',
    ),
  ];
}

class _Etat extends AppState {
  _Etat(this._api, {required this.admin, required this.tutelle});

  final ApiService _api;
  final bool admin;
  final bool tutelle;

  @override
  ApiService get api => _api;

  @override
  Church? get church => Church(
    id: tutelle ? 'eglise-tutelle' : 'eglise-mere',
    code: tutelle ? 'ESC-0002' : 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: tutelle ? 'Temple Tutelle' : 'Église Mère Shalom',
    nomTemple: tutelle ? 'Temple Tutelle' : 'Église Mère Shalom',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
    parentChurchId: tutelle ? 'eglise-mere' : null,
  );

  @override
  AppUser? get user =>
      const AppUser(id: 'u-test', fullName: 'Awa Koné', email: 'awa@test.ci');

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin;

  @override
  String? get role => admin ? 'admin_eglise' : 'membre';
}

Future<_ApiOffrir> _api(WidgetTester tester) async {
  final api = _ApiOffrir();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.membreEmail,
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
}

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$nom.png'),
  );
}

void main() {
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  testWidgets('fidèle mère, Votre église, tarifs verrouillés, capture 390', (
    tester,
  ) async {
    final api = await _api(tester);
    api.offrirMere = {
      ...api.offrirMere,
      'est_annexe': false,
      'est_mere': true,
      'eglise_donatrice_nom': 'Église Mère Shalom',
    };
    await _pomper(
      tester,
      const OffrirAbonnementScreen(),
      _Etat(api, admin: false, tutelle: false),
    );
    expect(find.text('Pour Église Mère Shalom'), findsOneWidget);
    expect(find.text('Votre église'), findsOneWidget);
    expect(find.text('Forfait choisi'), findsOneWidget);
    expect(find.text('Changer'), findsOneWidget);
    expect(find.byKey(const Key('duree-segmentee')), findsOneWidget);
    expect(find.byKey(const Key('resume-offre-offrir')), findsOneWidget);
    expect(find.textContaining('150 000 FCFA · 342,45 CAD'), findsOneWidget);
    expect(find.textContaining('1 200 000 FCFA'), findsNothing);
    expect(find.textContaining('60 000 FCFA'), findsNothing);
    expect(find.textContaining('environ '), findsWidgets);
    expect(find.textContaining('Soit'), findsNothing);
    expect(find.textContaining('/mois'), findsWidgets);
    expect(find.text('Tarifs verrouillés au paiement.'), findsOneWidget);
    expect(find.textContaining('figés par le serveur'), findsNothing);
    await _capture(tester, 'offrir_fidele_mere_390');
  });

  testWidgets('admin tutelle, porte menu et cible racine, capture 390', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const Scaffold(body: MaquetteMenu()),
      _Etat(api, admin: true, tutelle: true),
    );
    await tester.dragUntilVisible(
      find.text('Offrir l’abonnement'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.ensureVisible(find.text('Offrir l’abonnement'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Offrir l’abonnement'), findsOneWidget);
    await tester.tap(find.text('Offrir l’abonnement'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Pour Église Mère Shalom'), findsOneWidget);
    expect(find.text('Église mère racine'), findsOneWidget);
    await _capture(tester, 'offrir_admin_tutelle_390');
  });

  testWidgets('reçu complet et historique, capture 390', (tester) async {
    final api = await _api(tester);
    final recu = Map<String, dynamic>.from(
      api.captureOffrirTest['recu_donateur'] as Map,
    );
    api.offrirMere = {
      ...api.offrirMere,
      'historique': [recu],
    };
    await _pomper(
      tester,
      const OffrirAbonnementScreen(),
      _Etat(api, admin: false, tutelle: true),
    );
    await tester.scrollUntilVisible(
      find.text('Historique'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Historique'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('DON-2026-TEST01'), findsWidgets);
    expect(find.textContaining('342,45 CAD'), findsWidgets);
    expect(find.text('payé, activation immédiate'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pump(const Duration(milliseconds: 300));
    await _capture(tester, 'offrir_recu_historique_390');
  });

  testWidgets('durée segmentée, résumé unique, Changer feuille', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const OffrirAbonnementScreen(),
      _Etat(api, admin: false, tutelle: false),
    );
    await tester.tap(find.text('10 ans'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('resume-offre-offrir')), findsOneWidget);
    expect(
      find.textContaining('1 200 000 FCFA · 2 739,60 CAD'),
      findsOneWidget,
    );
    expect(find.textContaining('150 000 FCFA ·'), findsNothing);
    await tester.tap(find.text('Changer'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Comparer les forfaits'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.tap(find.text('Mission'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Mission'), findsOneWidget);
  });

  testWidgets('Payer ouvre la carte avant toute attente', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const OffrirAbonnementScreen(),
      _Etat(api, admin: false, tutelle: false),
    );
    await tester.scrollUntilVisible(
      find.text('Payer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Payer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('Nom sur la carte'), findsWidgets);
    expect(find.text('Numéro de carte'), findsWidgets);
    expect(api.dernierApercuToken, isNull);
    expect(api.appelsAnnulerDemande, 0);
  });

  testWidgets('demande en attente annulable et reprenable', (tester) async {
    final api = await _api(tester);
    final recu = Map<String, dynamic>.from(
      api.captureOffrirTest['recu_donateur'] as Map,
    );
    api.offrirMere = {
      ...api.offrirMere,
      'historique': [
        {...recu, 'statut': 'en_attente', 'payee_at': null},
      ],
    };
    await _pomper(
      tester,
      const OffrirAbonnementScreen(),
      _Etat(api, admin: false, tutelle: true),
    );
    await tester.scrollUntilVisible(
      find.text('Annuler la demande'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Annuler la demande'), findsOneWidget);
    await tester.tap(find.text('Annuler la demande'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Annuler la demande ?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmer-annuler-demande')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.appelsAnnulerDemande, 1);
    expect(find.text('Annuler la demande'), findsNothing);
    await tester.scrollUntilVisible(
      find.textContaining('annulée, aucun paiement'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('annulée, aucun paiement'), findsOneWidget);
  });

  testWidgets('notification Offrir ouvre le reçu, iOS absent', (tester) async {
    final api = await _api(tester);
    final etat = _Etat(api, admin: true, tutelle: true);
    final notifications = await tester.runAsync(
      () => chargerNotifications(etat),
    );
    final offrir = notifications!.where(
      (n) => n.titre == 'Offrir l’abonnement',
    );
    expect(offrir, hasLength(1));
    expect(offrir.single.ecran(), isA<OffrirAbonnementScreen>());

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final notificationsIos = await tester.runAsync(
      () => chargerNotifications(etat),
    );
    expect(
      notificationsIos!.where((n) => n.titre == 'Offrir l’abonnement'),
      isEmpty,
    );
    await _pomper(tester, const OffrirAbonnementScreen(), etat);
    expect(find.textContaining('Forfait de base gratuit'), findsOneWidget);
    expect(find.textContaining('FCFA'), findsNothing);
    expect(find.textContaining('CAD'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
