import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/projection_tablette.dart';
import 'package:esystem_church/screens/television_intelligente_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/television_intelligente.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiTelevision extends FauxApiService {
  final List<Map<String, dynamic>> journaux = [];
  bool revoquee = false;
  bool sessionActive = false;
  bool journalEchoue = false;
  bool sessionExpiree = false;
  bool lectureSessionsEchoue = false;

  @override
  Future<ProjectionTabletteData> getProjectionTablette() async {
    if (lectureSessionsEchoue) {
      throw const ApiException('Serveur indisponible.', 500);
    }
    return ProjectionTabletteData(
      sessions: [
        SessionProjectionTablette(
          id: 'session-tv',
          nom: 'Sarah M.',
          role: 'regie_culte',
          revoquee: revoquee,
          expireLe:
              sessionExpiree ? DateTime(2020, 1, 1) : DateTime(2099, 1, 1),
        ),
      ],
      role: 'admin_eglise',
    );
  }

  @override
  Future<AppairageProjection> creerSessionProjectionTablette() async =>
      const AppairageProjection(
        sessionId: 'session-tv',
        code: '123456',
        jeton: 'jeton-responsable-test',
      );

  @override
  Future<AppairageProjection> appairerProjectionTablette(
    Map<String, dynamic> corps,
  ) async {
    if (corps['code'] != '123456' &&
        corps['jeton'] != 'jeton-responsable-test') {
      throw const ApiException('Code expiré ou déjà utilisé.', 404);
    }
    sessionActive = true;
    return const AppairageProjection(sessionId: 'session-tv');
  }

  @override
  Future<void> journalTelevisionIntelligente(Map<String, dynamic> corps) async {
    if (journalEchoue) throw const ApiException('Journal impossible.', 500);
    journaux.add(Map<String, dynamic>.from(corps));
  }

  @override
  Future<void> revoquerSessionProjectionTablette(String id) async {
    revoquee = true;
    sessionActive = false;
  }
}

class _ServiceTelevision implements ServiceTelevisionIntelligente {
  bool disponible = true;
  bool trouve = true;
  bool connectee = false;
  bool lecture = false;
  int volumeActuel = 40;
  String? erreurRecherche;
  String? erreurConnexion;
  String? erreurEnvoi;
  String? erreurLecture;
  String? erreurVolume;
  String? erreurDeconnexion;
  String? erreurRevocation;
  Completer<void>? attenteRecherche;
  Completer<void>? attenteConnexion;
  bool modeRoku = false;
  final List<String> actions = [];
  final List<ContenuTelevision> contenus = [];

  @override
  Future<EtatTelevisionIntelligente> etat() async => EtatTelevisionIntelligente(
    disponible: disponible,
    raison: disponible ? '' : 'Contrôle direct disponible sur Android.',
    connectee: connectee,
    televisionId: connectee ? 'tv-1' : '',
    televisionNom: connectee ? 'TV Salle principale' : '',
    lecture: lecture,
    volume: volumeActuel,
    protocole: modeRoku ? 'TCL Roku' : 'Chromecast',
    capacites:
        modeRoku
            ? const {
              'dial',
              'dlna_lecture',
              'envoi_video',
              'envoi_audio',
              'pause',
              'airplay',
            }
            : capacitesTelevisionCast,
    limite:
        modeRoku
            ? 'Media Assistant vidéo audio. Image via Roku Media Player.'
            : '',
  );

  @override
  Future<List<TelevisionDecouverte>> rechercher() async {
    actions.add('rechercher');
    if (attenteRecherche != null) await attenteRecherche!.future;
    if (erreurRecherche != null) throw StateError(erreurRecherche!);
    if (!trouve) return const [];
    if (modeRoku) {
      return [
        TelevisionDecouverte(
          id: 'roku:test',
          nom: 'TCL Roku TV',
          description: 'TCL · 55S450G · Roku OS 14.1',
          protocole: 'TCL Roku',
          connectee: connectee,
          volume: volumeActuel,
          fabricant: 'TCL',
          modele: '55S450G',
          capacites: const {
            'dial',
            'dlna_lecture',
            'envoi_video',
            'envoi_audio',
            'pause',
            'airplay',
          },
          limite: 'Media Assistant vidéo audio. Image via Roku Media Player.',
        ),
        const TelevisionDecouverte(
          id: 'dlna:test',
          nom: 'Samsung Salle',
          description: 'Samsung',
          protocole: 'DLNA',
          fabricant: 'Samsung',
          capacites: {
            'dlna_direct',
            'envoi_image',
            'envoi_video',
            'envoi_audio',
            'pause',
            'volume',
            'ecran_noir',
          },
        ),
      ];
    }
    return [
      TelevisionDecouverte(
        id: 'tv-1',
        nom: 'TV Salle principale',
        description: 'Android TV',
        connectee: connectee,
        volume: volumeActuel,
      ),
    ];
  }

