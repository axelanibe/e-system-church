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
    // Seize, régie gauche, direct haut, aperçu bas, rail droite.
    for (final onglet in ['Bible', 'Chants', 'Annonces', 'Récents']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    expect(find.text('CONTENUS'), findsWidgets);
    expect(find.text('Bibliothèque'), findsOneWidget);
    expect(find.text('MÉDIAS'), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-bleu-nuit-droite')), findsOneWidget);
    expect(find.text('Écran'), findsOneWidget);
    expect(find.text('Précédent'), findsNothing);
    expect(find.text('Suivant'), findsNothing);
    expect(find.text('ÉCRANS'), findsOneWidget);
    expect(find.text('PROGRAMME DU CULTE'), findsOneWidget);
    expect(find.text('Sortie télévision'), findsNothing);
    expect(find.text('Taille du texte'), findsNothing);
    expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-gauche')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-droite')), findsNothing);
    expect(find.text('Tablette, sas 0'), findsOneWidget);
    expect(find.text('Choisis un contenu à gauche'), findsOneWidget);
    expect(find.text("Rien à l'ouverture."), findsOneWidget);
    expect(find.text('Calques'), findsNothing);
    expect(find.text('TAKE'), findsNothing);
    expect(find.text('Studio chant'), findsNothing);
    final contenuX = tester.getTopLeft(find.text('Bibliothèque').first).dx;
    final apercuY = tester.getTopLeft(find.text('Aperçu')).dy;
    final tvY = tester.getTopLeft(find.text('Direct télévision')).dy;
    final boutonY =
        tester.getTopLeft(find.byKey(const ValueKey('entete-envoyer'))).dy;
    final programmeX = tester.getTopLeft(find.text('PROGRAMME DU CULTE')).dx;
    expect(contenuX, lessThan(programmeX));
    expect(tvY, lessThan(apercuY));
    expect(boutonY, greaterThan(tvY));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('rail-bleu-nuit-droite'))).dx,
      greaterThan(programmeX),
    );
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('projection-logo'))).dy,
      lessThan(900),
    );
    // Bleu blanc seulement, aucun mode sombre.
    expect(find.byKey(const ValueKey('projection-sombre')), findsNothing);
    expect(find.byIcon(Icons.dark_mode_rounded), findsNothing);
    final contexte = tester.element(find.text('Direct télévision'));
    expect(Theme.of(contexte).brightness, Brightness.light);
    // Fond contraste qualité, Paramètres entête.
    await tester.tap(
      find.byKey(const ValueKey('entete-parametres-projection')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('PARAMÈTRES'), findsWidgets);
    expect(find.text('Taille texte'), findsOneWidget);
    expect(find.textContaining('Contraste vérifié'), findsOneWidget);
    await tester.tap(find.text('Blanc').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Retour').first);
    await tester.pump(const Duration(milliseconds: 300));
    // Bibliothèque unique entête, Bibles Recueils Fonds.
    await tester.tap(find.byKey(const ValueKey('entete-bibliotheque')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Louis Segond 1910'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('bibliotheque-onglet-1')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Open Hymnal'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bibliotheque-onglet-2')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fond lumière'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour').first);
    await tester.pump(const Duration(milliseconds: 300));
    // Télécommande QR, pilule Sas Programme.
    await tester.tap(find.byKey(const ValueKey('programme-sas-tablette')));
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
    expect(find.text('Tablette, sas 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('programme-sas-tablette')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Photo baptême'), findsWidgets);
    await tester.ensureVisible(find.text('Préparation').last);
    await tester.tap(find.text('Préparation').last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Retour'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Tablette, sas 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
