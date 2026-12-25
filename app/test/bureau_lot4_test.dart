import 'dart:convert';

import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/services/bible_hors_ligne_service.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _SourceLot4 implements BureauSource {
  @override
  Future<BureauDonnees> charger(AppState etat) async => const BureauDonnees(
    membresActifs: 128,
    cultesMois: 8,
    recettesMois: 415000,
    depensesMois: 125000,
  );

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

Widget _app({bool mere = true}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: mere ? null : 'eglise-mere-test',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: 'admin_eglise',
    eglises: [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: _SourceLot4(),
        heureFixe: DateTime(2026, 12, 16, 18, 9),
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _capture(WidgetTester tester, String nom) async {
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(BureauCoquille)),
    );
  });
  await tester.pump();
  // Golden bureau inconditionnel, échec si absent ou écart.
  await expectLater(
    find.byType(BureauCoquille),
    matchesGoldenFile('goldens/$nom'),
  );
}

Future<void> _stabiliser(WidgetTester tester) async {
  // Logo pause animé en boucle calme, aucun pumpAndSettle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _attendre(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
}

Future<void> _ouvrirRegie(WidgetTester tester) async {
  await tester.runAsync(() async {
    final bible = BibleHorsLigneService();
    await bible.getLivresBible();
    await bible.getChapitreBible(code: 'GEN', chapitre: 1);
    await bible.getChapitreBible(code: 'JHN', chapitre: 3);
  });
  await _stabiliser(tester);
  await tester.tap(find.byKey(const ValueKey('mode-culte-bas')));
  await _attendre(tester);
  await tester.tap(find.widgetWithText(OutlinedButton, 'Projection'));
  await _attendre(tester);
  expect(find.text('PROGRAMME DU CULTE'), findsOneWidget);
  expect(find.text('Direct télévision'), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canalStockage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final stockageTest = <String, String>{};
  setUp(() {
    stockageTest.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalStockage, (appel) async {
          final arguments = Map<String, dynamic>.from(
            appel.arguments as Map? ?? const {},
          );
          final cle = arguments['key']?.toString() ?? '';
          return switch (appel.method) {
            'read' => stockageTest[cle],
            'write' => stockageTest[cle] = arguments['value'].toString(),
            'delete' => stockageTest.remove(cle),
            'deleteAll' => stockageTest.clear(),
            'containsKey' => stockageTest.containsKey(cle),
            'readAll' => Map<String, String>.from(stockageTest),
            _ => null,
          };
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalStockage, null);
  });

  test('référence Bible analysée, mot rejeté', () {
    final ref = analyserReference('Jean 3:16');
    expect(ref?.livre, 'Jean');
    expect(ref?.chapitre, 3);
    expect(ref?.verset, 16);
    expect(analyserReference('Genèse 1 1')?.verset, 1);
    expect(analyserReference('1 Corinthiens 13:4')?.livre, '1 Corinthiens');
    expect(analyserReference('amour'), isNull);
    final plage = analyserReference('Matthieu 1:1-3');
    expect(plage?.livre, 'Matthieu');
    expect(plage?.verset, 1);
    expect(plage?.versetFin, 3);
    expect(analyserReference('1 Jean 1:9')?.livre, '1 Jean');
    expect(analyserPlageSeule('1:1-3', 'Matthieu')?.versetFin, 3);
  });

  test('suggestions intelligentes, 1 J, Mathieu, plage', () {
    const livres = [
      BureauLivreReference('MAT', 'Matthieu', 'Évangile selon Matthieu'),
      BureauLivreReference('JHN', 'Jean', 'Évangile selon Jean'),
      BureauLivreReference('1JN', '1 Jean', 'Première épître de Jean'),
      BureauLivreReference('JAS', 'Jacques', 'Épître de Jacques'),
      BureauLivreReference('GEN', 'Genèse', 'Genèse'),
    ];
    expect(suggestionsReferences('1 J', livres).first.libelle, '1 Jean');
    expect(suggestionsReferences('Mathieu', livres).first.libelle, 'Matthieu');
    expect(
      suggestionsReferences('Mathieu 1:1-3', livres).first.saisie,
      'Matthieu 1:1-3',
    );
    expect(resoudreLivreReference('Mathieu', livres)?.code, 'MAT');
    expect(resoudreLivreReference('1 J', livres)?.code, '1JN');
    expect(resoudreLivreReference('jn', livres)?.code, 'JHN');
  });

  test('texte long paginé, aucun mot perdu', () {
    final texte = List.filled(90, 'parole').join(' ');
    final pages = paginerDiapo(
      BureauDiapo(
        type: BureauDiapoType.verset,
        titre: 'Genèse 1:2',
        texte: texte,
      ),
    );
    expect(pages.length, greaterThan(1));
    expect(pages.first.titre, contains('1/'));
    expect(pages.map((p) => p.texte).join(' '), texte);
    for (final page in pages) {
      expect(page.texte.length, lessThanOrEqualTo(260));
    }
  });

  test('deux versions pagination synchronisée, aucun mot perdu', () {
    final principal = List.filled(90, 'parole').join(' ');
    final secondaire = List.filled(70, 'word').join(' ');
    final pages = paginerDiapo(
      BureauDiapo(
        type: BureauDiapoType.verset,
        titre: 'Genèse 1:1',
        version: 'Louis Segond 1910',
        texte: principal,
        titreSecondaire: 'Genesis 1:1',
        versionSecondaire: 'King James Version',
        texteSecondaire: secondaire,
      ),
    );
    expect(pages.length, greaterThan(1));
    expect(pages.map((p) => p.texte).join(' '), principal);
    expect(pages.map((p) => p.texteSecondaire).join(' '), secondaire);
    expect(pages.first.titre, contains('1/'));
    expect(pages.first.titreSecondaire, contains('1/'));
    final relu = BureauDiapo.fromJson(pages.first.toJson());
    expect(relu.texteSecondaire, pages.first.texteSecondaire);
    expect(relu.versionSecondaire, 'King James Version');
  });

  test('paroles découpées couplet refrain, texte gardé', () {
    final diapos = sectionsChant(
      'Chant Exemple',
      'Couplet 1\nLigne un\nLigne deux\n\nRefrain\nLigne refrain',
    );
    expect(diapos, hasLength(2));
    expect(diapos.first.section, 'Couplet 1');
    expect(diapos.first.texte, 'Ligne un\nLigne deux');
    expect(diapos.last.section, 'Refrain');
    expect(diapos.last.texte, 'Ligne refrain');
  });

  test('diapo réglages écran, aller retour JSON', () {
    const etat = BureauEtatSortie(
      diapo: BureauDiapo(
        type: BureauDiapoType.verset,
        titre: 'Jean 3:16',
        texte: 'Texte exact gardé.',
      ),
      reglages: BureauReglagesProjection(
        taille: 1.2,
        fond: BureauFondProjection.bleu,
      ),
      eglise: 'Temple Exemple',
    );
    final relu = BureauEtatSortie.depuisJson(etat.versJson());
    expect(relu.diapo.titre, 'Jean 3:16');
    expect(relu.reglages.taille, 1.2);
    expect(relu.reglages.fond, BureauFondProjection.bleu);
    final ecran = BureauEcranSortie.fromJson(
      jsonDecode(
            jsonEncode(
              const BureauEcranSortie(
                id: '2',
                nom: 'TV Exemple',
                x: 1440,
                y: 0,
                largeur: 1920,
                hauteur: 1080,
              ).toJson(),
            ),
          )
          as Map<String, dynamic>,
    );
    expect(ecran.libelle, contains('1920 × 1080'));
  });

  test('minuteur reste calculé, jamais négatif', () {
    final debut = DateTime(2026, 12, 16, 18);
    final diapo = const BureauDiapo(
      type: BureauDiapoType.minuteur,
      dureeSecondes: 300,
    ).demarrerMinuteur(debut);
    expect(diapo.resteSecondes(debut.add(const Duration(seconds: 61))), 239);
    expect(diapo.resteSecondes(debut.add(const Duration(hours: 2))), 0);
  });

  testWidgets('régie 1440 mère, Jean 3:16 exact, direct noir clavier', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    // Ouverture sans verset traînant, logo seulement.
    expect(
      find.textContaining('Au commencement, Dieu créa les cieux'),
      findsNothing,
    );
    expect(find.text('Temple Exemple'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot4_regie_1440.png');

    await tester.enterText(find.byType(TextField).first, 'Jean 3:16');
    await _stabiliser(tester);
    await _attendre(tester);
    expect(find.textContaining('Car Dieu a tant aimé le monde'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('entete-envoyer')));
    await _stabiliser(tester);
    expect(find.textContaining('Jean 3:16'), findsWidgets);

    // Pause bloquée sans liaison Écran, explication visible.
    await tester.tap(find.byKey(const ValueKey('projection-pause')));
    await tester.pump(const Duration(milliseconds: 140));
    expect(
      find.textContaining('Liaison inactive, touchez Écran'),
      findsWidgets,
    );
    expect(find.text('Direct · pause logo'), findsNothing);
    expect(find.text('Direct télévision'), findsOneWidget);
    await _capture(tester, 'bureau_lot4_pause_logo_debut_1440.png');
    await tester.pump(const Duration(milliseconds: 1700));
    await _capture(tester, 'bureau_lot4_pause_logo_1440.png');
    await _stabiliser(tester);
    expect(find.textContaining('Car Dieu a tant aimé le monde'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('projection-noir')));
    await _stabiliser(tester);
    await tester.tap(find.byKey(const ValueKey('projection-logo')));
    await _stabiliser(tester);
    expect(find.text('Temple Exemple'), findsWidgets);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _stabiliser(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('régie 1280 tutelle, chant annonce programme', (tester) async {
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(mere: false));
    await _ouvrirRegie(tester);
    expect(find.textContaining('Vue : Annexe'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot4_regie_tutelle_1280.png');
    await tester.tap(find.byKey(const ValueKey('projection-pause')));
    await tester.pump(const Duration(milliseconds: 140));
    expect(
      find.textContaining('Liaison inactive, touchez Écran'),
      findsWidgets,
    );
    expect(find.text('Direct · pause logo'), findsNothing);
    await _capture(tester, 'bureau_lot4_pause_logo_debut_tutelle_1280.png');
    await tester.pump(const Duration(milliseconds: 1700));
    await _capture(tester, 'bureau_lot4_pause_logo_tutelle_1280.png');
    await _stabiliser(tester);

    await tester.pump();
    await _stabiliser(tester);
    await tester.tap(find.byKey(const ValueKey('source-onglet-1')));
    await _stabiliser(tester);
    await tester.scrollUntilVisible(
      find.text('Titre du chant'),
      120,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('source-recueils-defilement')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await _stabiliser(tester);
    await tester.enterText(
      find.ancestor(
        of: find.text('Titre du chant'),
        matching: find.byType(TextField),
      ),
      'Chant Exemple',
    );
    await tester.enterText(
      find.ancestor(
        of: find.text('Paroles, ligne vide entre sections'),
        matching: find.byType(TextField),
      ),
      'Couplet 1\nParole exemple un\n\nRefrain\nParole exemple refrain',
    );
    await tester.scrollUntilVisible(
      find.text('Enregistrer'),
      120,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('source-recueils-defilement')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await _stabiliser(tester);
    expect(find.text('Chant Exemple'), findsWidgets);
    await tester.ensureVisible(find.text('Au programme').first);
    await tester.pump();
    await tester.tap(find.text('Au programme').first);
    await _stabiliser(tester);
    expect(find.textContaining('Couplet 1'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('source-onglet-3')));
    await _stabiliser(tester);
    await tester.scrollUntilVisible(
      find.text('Minuteur au programme'),
      120,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('source-annonces-defilement')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.ensureVisible(find.text('Minuteur au programme'));
    await tester.pump();
    await tester.tap(find.text('Minuteur au programme'));
    await _stabiliser(tester);
    expect(find.textContaining('Le culte commence'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sortie télévision plein écran verset', (tester) async {
    await _taille(tester, const Size(1280, 720));
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: const Scaffold(
          body: BureauRenduDiapo(
            diapo: BureauDiapo(
              type: BureauDiapoType.verset,
              titre: 'Genèse 1:1',
              texte: 'Au commencement, Dieu créa les cieux et la terre.',
              version: 'Louis Segond 1910',
            ),
            reglages: BureauReglagesProjection(),
            eglise: 'Temple Exemple',
          ),
        ),
      ),
    );
    await _stabiliser(tester);
    expect(find.textContaining('Louis Segond 1910'), findsOneWidget);
    await expectLater(
      find.byType(BureauRenduDiapo),
      matchesGoldenFile('goldens/bureau_lot4_sortie_tv.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('deux versions remontées agrandies 720p 1080p 4K', (
    tester,
  ) async {
    const court = BureauDiapo(
      type: BureauDiapoType.verset,
      titre: 'Genèse 1:1',
      texte: 'Au commencement, Dieu créa les cieux et la terre.',
      version: 'Louis Segond 1910',
      titreSecondaire: 'Genesis 1:1',
      versionSecondaire: 'King James Version',
      texteSecondaire: 'In the beginning God created the heaven and the earth.',
    );
    final long =
        paginerDiapo(
          BureauDiapo(
            type: BureauDiapoType.verset,
            titre: 'Genèse 1:2',
            texte: List.filled(48, 'parole de vie').join(' '),
            version: 'Louis Segond 1910',
            titreSecondaire: 'Genesis 1:2',
            versionSecondaire: 'King James Version',
            texteSecondaire: List.filled(48, 'word of life').join(' '),
          ),
        ).first;
    expect(long.titre, contains('1/'));
    expect(long.titreSecondaire, contains('1/'));

    for (final cas in [
      (
        const Size(1280, 720),
        court,
        52.0,
        'bureau_deux_versions_sortie_720p.png',
      ),
      (
        const Size(1920, 1080),
        court,
        78.0,
        'bureau_deux_versions_sortie_1080p.png',
      ),
      (const Size(3840, 2160), court, 156.0, ''),
      (const Size(1280, 720), long, 30.0, ''),
      (const Size(1920, 1080), long, 45.0, ''),
      (const Size(3840, 2160), long, 90.0, ''),
    ]) {
      final (tailleEcran, diapo, tailleMin, golden) = cas;
      await _taille(tester, tailleEcran);
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: Scaffold(
            body: BureauRenduDiapo(
              diapo: diapo,
              reglages: const BureauReglagesProjection(),
              eglise: 'Temple Exemple',
              heureFixe: DateTime(2026, 12, 16, 18, 9),
            ),
          ),
        ),
      );
      await _stabiliser(tester);
      final texteGauche = find.byKey(
        const ValueKey('version-principale-texte'),
      );
      final texteDroite = find.byKey(
        const ValueKey('version-secondaire-texte'),
      );
      final horloge = find.byKey(const ValueKey('horloge-television'));
      final rectGauche = tester.getRect(texteGauche);
      final rectDroite = tester.getRect(texteDroite);
      final rectHorloge = tester.getRect(horloge);
      final widgetGauche = tester.widget<Text>(texteGauche);
      final widgetDroite = tester.widget<Text>(texteDroite);
      expect(widgetGauche.style?.fontSize, greaterThan(tailleMin));
      expect(
        widgetDroite.style?.fontSize,
        closeTo(widgetGauche.style!.fontSize!, 0.01),
      );
      // Références haut, versets remontés, marges sûres.
      expect(rectGauche.top, lessThan(tailleEcran.height * 0.34));
      expect(rectDroite.top, closeTo(rectGauche.top, 1));
      expect(rectGauche.left, greaterThan(tailleEcran.width * 0.04));
      expect(rectDroite.right, lessThan(tailleEcran.width * 0.96));
      expect(rectGauche.bottom, lessThan(rectHorloge.top));
      expect(rectDroite.bottom, lessThan(rectHorloge.top));
      expect(tester.takeException(), isNull);
      if (golden.isNotEmpty) {
        await expectLater(
          find.byType(BureauRenduDiapo),
          matchesGoldenFile('goldens/$golden'),
        );
      }
    }
  });

  testWidgets('Esther 8:9 plus long, plage longue, pages synchronisées', (
    tester,
  ) async {
    late final String estherFr;
    late final String estherEn;
    late final String plageFr;
    late final String plageEn;
    await tester.runAsync(() async {
      final bible = BibleHorsLigneService();
      final fr = await bible.getChapitreBible(code: 'EST', chapitre: 8);
      final en = await bible.getChapitreBible(
        code: 'EST',
        chapitre: 8,
        version: 'kjv',
      );
      String verset(dynamic chapitre, int numero) =>
          chapitre.versets.firstWhere((v) => v.numero == numero).texte
              as String;
      estherFr = verset(fr, 9);
      estherEn = verset(en, 9);
      plageFr = [9, 10, 11, 12].map((n) => verset(fr, n)).join(' ');
      plageEn = [9, 10, 11, 12].map((n) => verset(en, n)).join(' ');
    });
    // Source embarquée vérifiée, Esther 8:9 King James plus
    // long verset, Louis Segond quatrième plus long.
    expect(estherFr.length, 425);
    expect(estherEn.length, 528);

    final cas = <(BureauDiapo, String, String)>[
      (
        BureauDiapo(
          type: BureauDiapoType.verset,
          titre: 'Esther 8:9',
          texte: estherFr,
          version: 'Louis Segond 1910',
          titreSecondaire: 'Esther 8:9',
          texteSecondaire: estherEn,
          versionSecondaire: 'King James Version',
        ),
        estherFr,
        estherEn,
      ),
      (
        BureauDiapo(
          type: BureauDiapoType.verset,
          titre: 'Esther 8:9-12',
          texte: plageFr,
          version: 'Louis Segond 1910',
          titreSecondaire: 'Esther 8:9-12',
          texteSecondaire: plageEn,
          versionSecondaire: 'King James Version',
        ),
        plageFr,
        plageEn,
      ),
    ];

    for (var index = 0; index < cas.length; index++) {
      final (diapo, texteFr, texteEn) = cas[index];
      final pages = paginerDiapo(diapo);
      expect(pages.length, greaterThan(1));
      expect(pages.map((p) => p.texte).join(' '), texteFr);
      expect(pages.map((p) => p.texteSecondaire).join(' '), texteEn);
      for (var i = 0; i < pages.length; i++) {
        expect(pages[i].titre, contains('${i + 1}/${pages.length}'));
        expect(pages[i].titreSecondaire, contains('${i + 1}/${pages.length}'));
      }

      for (final tailleEcran in [
        const Size(1280, 720),
        const Size(1920, 1080),
        const Size(3840, 2160),
      ]) {
        await _taille(tester, tailleEcran);
        // Chaque page rendue, aucun mot coupé par débordement.
        for (var i = 0; i < pages.length; i++) {
          await tester.pumpWidget(
            MaterialApp(
              theme: BureauApp.theme,
              home: Scaffold(
                body: BureauRenduDiapo(
                  diapo: pages[i],
                  reglages: const BureauReglagesProjection(),
                  eglise: 'Temple Exemple',
                  heureFixe: DateTime(2026, 12, 16, 18, 9),
                ),
              ),
            ),
          );
          await _stabiliser(tester);
          final gauche = find.byKey(const ValueKey('version-principale-texte'));
          final droite = find.byKey(const ValueKey('version-secondaire-texte'));
          final horloge = find.byKey(const ValueKey('horloge-television'));
          final rectGauche = tester.getRect(gauche);
          final rectDroite = tester.getRect(droite);
          final rectHorloge = tester.getRect(horloge);
          final tailleTexte = tester.widget<Text>(gauche).style!.fontSize!;
          expect(
            tailleTexte,
            greaterThan(tailleEcran.height * 0.052),
            reason: 'Esther page ${i + 1}, ${tailleEcran.height}p',
          );
          expect(rectGauche.left, greaterThan(tailleEcran.width * 0.04));
          expect(rectDroite.right, lessThan(tailleEcran.width * 0.96));
          expect(rectGauche.bottom, lessThan(rectHorloge.top));
          expect(rectDroite.bottom, lessThan(rectHorloge.top));
          expect(tester.takeException(), isNull);
          if (i == 0 && tailleEcran.height != 2160) {
            final nom =
                index == 0
                    ? 'bureau_esther_8_9_sortie_${tailleEcran.height.round()}p.png'
                    : 'bureau_esther_plage_sortie_${tailleEcran.height.round()}p.png';
            await expectLater(
              find.byType(BureauRenduDiapo),
              matchesGoldenFile('goldens/$nom'),
            );
          }
        }
      }
    }
  });

  testWidgets('flèches verset suivant, plage Matthieu 1:1-3', (tester) async {
    await _taille(tester, const Size(1536, 864));
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    await tester.enterText(find.byType(TextField).first, 'Mathieu 1:1-3');
    await _stabiliser(tester);
    expect(find.text('Matthieu 1:1-3'), findsWidgets);
    await _attendre(tester);
    expect(find.textContaining('Matthieu 1:1'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('entete-envoyer')));
    await _stabiliser(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _stabiliser(tester);
    expect(find.textContaining('Matthieu 1:2'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _stabiliser(tester);
    expect(find.textContaining('Matthieu 1:3'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _stabiliser(tester);
    expect(find.textContaining('Matthieu 1:2'), findsWidgets);
    await _capture(tester, 'bureau_projection_regie_1536x864.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('intervalle fermé 1 Jean 1:1-2, aucun verset 3', (tester) async {
    await _taille(tester, const Size(1536, 864));
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    await tester.enterText(find.byType(TextField).first, '1 Jean 1:1-2');
    await _stabiliser(tester);
    await _attendre(tester);
    expect(find.textContaining('1 Jean 1:1'), findsWidgets);
    expect(find.textContaining('1 Jean 1:3'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('entete-envoyer')));
    await _stabiliser(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _stabiliser(tester);
    expect(find.textContaining('1 Jean 1:2'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _attendre(tester);
    expect(find.text('Fin de l’intervalle choisi.'), findsWidgets);
    expect(find.textContaining('1 Jean 1:2'), findsWidgets);
    expect(find.textContaining('1 Jean 1:3'), findsNothing);
    expect(find.textContaining('1 Jean 2:1'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _stabiliser(tester);
    expect(find.textContaining('1 Jean 1:1'), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await _attendre(tester);
    expect(find.text('Début de l’intervalle choisi.'), findsWidgets);
    expect(find.textContaining('1 Jean 1:1'), findsWidgets);
    // Borne chapitre, fin chapitre 1 sans passage chapitre 2.
    await tester.enterText(find.byType(TextField).first, '1 Jean 1:9-10');
    await _stabiliser(tester);
    await _attendre(tester);
    // Projection déjà activée, nouvelle recherche affichée directement.
    expect(find.text('Direct télévision'), findsOneWidget);
    await _stabiliser(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _stabiliser(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _attendre(tester);
    expect(find.textContaining('1 Jean 1:10'), findsWidgets);
    expect(find.textContaining('1 Jean 2:1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sortie texte long ajusté 1536x864 et télévision', (
    tester,
  ) async {
    final long = List.filled(55, 'parole de vie').join(' ');
    for (final taille in [const Size(1536, 864), const Size(1920, 1080)]) {
      await _taille(tester, taille);
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: Scaffold(
            body: BureauRenduDiapo(
              diapo: BureauDiapo(
                type: BureauDiapoType.verset,
                titre: 'Genèse 1:2 · 1/2',
                texte: long,
                version: 'Louis Segond 1910',
              ),
              reglages: const BureauReglagesProjection(),
              eglise: 'Temple Exemple',
            ),
          ),
        ),
      );
      await _stabiliser(tester);
      expect(find.textContaining('Louis Segond 1910'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final nom =
          'bureau_projection_sortie_${taille.width.round()}x${taille.height.round()}.png';
      await expectLater(
        find.byType(BureauRenduDiapo),
        matchesGoldenFile('goldens/$nom'),
      );
    }
  });

  testWidgets('sortie télévision pause logo blanc animé', (tester) async {
    await _taille(tester, const Size(1280, 720));
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: const Scaffold(
          body: BureauRenduDiapo(
            diapo: BureauDiapo.logo,
            reglages: BureauReglagesProjection(),
            eglise: 'Temple Exemple',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 140));
    final fond = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('logo-pause-fond-blanc')),
    );
    expect(fond.color, Colors.white);
    expect(find.text('Temple Exemple'), findsOneWidget);
    await expectLater(
      find.byType(BureauRenduDiapo),
      matchesGoldenFile('goldens/bureau_lot4_sortie_tv_pause_debut.png'),
    );
    await tester.pump(const Duration(milliseconds: 1700));
    await expectLater(
      find.byType(BureauRenduDiapo),
      matchesGoldenFile('goldens/bureau_lot4_sortie_tv_pause_milieu.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('référence Bible automatique régie, 1 J puis V1-5', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    final champ = find.byType(TextField).first;
    await tester.tap(champ);
    await tester.enterText(champ, '1 J');
    await _stabiliser(tester);
    expect(find.text('1 Jean'), findsWidgets);
    await tester.enterText(champ, '1 J ');
    await _stabiliser(tester);
    var editable = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(editable.controller.text, '1 Jean ');
    await tester.enterText(champ, '1 Jean 3 V1-5');
    await tester.pump(const Duration(milliseconds: 500));
    await _attendre(tester);
    editable = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(editable.controller.text, '1 Jean 3:1-5');
    expect(find.textContaining('1 Jean 3:1'), findsWidgets);
    expect(find.textContaining('1 Jean 3:1-5'), findsWidgets);
    await _capture(tester, 'bureau_lot4_reference_bible_1440.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('deuxième version 1440, colonnes égales, retour aucune', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await tester.runAsync(() async {
      final bible = BibleHorsLigneService();
      await bible.getLivresBible(version: 'kjv');
      await bible.getChapitreBible(code: 'GEN', chapitre: 1, version: 'kjv');
    });
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    await tester.pump();
    await _stabiliser(tester);
    expect(find.byKey(const ValueKey('entete-double-bible')), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Genèse 1:1');
    await _attendre(tester);
    await tester.tap(find.text('PROGRAMME DU CULTE'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('entete-double-bible')));
    await _stabiliser(tester);
    await tester.tap(
      find.byKey(const ValueKey('double-bible-deuxieme-version')),
    );
    await _stabiliser(tester);
    expect(find.text('King James Version'), findsWidgets);
    expect(find.text('Ostervald · télécharger'), findsOneWidget);
    expect(find.text('World English Bible · télécharger'), findsOneWidget);
    expect(
      find.text('American Standard Version 1901 · télécharger'),
      findsOneWidget,
    );
    await tester.tap(find.text('King James Version').last);
    await _attendre(tester);
    await tester.pump();
    await _stabiliser(tester);
    expect(find.byKey(const ValueKey('sortie-deux-versions')), findsWidgets);
    expect(find.textContaining('Genèse 1:1 · Louis Segond 1910'), findsWidgets);
    expect(
      find.textContaining('Genesis 1:1 · King James Version'),
      findsWidgets,
    );
    expect(
      find.textContaining('Au commencement, Dieu créa les cieux'),
      findsWidgets,
    );
    expect(
      find.textContaining('In the beginning God created the heaven'),
      findsWidgets,
    );
    final gauche = tester.getSize(
      find.byKey(const ValueKey('version-principale-colonne')).first,
    );
    final droite = tester.getSize(
      find.byKey(const ValueKey('version-secondaire-colonne')).first,
    );
    expect(gauche.width, closeTo(droite.width, 0.01));
    expect(
      stockageTest.values.join('\n'),
      contains('"version_parallele":"kjv"'),
    );
    await _capture(tester, 'bureau_deux_versions_1440.png');

    await tester.tap(find.byKey(const ValueKey('entete-envoyer')));
    await _stabiliser(tester);
    expect(find.byKey(const ValueKey('sortie-deux-versions')), findsWidgets);

    await tester.pump();
    await _stabiliser(tester);
    await tester.tap(find.text('PROGRAMME DU CULTE'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('entete-double-bible')));
    await _stabiliser(tester);
    await tester.tap(
      find.byKey(const ValueKey('double-bible-deuxieme-version')),
    );
    await _stabiliser(tester);
    await tester.tap(find.text('Aucune deuxième version').last);
    await _attendre(tester);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byKey(const ValueKey('sortie-deux-versions')), findsNothing);
    expect(find.textContaining('In the beginning God created'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deuxième version 1280 capture', (tester) async {
    await _taille(tester, const Size(1280, 800));
    await tester.runAsync(() async {
      final bible = BibleHorsLigneService();
      await bible.getLivresBible(version: 'kjv');
      await bible.getChapitreBible(code: 'GEN', chapitre: 1, version: 'kjv');
    });
    await tester.pumpWidget(_app());
    await _ouvrirRegie(tester);
    await tester.pump();
    await _stabiliser(tester);
    await tester.enterText(find.byType(TextField).first, 'Genèse 1:1');
    await _attendre(tester);
    await tester.tap(find.text('PROGRAMME DU CULTE'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('entete-double-bible')));
    await _stabiliser(tester);
    await tester.tap(
      find.byKey(const ValueKey('double-bible-deuxieme-version')),
    );
    await _stabiliser(tester);
    await tester.tap(find.text('King James Version').last);
    await _attendre(tester);
    await tester.pump();
    await _stabiliser(tester);
    expect(find.byKey(const ValueKey('sortie-deux-versions')), findsWidgets);
    await _capture(tester, 'bureau_deux_versions_1280.png');
    expect(tester.takeException(), isNull);
  });
  testWidgets('régie vivante, média tablette aperçu programme direct auto', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    MediaProjectionTablette? media;
    late StateSetter maj;
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: StatefulBuilder(
          builder: (context, setState) {
            maj = setState;
            return Scaffold(
              body: BureauRegieProjection(
                eglise: 'Église Exemple',
                cleCache: 'test_projection_auto',
                heureFixe: DateTime(2026, 12, 21, 10),
                mediaTablette: media,
              ),
            );
          },
        ),
      ),
    );
    await _stabiliser(tester);
    maj(() {
      media = const MediaProjectionTablette(
        titre: 'Annonce reçue',
        type: 'presentation',
        texte: 'Bienvenue Shalom',
        demandeId: 'pt-auto',
        statut: 'en_attente',
        sequence: 1,
      );
    });
    await _stabiliser(tester);
    expect(find.text('Tablette, sas 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('programme-sas-tablette')));
    await _stabiliser(tester);
    expect(find.textContaining('Annonce reçue'), findsWidgets);
    expect(find.textContaining('Sas tablette'), findsWidgets);
    await tester.tap(find.text('Retour'));
    await _stabiliser(tester);
    maj(() {
      media = const MediaProjectionTablette(
        titre: 'Annonce reçue',
        type: 'presentation',
        texte: 'Bienvenue Shalom',
        demandeId: 'pt-auto',
        statut: 'projetee',
        direct: true,
        sequence: 2,
      );
    });
    await _stabiliser(tester);
    expect(find.textContaining('télévision automatique'), findsWidgets);
    expect(find.textContaining('Bienvenue Shalom'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
