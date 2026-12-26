import 'dart:io';

import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/culte_unique_screen.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

Widget _app({String role = 'admin_eglise', FauxApiService? api}) {
  final faux = api ?? FauxApiService();
  faux.roleCentreAccueil = role;
  final etat = AppState.pourTests(
    api: faux,
    user: const AppUser(
      id: 'u-test',
      fullName: 'Awa Koné',
      email: 'awa@test.ci',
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
      home: CulteUniqueScreen(heureFixe: DateTime(2026, 12, 24, 10, 15)),
    ),
  );
}

Future<void> _taille(WidgetTester testeur, Size taille) async {
  testeur.view.physicalSize = taille;
  testeur.view.devicePixelRatio = 1;
  addTearDown(testeur.view.reset);
}

Future<void> _chargerPolices() async {
  for (final famille in ['Inter', 'Roboto']) {
    final chargeur = FontLoader(famille);
    for (final fichier in [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ]) {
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
  const canalTelevision = MethodChannel(
    'ci.esystemchurch.esystem_church/television_intelligente',
  );
  setUp(() {
    final stockage = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalTelevision, (appel) async {
          if (appel.method == 'etat') {
            return {
              'disponible': false,
              'raison': 'Contrôle direct disponible sur Android.',
              'connectee': false,
            };
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalStockage, (appel) async {
          final arguments = Map<String, dynamic>.from(
            appel.arguments as Map? ?? const {},
          );
          final cle = arguments['key']?.toString() ?? '';
          return switch (appel.method) {
            'read' => stockage[cle],
            'write' => stockage[cle] = arguments['value'].toString(),
            'delete' => stockage[cle] = '',
            'readAll' => Map<String, String>.from(stockage),
            _ => null,
          };
        });
  });

  testWidgets('culte unique téléphone 390, onglets et écran noir', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app());
    await testeur.pumpAndSettle();
    expect(find.text('Culte'), findsWidgets);
    expect(find.byKey(const ValueKey('culte-mode')), findsOneWidget);
    expect(find.text('Responsable'), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-a-lecran')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('projection-apercu-suivant')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('projection-choisir-image')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('projection-choisir-video')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('projection-choisir-verset')),
      findsOneWidget,
    );
    expect(find.textContaining('Hors ligne'), findsNothing);
    await expectLater(
      find.byType(CulteUniqueScreen),
      matchesGoldenFile('goldens/culte_unique_390.png'),
    );
    await testeur.tap(find.byKey(const ValueKey('projection-ecran-noir')));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-confirmer-noir')));
    await testeur.pumpAndSettle();
    expect(find.textContaining('Écran noir'), findsWidgets);
    await testeur.tap(find.byKey(const ValueKey('projection-reprendre-ecran')));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('culte-onglet-1')));
    await testeur.pumpAndSettle();
    expect(find.text('File'), findsWidgets);
    expect(find.text('Famille B.'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('culte unique tablette 834, deux colonnes', (testeur) async {
    await _taille(testeur, const Size(834, 1112));
    await testeur.pumpWidget(_app(role: 'accueil_culte'));
    await testeur.pumpAndSettle();
    expect(find.text('Accueil'), findsWidgets);
    expect(find.byKey(const ValueKey('culte-onglet-0')), findsNothing);
    expect(
      find.byKey(const ValueKey('projection-choisir-image')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('projection-choisir-verset')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('centre-nouvelle-demande')),
      findsOneWidget,
    );
    await expectLater(
      find.byType(CulteUniqueScreen),
      matchesGoldenFile('goldens/culte_unique_834.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('culte unique ordinateur 1440, responsable modifier assigner', (
    testeur,
  ) async {
    await _taille(testeur, const Size(1440, 900));
    await testeur.pumpWidget(_app());
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(CulteUniqueScreen),
      matchesGoldenFile('goldens/culte_unique_1440.png'),
    );
    final assigner = find.byKey(const ValueKey('centre-assigner-ca-aicha'));
    await testeur.ensureVisible(assigner);
    await testeur.pumpAndSettle();
    await testeur.tap(assigner);
    await testeur.pumpAndSettle();
    expect(find.textContaining('Assigné'), findsWidgets);
    final modifier = find.byKey(const ValueKey('centre-modifier-ca-marie'));
    await testeur.ensureVisible(modifier);
    await testeur.pumpAndSettle();
    await testeur.tap(modifier);
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('centre-modif-texte-tv')), findsOneWidget);
    await testeur.enterText(
      find.byKey(const ValueKey('centre-modif-texte-tv')),
      'Merci Seigneur',
    );
    await testeur.tap(find.byKey(const ValueKey('centre-modif-enregistrer')));
    await testeur.pumpAndSettle();
    // Modification demande validée relance validation.
    expect(
      find.byKey(const ValueKey('centre-valider-ca-marie')),
      findsOneWidget,
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('culte unique régie, aucune note interne', (testeur) async {
    await _taille(testeur, const Size(1280, 800));
    await testeur.pumpWidget(_app(role: 'regie_culte'));
    await testeur.pumpAndSettle();
    expect(find.text('Régie'), findsWidgets);
    expect(find.textContaining('Guérison reçue'), findsNothing);
    expect(find.textContaining('07 00'), findsNothing);
    expect(find.text('Dieu agit encore'), findsWidgets);
    expect(
      find.byKey(const ValueKey('projection-choisir-verset')),
      findsOneWidget,
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('culte unique verset, aperçu programme envoi retrait erreur', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app());
    await testeur.pumpAndSettle();

    Future<void> voir(Key cle) async {
      final cible = find.byKey(cle);
      if (cible.evaluate().isEmpty) {
        try {
          await testeur.scrollUntilVisible(
            cible,
            250,
            scrollable:
                find
                    .descendant(
                      of: find.byType(ProjectionTabletteScreen),
                      matching: find.byType(Scrollable),
                    )
                    .first,
          );
        } catch (_) {
          await testeur.scrollUntilVisible(
            cible,
            -250,
            scrollable:
                find
                    .descendant(
                      of: find.byType(ProjectionTabletteScreen),
                      matching: find.byType(Scrollable),
                    )
                    .first,
          );
        }
      }
      await testeur.ensureVisible(cible);
      await testeur.pump();
      await testeur.pump(const Duration(milliseconds: 100));
    }

    Future<void> saisir(String reference) async {
      await voir(const ValueKey('projection-reference-verset'));
      await testeur.enterText(
        find.byKey(const ValueKey('projection-reference-verset')),
        reference,
      );
      await testeur.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 20; i++) {
        await testeur.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await testeur.pump();
        if (find.text('Bible en chargement…').evaluate().isEmpty) break;
      }
      await testeur.pump(const Duration(milliseconds: 100));
    }

    // Appairage, programme et envoi TV réels faux API.
    await voir(const ValueKey('projection-code'));
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.pumpAndSettle();
    expect(find.text('Connectée'), findsWidgets);

    await voir(const ValueKey('projection-choisir-verset'));
    await testeur.tap(find.byKey(const ValueKey('projection-choisir-verset')));
    await testeur.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('projection-panneau-verset')),
      findsOneWidget,
    );
    expect(
      testeur
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('projection-verset-precedent')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('référence Bible requise'), findsWidgets);

    await saisir('Jean 3:16');
    expect(
      find.byKey(const ValueKey('projection-verset-pret')),
      findsOneWidget,
    );
    expect(find.textContaining('Jean 3:16'), findsWidgets);
    expect(find.textContaining('Louis Segond 1910'), findsWidgets);
    expect(find.textContaining('Car Dieu a tant aimé le monde'), findsWidgets);
    await voir(const ValueKey('projection-apercu-suivant'));
    expect(find.textContaining('Aperçu suivant · Jean 3:16'), findsOneWidget);
    await voir(const ValueKey('projection-direct'));
    expect(find.byKey(const ValueKey('projection-direct')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('projection-ajouter-file')),
      findsOneWidget,
    );

    // Suivant puis Précédent, intervalle fermé déplacé.
    await voir(const ValueKey('projection-verset-suivant'));
    await testeur.tap(find.byKey(const ValueKey('projection-verset-suivant')));
    for (var i = 0; i < 20; i++) {
      await testeur.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await testeur.pump();
      if (find.text('Bible en chargement…').evaluate().isEmpty) break;
    }
    await testeur.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Jean 3:17'), findsWidgets);
    await voir(const ValueKey('projection-verset-precedent'));
    await testeur.tap(
      find.byKey(const ValueKey('projection-verset-precedent')),
    );
    for (var i = 0; i < 20; i++) {
      await testeur.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await testeur.pump();
      if (find.text('Bible en chargement…').evaluate().isEmpty) break;
    }
    await testeur.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Jean 3:16'), findsWidgets);

    // King James, même passage anglais.
    await voir(const ValueKey('projection-verset-king-james'));
    await testeur.tap(
      find.byKey(const ValueKey('projection-verset-king-james')),
    );
    for (var i = 0; i < 20; i++) {
      await testeur.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await testeur.pump();
      if (find.text('Bible en chargement…').evaluate().isEmpty) break;
    }
    await testeur.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('John 3:16'), findsWidgets);
    expect(find.textContaining('King James Version'), findsWidgets);
    expect(find.textContaining('For God so loved the world'), findsWidgets);

    // Programme, ajout file, verset remis puis envoi TV.
    await voir(const ValueKey('projection-ajouter-file'));
    await testeur.tap(find.byKey(const ValueKey('projection-ajouter-file')));
    await testeur.pumpAndSettle();
    expect(find.textContaining('File envoyée'), findsWidgets);
    await voir(const ValueKey('projection-mettre-verset'));
    await testeur.tap(find.byKey(const ValueKey('projection-mettre-verset')));
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await testeur.pump();
    await testeur.pump(const Duration(milliseconds: 100));
    await voir(const ValueKey('projection-direct'));
    await testeur.tap(find.byKey(const ValueKey('projection-direct')));
    await testeur.pumpAndSettle();
    await testeur.tap(
      find.byKey(const ValueKey('projection-confirmer-direct')),
    );
    await testeur.pumpAndSettle();
    expect(find.textContaining('Envoyé'), findsWidgets);

    // Erreur référence, ancien verset jamais envoyable.
    await saisir('Jean 3:999');
    await voir(const ValueKey('projection-verset-erreur'));
    expect(
      find.byKey(const ValueKey('projection-verset-erreur')),
      findsOneWidget,
    );
    expect(find.text('Verset introuvable.'), findsWidgets);
    expect(find.byKey(const ValueKey('projection-direct')), findsNothing);

    // Retrait complet.
    await voir(const ValueKey('projection-retirer-verset'));
    await testeur.tap(find.byKey(const ValueKey('projection-retirer-verset')));
    await testeur.pump();
    await testeur.pump(const Duration(milliseconds: 100));
    expect(
      find.byKey(const ValueKey('projection-verset-erreur')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('projection-verset-pret')), findsNothing);
    expect(testeur.takeException(), isNull);
  });
}