  @override
  Future<EtatTelevisionIntelligente> connecter(String televisionId) async {
    actions.add('connecter:$televisionId');
    if (attenteConnexion != null) await attenteConnexion!.future;
    if (erreurConnexion != null) throw StateError(erreurConnexion!);
    connectee = true;
    return EtatTelevisionIntelligente(
      disponible: true,
      connectee: true,
      televisionId: televisionId,
      televisionNom: modeRoku ? 'TCL Roku TV' : 'TV Salle principale',
      lecture: lecture,
      volume: volumeActuel,
      protocole: modeRoku ? 'TCL Roku' : 'Chromecast',
      capacites:
          modeRoku
              ? const {
                'dial',
                'dlna_lecture',
                'envoi_video',
                'envoi_audio',
                'pause',
                'airplay',
              }
              : capacitesTelevisionCast,
      limite:
          modeRoku
              ? 'Media Assistant vidéo audio. Image via Roku Media Player.'
              : '',
    );
  }

  @override
  Future<void> envoyer(ContenuTelevision contenu) async {
    actions.add('envoyer:${contenu.type}:${contenu.mime}');
    if (erreurEnvoi != null) throw StateError(erreurEnvoi!);
    contenus.add(contenu);
    lecture =
        contenu.mime.startsWith('video/') || contenu.mime.startsWith('audio/');
  }

  @override
  Future<void> pauseLecture(bool pause) async {
    actions.add(pause ? 'pause' : 'lecture');
    if (erreurLecture != null) throw StateError(erreurLecture!);
    lecture = !pause;
  }

  @override
  Future<void> volume(int valeur) async {
    actions.add('volume:$valeur');
    if (erreurVolume != null) throw StateError(erreurVolume!);
    volumeActuel = valeur;
  }

  @override
  Future<void> deconnecter() async {
    actions.add('deconnecter');
    if (erreurDeconnexion != null) throw StateError(erreurDeconnexion!);
    connectee = false;
    lecture = false;
  }

  @override
  Future<void> revoquer() async {
    actions.add('revoquer');
    if (erreurRevocation != null) throw StateError(erreurRevocation!);
    connectee = false;
    lecture = false;
  }

  @override
  Future<void> ouvrirAirPlay() async {
    actions.add('airplay');
  }
}

Widget _app(
  _ServiceTelevision service,
  _ApiTelevision api, {
  String role = 'admin_eglise',
  Future<MediaTelevisionChoisi?> Function()? choisirMedia,
  Future<String?> Function()? scannerQr,
  bool route = false,
}) {
  final etat = AppState.pourTests(
    api: api,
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
      home:
          route
              ? Builder(
                builder:
                    (context) => Scaffold(
                      body: Center(
                        child: FilledButton(
                          key: const ValueKey('ouvrir-television'),
                          onPressed:
                              () => Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder:
                                      (_) => TelevisionIntelligenteScreen(
                                        service: service,
                                        choisirMediaTest:
                                            choisirMedia ??
                                            () async => MediaTelevisionChoisi(
                                              nom: 'annonce.mp4',
                                              mime: 'video/mp4',
                                              octets: Uint8List.fromList([
                                                0,
                                                1,
                                                2,
                                                3,
                                              ]),
                                            ),
                                        scannerQrTest: scannerQr,
                                      ),
                                ),
                              ),
                          child: const Text('Ouvrir télévision'),
                        ),
                      ),
                    ),
              )
              : TelevisionIntelligenteScreen(
                service: service,
                choisirMediaTest:
                    choisirMedia ??
                    () async => MediaTelevisionChoisi(
                      nom: 'annonce.mp4',
                      mime: 'video/mp4',
                      octets: Uint8List.fromList([0, 1, 2, 3]),
                    ),
                scannerQrTest: scannerQr,
              ),
    ),
  );
}

