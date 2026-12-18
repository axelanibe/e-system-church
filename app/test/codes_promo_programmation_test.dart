import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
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

class _StockageMemoire implements StockageVerrouillage {
  final Map<String, String> valeurs = {};

  @override
  Future<String?> lire(String cle) async => valeurs[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;

  @override
  Future<void> supprimer(String cle) async => valeurs.remove(cle);
}

String _jour(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Future<Map<String, dynamic>> _creer(
  FauxApiService api,
  String code, {
  required int debutJours,
  required int finJours,
  bool repetition = true,
}) {
  final maintenant = DateTime.now();
  final debut = maintenant.add(Duration(days: debutJours));
  final fin = maintenant.add(Duration(days: finJours));
  return api.creerCodePromoPlateforme(
    code: code,
    typeReduction: 'pourcentage',
    valeur: 10,
    dateFin: _jour(fin),
    utilisationsMax: 50,
    debutAt: debut,
    finAt: fin,
    plansCibles: const ['mission', 'base'],
    cibleEglises: 'toutes',
    eglisesCibles: const [],
    utilisationsMaxParEglise: 1,
    repetitionAnnuelle: repetition,
    notificationActive: true,
    notificationAvantJours: 3,
  );
}

Future<FauxApiService> _apiSeed() async {
  final api = FauxApiService();
  api.eglisesPlateformeTest = [
    {
      'id': 'eglise-racine',
      'nom': 'Église Racine EXEMPLE',
      'nom_temple': 'Temple Racine EXEMPLE',
      'ville': 'Abidjan',
      'code': 'ESC-0100',
      'parent_church_id': null,
    },
    {
      'id': 'eglise-annexe',
      'nom': 'Annexe EXEMPLE',
      'nom_temple': 'Temple Annexe EXEMPLE',
      'ville': 'Bouaké',
      'code': 'ESC-0101',
      'parent_church_id': 'eglise-racine',
    },
  ];
  await api.login(
    identifiant: DemoAccounts.adminEmail,
    password: DemoAccounts.password,
  );
  await _creer(
    api,
    'ANCIEN',
    debutJours: -40,
    finJours: -10,
    repetition: false,
  );
  final vieux = await _creer(api, 'VIEUX', debutJours: -1, finJours: 10);
  await api.actionCodePromoPlateforme('${vieux['id']}', 'archiver');
  await _creer(api, 'RENTREE', debutJours: -1, finJours: 10);
  final camp = await _creer(api, 'CAMP', debutJours: -1, finJours: 10);
  await api.actionCodePromoPlateforme('${camp['id']}', 'pause');
  await _creer(api, 'NOEL', debutJours: 10, finJours: 40);
  return api;
}

Future<void> _pomper(WidgetTester tester, FauxApiService api) async {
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
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
          value: VerrouillageSecurite(
            stockage: _StockageMemoire(),
            biometrie: const BiometrieIndisponible(),
          ),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const PlateformeScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.tap(find.byKey(const ValueKey('onglet-Codes promo')));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
}

void _hauteurMinimale(WidgetTester tester, String cle) {
  final taille = tester.getSize(find.byKey(ValueKey(cle)));
  expect(taille.height, greaterThanOrEqualTo(44), reason: cle);
}

void main() {
  test('faux, états, actions, historique et validation période', () async {
    final api = await _apiSeed();
    final codes = await api.getCodesPromoPlateforme();
    Map<String, dynamic> parCode(String code) =>
        codes.firstWhere((promo) => promo['code'] == code);

    expect(parCode('NOEL')['etat'], 'programme');
    expect(parCode('RENTREE')['etat'], 'actif');
    expect(parCode('CAMP')['etat'], 'pause');
    expect(parCode('ANCIEN')['etat'], 'termine');
    expect(parCode('VIEUX')['etat'], 'archive');
    expect(parCode('NOEL')['plans_cibles'], ['mission', 'base']);
    expect(parCode('NOEL')['utilisations_max_par_eglise'], 1);
    expect(parCode('NOEL')['repetition_annuelle'], true);
    expect(parCode('NOEL')['notification_avant_jours'], 3);
    expect(parCode('NOEL')['cycle_debut'], isNotNull);
    expect((parCode('CAMP')['historique'] as List).first['action'], 'pause');

    final noel = parCode('NOEL');
    final pause = await api.actionCodePromoPlateforme('${noel['id']}', 'pause');
    expect(pause['etat'], 'pause');
    final reprise = await api.actionCodePromoPlateforme(
      '${noel['id']}',
      'reprendre',
    );
    expect(reprise['etat'], 'programme');
    final copie = await api.actionCodePromoPlateforme(
      '${noel['id']}',
      'dupliquer',
    );
    expect(copie['code'], 'NOEL-COPIE');
    expect(copie['utilisations_cycle'], 0);
    final archive = await api.actionCodePromoPlateforme(
      '${copie['id']}',
      'archiver',
    );
    expect(archive['etat'], 'archive');
    expect(archive['archive_at'], isNotNull);

    await expectLater(
      api.validerCodePromo(code: 'NOEL', dureeAnnees: 1, planCode: 'base'),
      throwsA(isA<ApiException>()),
    );
    final validation = await api.validerCodePromo(
      code: 'RENTREE',
      dureeAnnees: 1,
      planCode: 'base',
    );
    expect(validation.valide, true);
    await expectLater(
      api.validerCodePromo(
        code: 'RENTREE',
        dureeAnnees: 1,
        planCode: 'croissance',
      ),
      throwsA(isA<ApiException>()),
    );
  });

  testWidgets('liste 390, filtres, recherche, petits boutons, golden', (
    tester,
  ) async {
    final api = await tester.runAsync(_apiSeed);
    await _pomper(tester, api!);

    expect(find.text('Codes promo (5)'), findsOneWidget);
    expect(find.text('NOEL'), findsOneWidget);
    expect(find.text('Programmé'), findsOneWidget);
    expect(find.textContaining('0 sur 50 usages'), findsWidgets);
    for (final cle in [
      'codes-nouveau-code-promo',
      'promo-filtre-tous',
      'promo-filtre-programmes',
      'promo-filtre-actifs',
      'promo-filtre-pause',
      'promo-filtre-termines',
      'promo-filtre-archives',
    ]) {
      _hauteurMinimale(tester, cle);
    }
    final pause = find.text('Pause').first;
    expect(tester.getSize(pause).height, lessThanOrEqualTo(44));
    expect(find.text('Dupliquer'), findsWidgets);
    expect(find.text('Archiver'), findsWidgets);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/codes_promo_programmation_liste_390.png'),
    );

    await tester.tap(find.byKey(const ValueKey('promo-filtre-programmes')));
    await tester.pump();
    expect(find.text('NOEL'), findsOneWidget);
    expect(find.text('RENTREE'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('promo-filtre-tous')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('promo-recherche')),
      'rentree',
    );
    await tester.pump();
    expect(find.text('RENTREE'), findsOneWidget);
    expect(find.text('NOEL'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('détail 390, sections repliées, pause et historique', (
    tester,
  ) async {
    final api = await tester.runAsync(_apiSeed);
    await _pomper(tester, api!);

    await tester.tap(find.text('NOEL'));
    await tester.pumpAndSettle();
    expect(find.text('Code promo'), findsOneWidget);
    expect(find.text('Période'), findsOneWidget);
    expect(find.text('Ciblage'), findsOneWidget);
    expect(find.text('Plafonds'), findsOneWidget);
    expect(find.text('Répétition et notification'), findsOneWidget);
    expect(find.text('Historique'), findsOneWidget);
    // Détails fermés au départ, essentiel seul visible.
    expect(find.text('Plans'), findsNothing);
    expect(find.text('Création'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/codes_promo_programmation_detail_390.png'),
    );
    for (final cle in [
      'promo-detail-copier',
      'promo-detail-partager',
      'promo-detail-pause',
      'promo-detail-dupliquer',
      'promo-detail-archiver',
      'promo-section-periode',
      'promo-section-ciblage',
      'promo-section-plafonds',
      'promo-section-repetition',
      'promo-section-historique',
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey(cle)));
      _hauteurMinimale(tester, cle);
    }

    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-section-ciblage')),
    );
    await tester.tap(find.byKey(const ValueKey('promo-section-ciblage')));
    await tester.pump();
    expect(find.text('Mission, Base'), findsWidgets);
    expect(find.text('Toutes les églises'), findsWidgets);

    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-section-historique')),
    );
    await tester.tap(find.byKey(const ValueKey('promo-section-historique')));
    await tester.pump();
    expect(find.text('Création'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-detail-pause')),
    );
    await tester.tap(find.byKey(const ValueKey('promo-detail-pause')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('En pause'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('promo-detail-reprendre')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('formulaire 390, sections, ciblage racine, aperçu, golden', (
    tester,
  ) async {
    final api = await tester.runAsync(_apiSeed);
    await _pomper(tester, api!);

    await tester.tap(find.byKey(const ValueKey('codes-nouveau-code-promo')));
    await tester.pumpAndSettle();
    expect(find.text('Programmer un code'), findsOneWidget);
    expect(find.text('Pourcentage'), findsOneWidget);
    expect(find.text('Montant'), findsOneWidget);
    expect(find.byKey(const ValueKey('promo-debut')), findsOneWidget);
    expect(find.byKey(const ValueKey('promo-fin')), findsOneWidget);
    // Ciblage, plafonds et répétition repliés, résumés visibles.
    expect(find.textContaining('Mission, Base'), findsWidgets);
    expect(find.textContaining('50 usages, 1 par église'), findsWidgets);
    expect(find.byKey(const ValueKey('promo-plan-mission')), findsNothing);

    await tester.enterText(find.byType(TextFormField).at(0), 'NOËL');
    await tester.enterText(find.byType(TextFormField).at(1), '10');
    await tester.pump();
    expect(find.text('Accepté, enregistré comme NOEL.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/codes_promo_programmation_formulaire_390.png'),
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-form-section-ciblage')),
    );
    await tester.tap(find.byKey(const ValueKey('promo-form-section-ciblage')));
    await tester.pump();
    expect(find.byKey(const ValueKey('promo-plan-mission')), findsOneWidget);
    expect(find.byKey(const ValueKey('promo-plan-base')), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-cible-choisir')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('promo-cible-choisir')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Temple Racine EXEMPLE'), findsOneWidget);
    expect(find.textContaining('Temple Annexe EXEMPLE'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('promo-eglise-eglise-racine')));
    await tester.pump();

    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-form-section-repetition')),
    );
    await tester.tap(
      find.byKey(const ValueKey('promo-form-section-repetition')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('promo-notification')));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-notification-3')),
    );
    await tester.tap(find.byKey(const ValueKey('promo-notification-3')));
    await tester.pump();
    expect(find.textContaining('notification 3 jours avant'), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('promo-programmer')));
    _hauteurMinimale(tester, 'promo-programmer');
    expect(
      tester.getSize(find.byKey(const ValueKey('promo-programmer'))).width,
      lessThan(300),
    );
    await tester.tap(find.byKey(const ValueKey('promo-programmer')));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Codes promo (6)'), findsOneWidget);
    expect(find.text('NOEL'), findsWidgets);

    final codes = await tester.runAsync(() => api.getCodesPromoPlateforme());
    final cree = codes!.firstWhere(
      (promo) => promo['code'] == 'NOEL' && promo['cible_eglises'] == 'choisir',
    );
    expect(cree['plans_cibles'], ['mission', 'base']);
    expect(cree['eglises_cibles'], ['eglise-racine']);
    expect(cree['notification_active'], true);
    expect(cree['notification_avant_jours'], 3);
    expect(cree['repetition_annuelle'], true);
    expect(tester.takeException(), isNull);
  });
}
