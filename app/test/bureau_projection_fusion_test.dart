import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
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

  test('studio accords transposition et salle sans accords', () {
    expect(
      transposerAccords('[G] Gloire [Am] paix', 2),
      '[A] Gloire [Bm] paix',
    );
    expect(transposerAccords('[C] Gloire', -1), '[B] Gloire');
    expect(parolesSansAccords('[G] Gloire [D7] paix'), 'Gloire paix');
  });

  test('fond média réglages aller retour', () {
    const r = BureauReglagesProjection(fondMediaChemin: '/tmp/fond.jpg');
    expect(
      BureauReglagesProjection.fromJson(r.toJson()).fondMediaChemin,
      '/tmp/fond.jpg',
    );
  });

  testWidgets('projection classique contenu moniteurs programme sas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MediaProjectionTablette? media;
    late StateSetter maj;
    var tabletteOuverte = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: StatefulBuilder(
          builder: (context, setState) {
            maj = setState;
            return Scaffold(
              body: BureauRegieProjection(
                eglise: 'Temple Exemple',
                cleCache: 'test-classique',
                heureFixe: DateTime(2026, 12, 22, 10),
                mediaTablette: media,
                onOuvrirTablette: () => tabletteOuverte = true,
              ),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    // Premier jour, Sources gauche, aperçu haut, direct bas.
    for (final onglet in ['Bible', 'Chants', 'Annonce', 'Récents']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    expect(find.text('Sources'), findsOneWidget);
    expect(find.text('Régie'), findsOneWidget);
    expect(find.text('Programme du culte'), findsOneWidget);
    expect(find.text('Sortie télévision'), findsOneWidget);
    expect(find.text('Taille du texte'), findsOneWidget);
    expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-gauche')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-droite')), findsNothing);
    expect(find.textContaining('Sas tablette 0'), findsNothing);
    expect(find.text('Calques'), findsNothing);
    expect(find.text('TAKE'), findsNothing);
    expect(find.text('Studio chant'), findsNothing);
    final contenuX = tester.getTopLeft(find.text('Sources')).dx;
    final apercuY = tester.getTopLeft(find.text('Aperçu')).dy;
    final tvY = tester.getTopLeft(find.text('Direct télévision')).dy;
    final boutonY =
        tester
            .getTopLeft(find.byKey(const ValueKey('envoyer-direct-projection')))
            .dy;
    final programmeX = tester.getTopLeft(find.text('Programme du culte')).dx;
    expect(contenuX, lessThan(programmeX));
    expect(apercuY, lessThan(tvY));
    expect(boutonY, lessThan(apercuY));
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('projection-logo'))).dy,
      lessThan(900),
    );
    // Bleu blanc seulement, aucun mode sombre.
    expect(find.byKey(const ValueKey('projection-sombre')), findsNothing);
    expect(find.byIcon(Icons.dark_mode_rounded), findsNothing);
    final contexte = tester.element(find.text('Direct télévision'));
    expect(Theme.of(contexte).brightness, Brightness.light);
    // Fond contraste qualité, menu Plus Sources.
    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Fond et texte'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Fond et texte'), findsOneWidget);
    expect(find.textContaining('Contraste vérifié'), findsOneWidget);
    await tester.tap(find.text('Blanc').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump(const Duration(milliseconds: 300));
    // Bibliothèque téléchargements, menu Plus Sources.
    await tester.tap(find.byKey(const ValueKey('plus-sources-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Bibliothèque'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bibliothèque téléchargeable'), findsOneWidget);
    // Télécommande QR, menu Plus Programme.
    await tester.tap(find.byKey(const ValueKey('plus-programme-projection')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Télécommande QR'));
    await tester.pump();
    expect(tabletteOuverte, isTrue);
    // Sas validation, aucun direct automatique.
    maj(() {
      media = const MediaProjectionTablette(
        titre: 'Photo baptême',
        type: 'presentation',
        texte: 'Baptême',
        statut: 'en_attente',
        sequence: 7,
      );
    });
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Sas tablette 1'), findsWidgets);
    expect(find.text('Photo baptême'), findsWidgets);
    await tester.ensureVisible(find.text('Préparation').last);
    await tester.tap(find.text('Préparation').last);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Sas tablette 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
