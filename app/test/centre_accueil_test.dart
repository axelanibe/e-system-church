import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/centre_accueil.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/centre_accueil_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

Widget _app(
  Widget enfant, {
  String role = 'admin_eglise',
  FauxApiService? api,
}) {
  final etat = AppState.pourTests(
    api: api ?? FauxApiService(),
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
    await testeur.pumpWidget(
      _app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 19, 10, 15))),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Centre Accueil'), findsOneWidget);
    await expectLater(
      find.byType(CentreAccueilScreen),
      matchesGoldenFile('goldens/centre_accueil_telephone_390.png'),
    );
    await _voir(
      testeur,
      find.byKey(const ValueKey('centre-nouvelle-demande')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('centre-nouvelle-demande')),
    );
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('centre-nom')), findsOneWidget);
    await testeur.enterText(
      find.byKey(const ValueKey('centre-nom')),
      'Marie K.',
    );
    await _voir(testeur, find.byKey(const ValueKey('centre-ajouter')));
    await testeur.tap(find.byKey(const ValueKey('centre-ajouter')));
    await testeur.pumpAndSettle();
    expect(find.text('Ajoutée à la file'), findsOneWidget);
    expect(find.text('Marie K.'), findsWidgets);
    await _voir(testeur, find.byKey(const ValueKey('centre-onglet-0')));
    await testeur.tap(find.byKey(const ValueKey('centre-onglet-0')));
    await testeur.pumpAndSettle();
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
    await testeur.pumpWidget(
      _app(
        CentreAccueilScreen(
          bureau: true,
          heureFixe: DateTime(2026, 12, 19, 10, 15),
        ),
      ),
    );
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
    expect(find.text('Résumé'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('centre-saluee-ca-jean')));
    await testeur.tap(find.byKey(const ValueKey('centre-saluee-ca-jean')));
    await testeur.pumpAndSettle();
    expect(testeur.takeException(), isNull);
  });

  testWidgets('centre accueil régie 1280, nom seulement', (testeur) async {
    await _taille(testeur, const Size(1280, 800));
    await testeur.pumpWidget(
      _app(
        CentreAccueilScreen(
          bureau: true,
          heureFixe: DateTime(2026, 12, 19, 10, 15),
        ),
        role: 'regie_culte',
      ),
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
    await _voir(testeur, find.byKey(const ValueKey('centre-public-envoyer')));
    await testeur.tap(find.byKey(const ValueKey('centre-public-envoyer')));
    await testeur.pumpAndSettle();
    expect(find.textContaining('Demande reçue'), findsOneWidget);
    await expectLater(
      find.byType(CentreAccueilPublicScreen),
      matchesGoldenFile('goldens/centre_accueil_public_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });
  _testsBoutons();
}

class _FauxHorsLigne extends FauxApiService {
  @override
  Future<DemandeCentreAccueil> creerDemandeCentreAccueil(
    Map<String, dynamic> corps,
  ) async =>
      throw const ApiException('Hors ligne.', null, 'hors_ligne');
}

class _FauxErreur extends FauxApiService {
  @override
  Future<DemandeCentreAccueil> majDemandeCentreAccueil(
    String id,
    Map<String, dynamic> corps,
  ) async => throw const ApiException('Refus test visible.', 403);
}

Future<void> _montrer(WidgetTester t, Finder cible) async {
  for (var i = 0; i < 12 && cible.evaluate().isEmpty; i++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, 700));
    await t.pumpAndSettle();
  }
  for (var i = 0; i < 12 && cible.evaluate().isEmpty; i++) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await t.pumpAndSettle();
  }
  await t.ensureVisible(cible);
  await t.pumpAndSettle();
}

Future<void> _ouvrirTiroir(WidgetTester t) async {
  await _tap(t, find.byKey(const ValueKey('centre-nouvelle-demande')));
  expect(find.byKey(const ValueKey('centre-ajouter')), findsOneWidget);
}

Future<void> _tap(WidgetTester t, Finder cible) async {
  await _montrer(t, cible);
  await t.tap(cible);
  await t.pumpAndSettle();
}

void _testsBoutons() {
  testWidgets('super_admin file vivante, ajouter et valider', (t) async {
    await _taille(t, const Size(390, 844));
    final api = FauxApiService()..roleCentreAccueil = 'super_admin';
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        role: 'super_admin',
        api: api,
      ),
    );
    await t.pumpAndSettle();
    await _ouvrirTiroir(t);
    await t.enterText(find.byKey(const ValueKey('centre-nom')), 'Nadia T.');
    await _tap(t, find.byKey(const ValueKey('centre-ajouter')));
    expect(find.text('Ajoutée à la file'), findsOneWidget);
    expect(api.creationsCentreAccueil, 1);
    await _tap(t, find.byKey(const ValueKey('centre-onglet-1')));
    await _tap(t, find.byKey(const ValueKey('centre-valider-ca-aicha')));
    expect(find.text('Demande validée.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('nom court, erreur visible, aucun silence', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15))),
    );
    await t.pumpAndSettle();
    await _ouvrirTiroir(t);
    await _tap(t, find.byKey(const ValueKey('centre-ajouter')));
    expect(find.text('Nom requis'), findsWidgets);
    expect(find.byKey(const ValueKey('centre-ajouter')), findsOneWidget);
  });

  testWidgets('chaque choix, étape, onglet répond', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15))),
    );
    await t.pumpAndSettle();
    await _ouvrirTiroir(t);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/centre_accueil_tiroir_390.png'),
    );
    for (final type in [
      'nouvelle_personne',
      'priere',
      'assistance',
      'urgence_discrete',
      'temoignage',
    ]) {
      await _tap(t, find.byKey(ValueKey('centre-choix-$type')));
    }
    for (final source in ['qr_television', 'accueil', 'main_levee']) {
      await _tap(t, find.byKey(ValueKey('centre-choix-$source')));
    }
    await _tap(t, find.byKey(const ValueKey('centre-afficher-nom')));
    await _tap(t, find.byKey(const ValueKey('centre-partager-contact')));
    expect(find.byKey(const ValueKey('centre-telephone')), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    for (final onglet in [1, 2, 3, 0]) {
      await _tap(t, find.byKey(ValueKey('centre-onglet-$onglet')));
    }
    expect(find.text('Nouvelle demande'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('responsable, chaque action répond', (t) async {
    await _taille(t, const Size(1440, 900));
    final api = FauxApiService();
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(
          bureau: true,
          heureFixe: DateTime(2026, 12, 20, 10, 15),
        ),
        api: api,
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-onglet-1')));
    await _tap(t, find.byKey(const ValueKey('centre-valider-ca-aicha')));
    expect(find.text('Demande validée.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-monter-ca-aicha')));
    expect(find.text('Ordre de passage mis à jour.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-appeler-ca-aicha')));
    expect(find.text('Personne appelée.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-terminer-ca-aicha')));
    expect(find.text('Passage terminé.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-masquer-ca-marie')));
    expect(find.text('Nom masqué à la télévision.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-reporter-ca-paul')));
    expect(find.text('Demande reportée.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-ecarter-ca-sarah')));
    await t.tap(find.byKey(const ValueKey('centre-ecarter-annuler')));
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-ecarter-ca-sarah')));
    await t.tap(find.byKey(const ValueKey('centre-ecarter-confirmer')));
    await t.pumpAndSettle();
    expect(find.text('Demande écartée.'), findsOneWidget);
    expect(api.majCentreAccueil, greaterThanOrEqualTo(6));
    expect(t.takeException(), isNull);
  });

  testWidgets('régie, masquer envoyer terminer répondent', (t) async {
    await _taille(t, const Size(1280, 800));
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(
          bureau: true,
          heureFixe: DateTime(2026, 12, 20, 10, 15),
        ),
        role: 'regie_culte',
        api: FauxApiService()..roleCentreAccueil = 'regie_culte',
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-regie-masquer')));
    expect(find.text('Nom masqué à la télévision.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-envoyer-regie')));
    expect(find.text('Nom déjà à la régie.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-regie-terminer')));
    expect(find.text('Passage terminé.'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-envoyer-regie')));
    expect(find.text('Nom envoyé à la régie.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('après culte, chaque suivi répond', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15))),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-onglet-3')));
    for (final cle in [
      'centre-saluee-ca-jean',
      'centre-message-ca-jean',
      'centre-appel-ca-jean',
    ]) {
      await _tap(t, find.byKey(ValueKey(cle)));
      expect(find.text('Suivi mis à jour.'), findsOneWidget);
    }
  });

  testWidgets('erreur action visible, double appui bloqué', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        api: _FauxErreur(),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-onglet-1')));
    await _tap(t, find.byKey(const ValueKey('centre-valider-ca-aicha')));
    expect(find.text('Refus test visible.'), findsOneWidget);

    final api = FauxApiService();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        api: api,
      ),
    );
    await t.pumpAndSettle();
    await _ouvrirTiroir(t);
    await t.enterText(find.byKey(const ValueKey('centre-nom')), 'Double D.');
    await _montrer(t, find.byKey(const ValueKey('centre-ajouter')));
    await t.tap(find.byKey(const ValueKey('centre-ajouter')));
    await t.tap(find.byKey(const ValueKey('centre-ajouter')));
    await t.pumpAndSettle();
    expect(api.creationsCentreAccueil, 1);
  });

  testWidgets('accueil lecture seule expliquée, fidèle bloqué expliqué', (
    t,
  ) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        role: 'accueil_culte',
        api: FauxApiService()..roleCentreAccueil = 'accueil_culte',
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-onglet-1')));
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    final bouton = t.widget<FilledButton>(
      find.byKey(const ValueKey('centre-valider-ca-aicha')),
    );
    expect(bouton.onPressed, isNull);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        role: 'membre',
        api: FauxApiService()..roleCentreAccueil = 'membre',
      ),
    );
    await t.pumpAndSettle();
    await _montrer(
      t,
      find.byKey(const ValueKey('centre-nouvelle-demande')),
    );
    expect(
      find.text('Accueil ou responsable seulement'),
      findsOneWidget,
    );
    final boutonNouvelle = t.widget<FilledButton>(
      find.byKey(const ValueKey('centre-nouvelle-demande')),
    );
    expect(boutonNouvelle.onPressed, isNull);
  });

  testWidgets('QR créer puis renouveler répond', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15))),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-creer-qr')));
    expect(find.text('QR du culte prêt.'), findsOneWidget);
    expect(find.text('Nouveau QR'), findsOneWidget);
    await _tap(t, find.byKey(const ValueKey('centre-creer-qr')));
    expect(find.text('QR du culte prêt.'), findsOneWidget);
  });

  testWidgets('public, chaque bouton répond, nom court visible', (t) async {
    await _taille(t, const Size(390, 844));
    await t.pumpWidget(
      _app(const CentreAccueilPublicScreen(jeton: 'jeton-exemple')),
    );
    await t.pumpAndSettle();
    await _tap(t, find.byKey(const ValueKey('centre-public-envoyer')));
    expect(find.text('Écrivez votre nom.'), findsWidgets);
    for (final type in [
      'nouvelle_personne',
      'priere',
      'assistance',
      'urgence_discrete',
      'temoignage',
    ]) {
      await _tap(t, find.byKey(ValueKey('centre-public-choix-$type')));
    }
    await _tap(t, find.byKey(const ValueKey('centre-public-afficher-nom')));
    await _tap(t, find.byKey(const ValueKey('centre-public-partager-contact')));
    await _montrer(t, find.byKey(const ValueKey('centre-public-nom')));
    await t.enterText(
      find.byKey(const ValueKey('centre-public-nom')),
      'Jean P.',
    );
    await _tap(t, find.byKey(const ValueKey('centre-public-envoyer')));
    expect(find.textContaining('Demande reçue'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('hors ligne, entrée locale visible en attente', (t) async {
    await _taille(t, const Size(390, 844));
    final valeurs = <String, String>{};
    const canal = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async {
          final args = appel.arguments as Map?;
          final cle = args?['key'] as String?;
          switch (appel.method) {
            case 'read':
              return valeurs[cle];
            case 'write':
              valeurs[cle!] = args!['value'] as String;
              return null;
            case 'readAll':
              return Map<String, String>.from(valeurs);
            case 'containsKey':
              return valeurs.containsKey(cle);
            default:
              return null;
          }
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding
          .instance
          .defaultBinaryMessenger
          .setMockMethodCallHandler(canal, null),
    );
    await t.pumpWidget(
      _app(
        CentreAccueilScreen(heureFixe: DateTime(2026, 12, 20, 10, 15)),
        api: _FauxHorsLigne(),
      ),
    );
    await t.pumpAndSettle();
    await _ouvrirTiroir(t);
    await t.enterText(find.byKey(const ValueKey('centre-nom')), 'Hors L.');
    await _tap(t, find.byKey(const ValueKey('centre-ajouter')));
    expect(find.text('Hors ligne · en file'), findsOneWidget);
    expect(find.text('Hors L.'), findsOneWidget);
    expect(valeurs.values.join(), contains('centre_accueil.creer'));
    expect(t.takeException(), isNull);
  });
}
