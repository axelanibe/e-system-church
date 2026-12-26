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
      // Premier jour, Sources gauche, programme sortie droite.
      expect(find.text('CONTENUS'), findsWidgets);
      expect(find.text('Bibliothèque'), findsOneWidget);
      expect(find.text('ÉCRANS'), findsOneWidget);
      expect(find.text('PROGRAMME DU CULTE'), findsOneWidget);
      expect(find.text('MÉDIAS'), findsOneWidget);
      expect(find.text('Tablette, sas 0'), findsOneWidget);
      for (final onglet in ['Bible', 'Chants', 'Annonces', 'Récents']) {
        expect(find.text(onglet), findsWidgets, reason: onglet);
      }
      expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
      expect(find.byKey(const ValueKey('separateur-gauche')), findsNothing);
      expect(find.text('Calques'), findsNothing);
      expect(find.text('Ajouter calque'), findsNothing);
      expect(find.text('Régie direct'), findsNothing);
      // Pastilles haut, aperçu, direct bas.
      final apercu = tester.getTopLeft(find.text('Aperçu')).dy;
      final tv = tester.getTopLeft(find.text('Direct télévision')).dy;
      final bouton =
          tester.getTopLeft(find.byKey(const ValueKey('entete-envoyer'))).dy;
      expect(tv, lessThan(apercu));
      expect(bouton, greaterThan(tv));
      expect(find.text('Envoyer en direct'), findsNothing);
      expect(
        find.byKey(const ValueKey('entete-projection-allegee')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('entete-double-bible')), findsOneWidget);
      expect(find.text('Envoyer'), findsOneWidget);
      expect(find.text('À suivre'), findsNothing);
      expect(find.text('TAKE'), findsNothing);
      // Télécommande QR, pilule Sas Programme.
      await tester.tap(find.byKey(const ValueKey('programme-sas-tablette')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Télécommande QR'));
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
      expect(find.text('Direct'), findsWidgets);
      expect(find.text('Diffusion directe'), findsOneWidget);
      expect(find.text('Lancer le direct'), findsOneWidget);
      expect(find.text('Non connecté'), findsWidgets);
      await tester.tap(
        find.byKey(const ValueKey('entete-parametres-projection')),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.ensureVisible(find.text('Réglages').first);
      await tester.pump();
      await tester.tap(find.text('Réglages').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('Aucun calque choisi.'), findsOneWidget);
      expect(find.text('Transition'), findsOneWidget);
      expect(find.text('Audio du direct'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ajouter-source-reglages')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Aucun calque choisi.'), findsNothing);
      expect(find.text('Clé de diffusion'), findsWidgets);
      await tester.tap(find.byTooltip('Retour').first);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Programme direct'), findsOneWidget);
      expect(find.text('YouTube'), findsWidgets);
      expect(find.text('Page Facebook'), findsOneWidget);
      expect(find.text('Sortie télévision'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('ouvrir-connexion-youtube')),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.enterText(
        find.byKey(const ValueKey('direct-Clé de diffusion')),
        'cle-test-secrete',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('connecter-youtube')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Clé enregistrée, prêt'), findsOneWidget);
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
