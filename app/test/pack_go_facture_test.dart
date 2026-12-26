import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/offrir_abonnement_screen.dart';
import 'package:esystem_church/services/api_service.dart';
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
}

Future<FauxApiService> _api(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  api.cataloguePacksTest = const [
    PackCatalogue(
      tailleGo: 5,
      prixMontant: 10000,
      prixDevise: 'FCFA',
      pays: 'CI',
      etat: 'configure',
    ),
    PackCatalogue(
      tailleGo: 10,
      prixMontant: 18000,
      prixDevise: 'XOF',
      pays: 'CI',
      etat: 'configure',
    ),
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
  FauxApiService api, {
  double hauteur = 1600,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _Etat(api),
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

Future<void> _voir(WidgetTester tester, Finder cible) async {
  final vertical = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
  if (cible.evaluate().isEmpty && vertical.evaluate().isNotEmpty) {
    tester.state<ScrollableState>(vertical.first).position.jumpTo(0);
    await tester.pump(const Duration(milliseconds: 250));
  }
  for (var i = 0; i < 24 && cible.evaluate().isEmpty; i++) {
    await tester.drag(vertical.first, const Offset(0, -420));
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.ensureVisible(cible);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _toucher(WidgetTester tester, Finder cible) async {
  await _voir(tester, cible);
  await tester.tap(cible);
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _segment(String cle, String libelle) =>
    find.descendant(of: find.byKey(Key(cle)), matching: find.text(libelle));

void main() {
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  test('quota plan_code, pool actif base plus packs, Go 1024', () {
    final quota = QuotaAudio.fromJson(const {
      'plan_code': 'mission',
      'base_octets': 2 * octetsParGo,
      'packs_octets': 5 * octetsParGo,
      'quota_octets': 25 * octetsParGo,
      'utilise_octets': octetsParGo,
      'detail_eglises': [
        {
          'church_id': 'a',
          'nom': 'A',
          'limite_octets': 8 * octetsParGo,
          'reserve_octets': octetsParGo,
        },
      ],
    });
    expect(quota.planCode, 'mission');
    expect(quota.poolActifOctets, 7 * octetsParGo);
    expect(quota.limitesDepassentPool, isTrue);
    expect(quota.reservesDepassentPool, isFalse);
    expect(quota.partUtilisee, closeTo(1 / 7, 0.001));
  });

  test('catalogue FCFA XOF XAF exact, autre devise null local', () {
    for (final devise in ['FCFA', 'XOF', 'XAF']) {
      final pack = PackCatalogue(
        tailleGo: 5,
        prixMontant: 10000,
        prixDevise: devise,
        etat: 'configure',
      );
      expect(pack.montantFcfaDuree(3), 30000, reason: devise);
    }
    const cad = PackCatalogue(
      tailleGo: 5,
      prixMontant: 15,
      prixDevise: 'CAD',
      etat: 'configure',
    );
    expect(cad.montantFcfaDuree(3), isNull);
    expect(cad.montantCatalogueDuree(3), 45);
  });

  testWidgets('abonnement sélection unique, désélection, durée suit puis '
      'manuelle, promo abonnement seul', (tester) async {
    final api = await _api(tester);
    final fin = DateTime.now().add(const Duration(days: 30));
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    await tester.runAsync(
      () => api.creerCodePromoPlateforme(
        code: 'LANCEMENT',
        typeReduction: 'pourcentage',
        valeur: 10,
        dateFin: iso(fin),
        utilisationsMax: 5,
      ),
    );
    await _pomper(tester, const AbonnementScreen(), api);
    await _voir(tester, find.text('Packs d’espace'));
    expect(find.text('Choisi'), findsNothing);
    expect(find.text('Durée du pack'), findsNothing);

    await _toucher(tester, find.byKey(const Key('choisir-pack-5')));
    expect(find.text('Choisi'), findsOneWidget);
    expect(find.text('Durée du pack'), findsOneWidget);
    expect(find.text('Paiement'), findsNothing);
    expect(api.appelsCommandePaypal, 0);

    // Durée abonnement 3 ans, pack suit par défaut.
    await _toucher(tester, _segment('duree-segmentee', '3 ans'));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('Pack 5 Go, 3 ans'), findsOneWidget);
    expect(find.text('30 000 FCFA'), findsWidgets);

    // Promo 10 pour cent sur abonnement 405 000 seulement.
    await _voir(tester, find.widgetWithText(TextField, 'Code promo'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Code promo'),
      'LANCEMENT',
    );
    await _toucher(tester, find.text('Appliquer'));
    await tester.pump(const Duration(milliseconds: 600));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('364 500 FCFA'), findsWidgets);
    expect(find.text('394 500 FCFA'), findsWidgets);

    // Durée pack manuelle 10 ans, puis abonnement 1 an.
    await _toucher(tester, _segment('duree-pack-segmentee', '10 ans'));
    await _toucher(tester, _segment('duree-segmentee', '1 an'));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('Pack 5 Go, 10 ans'), findsOneWidget);
    expect(find.text('250 000 FCFA'), findsWidgets);

    // Retoucher désélectionne, durée pack disparaît.
    await _toucher(tester, find.byKey(const Key('choisir-pack-5')));
    expect(find.text('Choisi'), findsNothing);
    expect(find.text('Durée du pack'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('autre devise, total exact aperçu serveur avant paiement', (
    tester,
  ) async {
    final api = await _api(tester);
    api.cataloguePacksTest = const [
      PackCatalogue(
        tailleGo: 5,
        prixMontant: 15,
        prixDevise: 'CAD',
        pays: 'CA',
        etat: 'configure',
      ),
    ];
    await _pomper(tester, const AbonnementScreen(), api);
    await _toucher(tester, find.byKey(const Key('choisir-pack-5')));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('15 CAD'), findsWidgets);
    expect(find.text('Total exact à l’aperçu'), findsOneWidget);
    await _toucher(tester, find.text('Renouveler'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('6 570 FCFA'), findsWidgets);
    expect(find.text('156 570 FCFA'), findsWidgets);
    expect(api.dernierPackTailleGo, 5);
    expect(api.dernierePackDureeAnnees, 1);
    expect(api.appelsCommandePaypal, 0);
  });

  testWidgets('facture pack détail, reprise pending restaure tout', (
    tester,
  ) async {
    final api = await _api(tester);
    final fin = DateTime.now().add(const Duration(days: 30));
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    await tester.runAsync(
      () => api.creerCodePromoPlateforme(
        code: 'LANCEMENT',
        typeReduction: 'pourcentage',
        valeur: 10,
        dateFin: iso(fin),
        utilisationsMax: 5,
      ),
    );
    api.facturesAbonnement = [
      {
        'id': 'facture-pending',
        'numero': 'ABO-2026-001',
        'statut': 'en_attente',
        'created_at': '2026-12-18T10:00:00Z',
        'duree_annees': 3,
        'plan_code': 'mission',
        'code_promo': 'LANCEMENT',
        'montant_abonnement_fcfa': 162000,
        'montant_pack_fcfa': 100000,
        'montant_fcfa': 262000,
        'montant_cad': 598.15,
        'pack_taille_go': 5,
        'pack_duree_annees': 10,
        'pack_prix_annuel': 10000,
        'pack_devise': 'FCFA',
        'pack_pays': 'CI',
      },
    ];
    await _pomper(
      tester,
      const AbonnementScreen(segmentInitial: 1),
      api,
      hauteur: 844,
    );
    expect(find.textContaining('Pack 5 Go, 10 an(s)'), findsWidgets);
    expect(find.text('Reprendre'), findsOneWidget);
    expect(find.text('Annuler la demande'), findsOneWidget);

    await tester.tap(
      find.byKey(const Key('reprendre-demande-facture-pending')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('162 000 FCFA'), findsWidgets);
    expect(find.text('100 000 FCFA'), findsWidgets);
    expect(find.text('262 000 FCFA'), findsWidgets);
    expect(api.appelsCommandePaypal, 0);

    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('Abonnement, 3 ans'), findsOneWidget);
    expect(find.text('Pack 5 Go, 10 ans'), findsOneWidget);
    expect(find.textContaining('LANCEMENT, abonnement'), findsOneWidget);
    final segmentPack = tester.widget<SegmentedButton<int>>(
      find.byKey(const Key('duree-pack-segmentee')),
    );
    expect(segmentPack.selected, {10});

    await _toucher(tester, find.text('Renouveler'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.derniereFactureAbonnement, 'facture-pending');
    expect(api.dernierPlanCodePaypal, 'mission');
    expect(api.dernierCodePromoPaypal, 'LANCEMENT');
    expect(api.dernierPackTailleGo, 5);
    expect(api.dernierePackDureeAnnees, 10);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('distribution pool actif, curseurs, dépassement bloqué', (
    tester,
  ) async {
    final api = await _api(tester);
    api.packsAudioTestGo = [5];
    api.planCodePoolTest = 'mission';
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
        limiteOctets: 8 * octetsParGo,
        reserveOctets: octetsParGo,
      ),
    ];
    await _pomper(tester, const AbonnementScreen(), api);
    await _voir(tester, find.text('Stockage partagé'));
    // Pool actif historique 2 plus 5, jamais quota plan choisi.
    expect(find.textContaining('sur 7 Go'), findsOneWidget);
    expect(find.text('Plan choisi, 1 Go après paiement.'), findsOneWidget);
    expect(
      find.text('Limites actuelles au dessus du pool actif.'),
      findsOneWidget,
    );
    await _toucher(tester, find.text('Répartir Annexe EXEMPLE'));
    expect(find.text('Pool actif, 7 Go'), findsOneWidget);
    expect(
      find.textContaining('Limites distribuées, 8 Go / 7 Go'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Réserve incluse dans la limite'),
      findsOneWidget,
    );
    final curseurLimite = tester.widget<Slider>(
      find.byKey(const Key('curseur-limite-repartition')),
    );
    expect(curseurLimite.min, 0);
    expect(curseurLimite.max, 7);
    final curseurReserve = tester.widget<Slider>(
      find.byKey(const Key('curseur-reserve-repartition')),
    );
    expect(curseurReserve.min, 0);
    expect(curseurReserve.max, 7);
    var enregistrer = tester.widget<FilledButton>(
      find.byKey(const Key('enregistrer-repartition')),
    );
    expect(enregistrer.onPressed, isNull);

    curseurLimite.onChanged!(6);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining('Limites distribuées, 6 Go / 7 Go'),
      findsOneWidget,
    );
    expect(find.text('Reste, 1 Go'), findsOneWidget);
    enregistrer = tester.widget<FilledButton>(
      find.byKey(const Key('enregistrer-repartition')),
    );
    expect(enregistrer.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('enregistrer-repartition')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.detailPoolTest.last.limiteOctets, 6 * octetsParGo);
    expect(api.detailPoolTest.last.reserveOctets, octetsParGo);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offrir sélection, durée, lignes, capture 390 pack choisi', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(tester, const OffrirAbonnementScreen(), api, hauteur: 844);
    await _voir(tester, find.text('Packs d’espace'));
    expect(find.text('Choisi'), findsNothing);
    await _toucher(tester, find.byKey(const Key('choisir-pack-5')));
    await _toucher(tester, _segment('duree-segmentee', '3 ans'));
    // ignore: avoid_print
    await _voir(tester, find.byKey(const Key('resume-offre-offrir')));
    expect(find.text('Abonnement, 3 ans'), findsOneWidget);
    expect(find.text('Pack 5 Go, 3 ans'), findsOneWidget);
    expect(find.text('435 000 FCFA'), findsWidgets);
    await expectLater(
      find.byType(OffrirAbonnementScreen),
      matchesGoldenFile('goldens/offrir_pack_choisi_390.png'),
    );
    // Manuelle 1 an, abonnement reste 3 ans.
    await _toucher(tester, _segment('duree-pack-segmentee', '1 an'));
    await _voir(tester, find.byKey(const Key('resume-offre-offrir')));
    expect(find.text('Pack 5 Go, 1 an'), findsOneWidget);
    expect(find.text('415 000 FCFA'), findsWidgets);
    await _toucher(tester, find.text('Payer'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(api.dernierPackTailleGo, 5);
    expect(api.dernierePackDureeAnnees, 1);
    expect(api.appelsCommandePaypal, 0);
  });

  testWidgets('offrir reprise pending et annulation gardées', (tester) async {
    final api = await _api(tester);
    final recu = Map<String, dynamic>.from(
      api.captureOffrirTest['recu_donateur'] as Map,
    );
    api.offrirMere = {
      ...api.offrirMere,
      'historique': [
        {
          ...recu,
          'id': 'offrir-pending',
          'statut': 'en_attente',
          'payee_at': null,
          'duree_annees': 3,
          'plan_code': 'mission',
          'montant_abonnement_fcfa': 180000,
          'montant_pack_fcfa': 30000,
          'montant_fcfa': 210000,
          'montant_cad': 479.43,
          'montant_devise': 479.43,
          'pack_taille_go': 5,
          'pack_duree_annees': 3,
          'pack_prix_annuel': 10000,
          'pack_devise': 'FCFA',
          'pack_pays': 'CI',
        },
      ],
    };
    await _pomper(tester, const OffrirAbonnementScreen(), api);
    await _voir(
      tester,
      find.byKey(const Key('reprendre-demande-offrir-pending')),
    );
    expect(find.textContaining('Pack'), findsWidgets);
    await tester.tap(find.byKey(const Key('reprendre-demande-offrir-pending')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('180 000 FCFA'), findsWidgets);
    expect(find.text('30 000 FCFA'), findsWidgets);
    expect(find.text('210 000 FCFA'), findsWidgets);
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await _voir(tester, find.byKey(const Key('resume-offre-offrir')));
    expect(find.text('Pack 5 Go, 3 ans'), findsWidgets);
    await _voir(
      tester,
      find.byKey(const Key('annuler-demande-offrir-pending')),
    );
    await tester.tap(find.byKey(const Key('annuler-demande-offrir-pending')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('confirmer-annuler-demande')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.appelsAnnulerDemande, 1);
    expect(find.textContaining('annulée, aucun paiement'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('abonnement capture 390 pack choisi', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const AbonnementScreen(), api, hauteur: 844);
    await _toucher(tester, find.byKey(const Key('choisir-pack-5')));
    await _voir(tester, find.text('Récapitulatif'));
    expect(find.text('Pack 5 Go, 1 an'), findsOneWidget);
    await expectLater(
      find.byType(AbonnementScreen),
      matchesGoldenFile('goldens/abonnement_pack_choisi_390.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS offrir, aucun pack prix achat', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final api = await _api(tester);
    await _pomper(tester, const OffrirAbonnementScreen(), api, hauteur: 844);
    expect(find.textContaining('Pack'), findsNothing);
    expect(find.textContaining('FCFA'), findsNothing);
    expect(find.text('Payer'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
