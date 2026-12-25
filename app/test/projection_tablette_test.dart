import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/projection_tablette.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/screens/television_intelligente_screen.dart';
import 'package:esystem_church/services/api_service.dart';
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

class _ApiProjectionControle extends FauxApiService {
  bool horsLigne = false;
  bool sessionExpiree = false;
  bool directEchoue = false;
  bool qrEchoue = false;
  bool revocationEchoue = false;
  int lectures = 0;
  int appairages = 0;
  final List<Map<String, dynamic>> creations = [];
  final List<String> statuts = [];
  bool direct = true;
  bool revoquee = false;
  List<DemandeProjectionTablette> demandesExtra = [];
  Map<String, Uint8List> contenus = {};

  @override
  Future<ProjectionTabletteData> getProjectionTablette() async {
    lectures++;
    if (horsLigne) {
      throw const ApiException('Hors ligne.', null, 'hors_ligne');
    }
    return ProjectionTabletteData(
      demandes: [
        ...demandesExtra,
        DemandeProjectionTablette(
          id: 'pt-annonce',
          type: 'image',
          titre: 'Annonce du dîner',
          nomFichier: 'annonce.png',
          taille: 1200,
          place: 'bas_ecran',
          statut: statuts.isEmpty ? 'en_attente' : statuts.last,
          envoyeurNom: 'Grâce A.',
          aContenu: true,
          creeLe: DateTime(2026, 12, 20, 10),
        ),
      ],
      sessions: [
        SessionProjectionTablette(
          id: 'pt-session',
          nom: 'Sarah M.',
          role: 'regie_culte',
          appareil: 'Tablette',
          revoquee: revoquee,
          expireLe:
              sessionExpiree ? DateTime(2026, 12, 20, 9) : DateTime(2099, 1, 1),
        ),
      ],
      directPasteur: direct,
      directAutorise: direct,
      role: 'admin_eglise',
    );
  }

  @override
  Future<AppairageProjection> appairerProjectionTablette(
    Map<String, dynamic> corps,
  ) async {
    appairages++;
    if (horsLigne) {
      throw const ApiException('Hors ligne.', null, 'hors_ligne');
    }
    return AppairageProjection(sessionId: 'pt-session', directAutorise: direct);
  }

  @override
  Future<AppairageProjection> creerSessionProjectionTablette() async {
    if (qrEchoue) throw const ApiException('QR impossible.', 500);
    return const AppairageProjection(
      sessionId: 'pt-session',
      code: '482913',
      jeton: 'jeton-exemple-projection',
    );
  }

  @override
  Future<void> reglagesProjectionTablette(bool directPasteur) async {
    if (directEchoue) throw const ApiException('Direct impossible.', 500);
    direct = directPasteur;
  }

  @override
  Future<void> revoquerSessionProjectionTablette(String id) async {
    if (revocationEchoue) {
      throw const ApiException('Révocation impossible.', 500);
    }
    revoquee = true;
  }

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTablette(
    Map<String, dynamic> corps,
  ) async {
    creations.add(Map<String, dynamic>.from(corps));
    if (horsLigne) {
      throw const ApiException('Hors ligne.', null, 'hors_ligne');
    }
    return DemandeProjectionTablette(
      id: 'pt-nouvelle',
      type: '${corps['type']}',
      titre: '${corps['titre']}',
      statut: corps['direct'] == true ? 'projetee' : 'en_attente',
      direct: corps['direct'] == true,
      aContenu: corps.containsKey('contenu_base64'),
    );
  }

  @override
  Future<DemandeProjectionTablette> creerDemandeProjectionTabletteBinaire(
    Map<String, dynamic> corps,
    Uint8List octets, {
    void Function(double progression)? surProgression,
  }) async {
    surProgression?.call(1);
    return creerDemandeProjectionTablette({
      ...corps,
      'taille': octets.length,
      'contenu_base64': 'binaire',
    });
  }

