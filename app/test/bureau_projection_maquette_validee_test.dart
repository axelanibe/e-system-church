import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/services/bible_hors_ligne_service.dart';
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

  testWidgets('maquette validée disposition boutons Jean fond sas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final bible = BibleHorsLigneService();
      await bible.getLivresBible();
      await bible.getChapitreBible(code: 'JHN', chapitre: 1);
    });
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
                eglise: 'Temple Exemple',
                cleCache: 'test-maquette-validee',
                heureFixe: DateTime(2026, 12, 25, 10),
                mediaTablette: media,
                onOuvrirTablette: () {},
              ),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));

    // Disposition, Médias haut, Contenus bas, Direct haut,
    // Aperçu bas, Programme droite, bord liaison extrême droite.
    expect(
      tester.getTopLeft(find.text('MÉDIAS')).dy,
      lessThan(tester.getTopLeft(find.text('CONTENUS')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Direct télévision')).dy,
      lessThan(tester.getTopLeft(find.text('Aperçu')).dy),
    );
    expect(
      tester.getTopLeft(find.text('CONTENUS')).dx,
      lessThan(tester.getTopLeft(find.text('Direct télévision')).dx),
    );
    expect(
      tester.getTopLeft(find.text('Direct télévision')).dx,
      lessThan(tester.getTopLeft(find.text('PROGRAMME DU CULTE')).dx),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('rail-bleu-nuit-droite'))).dx,
      greaterThan(tester.getTopLeft(find.text('PROGRAMME DU CULTE')).dx),
    );
    for (final libelle in [
      'Bibliothèque',
      'Tablette',
      'Noir',
      'Logo',
      'Effacer',
      'Écran',
      'Envoyer',
      'Pause',
      'Importer',
      'Bible',
      'Chants',
      'Annonces',
    ]) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    expect(find.text('Suivant'), findsNothing);
    expect(find.text('Précédent'), findsNothing);
    expect(find.text("Rien à l'ouverture."), findsOneWidget);
    await expectLater(
      find.byType(BureauRegieProjection),
      matchesGoldenFile('goldens/bureau_projection_maquette_1440.png'),
    );

    // Jean 1:1 exact seul, sélection jamais direct automatique.
    await tester.enterText(find.byType(TextField).first, 'Jean 1:1');
    await tester.tap(find.text('Chercher'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining('Au commencement était la Parole'),
      findsWidgets,
    );
    expect(find.textContaining('Elle était au commencement'), findsNothing);

    // Ajout programme plus, fond élément Bibliothèque.
    await tester.tap(find.byTooltip('Ajouter au programme').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('fond global'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('entete-bibliotheque')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Fond de Jean 1:1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fond-element-blanc')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('fond blanc'), findsWidgets);

    // Recherche effacée, programme garde le verset.
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Choisis un contenu à gauche'), findsNothing);
    expect(find.textContaining('Au commencement était la Parole'), findsWidgets);

    // Supprimer direct programme, annuler restaure.
    final avant = find.byIcon(Icons.delete_outline_rounded).last;
    await tester.tap(avant);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Annuler'), findsOneWidget);
    tester.widget<SnackBarAction>(find.widgetWithText(SnackBarAction, 'Annuler')).onPressed();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.textContaining('fond blanc'), findsWidgets);

    // Envoyer sans liaison, erreur claire, aucun faux direct.
    await tester.tap(find.byKey(const ValueKey('entete-envoyer')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Liaison inactive'), findsWidgets);

    // Sas tablette badge, validation programme jamais direct.
    maj(() {
      media = const MediaProjectionTablette(
        titre: 'Photo baptême',
        type: 'presentation',
        texte: 'Baptême',
        statut: 'en_attente',
        sequence: 3,
      );
    });
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Tablette, sas 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('programme-sas-tablette')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Sas tablette'), findsWidgets);
    expect(find.text('Télécommande QR'), findsOneWidget);
    await tester.tap(find.text('Préparation').last);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Retour'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Tablette, sas 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