Future<void> _taille(WidgetTester testeur) async {
  testeur.view.physicalSize = const Size(390, 844);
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

Future<void> _toucher(WidgetTester testeur, Finder cible) async {
  await _voir(testeur, cible);
  await testeur.tap(cible);
  await testeur.pumpAndSettle();
}

Future<void> _toucherAsync(WidgetTester testeur, Finder cible) async {
  await _voir(testeur, cible);
  await testeur.runAsync(() async {
    await testeur.tap(cible);
    await Future<void>.delayed(const Duration(seconds: 2));
  });
  await testeur.pumpAndSettle();
}

Future<void> _chargerPolices() async {
  final chargeur = FontLoader('Inter');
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

Future<void> _saisirReference(WidgetTester testeur, String reference) async {
  await _voir(testeur, find.byKey(const ValueKey('television-reference')));
  await testeur.enterText(
    find.byKey(const ValueKey('television-reference')),
    reference,
  );
  await testeur.pump(const Duration(milliseconds: 400));
  await testeur.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await testeur.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_chargerPolices);
  const canalStockage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final stockage = <String, String>{};
  setUp(() {
    stockage.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canalStockage, (appel) async {
          final arguments = Map<String, dynamic>.from(
            appel.arguments as Map? ?? const {},
          );
          final cle = arguments['key']?.toString() ?? '';
          return switch (appel.method) {
            'read' => stockage[cle],
            'write' => stockage[cle] = arguments['value'].toString(),
            'delete' => stockage.remove(cle),
            _ => null,
          };
        });
  });

  testWidgets('chaque bouton télévision répond', (testeur) async {
    await _taille(testeur);
    final service = _ServiceTelevision()..trouve = false;
    final api = _ApiTelevision();
    await testeur.pumpWidget(_app(service, api));
    await testeur.pumpAndSettle();

    expect(find.text('Contrôler la télévision'), findsOneWidget);
    expect(
      testeur
          .widget<FilledButton>(
            find.byKey(const ValueKey('television-appairer')),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Choisissez d’abord une télévision.'), findsOneWidget);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    expect(find.text('Aucune télévision trouvée'), findsOneWidget);

    service.trouve = true;
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    expect(find.text('TV Salle principale'), findsOneWidget);
    await _toucher(testeur, find.byKey(const ValueKey('television-tv-1')));
    await testeur.drag(find.byType(ListView), const Offset(0, 800));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_intelligente_recherche_390.png'),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    await testeur.drag(find.byType(ListView), const Offset(0, 800));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_intelligente_appairage_390.png'),
    );

    expect(find.text('DLNA indisponible'), findsOneWidget);
    expect(find.text('AirPlay à vérifier'), findsOneWidget);
    expect(
      testeur
          .widget<ActionChip>(
            find.byKey(const ValueKey('television-protocole-dlna')),
          )
          .onPressed,
      isNull,
    );
    expect(
      testeur
          .widget<ActionChip>(
            find.byKey(const ValueKey('television-protocole-airplay')),
          )
          .onPressed,
      isNotNull,
    );
    expect(find.textContaining('Capacités selon télévision'), findsOneWidget);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-protocole-android-tv')),
    );
    expect(find.text('Android TV via Chromecast intégré.'), findsWidgets);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-retour-liste')),
    );
    expect(find.text('Liste des télévisions.'), findsWidgets);
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-protocole-chromecast')),
    );
    await testeur.drag(find.byType(ListView), const Offset(0, 600));
    await testeur.pumpAndSettle();
    expect(find.text('Chromecast choisi.'), findsWidgets);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-refuser-appairage')),
    );
    expect(find.textContaining('Appairage refusé'), findsWidgets);
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));

    await testeur.enterText(
      find.byKey(const ValueKey('television-code')),
      '000000',
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-valider-code')),
    );
    expect(find.text('Code expiré ou déjà utilisé.'), findsWidgets);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    expect(
      find.textContaining('Connecté · TV Salle principale'),
      findsOneWidget,
    );
    expect(
      testeur
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('television-lecture')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Pause désactivée'), findsOneWidget);
    expect(service.actions, contains('connecter:tv-1'));
    expect(api.journaux.map((j) => j['action']), contains('connexion'));
    await testeur.drag(find.byType(ListView), const Offset(0, 800));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_intelligente_controle_390.png'),
    );

    await _saisirReference(testeur, 'Jean 1:1');
    expect(find.byKey(const ValueKey('television-verset')), findsNothing);
    expect(
      find.textContaining('Au commencement était la Parole'),
      findsWidgets,
    );
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(service.contenus.last.type, 'verset');
    expect(service.contenus.last.mime, 'image/png');

    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-1')));
    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-0')));
    expect(
      find.textContaining('Jean 1:1 · Louis Segond 1910 prêt'),
      findsWidgets,
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-1')));
    await testeur.enterText(
      find.byKey(const ValueKey('television-chant-titre')),
      'Saint saint saint',
    );
    await testeur.enterText(
      find.byKey(const ValueKey('television-chant-texte')),
      'Couplet de test',
    );
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(service.contenus.last.type, 'chant');

    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-2')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-choisir-media')),
    );
    expect(find.textContaining('annonce.mp4'), findsWidgets);
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(service.contenus.last.mime, 'video/mp4');

    await _toucher(testeur, find.byKey(const ValueKey('television-lecture')));
    expect(service.actions, contains('pause'));
    await _toucher(testeur, find.byKey(const ValueKey('television-lecture')));
    expect(service.actions, contains('lecture'));

    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-3')));
    await testeur.enterText(
      find.byKey(const ValueKey('television-nom')),
      'Famille Test',
    );
    await testeur.pumpAndSettle();
    expect(find.text('Consentement affichage nom requis.'), findsOneWidget);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-nom-consentement')),
    );
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(service.contenus.last.type, 'nom');
    expect(api.journaux.where((j) => j['type_contenu'] == 'nom'), isNotEmpty);
    expect(api.journaux.toString(), isNot(contains('Famille Test')));

    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-ecran-noir')),
    );
    expect(find.text('Écran noir'), findsWidgets);
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-ecran-noir')),
    );
    expect(find.text('Écran rallumé.'), findsWidgets);

    expect(
      testeur
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('television-source')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Source désactivée'), findsOneWidget);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-volume-plus')),
    );
    expect(service.volumeActuel, 45);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-volume-moins')),
    );
    expect(service.volumeActuel, 40);
    await _voir(testeur, find.byKey(const ValueKey('television-volume')));
    await testeur.drag(
      find.byKey(const ValueKey('television-volume')),
      const Offset(80, 0),
    );
    await testeur.pumpAndSettle();
    expect(service.volumeActuel, greaterThan(40));
    expect(find.textContaining('Volume '), findsWidgets);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-deconnecter')),
    );
    expect(find.textContaining('Appairage gardé'), findsWidgets);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    expect(
      find.text('Appairage déjà autorisé pour cette télévision.'),
      findsOneWidget,
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-reconnecter')),
    );
    expect(
      find.textContaining('Connecté · TV Salle principale'),
      findsOneWidget,
    );

    await _toucher(testeur, find.byKey(const ValueKey('television-revoquer')));
    await testeur.tap(
      find.byKey(const ValueKey('television-revocation-annuler')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Révocation annulée.'), findsWidgets);
    await _toucher(testeur, find.byKey(const ValueKey('television-revoquer')));
    await testeur.tap(
      find.byKey(const ValueKey('television-revocation-confirmer')),
    );
    await testeur.pumpAndSettle();
    expect(api.revoquee, isTrue);
    expect(service.actions, contains('revoquer'));
    expect(find.textContaining('Accès révoqué'), findsWidgets);
  });

  testWidgets('accueil code responsable, fidèle refusé', (testeur) async {
    await _taille(testeur);
    final service = _ServiceTelevision();
    final api = _ApiTelevision();
    await testeur.pumpWidget(_app(service, api, role: 'accueil_culte'));
    await testeur.pumpAndSettle();
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    expect(
      testeur
          .widget<FilledButton>(
            find.byKey(const ValueKey('television-responsable-autoriser')),
          )
          .onPressed,
      isNull,
    );
    await testeur.enterText(
      find.byKey(const ValueKey('television-code')),
      '123456',
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-valider-code')),
    );
    expect(find.textContaining('Connecté'), findsWidgets);

    await testeur.pumpWidget(
      _app(_ServiceTelevision(), _ApiTelevision(), role: 'membre'),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Télévision réservée'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('television-hdmi-refuse')),
      findsOneWidget,
    );
  });

  testWidgets('indisponible honnête et capture téléphone', (testeur) async {
    await _taille(testeur);
    final service = _ServiceTelevision()..disponible = false;
    await testeur.pumpWidget(_app(service, _ApiTelevision()));
    await testeur.pumpAndSettle();
    expect(find.textContaining('disponible sur Android'), findsWidgets);
    expect(
      testeur
          .widget<FilledButton>(
            find.byKey(const ValueKey('television-rechercher')),
          )
          .onPressed,
      isNull,
    );
    expect(find.byKey(const ValueKey('television-hdmi')), findsOneWidget);
    await _toucher(testeur, find.byKey(const ValueKey('television-hdmi')));
    expect(find.textContaining('Menu Projection'), findsWidgets);
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_intelligente_390.png'),
    );
  });

  testWidgets('retour, scanner, HDMI et erreurs répondent', (testeur) async {
    await _taille(testeur);
    final service = _ServiceTelevision();
    final api = _ApiTelevision();
    var scan = '__code_manuel__';
    await testeur.pumpWidget(
      _app(service, api, route: true, scannerQr: () async => scan),
    );
    await testeur.tap(find.byKey(const ValueKey('ouvrir-television')));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('television-retour')));
    await testeur.pumpAndSettle();
    expect(find.text('Ouvrir télévision'), findsOneWidget);

    await testeur.tap(find.byKey(const ValueKey('ouvrir-television')));
    await testeur.pumpAndSettle();
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-scanner-qr')),
    );
    expect(find.text('Entrez le code responsable.'), findsWidgets);

    scan = 'qr-invalide';
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-scanner-qr')),
    );
    expect(find.textContaining('QR responsable invalide'), findsWidgets);

    scan = jsonEncode({
      'type': 'esystem-projection-tablette',
      'jeton': 'jeton-responsable-test',
    });
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-scanner-qr')),
    );
    expect(find.textContaining('Connecté'), findsWidgets);

    await _toucher(testeur, find.byKey(const ValueKey('television-hdmi')));
    expect(find.text('Ouvrir télévision'), findsOneWidget);
  });

  testWidgets('scanner retour et code manuel répondent', (testeur) async {
    await _taille(testeur);
    String? resultat = 'initial';
    await testeur.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: FilledButton(
                  onPressed: () async {
                    resultat = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder:
                            (_) => const ScannerQrTelevision(
                              apercuTest: SizedBox.expand(),
                            ),
                      ),
                    );
                  },
                  child: const Text('Scanner'),
                ),
              ),
        ),
      ),
    );
    await testeur.tap(find.text('Scanner'));
    await testeur.pumpAndSettle();
    await testeur.tap(
      find.byKey(const ValueKey('television-scan-code-manuel')),
    );
    await testeur.pumpAndSettle();
    expect(resultat, '__code_manuel__');

    await testeur.tap(find.text('Scanner'));
    await testeur.pumpAndSettle();
    await testeur.tap(find.byKey(const ValueKey('television-scan-retour')));
    await testeur.pumpAndSettle();
    expect(resultat, isNull);
  });

  testWidgets('chargements erreurs journal et session expirée', (
    testeur,
  ) async {
    await _taille(testeur);
    final service = _ServiceTelevision()..attenteRecherche = Completer<void>();
    final api = _ApiTelevision();
    await testeur.pumpWidget(_app(service, api));
    await testeur.pumpAndSettle();
    await _voir(testeur, find.byKey(const ValueKey('television-rechercher')));
    await testeur.tap(find.byKey(const ValueKey('television-rechercher')));
    await testeur.pump();
    expect(find.text('Recherche en cours'), findsOneWidget);
    expect(find.textContaining('Bouton désactivé'), findsOneWidget);
    service.attenteRecherche!.complete();
    service.attenteRecherche = null;
    await testeur.pumpAndSettle();

    service.erreurRecherche = 'Réseau télévision impossible.';
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    expect(find.text('Réseau télévision impossible.'), findsWidgets);
    service.erreurRecherche = null;
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));

    await testeur.enterText(
      find.byKey(const ValueKey('television-code')),
      '123',
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-valider-code')),
    );
    expect(find.text('Code responsable à 6 chiffres requis.'), findsWidgets);

    service.attenteConnexion = Completer<void>();
    await _voir(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    await testeur.tap(
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    await testeur.pump();
    expect(find.text('Autorisation en cours'), findsWidgets);
    expect(find.textContaining('Action en cours'), findsWidgets);
    service.erreurConnexion = 'Télévision a refusé la connexion.';
    service.attenteConnexion!.complete();
    service.attenteConnexion = null;
    await testeur.pumpAndSettle();
    expect(find.text('Télévision a refusé la connexion.'), findsWidgets);

    service.erreurConnexion = null;
    api.journalEchoue = true;
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    expect(find.textContaining('Journal serveur à vérifier'), findsWidgets);
    api.journalEchoue = false;

    await _saisirReference(testeur, 'Jean 1:1');
    service.erreurEnvoi = 'Envoi télévision refusé.';
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(find.text('Envoi télévision refusé.'), findsWidgets);
    service.erreurEnvoi = null;
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-envoyer')),
    );
    expect(find.text('Envoyé à la télévision.'), findsWidgets);

    service.erreurVolume = 'Volume télévision refusé.';
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-volume-plus')),
    );
    expect(find.text('Volume télévision refusé.'), findsWidgets);
    expect(service.volumeActuel, 40);
    service.erreurVolume = null;

    service.erreurDeconnexion = 'Déconnexion télévision refusée.';
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-deconnecter')),
    );
    expect(find.text('Déconnexion télévision refusée.'), findsWidgets);
    service.erreurDeconnexion = null;

    service.erreurRevocation = 'Révocation télévision refusée.';
    await _toucher(testeur, find.byKey(const ValueKey('television-revoquer')));
    await testeur.tap(
      find.byKey(const ValueKey('television-revocation-confirmer')),
    );
    await testeur.pumpAndSettle();
    expect(find.text('Révocation télévision refusée.'), findsWidgets);

    stockage['television_intelligente_eglise-test_u-test'] = jsonEncode({
      'session_id': 'session-tv',
      'television_id': 'tv-1',
    });
    final apiExpiree = _ApiTelevision()..sessionExpiree = true;
    await testeur.pumpWidget(const SizedBox.shrink());
    await testeur.pumpWidget(_app(_ServiceTelevision(), apiExpiree));
    await testeur.pumpAndSettle();
    expect(find.textContaining('expirée ou révoquée'), findsWidgets);
    expect(
      stockage.containsKey('television_intelligente_eglise-test_u-test'),
      isFalse,
    );
  });

  testWidgets('média annulé format refusé écran noir sans contenu', (
    testeur,
  ) async {
    await _taille(testeur);
    MediaTelevisionChoisi? media;
    await testeur.pumpWidget(
      _app(
        _ServiceTelevision(),
        _ApiTelevision(),
        choisirMedia: () async => media,
      ),
    );
    await testeur.pumpAndSettle();
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-ecran-noir')),
    );
    expect(find.text('Écran noir actif.'), findsWidgets);
    await _toucherAsync(
      testeur,
      find.byKey(const ValueKey('television-ecran-noir')),
    );
    expect(find.text('Aucun contenu à rallumer.'), findsWidgets);

    await _toucher(testeur, find.byKey(const ValueKey('television-onglet-2')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-choisir-media')),
    );
    expect(find.text('Aucun média choisi.'), findsWidgets);
    media = MediaTelevisionChoisi(
      nom: 'document.bin',
      mime: 'application/octet-stream',
      octets: Uint8List.fromList([1]),
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-choisir-media')),
    );
    expect(find.text('Format média non pris en charge.'), findsWidgets);
  });
  testWidgets('Bible entière référence seule versions navigation', (
    testeur,
  ) async {
    await _taille(testeur);
    final service = _ServiceTelevision();
    await testeur.pumpWidget(_app(service, _ApiTelevision()));
    await testeur.pumpAndSettle();
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );

    expect(find.byKey(const ValueKey('television-verset')), findsNothing);
    expect(
      testeur
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('television-bible-precedent')),
          )
          .onPressed,
      isNull,
    );
    expect(
      find.textContaining('Précédent et Suivant désactivés'),
      findsOneWidget,
    );

    await _voir(testeur, find.byKey(const ValueKey('television-reference')));
    await testeur.enterText(
      find.byKey(const ValueKey('television-reference')),
      '1 J',
    );
    await testeur.pumpAndSettle();
    expect(find.text('1 Jean'), findsWidgets);
    await _saisirReference(testeur, '1 J 1 V1-2');
    expect(find.textContaining('1 Jean 1:1-2'), findsWidgets);
    expect(
      find.textContaining('Ce qui était dès le commencement'),
      findsWidgets,
    );
    expect(find.textContaining('car la vie a été manifestée'), findsWidgets);
    expect(
      find.textContaining('nous vous l’annonçons, à vous aussi'),
      findsNothing,
    );

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-bible-suivant')),
    );
    expect(find.textContaining('1 Jean 1:3-4'), findsWidgets);
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-bible-precedent')),
    );
    expect(find.textContaining('1 Jean 1:1-2'), findsWidgets);

    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-bible-king-james')),
    );
    expect(find.textContaining('1 John 1:1-2'), findsWidgets);
    expect(
      find.textContaining('That which was from the beginning'),
      findsWidgets,
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-bible-louis-segond')),
    );
    expect(find.textContaining('1 Jean 1:1-2'), findsWidgets);

    await _saisirReference(testeur, 'Jean 3:16-17');
    expect(find.textContaining('Jean 3:16-17'), findsWidgets);
    expect(find.textContaining('Car Dieu a tant aimé le monde'), findsWidgets);
    await _saisirReference(testeur, 'Jean 3:999');
    expect(
      find.byKey(const ValueKey('television-bible-erreur')),
      findsOneWidget,
    );
    expect(find.text('Verset introuvable.'), findsWidgets);
    expect(
      testeur
          .widget<FilledButton>(
            find.byKey(const ValueKey('television-envoyer')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('TCL Roku Samsung DLNA capacités réelles', (testeur) async {
    await _taille(testeur);
    final service = _ServiceTelevision()..modeRoku = true;
    final api = _ApiTelevision();
    await testeur.pumpWidget(_app(service, api));
    await testeur.pumpAndSettle();
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-rechercher')),
    );
    expect(find.text('TCL Roku TV'), findsOneWidget);
    expect(find.text('Samsung Salle'), findsOneWidget);
    expect(find.textContaining('TCL Roku'), findsWidgets);
    await testeur.drag(find.byType(ListView), const Offset(0, 800));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_roku_recherche_390.png'),
    );
    await _toucher(testeur, find.byKey(const ValueKey('television-roku:test')));
    await _toucher(testeur, find.byKey(const ValueKey('television-appairer')));
    expect(find.text('DLNA Media Player'), findsOneWidget);
    expect(find.text('DIAL détecté'), findsOneWidget);
    expect(find.text('AirPlay iPhone'), findsOneWidget);
    expect(find.textContaining('Image via Roku Media Player'), findsWidgets);
    await testeur.drag(find.byType(ListView), const Offset(0, 800));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_roku_appairage_390.png'),
    );
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-protocole-airplay')),
    );
    expect(service.actions, contains('airplay'));
    await _toucher(
      testeur,
      find.byKey(const ValueKey('television-responsable-autoriser')),
    );
    expect(find.textContaining('Connecté · TCL Roku TV'), findsOneWidget);
    expect(api.journaux.last['protocole'], 'roku');
    expect(
      testeur
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('television-ecran-noir')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Écran noir direct désactivé'), findsOneWidget);
    await _voir(testeur, find.byKey(const ValueKey('television-volume')));
    expect(
      testeur
          .widget<Slider>(find.byKey(const ValueKey('television-volume')))
          .onChanged,
      isNull,
    );
    expect(
      find.text('Volume désactivé. Utilisez la télécommande.'),
      findsOneWidget,
    );
    await testeur.drag(find.byType(ListView), const Offset(0, 1200));
    await testeur.pumpAndSettle();
    await expectLater(
      find.byType(TelevisionIntelligenteScreen),
      matchesGoldenFile('goldens/television_roku_controle_390.png'),
    );
  });
}
