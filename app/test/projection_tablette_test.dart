import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiCultes extends FauxApiService {
  @override
  Future<List<Culte>> getCultes() async => const [];
}

Widget _app(
  Widget enfant, {
  String role = 'admin_eglise',
  FauxApiService? api,
}) {
  final etat = AppState.pourTests(
    api: api ?? FauxApiService(),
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
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: Scaffold(body: enfant),
    ),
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

Future<void> _chargerPolices() async {
  const familles = {
    'Inter': [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ],
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
  };
  for (final entree in familles.entries) {
    final chargeur = FontLoader(entree.key);
    for (final fichier in entree.value) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_chargerPolices);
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
    expect(find.text('Projection'), findsOneWidget);
    expect(find.text('Annonce du dîner'), findsWidgets);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_tablette_bureau_1440.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.tap(find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsOneWidget);
    expect(find.textContaining('4 8 2'), findsWidgets);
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
    expect(find.text('Connectée'), findsWidgets);
    expect(find.textContaining('Accès direct'), findsNothing);
    expect(find.text('Choisir un média'), findsOneWidget);
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    expect(find.text('Pasteur principal'), findsWidgets);
    expect(find.text('Réseau'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Détails'), findsNothing);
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
    expect(find.text('Connectée'), findsWidgets);
    expect(find.textContaining('Comment cela'), findsNothing);
    expect(find.textContaining('Permissions par'), findsNothing);
    expect(find.text('Image'), findsNothing);
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    expect(find.text('Accueil'), findsWidgets);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Afficher QR'), findsNothing);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/projection_telephone_accueil_tiroir_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, pasteur appairé essentiel', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen()));
    await testeur.pumpAndSettle();
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.tap(find.byKey(const ValueKey('projection-appairer')));
    await testeur.pumpAndSettle();
    expect(find.text('Choisir un média'), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-apercu')), findsOneWidget);
    expect(find.text('Récents'), findsOneWidget);
    expect(find.text('File'), findsOneWidget);
    expect(find.text('Place'), findsNothing);
    expect(find.byKey(const ValueKey('projection-direct')), findsNothing);
    expect(find.text('Connectée'), findsOneWidget);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_telephone_pasteur_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, régie tiroir détails', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(
      _app(const ProjectionTabletteScreen(), role: 'regie_culte'),
    );
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    expect(find.text('Régie'), findsWidgets);
    expect(find.text('Réseau'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Détails'), findsNothing);
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsNothing);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/projection_telephone_regie_tiroir_390.png'),
    );
    await testeur.tap(find.byKey(const ValueKey('projection-aide')));
    await testeur.pumpAndSettle();
    expect(find.text('Scanner, choisir, projeter.'), findsOneWidget);
    await testeur.tap(find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsOneWidget);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, pasteur média sélectionné', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    final octets = await testeur.runAsync(
      () => File('assets/logo-e-system-pro.png').readAsBytes(),
    );
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          sessionInitiale: 'pt-session',
          mediaInitialNom: 'Annonce culte.png',
          mediaInitialOctets: octets!,
        ),
      ),
    );
    await testeur.pumpAndSettle();
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await testeur.pump();
    expect(find.byKey(const ValueKey('projection-remplacer')), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-retirer')), findsOneWidget);
    expect(find.text('Plein'), findsOneWidget);
    expect(find.text('Bas'), findsOneWidget);
    expect(find.text('Droit'), findsOneWidget);
    final bouton = testeur.widget<FilledButton>(
      find.byKey(const ValueKey('projection-direct')),
    );
    expect(bouton.onPressed, isNotNull);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_telephone_selection_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, envoi et erreur', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    final octets = await testeur.runAsync(
      () => File('assets/logo-e-system-pro.png').readAsBytes(),
    );
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          sessionInitiale: 'pt-session',
          mediaInitialNom: 'Annonce culte.png',
          mediaInitialOctets: octets!,
          envoiInitial: true,
        ),
      ),
    );
    await testeur.pump(const Duration(milliseconds: 300));
    await testeur.pump();
    expect(
      find.byKey(const ValueKey('projection-progression')),
      findsOneWidget,
    );
    expect(find.text('Envoi…'), findsOneWidget);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_telephone_envoi_390.png'),
    );
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          key: const ValueKey('projection-erreur-test'),
          sessionInitiale: 'pt-session',
          mediaInitialNom: 'Annonce culte.png',
          mediaInitialOctets: octets!,
          erreurInitiale: 'Envoi impossible',
        ),
      ),
    );
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-erreur')), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_telephone_erreur_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('projection téléphone 390, pasteur tiroir', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen()));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    expect(find.text('Pasteur principal'), findsWidgets);
    expect(find.text('Afficher QR'), findsOneWidget);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/projection_telephone_pasteur_tiroir_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('cultes téléphone 390, quatre onglets sans projection', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(const CultesScreen(), api: _ApiCultes()));
    await testeur.pumpAndSettle();
    expect(find.text('Culte'), findsWidgets);
    for (final onglet in const ['Présences', 'Visiteurs', 'Centre Accueil']) {
      expect(find.text(onglet), findsOneWidget);
    }
    expect(find.text('Projection tablette'), findsNothing);
    expect(find.text('Projection'), findsNothing);
    await expectLater(
      find.byType(CultesScreen),
      matchesGoldenFile('goldens/cultes_quatre_onglets_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });
}
