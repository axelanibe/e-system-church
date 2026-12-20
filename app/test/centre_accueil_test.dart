import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/centre_accueil_screen.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

Widget _app(Widget enfant, {String role = 'admin_eglise'}) {
  final etat = AppState.pourTests(
    api: FauxApiService(),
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
  testWidgets('centre accueil téléphone 390, saisie et QR', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 19, 10, 15))));
    await testeur.pumpAndSettle();
    expect(find.text('Centre Accueil culte'), findsOneWidget);
    await expectLater(
      find.byType(CentreAccueilScreen),
      matchesGoldenFile('goldens/centre_accueil_telephone_390.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('centre-nom')));
    await testeur.enterText(
      find.byKey(const ValueKey('centre-nom')),
      'Marie K.',
    );
    await _voir(testeur, find.byKey(const ValueKey('centre-ajouter')));
    await testeur.tap(find.byKey(const ValueKey('centre-ajouter')));
    await testeur.pumpAndSettle();
    expect(find.text('Demande ajoutée à la file.'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('centre-creer-qr')));
    await testeur.tap(find.byKey(const ValueKey('centre-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('centre-qr-tv')), findsOneWidget);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('centre accueil bureau 1440, responsable et après culte', (
    testeur,
  ) async {
    await _taille(testeur, const Size(1440, 900));
    await testeur.pumpWidget(_app(CentreAccueilScreen(bureau: true, heureFixe: DateTime(2026, 12, 19, 10, 15))));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(CentreAccueilScreen),
      matchesGoldenFile('goldens/centre_accueil_bureau_1440.png'),
    );
    await _voir(testeur, find.byKey(const ValueKey('centre-onglet-1')));
    await testeur.tap(find.byKey(const ValueKey('centre-onglet-1')));
    await testeur.pumpAndSettle();
    // Urgence discrète toujours en premier.
    final urgence = testeur.getTopLeft(find.text('Famille B.')).dy;
    final marie = testeur.getTopLeft(find.text('Marie K.')).dy;
    expect(urgence, lessThan(marie));
    await _voir(testeur, find.byKey(const ValueKey('centre-valider-ca-aicha')));
    await testeur.tap(find.byKey(const ValueKey('centre-valider-ca-aicha')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('centre-appeler-ca-aicha')), findsOne);
    await _voir(testeur, find.byKey(const ValueKey('centre-onglet-3')));
    await testeur.tap(find.byKey(const ValueKey('centre-onglet-3')));
    await testeur.pumpAndSettle();
    expect(find.text('Résumé du culte'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('centre-saluee-ca-jean')));
    await testeur.tap(find.byKey(const ValueKey('centre-saluee-ca-jean')));
    await testeur.pumpAndSettle();
    expect(testeur.takeException(), isNull);
  });

  testWidgets('centre accueil régie 1280, nom seulement', (testeur) async {
    await _taille(testeur, const Size(1280, 800));
    await testeur.pumpWidget(
      _app(CentreAccueilScreen(bureau: true, heureFixe: DateTime(2026, 12, 19, 10, 15)), role: 'regie_culte'),
    );
    await testeur.pumpAndSettle();
    await _voir(testeur, find.byKey(const ValueKey('centre-onglet-2')));
    await testeur.tap(find.byKey(const ValueKey('centre-onglet-2')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('centre-apercu-tv')), findsOneWidget);
    expect(find.byKey(const ValueKey('centre-nom-tv')), findsOneWidget);
    expect(find.text('Marie K.'), findsWidgets);
    // Régie, aucun téléphone, aucun motif privé.
    expect(find.textContaining('07 00'), findsNothing);
    expect(find.textContaining('Guérison reçue'), findsNothing);
    expect(find.textContaining('Jean P.'), findsWidgets);
    await expectLater(
      find.byType(CentreAccueilScreen),
      matchesGoldenFile('goldens/centre_accueil_regie_1280.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('centre accueil public QR téléphone', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(
      _app(const CentreAccueilPublicScreen(jeton: 'jeton-exemple')),
    );
    await testeur.pumpAndSettle();
    expect(find.textContaining('Temple Exemple'), findsOneWidget);
    await testeur.enterText(
      find.byKey(const ValueKey('centre-public-nom')),
      'Jean P.',
    );
    await _voir(
      testeur,
      find.byKey(const ValueKey('centre-public-envoyer')),
    );
    await testeur.tap(find.byKey(const ValueKey('centre-public-envoyer')));
    await testeur.pumpAndSettle();
    expect(find.textContaining('Demande reçue'), findsOneWidget);
    await expectLater(
      find.byType(CentreAccueilPublicScreen),
      matchesGoldenFile('goldens/centre_accueil_public_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });
}
