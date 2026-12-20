import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

Widget _app(Widget enfant, {String role = 'admin_eglise'}) {
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u-test',
      fullName: 'Sarah M.',
      email: 'sarah@test.ci',
    ),
    church: const Church(
      id: 'eglise-test',
      code: 'ESC-0001',
      name: 'Ministère Grâce Divine',
      nomTemple: 'Temple Shalom',
      city: 'Cocody',
      commune: 'Cocody',
      status: 'active',
      paysIso: 'CI',
      devise: 'FCFA',
    ),
    role: role,
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(home: Scaffold(body: enfant)),
  );
}

Future<void> _taille(WidgetTester testeur, Size taille) async {
  testeur.view.physicalSize = taille;
  testeur.view.devicePixelRatio = 1;
  addTearDown(testeur.view.reset);
}

Future<void> _voir(WidgetTester testeur, Finder cible) async {
  await testeur.scrollUntilVisible(
    cible,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await testeur.pumpAndSettle();
}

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

  testWidgets('projection tablette bureau 1440, régie et TV', (testeur) async {
    await _taille(testeur, const Size(1440, 900));
    MediaProjectionTablette? projete;
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          bureau: true,
          onProjeter: (media) => projete = media,
        ),
      ),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Projection depuis la tablette'), findsOneWidget);
    expect(find.text('Annonce du dîner'), findsOneWidget);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_tablette_bureau_1440.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.tap(find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsOneWidget);
    expect(find.textContaining('482'), findsWidgets);
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-valider-pt-annonce')),
    );
    await testeur.ensureVisible(
      find.byKey(const ValueKey('projection-valider-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    await testeur.runAsync(() async {
      await testeur.tap(
        find.byKey(const ValueKey('projection-valider-pt-annonce')),
      );
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await testeur.pumpAndSettle();
    expect(projete?.titre, 'Annonce du dîner');
    expect(projete?.place, 'bas_ecran');
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection tablette 820, appairage et direct pasteur', (
    testeur,
  ) async {
    await _taille(testeur, const Size(820, 1180));
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen()));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_tablette_820.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('projection-code')));
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.tap(find.byKey(const ValueKey('projection-appairer')));
    await testeur.pumpAndSettle();
    expect(find.text('Connectée à la régie'), findsWidgets);
    expect(find.textContaining('Accès direct télévision'), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-direct')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('projection-envoyer-regie')),
      findsOneWidget,
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, accueil sans direct', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(
      _app(const ProjectionTabletteScreen(), role: 'accueil_culte'),
    );
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_tablette_telephone_390.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('projection-code')));
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.tap(find.byKey(const ValueKey('projection-appairer')));
    await testeur.pumpAndSettle();
    // Faux API directAutorise vrai, rôle accueil affiché sans libellé pasteur.
    expect(find.textContaining('Accueil. Salle principale'), findsOneWidget);
    expect(testeur.takeException(), isNull);
  });
}
