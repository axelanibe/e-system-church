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

  testWidgets('espace fusion tiroirs fond studio sas', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
                cleCache: 'test-fusion',
                heureFixe: DateTime(2026, 12, 22, 10),
                mediaTablette: media,
                onOuvrirTablette: () {},
              ),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Programme du culte'), findsOneWidget);
    expect(find.text('Télévision maintenant'), findsOneWidget);
    expect(find.text('Sorties'), findsOneWidget);
    expect(find.text('Projeter'), findsOneWidget);
    expect(find.text('Régie'), findsOneWidget);
    expect(find.text('HDMI · Secours'), findsWidgets);
    expect(find.text('TAKE'), findsOneWidget);
    expect(find.text('Écran noir'), findsOneWidget);
    expect(find.textContaining('État système'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fusion-sombre')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Mode sombre régie'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('fusion-sombre')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('filtre-smart-fusion')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fusion-fond')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fond et texte'), findsOneWidget);
    expect(find.textContaining('Contraste vérifié'), findsOneWidget);
    await tester.tap(find.text('Blanc').first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('fusion-studio')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Studio chant'), findsOneWidget);
    expect(find.text('Rendu salle, sans accords'), findsOneWidget);
    expect(find.text('Retour musiciens, avec accords'), findsOneWidget);
    await tester.tap(find.text('Transposer +1'));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('fusion-studio')));
    await tester.pump(const Duration(milliseconds: 300));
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
