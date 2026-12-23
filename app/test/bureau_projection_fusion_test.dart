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
    // Contenu gauche, télévision haut, aperçu bas, programme droite.
    for (final onglet in [
      'Bible',
      'Chants',
      'Médias',
      'Annonces',
      'Temps',
      'Bibliothèque',
    ]) {
      expect(find.text(onglet), findsWidgets, reason: onglet);
    }
    expect(find.text('Contenu'), findsOneWidget);
    expect(find.text('Télévision maintenant'), findsOneWidget);
    expect(find.text('Programme du culte'), findsOneWidget);
    expect(find.textContaining('Sas tablette 0'), findsOneWidget);
    expect(find.textContaining('Sortie HDMI'), findsWidgets);
    expect(find.text('Sources'), findsNothing);
    expect(find.text('Calques'), findsNothing);
    expect(find.text('TAKE'), findsNothing);
    expect(find.text('Studio chant'), findsNothing);
    final contenuX = tester.getTopLeft(find.text('Contenu')).dx;
    final tvY = tester.getTopLeft(find.text('Programme télévision')).dy;
    final boutonY =
        tester.getTopLeft(find.byKey(const ValueKey('envoyer-melangeur'))).dy;
    final apercuY = tester.getTopLeft(find.text('Préparation').last).dy;
    final programmeX = tester.getTopLeft(find.text('Programme du culte')).dx;
    expect(contenuX, lessThan(programmeX));
    expect(tvY, lessThan(boutonY));
    expect(boutonY, lessThan(apercuY));
    // Tout visible sans défilement, bas aperçu dans écran.
    expect(
      tester.getBottomLeft(find.text('Préparation').last).dy,
      lessThan(900),
    );
    // Panneaux repliables, centre élargi, retour visible.
    await tester.tap(find.byKey(const ValueKey('replier-contenu')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('deplier-contenu')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deplier-contenu')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('replier-programme')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('deplier-programme')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('deplier-programme')));
    await tester.pump(const Duration(milliseconds: 300));
    // Sombre optionnel, clair défaut.
    await tester.tap(find.byKey(const ValueKey('projection-sombre')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Mode sombre régie'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('projection-sombre')));
    await tester.pump(const Duration(milliseconds: 300));
    // Fond contraste qualité, dialogue compact.
    await tester.tap(find.byKey(const ValueKey('projection-fond')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fond et texte'), findsOneWidget);
    expect(find.textContaining('Contraste vérifié'), findsOneWidget);
    await tester.tap(find.text('Blanc').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Fermer'));
    await tester.pump(const Duration(milliseconds: 300));
    // Bibliothèque téléchargements gauche.
    await tester.tap(find.text('Bibliothèque').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bibliothèque téléchargeable'), findsOneWidget);
    // Télécommande QR droite visible.
    await tester.ensureVisible(
      find.byKey(const ValueKey('ouvrir-projection-tablette')),
    );
    await tester.tap(find.byKey(const ValueKey('ouvrir-projection-tablette')));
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
    expect(find.textContaining('Sas tablette 0'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
