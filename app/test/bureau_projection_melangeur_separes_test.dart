import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final stockage = <String, String>{};
  setUp(() {
    stockage.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async {
          final args = Map<String, dynamic>.from(
            appel.arguments as Map? ?? const {},
          );
          final cle = args['key']?.toString() ?? '';
          return switch (appel.method) {
            'read' => stockage[cle],
            'write' => stockage[cle] = args['value'].toString(),
            'delete' => stockage.remove(cle),
            'deleteAll' => stockage.clear(),
            'containsKey' => stockage.containsKey(cle),
            'readAll' => Map<String, String>.from(stockage),
            _ => null,
          };
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  test('rôles navigation séparation', () {
    expect(
      modulesPourRole('admin_eglise'),
      containsAll([BureauModule.projection, BureauModule.melangeurDirect]),
    );
    expect(
      modulesPourRole('regie_culte'),
      containsAll([BureauModule.projection, BureauModule.melangeurDirect]),
    );
    expect(modulesPourRole('accueil_culte'), contains(BureauModule.projection));
    expect(accesModuleBureau('accueil_culte', BureauModule.projection), isTrue);
    expect(accesModuleBureau('regie_culte', BureauModule.projection), isTrue);
    expect(
      accesModuleBureau('regie_culte', BureauModule.melangeurDirect),
      isTrue,
    );
    expect(
      modulesPourRole('admin_eglise', estTutelle: false),
      contains(BureauModule.annexes),
    );
    expect(
      modulesPourRole('admin_eglise', estTutelle: true),
      isNot(contains(BureauModule.annexes)),
    );
    expect(
      modulesPourRole('admin_eglise', estTutelle: true),
      containsAll([BureauModule.projection, BureauModule.melangeurDirect]),
    );
    expect(
      accesModuleBureau('admin_eglise', BureauModule.annexes, estTutelle: true),
      isFalse,
    );
  });

  test('nom média technique jamais affiché', () {
    const d = BureauDiapo(
      type: BureauDiapoType.photo,
      titre: '20ffa0_9339cc1469664f',
    );
    expect(d.libelle, 'Photo');
  });

  for (final taille in [const Size(1440, 900), const Size(1280, 800)]) {
    testWidgets('projection classique ${taille.width.round()}', (tester) async {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var tabletteOuverte = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: Scaffold(
            body: BureauRegieProjection(
              eglise: 'Temple Exemple',
              cleCache: 'test-separe-projection-${taille.width.round()}',
              heureFixe: DateTime(2026, 12, 20, 9, 30),
              onOuvrirTablette: () => tabletteOuverte = true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Version 2, contenus gauche, aperçu centre, liste droite.
      expect(find.text('Contenus'), findsOneWidget);
      expect(find.text('Liste de diffusion'), findsOneWidget);
      expect(find.textContaining('Programme du culte'), findsOneWidget);
      expect(find.text('Aperçu'), findsOneWidget);
      expect(find.text('Projection'), findsOneWidget);
      expect(find.text('Vignettes de diaporama'), findsOneWidget);
      expect(find.text('Écran sélectionné :'), findsOneWidget);
      expect(find.text('Projection inactive'), findsOneWidget);
      expect(find.textContaining('Sortie HDMI'), findsWidgets);
      expect(find.textContaining('Sas tablette'), findsWidgets);
      for (final onglet in [
        'Bible',
        'Recueils',
        'Médias',
        'Annonces',
        'Temps',
        'Bibliothèque',
      ]) {
        expect(find.text(onglet), findsWidgets, reason: onglet);
      }
      expect(find.text('Sources'), findsNothing);
      expect(find.text('Calques'), findsNothing);
      expect(find.text('Ajouter calque'), findsNothing);
      expect(find.text('Régie direct'), findsNothing);
      // Disposition version 2, gauche centre droite, vignettes bas.
      final contenusX = tester.getTopLeft(find.text('Contenus')).dx;
      final apercuX =
          tester
              .getTopLeft(find.byKey(const ValueKey('centre-projection-v2')))
              .dx;
      final listeX = tester.getTopLeft(find.text('Liste de diffusion')).dx;
      expect(contenusX, lessThan(apercuX));
      expect(apercuX, lessThan(listeX));
      final centreY =
          tester
              .getTopLeft(find.byKey(const ValueKey('centre-projection-v2')))
              .dy;
      final vignettesY =
          tester.getTopLeft(find.byKey(const ValueKey('vignettes-v2'))).dy;
      expect(centreY, lessThan(vignettesY));
      expect(find.text('Activer projection'), findsOneWidget);
      // Onglets centre réels.
      await tester.tap(find.byKey(const ValueKey('onglet-projection-v2')));
      await tester.pump();
      expect(find.text('EN DIRECT'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('onglet-apercu-v2')));
      await tester.pump();
      expect(find.text('SUIVANT'), findsOneWidget);
      expect(find.byKey(const ValueKey('vignette-v2-0')), findsOneWidget);
      expect(find.text('TAKE'), findsNothing);
      // Tablette visible droite, sans chercher.
      await tester.ensureVisible(
        find.byKey(const ValueKey('ouvrir-projection-tablette')),
      );
      await tester.tap(
        find.byKey(const ValueKey('ouvrir-projection-tablette')),
      );
      await tester.pump();
      expect(tabletteOuverte, isTrue);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(BureauRegieProjection),
        matchesGoldenFile(
          'goldens/bureau_projection_classique_${taille.width.round()}.png',
        ),
      );
    });

    testWidgets('mélangeur direct ${taille.width.round()}', (tester) async {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: BureauApp.theme,
          home: Scaffold(
            body: BureauRegieProjection(
              mode: BureauModeRegie.melangeur,
              eglise: 'Temple Exemple',
              cleCache: 'test-separe-melangeur-${taille.width.round()}',
              heureFixe: DateTime(2026, 12, 20, 9, 30),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Régie direct'), findsOneWidget);
      await tester.tap(find.text('Réglages'));
      await tester.pump();
      expect(find.text('Aucun calque choisi.'), findsOneWidget);
      expect(find.text('Transition'), findsOneWidget);
      expect(find.text('Audio du direct'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ajouter-source-reglages')));
      await tester.pump();
      expect(find.text('Aucun calque choisi.'), findsNothing);
      expect(find.text('Programme direct'), findsOneWidget);
      expect(find.text('Envoyer au programme'), findsOneWidget);
      expect(find.text('Réseaux sociaux'), findsOneWidget);
      expect(find.text('YouTube'), findsWidgets);
      expect(find.text('Facebook'), findsWidgets);
      expect(find.text('Clé de diffusion'), findsOneWidget);
      expect(find.text('Clé API'), findsOneWidget);
      expect(find.text('Sortie télévision'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('droite-programme')));
      await tester.pump();
      expect(find.text('État du direct'), findsOneWidget);
      expect(find.text('À suivre'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('droite-reseaux-son')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('direct-Clé de diffusion')),
        'cle-test-secrete',
      );
      await tester.pump(const Duration(milliseconds: 300));
      // Coffre seulement, jamais cache programme.
      expect(
        stockage.entries
            .where((e) => e.value.contains('cle-test-secrete'))
            .every((e) => e.key.contains('_direct_')),
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(BureauRegieProjection),
        matchesGoldenFile(
          'goldens/bureau_melangeur_direct_${taille.width.round()}.png',
        ),
      );
    });
  }
}
