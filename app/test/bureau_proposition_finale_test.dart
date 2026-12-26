import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_direct_commande.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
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

  Future<void> ouvrir(
    WidgetTester tester, {
    BureauModeRegie mode = BureauModeRegie.projection,
    Size taille = const Size(1440, 900),
    double dpr = 1,
    String cle = 'test-proposition-finale',
  }) async {
    tester.view.physicalSize = taille;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRegieProjection(
            mode: mode,
            eglise: 'Temple Exemple',
            cleCache: cle,
            heureFixe: DateTime(2026, 12, 22, 9, 30),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  test('volumes table de son appliqués commande FFmpeg', () {
    const config = BureauConfigDirect(
      source: BureauSourceDirect.camera,
      qualite: BureauQualiteDirect.hd720,
      camera: 'Caméra USB',
      micro: 'Micro USB',
      volumeMicro: 0.5,
      volumeSortie: 1.2,
      destinations: [
        BureauDestinationDirect(
          plateforme: 'YouTube',
          serveur: 'rtmps://a.rtmps.youtube.com/live2',
          cle: 'abc',
        ),
      ],
    );
    expect(argumentsFfmpegDirect(config).join(' '), contains('volume=0.600'));
  });

  testWidgets('projection seize Bibliothèque Régie Programme rail', (
    tester,
  ) async {
    await ouvrir(tester);
    expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-gauche')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-droite')), findsNothing);
    expect(find.text('CONTENUS'), findsWidgets);
    expect(find.text('Bibliothèque'), findsOneWidget);
    expect(find.text('MÉDIAS'), findsOneWidget);
    expect(find.text('ÉCRANS'), findsOneWidget);
    expect(find.text('PROGRAMME DU CULTE'), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-bleu-nuit-droite')), findsOneWidget);
    for (final onglet in ['Bible', 'Chants', 'Annonces', 'Récents']) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    expect(find.text('Télécharger une Bible'), findsNothing);
    expect(find.text('Importer des paroles'), findsNothing);
    expect(find.text('Liaison inactive'), findsWidgets);
    expect(find.text('Écran'), findsOneWidget);
    expect(find.text('Sortir'), findsNothing);
    expect(find.text('Fermer'), findsNothing);
    expect(
      tester.getTopLeft(find.text('CONTENUS').first).dx <
          tester.getTopLeft(find.text('ÉCRANS')).dx,
      isTrue,
    );
    expect(
      tester.getTopLeft(find.text('ÉCRANS')).dx <
          tester.getTopLeft(find.text('PROGRAMME DU CULTE')).dx,
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('source-onglet-1')));
    await tester.pump();
    expect(find.text('Importer des paroles'), findsOneWidget);
    expect(find.text('Télécharger une Bible'), findsNothing);
    expect(stockage.values.join(' '), contains('"tiroir_bibliotheque":1'));

    expect(find.text('Glisser images ou vidéos ici'), findsOneWidget);
    expect(find.text('Importer'), findsWidgets);

    await tester.tap(
      find.byKey(const ValueKey('entete-parametres-projection')),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.byKey(const ValueKey('reglage-bandeau')));
    await tester.tap(find.byKey(const ValueKey('reglage-bandeau')));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('reglage-filtre-clair')),
    );
    await tester.tap(find.byKey(const ValueKey('reglage-filtre-clair')));
    await tester.pump();
    await tester.tap(find.byTooltip('Retour').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('bandeau-sortie')), findsWidgets);
    expect(find.byKey(const ValueKey('filtre-image-clair')), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('source-onglet-3')));
    await tester.pump();
    expect(find.text('Titre annonce'), findsOneWidget);

    final theme = Theme.of(tester.element(find.byType(BureauRegieProjection)));
    expect(theme.brightness, Brightness.light);
    expect(tester.takeException(), isNull);
  });

  testWidgets('projection petit écran 1280x720 dpr 1,5 tient', (tester) async {
    await ouvrir(
      tester,
      taille: const Size(1280, 720),
      dpr: 1.5,
      cle: 'test-proposition-petit',
    );
    expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
    expect(find.text('CONTENUS'), findsWidgets);
    expect(find.text('Bibliothèque'), findsOneWidget);
    expect(find.text('ÉCRANS'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Direct télévision'), findsOneWidget);
    expect(find.text('Envoyer en direct'), findsNothing);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.byKey(const ValueKey('separateur-gauche')), findsNothing);
    expect(find.byKey(const ValueKey('separateur-droite')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('streaming caméras CUT fondu réseaux table de son', (
    tester,
  ) async {
    await ouvrir(
      tester,
      mode: BureauModeRegie.melangeur,
      cle: 'test-proposition-streaming',
    );
    expect(find.text('Direct'), findsWidgets);
    expect(find.text('Programme direct'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Diffusion directe'), findsOneWidget);
    expect(find.text('Lancer le direct'), findsOneWidget);
    expect(find.text('YouTube'), findsWidgets);
    expect(find.text('Page Facebook'), findsOneWidget);
    for (var i = 1; i <= 2; i++) {
      expect(find.byKey(ValueKey('camera-emplacement-$i')), findsOneWidget);
      expect(find.text('Caméra $i'), findsOneWidget);
    }
    expect(find.text('Écran PC'), findsOneWidget);
    expect(find.text('Non détectée'), findsNWidgets(2));
    expect(find.text('CUT'), findsOneWidget);
    expect(find.text('Fondu'), findsWidgets);

    await tester.tap(find.text('CUT'));
    await tester.pump();
    expect(find.byKey(const ValueKey('duree-fondu')), findsNothing);
    await tester.tap(find.text('Fondu').first);
    await tester.pump();
    expect(find.byKey(const ValueKey('duree-fondu')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('camera-emplacement-2')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(seconds: 13));
    expect(find.textContaining('Caméra 2'), findsWidgets);

    final slider = find.byKey(const ValueKey('volume-micro'));
    await tester.ensureVisible(slider);
    await tester.pump(const Duration(milliseconds: 300));
    final avant = tester.widget<Slider>(slider).value;
    await tester.drag(slider, const Offset(-70, 0));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, lessThan(avant));
    await tester.ensureVisible(find.byKey(const ValueKey('entete-son')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('entete-son')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('table-son')), findsOneWidget);
    expect(find.text('Table de son'), findsWidgets);
    expect(find.byKey(const ValueKey('volume-media')), findsOneWidget);
    expect(find.byKey(const ValueKey('volume-sortie')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('streaming petit écran tient sans défilement principal', (
    tester,
  ) async {
    await ouvrir(
      tester,
      mode: BureauModeRegie.melangeur,
      taille: const Size(1280, 720),
      dpr: 1.5,
      cle: 'test-proposition-streaming-petit',
    );
    expect(find.text('Programme direct'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Caméras et écran'), findsOneWidget);
    expect(find.text('CUT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
