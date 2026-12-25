import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_palette_eglise.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/services/bible_hors_ligne_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('calque scène état sortie, aller retour JSON', () {
    const calque = BureauCalqueMelangeur(
      id: 'c1',
      diapo: BureauDiapo(
        type: BureauDiapoType.annonce,
        titre: 'Bienvenue',
        texte: 'Texte calque',
      ),
      x: 0.2,
      y: 0.15,
      largeur: 0.6,
      hauteur: 0.5,
      opacite: 0.8,
      recadrageGauche: 0.1,
      recadrageBas: 0.2,
      verrouille: true,
    );
    const etat = BureauEtatSortie(
      diapo: BureauDiapo.logo,
      reglages: BureauReglagesProjection(
        moment: 'Louange',
        qualite: BureauQualiteProjection.uhd8k,
      ),
      eglise: 'Temple Exemple',
      calques: [calque],
      transition: BureauTransitionMelangeur.fondu,
      dureeFonduMs: 1200,
      sequence: 7,
    );
    final relu = BureauEtatSortie.depuisJson(etat.versJson());
    expect(relu.calques.single.x, 0.2);
    expect(relu.calques.single.recadrageGauche, 0.1);
    expect(relu.calques.single.verrouille, isTrue);
    expect(relu.transition, BureauTransitionMelangeur.fondu);
    expect(relu.sequence, 7);
    final scene = BureauSceneMelangeur.fromJson(
      BureauSceneMelangeur(
        moment: 'Louange',
        diapo: etat.diapo,
        reglages: etat.reglages,
        calques: etat.calques,
      ).toJson(),
    );
    expect(scene.moment, 'Louange');
    expect(scene.calques.single.diapo.texte, 'Texte calque');
  });

  testWidgets('composition calque glisser redimensionner', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var calque = const BureauCalqueMelangeur(
      id: 'c1',
      diapo: BureauDiapo(
        type: BureauDiapoType.annonce,
        titre: 'Annonce',
        texte: 'Calque déplaçable',
      ),
      x: 0.2,
      y: 0.2,
      largeur: 0.5,
      hauteur: 0.5,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: StatefulBuilder(
          builder:
              (context, maj) => Scaffold(
                body: BureauRenduComposition(
                  diapo: const BureauDiapo(
                    type: BureauDiapoType.annonce,
                    titre: '',
                    texte: '',
                  ),
                  calques: [calque],
                  reglages: const BureauReglagesProjection(
                    moment: 'Louange',
                    horloge: false,
                  ),
                  eglise: 'Temple Exemple',
                  calqueChoisi: 'c1',
                  onChoisirCalque: (_) {},
                  onDeplacerCalque:
                      (_, dx, dy) =>
                          maj(() => calque = calque.copie(x: calque.x + dx)),
                  onRedimensionnerCalque:
                      (_, dx, dy) => maj(
                        () =>
                            calque = calque.copie(largeur: calque.largeur + dx),
                      ),
                ),
              ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Calque déplaçable'), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('calque-melangeur-c1')),
      const Offset(128, 0),
    );
    await tester.pump();
    expect(calque.x, greaterThan(0.28));
    await tester.drag(
      find.byKey(const ValueKey('poignee-calque-c1')),
      const Offset(128, 0),
    );
    await tester.pump();
    expect(calque.largeur, greaterThan(0.58));
  });

  testWidgets('régie mélangeur onglets scène envoi annuler verrou', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            mode: BureauModeRegie.melangeur,
            eglise: 'Temple Exemple',
            cleCache: 'test-melangeur',
            heureFixe: DateTime(2026, 12, 19, 12),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Direct'), findsWidgets);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Programme direct'), findsOneWidget);
    expect(find.text('Diffusion directe'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('entete-parametres-projection')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(
      find.byKey(const ValueKey('ajouter-calque-apercu')),
    );
    await tester.tap(find.byKey(const ValueKey('ajouter-calque-apercu')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Calques'), findsWidgets);
    await tester.ensureVisible(find.text('Scènes').first);
    await tester.pump();
    await tester.tap(find.text('Scènes').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Louange').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Scène Louange'), findsWidgets);
    await tester.ensureVisible(
      find.byKey(const ValueKey('enregistrer-scene-melangeur')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('enregistrer-scene-melangeur')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Retour').first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey('entete-envoyer-direct')));
    await tester.pump();
    expect(find.text('En direct.'), findsWidgets);
    await tester.tap(find.byTooltip('Verrouiller'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Déverrouiller'), findsOneWidget);
    await expectLater(
      find.byType(BureauRegieProjection),
      matchesGoldenFile('goldens/bureau_melangeur_1440.png'),
    );
  });

  testWidgets('sortie curseur masqué sans focus, régie curseur visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final etat = ValueNotifier(
      const BureauEtatSortie(
        diapo: BureauDiapo.logo,
        reglages: BureauReglagesProjection(moment: 'Louange'),
        eglise: 'Temple Exemple',
      ),
    );
    await tester.pumpWidget(BureauSortieApp(etat: etat));
    await tester.pump();
    final region = tester.widget<MouseRegion>(
      find.byKey(const ValueKey('sortie-curseur-masque')),
    );
    expect(region.cursor, SystemMouseCursors.none);
    expect(region.opaque, isTrue);
    expect(find.byType(IgnorePointer), findsWidgets);
    expect(find.byType(ExcludeFocus), findsOneWidget);
    final souris = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await souris.addPointer(location: const Offset(10, 10));
    await souris.moveTo(const Offset(320, 180));
    await tester.pump();
    expect(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.none,
    );
    await souris.removePointer();

    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            eglise: 'Temple Exemple',
            cleCache: 'test-curseur-regie',
            heureFixe: DateTime(2026, 12, 19, 12),
          ),
        ),
      ),
    );
    await tester.pump();
    final regie = tester.widget<MouseRegion>(
      find.byKey(const ValueKey('regie-curseur-visible')),
    );
    expect(regie.cursor, SystemMouseCursors.basic);
  });

  test('palettes église contraste lisible, défaut bleu blanc', () {
    for (final palette in BureauPaletteEglise.values) {
      final spec = paletteEglise(
        BureauReglagesProjection(
          palette: palette,
          couleurPersonnalisee: 0xFFFFFF00,
        ),
      );
      expect(spec.lisible, isTrue, reason: palette.libelle);
      expect(spec.contrasteTexte, greaterThanOrEqualTo(4.5));
      expect(spec.contrasteAccent, greaterThanOrEqualTo(4.5));
      expect(spec.contrasteBouton, greaterThanOrEqualTo(4.5));
    }
    final defaut = paletteEglise(const BureauReglagesProjection());
    expect(defaut.accent, const Color(0xFF1463D8));
    expect(defaut.texte, Colors.white);
    expect(analyserHexCouleur('#12ABEF'), 0xFF12ABEF);
    expect(analyserHexCouleur('jaune'), isNull);
  });

  testWidgets('Bible anglaise King James, interface références anglais', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final bible = BibleHorsLigneService();
      await bible.getLivresBible();
      await bible.getChapitreBible(code: 'GEN', chapitre: 1);
      await bible.getLivresBible(version: 'kjv');
      await bible.getChapitreBible(code: 'GEN', chapitre: 1, version: 'kjv');
      await bible.getChapitreBible(code: 'JHN', chapitre: 3, version: 'kjv');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            eglise: 'Example Church',
            cleCache: 'test-bible-anglaise',
            heureFixe: DateTime(2026, 12, 19, 12),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Genèse 1:1'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Genèse 1:1');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    expect(find.text('Genèse 1:1'), findsWidgets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(
      find.byKey(const ValueKey('entete-double-bible')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('entete-double-bible')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.byKey(const ValueKey('double-bible-premiere-version')),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('English · King James').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Genesis 1:1'), findsWidgets);
    expect(
      find.textContaining(
        'In the beginning God created the heaven and the earth.',
      ),
      findsWidgets,
    );
    expect(find.text('Search'), findsOneWidget);
    expect(find.byTooltip('Double Bible'), findsOneWidget);
    expect(find.textContaining('Genèse'), findsNothing);
    expect(find.textContaining('Louis Segond'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'John 3:16');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('John 3:16'), findsWidgets);
    expect(find.textContaining('For God so loved the world'), findsWidgets);
    expect(find.textContaining('Jean 3:16'), findsNothing);
    await expectLater(
      find.byType(BureauRegieProjection),
      matchesGoldenFile('goldens/bureau_melangeur_bible_anglaise_1440.png'),
    );
  });

  testWidgets('palette personnalisée scène animation capture', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            eglise: 'Temple Exemple',
            cleCache: 'test-palette-eglise',
            heureFixe: DateTime(2026, 12, 19, 12),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.byKey(const ValueKey('entete-parametres-projection')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('couleurs-eglise')),
      300,
      scrollable:
          find
              .descendant(
                of: find.byKey(const ValueKey('tiroir-plus-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
    );
    await tester.pump();
    expect(find.text('Couleurs église'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('palette-emeraude')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('palette-emeraude')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Contraste texte'), findsOneWidget);
    expect(find.textContaining('Lisible'), findsOneWidget);
    await expectLater(
      find.byType(BureauRegieProjection),
      matchesGoldenFile('goldens/bureau_melangeur_palette_1440.png'),
    );
  });

  testWidgets('nom témoignage membre consentement scène autosave', (
    tester,
  ) async {
    for (final taille in [const Size(1440, 900), const Size(1280, 800)]) {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      stockageTest.clear();
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: Scaffold(
            body: BureauRegieProjection(
              key: ValueKey('regie-nom-${taille.width.round()}'),
              eglise: 'Temple Exemple',
              cleCache: 'test-nom-temoignage-${taille.width.round()}',
              heureFixe: DateTime(2026, 12, 19, 12),
              nomsMembres: const ['Marie Exemple', 'Paul Exemple'],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(
        find.byKey(const ValueKey('entete-parametres-projection')),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(const ValueKey('parametres-temps-culte')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Parole').first);
      await tester.pump();
      await tester.tap(find.text('Témoignage').first);
      await tester.pump();
      expect(find.byKey(const ValueKey('nom-temoignage')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('nom-temoignage')),
        'Mar',
      );
      await tester.pump();
      expect(find.text('Marie Exemple'), findsOneWidget);
      await tester.tap(find.text('Marie Exemple'));
      await tester.pump();
      expect(find.byKey(const ValueKey('sortie-nom-temoignage')), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('afficher-nom-temoignage')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('afficher-nom-temoignage')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('sortie-nom-temoignage')), findsWidgets);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('afficher-nom-temoignage')),
            )
            .value,
        isTrue,
      );
      expect(stockageTest.values.join().contains('Marie Exemple'), isTrue);
      await expectLater(
        find.byType(BureauRegieProjection),
        matchesGoldenFile(
          'goldens/bureau_temoignage_nom_regie_${taille.width.round()}.png',
        ),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('effacer-nom-temoignage')),
      );
      await tester.tap(find.byKey(const ValueKey('effacer-nom-temoignage')));
      await tester.pump();
      expect(find.byKey(const ValueKey('sortie-nom-temoignage')), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('régie mélangeur capture 1280', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            mode: BureauModeRegie.melangeur,
            eglise: 'Temple Exemple',
            cleCache: 'test-melangeur-1280',
            heureFixe: DateTime(2026, 12, 19, 12),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.byKey(const ValueKey('entete-parametres-projection')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('Calques').first);
    await tester.pump();
    await tester.tap(find.text('Calques').first);
    await tester.pump();
    await tester.tap(find.byTooltip('Retour').first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byType(BureauRegieProjection),
      matchesGoldenFile('goldens/bureau_melangeur_1280.png'),
    );
  });
}