  @override
  Future<Uint8List> contenuBinaireDemandeProjectionTablette(String id) async =>
      contenus[id] ??
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      );

  @override
  Future<DemandeProjectionTablette> majDemandeProjectionTablette(
    String id,
    Map<String, dynamic> corps,
  ) async {
    statuts.add('${corps['statut']}');
    return DemandeProjectionTablette(
      id: id,
      type: 'image',
      titre: 'Annonce du dîner',
      statut: '${corps['statut']}',
      aContenu: true,
    );
  }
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
  final ancetre = find.ancestor(of: cible, matching: find.byType(Scrollable));
  await testeur.scrollUntilVisible(
    cible,
    300,
    scrollable:
        ancetre.evaluate().isEmpty
            ? find.byType(Scrollable).first
            : ancetre.first,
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
  test('inscription créateur, rôle admin complet', () {
    final resultat = AuthResult.fromJson({
      'token': 'jeton-test',
      'user': {'id': 'u1', 'full_name': 'Créateur', 'email': 'c@test.ci'},
      'church': {
        'id': 'e1',
        'code': 'ESC-0001',
        'name': 'Église indépendante',
        'status': 'active',
      },
      'eglises': [
        {
          'role': 'admin_eglise',
          'church': {
            'id': 'e1',
            'code': 'ESC-0001',
            'name': 'Église indépendante',
            'status': 'active',
          },
        },
      ],
    });
    expect(resultat.church.role, 'admin_eglise');
  });

  testWidgets('code six chiffres et QR toujours visibles, envoi auto', (
    testeur,
  ) async {
    await _taille(testeur, const Size(820, 1180));
    final api = _ApiProjectionControle();
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen(), api: api));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-scanner-qr')), findsOneWidget);
    expect(find.text('Code 6 chiffres'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('projection-code')));
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.pumpAndSettle();
    expect(api.appairages, 1);
    expect(
      find.byKey(const ValueKey('projection-choisir-media')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('projection-code')), findsOneWidget);
    expect(testeur.takeException(), isNull);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_chargerPolices);
  const canalStockage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  const canalTelevision = MethodChannel(
    'ci.esystemchurch.esystem_church/television_intelligente',
  );
  final stockageTest = <String, String>{};
  setUp(() {
    stockageTest.clear();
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalTelevision, null);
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
    expect(
      find.byKey(const ValueKey('projection-television-intelligente')),
      findsNothing,
    );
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
    await testeur.pump(const Duration(seconds: 3));
    await testeur.pumpAndSettle();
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
    expect(find.text('Réseau automatique'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Détails'), findsNothing);
    expect(
      find.byKey(const ValueKey('projection-envoyer-regie-details')),
      findsOneWidget,
    );
    expect(find.text('Wi-Fi'), findsNothing);
    expect(find.text('Internet secours'), findsWidgets);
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
    expect(find.text('Image'), findsOneWidget);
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
    expect(find.text('Activité'), findsNothing);
    expect(find.textContaining('Demande reçue'), findsNothing);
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
    expect(find.text('Réseau automatique'), findsOneWidget);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Envoyer'), findsOneWidget);
    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('Détails'), findsNothing);
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsNothing);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/projection_telephone_regie_tiroir_390.png'),
    );
    expect(find.text('Aide'), findsNothing);
    expect(find.textContaining('Local direct, sinon'), findsNothing);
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
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await testeur.pump();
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
          mediaInitialOctets: octets,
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

  testWidgets('réseau automatique, aperçu récents appairage visibles', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    final api = _ApiProjectionControle();
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen(), api: api));
    await testeur.pumpAndSettle();
    expect(find.text('Internet secours'), findsOneWidget);
    await testeur.tap(find.byKey(const ValueKey('projection-apercu')));
    await testeur.pumpAndSettle();
    expect(find.text('Choisir média'), findsWidgets);
    await testeur.tap(
      find.byKey(const ValueKey('projection-recent-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(
      find.text('Appairage requis avant reprise du média.'),
      findsOneWidget,
    );
    await testeur.tap(find.byKey(const ValueKey('projection-appairer')));
    await testeur.pumpAndSettle();
    expect(api.appairages, 0);
    expect(find.text('Code régie à 6 chiffres requis.'), findsOneWidget);
    await testeur.enterText(
      find.byKey(const ValueKey('projection-code')),
      '482913',
    );
    await testeur.pumpAndSettle();
    expect(api.appairages, 1);
    expect(find.text('Connectée'), findsOneWidget);
    await testeur.tap(
      find.byKey(const ValueKey('projection-recent-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Plein'), findsOneWidget);
    expect(find.byKey(const ValueKey('projection-direct')), findsOneWidget);
    await testeur.tap(find.byKey(const ValueKey('projection-place-bas_ecran')));
    await testeur.pumpAndSettle();
    expect(find.text('Place Bas'), findsWidgets);
    await testeur.tap(find.byKey(const ValueKey('projection-retirer')));
    await testeur.pumpAndSettle();
    expect(find.text('Média retiré'), findsWidgets);
    expect(find.text('Choisir un média'), findsOneWidget);
    final lectures = api.lectures;
    await testeur.tap(find.byKey(const ValueKey('projection-reseau-chip')));
    await testeur.pumpAndSettle();
    expect(api.lectures, greaterThan(lectures));
    expect(find.text('Internet secours joignable'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('hors ligne, file persistante reprise même client_uuid', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    final octets = await testeur.runAsync(
      () => File('assets/logo-e-system-pro.png').readAsBytes(),
    );
    final api = _ApiProjectionControle()..horsLigne = true;
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          sessionInitiale: 'pt-session',
          mediaInitialNom: 'Annonce culte.png',
          mediaInitialOctets: octets!,
          heureFixe: DateTime(2026, 12, 20, 12),
        ),
        api: api,
        role: 'accueil_culte',
      ),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Session gardée'), findsOneWidget);
    expect(find.textContaining('Hors ligne'), findsNothing);
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-envoyer-regie')),
    );
    await testeur.tap(find.byKey(const ValueKey('projection-envoyer-regie')));
    await testeur.pumpAndSettle();
    expect(api.creations, hasLength(1));
    final uuid = api.creations.single['client_uuid'];
    expect(uuid, isNotEmpty);
    expect(find.textContaining('En file'), findsWidgets);
    expect(
      stockageTest.keys.where((k) => k.startsWith('projection_file_')),
      hasLength(1),
    );
    expect(find.text('En file · voir'), findsOneWidget);
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await testeur.pump();
    await expectLater(
      find.byType(ProjectionTabletteScreen),
      matchesGoldenFile('goldens/projection_telephone_hors_ligne_390.png'),
    );
    api.horsLigne = false;
    await testeur.drag(find.byType(ListView).first, const Offset(0, 900));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    expect(find.text('File · 1'), findsWidgets);
    await testeur.tap(find.byKey(const ValueKey('projection-tester-regie')));
    await testeur.pumpAndSettle();
    expect(api.creations, hasLength(2));
    expect(api.creations.last['client_uuid'], uuid);
    expect(find.text('File · 1'), findsNothing);
    expect(
      stockageTest.keys.where((k) => k.startsWith('projection_file_')),
      isEmpty,
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('ajouter à la file, ordre retirer reprise automatique', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    final octets = await testeur.runAsync(
      () => File('assets/logo-e-system-pro.png').readAsBytes(),
    );
    stockageTest['projection_file_u-test_eglise-test'] = jsonEncode([
      {
        'client_uuid': 'proj-file-1',
        'session_id': 'pt-session',
        'type': 'photo',
        'titre': 'Premier média',
        'nom_fichier': 'premier.png',
        'mime': 'image/png',
        'place': 'plein_ecran',
        'direct': false,
        'contenu_base64': base64Encode([1, 2, 3]),
        'endpoint_local': '',
        'jeton_local': '',
        'local_recu': false,
        'cree_le': '2026-12-20T11:00:00',
      },
    ]);
    final api = _ApiProjectionControle()..horsLigne = true;
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          sessionInitiale: 'pt-session',
          mediaInitialNom: 'Deuxième média.png',
          mediaInitialOctets: octets!,
          heureFixe: DateTime(2026, 12, 20, 12),
        ),
        api: api,
        role: 'accueil_culte',
      ),
    );
    await testeur.pumpAndSettle();
    expect(find.text('File · 1'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('projection-ajouter-file')));
    await testeur.tap(find.byKey(const ValueKey('projection-ajouter-file')));
    await testeur.pumpAndSettle();
    expect(find.text('Ajouté à la file · position 2'), findsWidgets);
    expect(find.text('File · 2'), findsOneWidget);
    expect(find.text('Premier média'), findsOneWidget);
    expect(find.text('Image'), findsWidgets);
    final fileSauvee =
        jsonDecode(stockageTest['projection_file_u-test_eglise-test']!) as List;
    expect(fileSauvee, hasLength(2));
    final uuidDeuxieme = fileSauvee.last['client_uuid'] as String;
    await _voir(
      testeur,
      find.byKey(ValueKey('projection-file-monter-$uuidDeuxieme')),
    );
    await testeur.tap(
      find.byKey(ValueKey('projection-file-monter-$uuidDeuxieme')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('File · position 1'), findsWidgets);
    final fileReordonnee =
        jsonDecode(stockageTest['projection_file_u-test_eglise-test']!) as List;
    expect(fileReordonnee.first['client_uuid'], uuidDeuxieme);
    await testeur.tap(
      find.byKey(const ValueKey('projection-file-retirer-proj-file-1')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('File · 1'), findsOneWidget);
    expect(find.text('Premier média'), findsNothing);
    api.horsLigne = false;
    await testeur.tap(find.byKey(const ValueKey('projection-reseau-chip')));
    await testeur.pumpAndSettle();
    expect(api.creations.single['client_uuid'], uuidDeuxieme);
    expect(find.text('File · 1'), findsNothing);
    expect(
      stockageTest.containsKey('projection_file_u-test_eglise-test'),
      isFalse,
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('file restaurée stockage, session expirée effacée', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    stockageTest['projection_session_id'] = 'pt-session';
    stockageTest['projection_file_u-test_eglise-test'] = jsonEncode([
      {
        'client_uuid': 'proj-stable-test',
        'session_id': 'pt-session',
        'type': 'photo',
        'titre': 'Annonce restaurée',
        'nom_fichier': 'annonce.png',
        'mime': 'image/png',
        'place': 'plein_ecran',
        'direct': false,
        'contenu_base64': base64Encode([1, 2, 3]),
        'endpoint_local': '',
        'jeton_local': '',
        'local_recu': false,
        'cree_le': '2026-12-20T11:00:00',
      },
    ]);
    final api = _ApiProjectionControle()..sessionExpiree = true;
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(heureFixe: DateTime(2026, 12, 20, 12)),
        api: api,
        role: 'accueil_culte',
      ),
    );
    await testeur.pumpAndSettle();
    expect(find.text('À appairer'), findsOneWidget);
    expect(find.textContaining('Session expirée'), findsWidgets);
    expect(stockageTest.containsKey('projection_session_id'), isFalse);
    expect(api.creations.single['client_uuid'], 'proj-stable-test');
    expect(testeur.takeException(), isNull);
  });

  testWidgets('régie téléphone, plus tard reprendre refuser valider', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    final api = _ApiProjectionControle();
    await testeur.pumpWidget(
      _app(const ProjectionTabletteScreen(), api: api, role: 'regie_culte'),
    );
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    await _voir(testeur, find.textContaining('File ·'));
    await testeur.tap(find.textContaining('File ·'));
    await testeur.pumpAndSettle();
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-plus-tard-pt-annonce')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('projection-plus-tard-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(api.statuts.last, 'plus_tard');
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-plus-tard-pt-annonce')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('projection-plus-tard-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(api.statuts.last, 'en_attente');
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-refuser-pt-annonce')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('projection-refuser-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Refuser'), findsWidgets);
    await testeur.tap(
      find.byKey(const ValueKey('projection-confirmer-refus-pt-annonce')),
    );
    await testeur.pumpAndSettle();
    expect(api.statuts.last, 'refusee');
    expect(testeur.takeException(), isNull);
  });

  testWidgets('régie QR direct révocation erreurs visibles', (testeur) async {
    await _taille(testeur, const Size(390, 844));
    final api =
        _ApiProjectionControle()
          ..qrEchoue = true
          ..directEchoue = true
          ..revocationEchoue = true;
    await testeur.pumpWidget(
      _app(const ProjectionTabletteScreen(), api: api, role: 'regie_culte'),
    );
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('projection-details')));
    await testeur.pumpAndSettle();
    await _voir(testeur, find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.tap(find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.text('QR impossible.'), findsWidgets);
    api.qrEchoue = false;
    await testeur.tap(find.byKey(const ValueKey('projection-creer-qr')));
    await testeur.pumpAndSettle();
    expect(find.byKey(const ValueKey('projection-qr-regie')), findsOneWidget);
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-direct-pasteur')),
    );
    await testeur.tap(find.byKey(const ValueKey('projection-direct-pasteur')));
    await testeur.pumpAndSettle();
    expect(find.text('Direct impossible.'), findsWidgets);
    expect(api.direct, isTrue);
    await _voir(testeur, find.textContaining('File ·'));
    await testeur.tap(find.textContaining('File ·'));
    await testeur.pumpAndSettle();
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-revoquer-pt-session')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('projection-revoquer-pt-session')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Révocation impossible.'), findsWidgets);
    api.revocationEchoue = false;
    await testeur.tap(
      find.byKey(const ValueKey('projection-revoquer-pt-session')),
    );
    await testeur.pumpAndSettle();
    expect(api.revoquee, isTrue);
    await _voir(testeur, find.text('Fermée'));
    expect(find.text('Fermée'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('fidèle et trésorier, projection verrouillée détails actifs', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    for (final role in const ['fidele', 'tresorier']) {
      await testeur.pumpWidget(
        _app(
          ProjectionTabletteScreen(key: ValueKey('projection-$role')),
          api: _ApiProjectionControle(),
          role: role,
        ),
      );
      await testeur.pumpAndSettle();
      expect(find.text('Projection réservée'), findsOneWidget);
      expect(find.byKey(const ValueKey('projection-apercu')), findsNothing);
      await testeur.tap(
        find.byKey(const ValueKey('projection-voir-permissions')),
      );
      await testeur.pumpAndSettle();
      expect(find.text('Réseau automatique'), findsOneWidget);
      expect(find.text('Permissions'), findsOneWidget);
      await testeur.tap(find.byTooltip('Fermer'));
      await testeur.pumpAndSettle();
    }
    expect(testeur.takeException(), isNull);
  });

  testWidgets('cultes téléphone 390, quatre onglets sans projection', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(const CultesScreen(), api: _ApiCultes()));
    await testeur.pumpAndSettle();
    expect(find.text('Culte'), findsWidgets);
    for (final onglet in const ['Présences', 'Visiteurs']) {
      expect(find.text(onglet), findsOneWidget);
    }
    expect(find.text('Projection tablette'), findsNothing);
    await expectLater(
      find.byType(CultesScreen),
      matchesGoldenFile('goldens/cultes_quatre_onglets_390.png'),
    );
    expect(testeur.takeException(), isNull);
  });

  testWidgets('entrée unique télévision intelligente et retour HDMI', (
    testeur,
  ) async {
    await _taille(testeur, const Size(390, 844));
    await testeur.pumpWidget(_app(const ProjectionTabletteScreen()));
    await testeur.pumpAndSettle();
    expect(find.text('Télévision intelligente'), findsOneWidget);
    await _voir(
      testeur,
      find.byKey(const ValueKey('projection-television-intelligente')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('projection-television-intelligente')),
    );
    await testeur.pump();
    await testeur.pump(const Duration(milliseconds: 600));
    expect(find.byType(TelevisionIntelligenteScreen), findsOneWidget);
    expect(find.text('Même Wi-Fi requis'), findsOneWidget);
    // Recherche automatique en cours, indicateur animé sans fin en test.
    await testeur.ensureVisible(
      find.byKey(const ValueKey('television-hdmi')),
    );
    await testeur.pump(const Duration(milliseconds: 600));
    await testeur.tap(find.byKey(const ValueKey('television-hdmi')));
    await testeur.pump();
    await testeur.pump(const Duration(milliseconds: 600));
    expect(find.byType(ProjectionTabletteScreen), findsOneWidget);
    expect(find.text('Régie HDMI active'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });
  testWidgets('bureau arrière-plan, nouvelle demande aperçu automatique', (
    testeur,
  ) async {
    await _taille(testeur, const Size(1440, 900));
    final api = _ApiProjectionControle();
    final automatiques = <MediaProjectionTablette>[];
    final directs = <MediaProjectionTablette>[];
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          bureau: true,
          onMediaAutomatique: automatiques.add,
          onProjeter: directs.add,
        ),
        api: api,
        role: 'regie_culte',
      ),
    );
    await testeur.pumpAndSettle();
    expect(automatiques, isEmpty);
    api.demandesExtra = [
      DemandeProjectionTablette(
        id: 'pt-nouvelle-auto',
        type: 'image',
        titre: 'Nouvelle annonce',
        nomFichier: 'nouvelle.png',
        statut: 'en_attente',
        aContenu: true,
        creeLe: DateTime.now(),
        clientUuid: 'client-auto-1',
        cheminLocal: '/tmp/nouvelle.png',
      ),
    ];
    await testeur.pump(const Duration(milliseconds: 900));
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await testeur.pump();
    expect(automatiques.single.titre, 'Nouvelle annonce');
    expect(automatiques.single.statut, 'en_attente');
    expect(automatiques.single.direct, isFalse);
    expect(directs, isEmpty);
    expect(
      find.byKey(const ValueKey('projection-reception-etat')),
      findsOneWidget,
    );
    expect(find.textContaining('aperçu prêt'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });

  testWidgets('bureau arrière-plan, direct pasteur télévision automatique', (
    testeur,
  ) async {
    await _taille(testeur, const Size(1440, 900));
    final api = _ApiProjectionControle();
    final directs = <MediaProjectionTablette>[];
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(bureau: true, onProjeter: directs.add),
        api: api,
      ),
    );
    await testeur.pumpAndSettle();
    api.demandesExtra = [
      DemandeProjectionTablette(
        id: 'pt-direct-auto',
        type: 'video',
        titre: 'Vidéo directe',
        nomFichier: 'directe.mp4',
        statut: 'validee',
        direct: true,
        aContenu: true,
        creeLe: DateTime.now(),
        clientUuid: 'client-direct-1',
        cheminLocal: '/tmp/directe.mp4',
      ),
    ];
    await testeur.pump(const Duration(milliseconds: 900));
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await testeur.pump();
    expect(directs.single.titre, 'Vidéo directe');
    expect(directs.single.type, 'video');
    expect(directs.single.direct, isTrue);
    expect(api.statuts, contains('projetee'));
    expect(testeur.takeException(), isNull);
  });

  testWidgets('bureau types image vidéo présentation aperçu automatique', (
    testeur,
  ) async {
    await _taille(testeur, const Size(1440, 900));
    final api = _ApiProjectionControle();
    final archive =
        Archive()..addFile(
          ArchiveFile.string(
            'ppt/slides/slide1.xml',
            '<p><a:t>Bienvenue</a:t><a:t>Shalom</a:t></p>',
          ),
        );
    final fichierPres = File('/tmp/accueil-auto.pptx')
      ..writeAsBytesSync(ZipEncoder().encode(archive)!);
    addTearDown(() => fichierPres.deleteSync());
    final automatiques = <MediaProjectionTablette>[];
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          bureau: true,
          onMediaAutomatique: automatiques.add,
          onProjeter: (_) {},
        ),
        api: api,
        role: 'responsable_culte',
      ),
    );
    await testeur.pumpAndSettle();
    api.demandesExtra = [
      DemandeProjectionTablette(
        id: 'pt-pres-auto',
        type: 'presentation',
        titre: 'Présentation accueil',
        nomFichier: 'accueil.pptx',
        statut: 'en_attente',
        aContenu: true,
        creeLe: DateTime.now(),
        cheminLocal: fichierPres.path,
      ),
      DemandeProjectionTablette(
        id: 'pt-video-auto',
        type: 'video',
        titre: 'Vidéo accueil',
        nomFichier: 'accueil.mp4',
        statut: 'en_attente',
        aContenu: true,
        creeLe: DateTime.now(),
        cheminLocal: '/tmp/accueil.mp4',
      ),
    ];
    await testeur.pump(const Duration(milliseconds: 900));
    await testeur.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await testeur.pump();
    expect(
      automatiques.map((m) => m.type),
      containsAll(['presentation', 'video']),
    );
    expect(
      automatiques.firstWhere((m) => m.type == 'presentation').texte,
      contains('Bienvenue'),
    );
    expect(testeur.takeException(), isNull);
  });
  testWidgets('capture bureau réception automatique 1440', (testeur) async {
    await _taille(testeur, const Size(1440, 900));
    final api = _ApiProjectionControle();
    await testeur.pumpWidget(
      _app(
        ProjectionTabletteScreen(
          bureau: true,
          onMediaAutomatique: (_) {},
          onProjeter: (_) {},
        ),
        api: api,
        role: 'regie_culte',
      ),
    );
    await testeur.pumpAndSettle();
    api.demandesExtra = [
      DemandeProjectionTablette(
        id: 'pt-capture-auto',
        type: 'image',
        titre: 'Annonce reçue automatiquement',
        nomFichier: 'annonce.png',
        statut: 'en_attente',
        aContenu: true,
        creeLe: DateTime.now(),
        cheminLocal: '/tmp/annonce.png',
      ),
    ];
    await testeur.pump(const Duration(milliseconds: 900));
    await testeur.pump();
    expect(find.textContaining('aperçu prêt'), findsWidgets);
    expect(testeur.takeException(), isNull);
  });
}
