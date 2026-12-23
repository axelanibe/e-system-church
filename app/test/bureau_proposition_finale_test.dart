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

  testWidgets('projection bibliothèque tiroirs badges entête séparateur', (
    tester,
  ) async {
    await ouvrir(tester);
    expect(find.byKey(const ValueKey('entete-modulaire')), findsOneWidget);
    expect(find.text('Contenus'), findsOneWidget);
    expect(find.text('Bibliothèque'), findsWidgets);
    expect(
      find.byKey(const ValueKey('recherche-commune-bibliotheque')),
      findsOneWidget,
    );
    for (var i = 0; i < 6; i++) {
      expect(find.byKey(ValueKey('badge-bibliotheque-$i')), findsOneWidget);
    }
    expect(find.text('Télécharger une Bible'), findsOneWidget);
    expect(find.text('Importer des paroles'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tiroir-bibliotheque-1')));
    await tester.pump();
    expect(find.text('Importer des paroles'), findsOneWidget);
    expect(find.text('Télécharger une Bible'), findsNothing);
    expect(stockage.values.join(' '), contains('"tiroir_bibliotheque":1'));

    await tester.tap(find.byKey(const ValueKey('tiroir-bibliotheque-2')));
    await tester.pump();
    expect(find.text('Glisser photos et vidéos ici'), findsOneWidget);
    expect(find.text('Importer'), findsWidgets);
    expect(find.text('Importer des paroles'), findsNothing);

    for (final cle in [
      'entete-telecharger-bible',
      'entete-recueils',
      'entete-medias',
      'entete-fonds',
      'entete-bandeau',
      'entete-verset-bas',
      'entete-logo',
      'entete-annonce',
      'entete-cameras',
      'entete-son',
      'entete-filtres',
      'entete-ecrans',
      'entete-parametres',
      'entete-disposition',
    ]) {
      expect(find.byKey(ValueKey(cle)), findsOneWidget, reason: cle);
    }

    await tester.tap(find.byKey(const ValueKey('entete-bandeau')));
    await tester.pump();
    expect(find.byKey(const ValueKey('bandeau-sortie')), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('entete-filtres')));
    await tester.pump();
    expect(find.byKey(const ValueKey('filtre-image-clair')), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('entete-annonce')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('entete-annonce')));
    await tester.pump();
    expect(find.text('Titre annonce'), findsOneWidget);

    final avant =
        tester.getTopLeft(find.byKey(const ValueKey('separateur-gauche'))).dx;
    await tester.drag(
      find.byKey(const ValueKey('separateur-gauche')),
      const Offset(70, 0),
    );
    await tester.pump();
    final apres =
        tester.getTopLeft(find.byKey(const ValueKey('separateur-gauche'))).dx;
    expect(apres, greaterThan(avant + 30));

    await tester.ensureVisible(
      find.byKey(const ValueKey('entete-disposition')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('entete-disposition')));
    await tester.pump();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('separateur-gauche'))).dx,
      closeTo(avant, 2),
    );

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
    // Très petit écran, entête repliée, disposition version 2 gardée.
    expect(find.byKey(const ValueKey('entete-modulaire')), findsNothing);
    expect(find.text('Contenus'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Liste de diffusion'), findsOneWidget);
    expect(find.byKey(const ValueKey('vignettes-v2')), findsOneWidget);
    expect(find.byKey(const ValueKey('separateur-gauche')), findsOneWidget);
    expect(find.byKey(const ValueKey('separateur-droite')), findsOneWidget);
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
    expect(find.text('Régie direct'), findsOneWidget);
    expect(find.text('Programme direct'), findsOneWidget);
    expect(find.text('Prévisualisation'), findsOneWidget);
    expect(find.text('Réseaux sociaux'), findsOneWidget);
    expect(find.text('YouTube'), findsWidgets);
    expect(find.text('Facebook'), findsWidgets);
    for (var i = 1; i <= 5; i++) {
      expect(find.byKey(ValueKey('camera-emplacement-$i')), findsOneWidget);
      expect(find.text('Caméra $i'), findsOneWidget);
    }
    expect(find.text('Non détectée'), findsNWidgets(5));
    expect(find.text('CUT'), findsOneWidget);
    expect(find.text('Fondu'), findsWidgets);

    await tester.tap(find.text('CUT'));
    await tester.pump();
    expect(find.byKey(const ValueKey('duree-fondu')), findsNothing);
    await tester.tap(find.text('Fondu').first);
    await tester.pump();
    expect(find.byKey(const ValueKey('duree-fondu')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('camera-emplacement-3')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(seconds: 13));
    expect(find.textContaining('Caméra 3'), findsWidgets);

    await tester.ensureVisible(find.byKey(const ValueKey('entete-son')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('entete-son')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('table-son')), findsOneWidget);
    expect(find.text('Table de son'), findsOneWidget);
    final slider = find.byKey(const ValueKey('volume-micro'));
    expect(slider, findsOneWidget);
    await tester.ensureVisible(slider);
    await tester.pump(const Duration(milliseconds: 300));
    final avant = tester.widget<Slider>(slider).value;
    await tester.drag(slider, const Offset(-70, 0));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, lessThan(avant));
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
    expect(find.text('Prévisualisation'), findsOneWidget);
    expect(find.byKey(const ValueKey('rangee-cameras')), findsOneWidget);
    expect(find.text('CUT'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
