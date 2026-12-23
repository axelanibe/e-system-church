import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:esystem_church/bureau/bureau_direct_commande.dart';
import 'package:esystem_church/bureau/bureau_direct_ffmpeg.dart';
import 'package:esystem_church/services/projection_file_attente_io.dart';
import 'package:esystem_church/services/projection_locale_client.dart';
import 'package:esystem_church/services/projection_locale_crypto.dart';
import 'package:esystem_church/services/projection_locale_io.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

bool get _ffmpegDisponible {
  if (!Platform.isLinux) return false;
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  setUpAll(() => HttpOverrides.global = null);
  group('commande direct FFmpeg', () {
    test('programme double RTMPS un encodage tee', () {
      const config = BureauConfigDirect(
        source: BureauSourceDirect.programme,
        qualite: BureauQualiteDirect.hd1080,
        micro: 'Micro (USB)',
        destinations: [
          BureauDestinationDirect(
            plateforme: 'youtube',
            serveur: 'rtmps://a.rtmps.youtube.com/live2',
            cle: 'cle-youtube-secrete',
          ),
          BureauDestinationDirect(
            plateforme: 'facebook',
            serveur: 'rtmps://live-api-s.facebook.com:443/rtmp/',
            cle: 'cle-facebook-secrete',
          ),
        ],
      );
      final args = argumentsFfmpegDirect(config);
      final joint = args.join(' ');
      expect(joint, contains('gfxcapture'));
      expect(joint, contains('h264_mf'));
      expect(joint, contains('audio=Micro (USB)'));
      expect(joint, isNot(contains('onfail=ignore')));
      expect(args, isNot(contains('-minrate')));
      expect(joint, isNot(contains('use_fifo')));
      expect(joint, contains('hwdownload,format=bgra'));
      expect(joint, contains('rtmps://a.rtmps.youtube.com/live2/cle-youtube'));
      expect(joint, isNot(contains('libx264')));
      expect(args, isNot(contains('-nostdin')));
      expect(
        expurgerJournalDirect('rtmps://x/live/cle-youtube-secrete', [
          'cle-youtube-secrete',
        ]),
        isNot(contains('cle-youtube-secrete')),
      );
    });

    test('caméra écran destinations invalides', () {
      const camera = BureauConfigDirect(
        source: BureauSourceDirect.camera,
        qualite: BureauQualiteDirect.hd720,
        camera: 'Caméra USB',
        micro: '',
        destinations: [
          BureauDestinationDirect(
            plateforme: 'youtube',
            serveur: 'rtmps://a.rtmps.youtube.com/live2',
            cle: 'abc',
          ),
        ],
      );
      expect(
        argumentsFfmpegDirect(camera).join(' '),
        contains('video=Caméra USB'),
      );
      expect(argumentsFfmpegDirect(camera).join(' '), contains('anullsrc'));
      final ecran = BureauConfigDirect(
        source: BureauSourceDirect.ecran,
        qualite: BureauQualiteDirect.hd720,
        destinations: camera.destinations,
      );
      expect(argumentsFfmpegDirect(ecran).join(' '), contains('ddagrab'));
      expect(
        argumentsFfmpegDirect(ecran).join(' '),
        contains('hwdownload,format=bgra'),
      );
      expect(
        argumentsFfmpegDirect(camera).join(' '),
        isNot(contains('hwdownload')),
      );
      expect(
        () => argumentsFfmpegDirect(
          const BureauConfigDirect(
            source: BureauSourceDirect.ecran,
            qualite: BureauQualiteDirect.hd720,
            destinations: [
              BureauDestinationDirect(
                plateforme: 'youtube',
                serveur: 'rtmp://insecure/live',
                cle: 'abc',
              ),
            ],
          ),
        ),
        throwsArgumentError,
      );
    });

    test('replis démarrage et erreur claire', () {
      const programme = BureauConfigDirect(
        source: BureauSourceDirect.programme,
        qualite: BureauQualiteDirect.hd720,
        destinations: [
          BureauDestinationDirect(
            plateforme: 'youtube',
            serveur: 'rtmps://a.rtmps.youtube.com/live2',
            cle: 'abc',
          ),
        ],
      );
      final replis = replisDirect(programme);
      expect(replis, hasLength(2));
      expect(replis.first.captureProgramme, 'gdigrab');
      expect(replis.last.captureProgramme, 'gdigrab');
      expect(replis.last.encodeurLogiciel, isTrue);
      final logiciel = argumentsFfmpegDirect(replis.last).join(' ');
      expect(logiciel, contains('-hw_encoding 0'));
      const camera = BureauConfigDirect(
        source: BureauSourceDirect.camera,
        qualite: BureauQualiteDirect.hd720,
        camera: 'Caméra USB',
        destinations: [
          BureauDestinationDirect(
            plateforme: 'youtube',
            serveur: 'rtmps://a.rtmps.youtube.com/live2',
            cle: 'abc',
          ),
        ],
      );
      final replisCamera = replisDirect(camera);
      expect(replisCamera.first.cameraSansContrainte, isTrue);
      expect(
        argumentsFfmpegDirect(replisCamera.first),
        isNot(contains('-video_size')),
      );
      expect(
        messageErreurDirect(['Connection refused'], codeSortie: 1),
        contains('Destination injoignable'),
      );
      expect(
        messageErreurDirect(['TLS certificate verify failed'], codeSortie: 1),
        contains('Connexion sécurisée refusée'),
      );
      expect(
        messageErreurDirect(['Server error: invalid stream'], codeSortie: 1),
        contains('clé'),
      );
    });

    test('appareils DirectShow et progression', () {
      final appareils = BureauAppareilsDirect.depuisSortieDshow('''
[dshow] DirectShow video devices
[dshow] "Caméra USB"
[dshow]   Alternative name "@device_pnp_usb"
[dshow] DirectShow audio devices
[dshow] "Micro USB"
''');
      expect(appareils.cameras, ['Caméra USB']);
      expect(appareils.micros, ['Micro USB']);
      final progression = BureauProgressionDirect.depuisLigne(
        'frame= 300 fps=30.0 size= 7500KiB time=00:00:10.00 '
        'bitrate=6000.0kbits/s drop=2',
      );
      expect(progression?.debitKbps, 6000);
      expect(progression?.perdues, 2);
      expect(progression?.octets, 7500 * 1024);
      expect(progression?.preuveEnvoi, isTrue);
      final zero = BureauProgressionDirect.depuisLigne(
        'frame= 90 fps=30.0 size= 0KiB time=00:00:03.00 '
        'bitrate=N/A speed=1x',
      );
      expect(zero?.images, 90);
      expect(zero?.debitKbps, 0);
      expect(zero?.preuveEnvoi, isFalse);
    });
  });

  group('direct FFmpeg local destinations simulées', () {
    const destinationFermee = BureauDestinationDirect(
      plateforme: 'YouTube simulé',
      serveur: 'rtmp://127.0.0.1:19399/live',
      cle: 'cle-locale-secrete',
    );
    BureauConfigDirect config(BureauDestinationDirect d) => BureauConfigDirect(
      source: BureauSourceDirect.test,
      qualite: BureauQualiteDirect.hd720,
      destinations: [d],
    );

    test('destination fermée, erreur claire, aucun faux succès', () async {
      final moteur = BureauMoteurDirect();
      final statuts = <String>[];
      await expectLater(
        moteur.demarrer(config(destinationFermee), surStatut: statuts.add),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            isNot(contains('cle-locale-secrete')),
          ),
        ),
      );
      expect(moteur.enCours, isFalse);
      expect(statuts.join(' '), isNot(contains('Direct en cours')));
      expect(statuts.join(' '), isNot(contains('cle-locale-secrete')));
    }, skip: !_ffmpegDisponible);

    test('récepteur RTMP local, image octets débit prouvés', () async {
      final dossier = await Directory.systemTemp.createTemp('esc-direct-');
      addTearDown(() => dossier.delete(recursive: true));
      final sortie = File('${dossier.path}/recu.flv');
      final recepteur = await Process.start('ffmpeg', [
        '-hide_banner',
        '-loglevel',
        'error',
        '-listen',
        '1',
        '-timeout',
        '15000000',
        '-i',
        'rtmp://127.0.0.1:19398/live/cle-locale',
        '-c',
        'copy',
        '-y',
        sortie.path,
      ]);
      addTearDown(() => recepteur.kill());
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final moteur = BureauMoteurDirect();
      final statuts = <String>[];
      await moteur.demarrer(
        config(
          const BureauDestinationDirect(
            plateforme: 'YouTube simulé',
            serveur: 'rtmp://127.0.0.1:19398/live',
            cle: 'cle-locale',
          ),
        ),
        surStatut: statuts.add,
      );
      expect(moteur.enCours, isTrue);
      expect(moteur.progression?.preuveEnvoi, isTrue);
      expect(moteur.progression?.octets, greaterThan(0));
      expect(moteur.progression?.debitKbps, greaterThan(0));
      expect(statuts.join(' '), contains('kbit/s'));
      await Future<void>.delayed(const Duration(seconds: 2));
      await moteur.arreter();
      expect(moteur.enCours, isFalse);
      await recepteur.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          recepteur.kill();
          return -1;
        },
      );
      expect(await sortie.length(), greaterThan(10000));
    }, skip: !_ffmpegDisponible);
  });

  group('transport local chiffré', () {
    late ServeurProjectionLocale serveur;
    late ClientProjectionLocale client;
    late List<DemandeLocaleRecue> recues;

    setUp(() async {
      recues = [];
      serveur = ServeurProjectionLocale(port: 47831);
      await serveur.demarrer((d) => recues.add(d));
      await serveur.renouvelerAppairage(adresse: '127.0.0.1');
      client = ClientProjectionLocale();
    });

    tearDown(() {
      client.fermer();
      serveur.arreter();
    });

    test('appairage unique média chiffré priorité reprise', () async {
      expect(serveur.appairage, isNotNull);
      expect(await client.appairer(serveur.appairage!), isTrue);
      expect(serveur.appairage, isNull);
      final octets = Uint8List.fromList(
        List<int>.generate(900 * 1024, (i) => i % 251),
      );
      final ok = await client.envoyer(
        requeteId: 'test-urgent',
        manifeste: {
          'type': 'photo',
          'titre': 'Test',
          'nom_fichier': 'test.jpg',
          'place': 'plein_ecran',
          'direct': true,
          'nom': 'Test',
          'role': 'regie_culte',
          'mime': 'image/jpeg',
          'taille': octets.length,
        },
        octets: octets,
        priorite: PrioriteProjectionLocale.urgente,
      );
      expect(ok, isTrue);
      expect(recues, hasLength(1));
      expect(recues.single.direct, isFalse);
      expect(recues.single.priorite, 'urgente');
      expect(await File(recues.single.chemin).length(), octets.length);
      expect(client.mesures.latenceMs, greaterThanOrEqualTo(0));
      expect(client.mesures.debitMbps, greaterThan(0));
    });

    test('QR expiré refusé', () async {
      final expire = AppairageLocalQr(
        endpoint: serveur.endpoint,
        sessionId: serveur.appairage!.sessionId,
        secret: serveur.appairage!.secret,
        expireLe: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(await client.appairer(expire), isFalse);
    });

    test('benchmark parallèle borné stable', () async {
      expect(await client.appairer(serveur.appairage!), isTrue);
      final octets = Uint8List.fromList(
        List<int>.generate(1024 * 1024, (i) => i % 241),
      );
      Map<String, dynamic> manifeste(String titre) => {
        'type': 'photo',
        'titre': titre,
        'nom_fichier': '$titre.jpg',
        'place': 'plein_ecran',
        'direct': false,
        'nom': 'Test',
        'role': 'regie_culte',
        'mime': 'image/jpeg',
        'taille': octets.length,
      };
      final debut = Stopwatch()..start();
      final resultats = await Future.wait([
        client.envoyer(
          requeteId: 'bench-precharge',
          manifeste: manifeste('precharge'),
          octets: octets,
          priorite: PrioriteProjectionLocale.prechargement,
        ),
        client.envoyer(
          requeteId: 'bench-normal',
          manifeste: manifeste('normal'),
          octets: octets,
        ),
        client.envoyer(
          requeteId: 'bench-urgent',
          manifeste: manifeste('urgent'),
          octets: octets,
          priorite: PrioriteProjectionLocale.urgente,
        ),
      ]);
      debut.stop();
      expect(resultats, everyElement(isTrue));
      expect(recues.map((d) => d.titre), ['urgent', 'normal']);
      expect(
        await client.envoyer(
          requeteId: 'bench-precharge',
          manifeste: {
            ...manifeste('precharge'),
            'client_uuid': 'bench-precharge',
          },
          octets: octets,
          priorite: PrioriteProjectionLocale.urgente,
        ),
        isTrue,
      );
      expect(recues.map((d) => d.titre), ['urgent', 'normal', 'precharge']);
      expect(recues.last.clientUuid, 'bench-precharge');
      expect(client.mesures.enCours, 0);
      expect(client.mesures.echecs, 0);
      // Rapport test, boucle locale seulement.
      // ignore: avoid_print
      print(
        'BENCH_LOCAL duree_ms=${debut.elapsedMilliseconds} '
        'latence_ms=${client.mesures.latenceMs.toStringAsFixed(1)} '
        'debit_mbps=${client.mesures.debitMbps.toStringAsFixed(1)} '
        'reprises=${client.mesures.reprises}',
      );
    });
  });

  test('file hors ligne chiffrée reprise', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final dossier = await Directory.systemTemp.createTemp('esc-file-');
    addTearDown(() => dossier.delete(recursive: true));
    final file = FileAttenteProjection(dossierBase: dossier);
    final octets = Uint8List.fromList(utf8.encode('média secret test'));
    await file.ajouter(
      id: 'file-1',
      manifeste: {'type': 'photo', 'titre': 'Test'},
      octets: octets,
      localLivre: false,
    );
    final brut = await File(
      '${dossier.path}/projection-file-attente/file-1.bin',
    ).readAsBytes();
    expect(
      utf8.decode(brut, allowMalformed: true),
      isNot(contains('média secret')),
    );
    final relues = await file.lire();
    expect(relues.single.octets, octets);
    await file.retirer('file-1');
    expect(await file.lire(), isEmpty);
  });
}
