import 'dart:io';

import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/projection_tablette_screen.dart';
import 'package:esystem_church/services/projection_locale_client.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/projection_locale_io.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _SourceTest implements BureauSource {
  @override
  Future<BureauDonnees> charger(AppState etat) async =>
      const BureauDonnees(membresActifs: 12);

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

Widget _coquille({DateTime? heureFixe, BureauModule? module}) {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: 'admin_eglise',
    eglises: [const Membership(church: eglise, role: 'admin_eglise')],
  );
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: etat),
      ChangeNotifierProvider<PreferencesLocales>.value(
        value: PreferencesLocales(),
      ),
    ],
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: _SourceTest(),
        heureFixe: heureFixe,
        moduleInitial: module ?? BureauModule.tableauBord,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HttpOverrides.global = null);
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

  test('cache préchargé gardé, progression réelle, mesures', () async {
    final recues = <DemandeLocaleRecue>[];
    final mesures = <MesuresReceptionProjection>[];
    final serveur = ServeurProjectionLocale(port: 47841);
    final client = ClientProjectionLocale();
    addTearDown(() async {
      client.fermer();
      await serveur.arreter();
    });
    await serveur.demarrer(recues.add, surMesures: mesures.add);
    await serveur.renouvelerAppairage(adresse: '127.0.0.1');
    expect(await client.appairer(serveur.appairage!), isTrue);
    final octets = Uint8List.fromList(
      List<int>.generate(700 * 1024, (i) => i % 239),
    );
    Map<String, dynamic> manifeste() => {
      'client_uuid': 'cache-test',
      'type': 'photo',
      'titre': 'Cache test',
      'nom_fichier': 'cache.jpg',
      'place': 'plein_ecran',
      'direct': false,
      'nom': 'Tablette',
      'role': 'regie_culte',
      'mime': 'image/jpeg',
      'taille': octets.length,
    };
    final progressions = <double>[];
    expect(
      await client.envoyer(
        requeteId: 'cache-test',
        manifeste: manifeste(),
        octets: octets,
        priorite: PrioriteProjectionLocale.prechargement,
        surProgression: progressions.add,
      ),
      isTrue,
    );
    expect(recues, isEmpty);
    expect(progressions.first, lessThan(1));
    expect(progressions.last, 1);
    expect(serveur.mesures.prechargees, 1);
    expect(serveur.mesures.cacheOctets, octets.length);
    expect(serveur.mesures.debitMbps, greaterThan(0));
    expect(mesures.any((m) => m.progression != null), isTrue);

    // Nouveau QR, session et cache jamais coupés.
    await serveur.renouvelerAppairage(adresse: '127.0.0.1');
    expect(serveur.appaire, isTrue);
    expect(serveur.mesures.cacheOctets, octets.length);
    expect(
      await client.envoyer(
        requeteId: 'cache-test',
        manifeste: manifeste(),
        octets: octets,
        priorite: PrioriteProjectionLocale.urgente,
      ),
      isTrue,
    );
    expect(recues.single.titre, 'Cache test');
    expect(serveur.mesures.activationsCache, 1);
    expect(serveur.mesures.recues, 1);
    expect(client.mesures.debitMbps, greaterThan(0));
  });

  test('cache fichier déterministe réutilisé', () async {
    final octets = Uint8List.fromList([1, 2, 3, 4, 5]);
    final chemin = await ecrireFichierCacheProjection(
      'demande-test',
      'annonce.jpg',
      octets,
    );
    expect(chemin, isNotNull);
    expect(
      await cheminCacheProjection('demande-test', 'annonce.jpg'),
      chemin,
    );
    final modifie = await File(chemin!).lastModified();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      await ecrireFichierCacheProjection(
        'demande-test',
        'annonce.jpg',
        octets,
      ),
      chemin,
    );
    expect(await File(chemin).lastModified(), modifie);
  });

  testWidgets('média reçu, aperçu programme automatiques', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    Widget regie(MediaProjectionTablette? media) => MaterialApp(
      theme: BureauApp.theme,
      home: Scaffold(
        body: BureauRegieProjection(
          eglise: 'Temple Exemple',
          cleCache: 'test-media-auto',
          heureFixe: DateTime(2026, 12, 21, 18),
          mediaTablette: media,
        ),
      ),
    );
    await tester.pumpWidget(regie(null));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpWidget(
      regie(
        const MediaProjectionTablette(
          titre: '1 Corinthiens 13:4-7 · Louis Segond 1910',
          type: 'presentation',
          texte: 'La charité est patiente, elle est pleine de bonté.',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Programme télévision'), findsOneWidget);
    expect(find.text('Prévisualisation'), findsOneWidget);
    expect(
      find.textContaining('1 Corinthiens 13:4-7'),
      findsWidgets,
    );
    expect(find.textContaining('élément(s)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('réception permanente hors module projection', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_coquille());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.pump(const Duration(milliseconds: 800));
    expect(
      find.byType(ProjectionTabletteScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byType(BureauRegieProjection, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.byType(ProjectionTabletteScreen), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  for (final (nom, taille, dpr) in [
    ('1280x720', const Size(1280, 720), 1.0),
    ('1280x720_dpr15', const Size(1280, 720), 1.5),
  ]) {
    testWidgets('capture projection $nom', (tester) async {
      tester.view.physicalSize = taille;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _coquille(
          heureFixe: DateTime(2026, 12, 21, 18),
          module: BureauModule.projection,
        ),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Programme télévision'), findsOneWidget);
      expect(find.text('Prévisualisation'), findsOneWidget);
      expect(find.text('Chercher'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile('goldens/bureau_projection_$nom.png'),
      );
    });
  }
}
