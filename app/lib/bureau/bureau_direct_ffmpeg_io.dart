import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'bureau_direct_commande.dart';

/// Moteur FFmpeg Windows, processus séparé LGPL.
/// Binaire livré à côté application, jamais PATH système supposé.
/// Clés seulement arguments processus, journaux expurgés.
class BureauMoteurDirect {
  Process? _processus;
  StreamSubscription<String>? _sortie;
  StreamSubscription<String>? _erreur;
  BureauProgressionDirect? _progression;
  String _dernierJournal = '';
  final List<String> _lignesErreur = [];
  String? _encodeur;
  bool _encodeurLogiciel = false;
  int? _dernierCodeSortie;
  List<String> _secrets = const [];
  Future<void>? _operation;
  Timer? _surveillance;
  BureauConfigDirect? _configActive;
  void Function(String statut)? _surStatut;
  DateTime? _demarreLe;
  DateTime? _progressionLe;
  DateTime? _preuveLe;
  int _octetsMax = 0;
  bool _repliTente = false;
  bool _arretDemande = false;
  int _generation = 0;

  bool get enCours => _processus != null;
  BureauProgressionDirect? get progression => _progression;
  String get dernierJournal => _dernierJournal;

  Future<String?> localiser() async {
    final force = Platform.environment['ESC_FFMPEG_PATH'] ?? '';
    if (force.isNotEmpty) return await File(force).exists() ? force : null;
    if (!Platform.isWindows) return 'ffmpeg';
    final dossier = File(Platform.resolvedExecutable).parent.path;
    final candidats = ['$dossier\\ffmpeg\\ffmpeg.exe', '$dossier\\ffmpeg.exe'];
    for (final candidat in candidats) {
      if (await File(candidat).exists()) return candidat;
    }
    return null;
  }

  Future<ProcessResult> _executer(
    String executable,
    List<String> arguments, {
    Duration delai = const Duration(seconds: 12),
  }) {
    return Process.run(executable, arguments, runInShell: false).timeout(delai);
  }

  Future<BureauAppareilsDirect> appareils() async {
    final executable = await localiser();
    if (executable == null) return const BureauAppareilsDirect();
    try {
      final resultat = await _executer(executable, [
        '-hide_banner',
        '-list_devices',
        'true',
        '-f',
        'dshow',
        '-i',
        'dummy',
      ]);
      return BureauAppareilsDirect.depuisSortieDshow(
        '${resultat.stdout}\n${resultat.stderr}',
      );
    } catch (_) {
      return const BureauAppareilsDirect();
    }
  }

  Future<bool> _testerEncodeur(
    String executable,
    String encodeur, {
    bool logiciel = false,
    BureauQualiteDirect qualite = BureauQualiteDirect.hd720,
  }) async {
    try {
      final resultat = await _executer(executable, [
        '-hide_banner',
        '-loglevel',
        'error',
        '-f',
        'lavfi',
        '-i',
        'testsrc2=size=${qualite.largeur}x${qualite.hauteur}:rate=30',
        '-t',
        '1',
        '-r',
        '30',
        '-c:v',
        encodeur,
        if (encodeur == 'h264_mf' && logiciel) ...['-hw_encoding', '0'],
        '-b:v',
        '${qualite.debitKbps}k',
        '-maxrate',
        '${qualite.debitKbps}k',
        '-bufsize',
        '${qualite.debitKbps * 2}k',
        '-g',
        '60',
        '-pix_fmt',
        'yuv420p',
        '-f',
        'null',
        '-',
      ]);
      return resultat.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Encodeur testé qualité réelle, matériel puis logiciel.
  /// libopenh264 absent du binaire Windows livré, jamais promis.
  Future<String> encodeurDisponible({
    BureauQualiteDirect qualite = BureauQualiteDirect.hd720,
  }) async {
    if (_encodeur != null) return _encodeur!;
    final executable = await localiser();
    if (executable == null) return '';
    final candidats = Platform.isWindows
        ? [('h264_mf', false), ('h264_mf', true)]
        : [('libx264', false), ('libopenh264', false)];
    for (final (encodeur, logiciel) in candidats) {
      if (await _testerEncodeur(
        executable,
        encodeur,
        logiciel: logiciel,
        qualite: qualite,
      )) {
        _encodeur = encodeur;
        _encodeurLogiciel = logiciel;
        return encodeur;
      }
    }
    return '';
  }

  Future<void> demarrer(
    BureauConfigDirect config, {
    required void Function(String statut) surStatut,
  }) {
    // Double clic, un seul processus. Démarrage pendant arrêt,
    // attendre fin arrêt avant relancer caméra ou capture.
    final enCours = _operation;
    if (enCours != null) return enCours;
    if (_processus != null) return Future<void>.value();
    final operation = _demarrer(config, surStatut);
    _operation = operation;
    return operation.whenComplete(() {
      if (identical(_operation, operation)) _operation = null;
    });
  }

  Future<void> _demarrer(
    BureauConfigDirect config,
    void Function(String statut) surStatut, {
    int etape = 0,
  }) async {
    final generation = ++_generation;
    final executable = await localiser();
    if (executable == null) {
      throw StateError(
        'Moteur FFmpeg absent. Réinstaller le logiciel complet.',
      );
    }
    final encodeur = await encodeurDisponible(qualite: config.qualite);
    if (encodeur.isEmpty) {
      throw StateError('Encodeur H.264 Windows indisponible.');
    }
    final configReelle = config.copie(
      encodeur: encodeur,
      encodeurLogiciel: config.encodeurLogiciel || _encodeurLogiciel,
    );
    _configActive = configReelle;
    _surStatut = surStatut;
    _repliTente = etape > 0;
    _dernierCodeSortie = null;
    _arretDemande = false;
    _secrets = [
      for (final d in config.destinations) ...[d.cle, d.url],
    ];
    _progression = null;
    _preuveLe = null;
    _octetsMax = 0;
    _dernierJournal = '';
    _lignesErreur.clear();
    _demarreLe = DateTime.now();
    _progressionLe = null;
    final processus = await Process.start(
      executable,
      argumentsFfmpegDirect(configReelle),
      runInShell: false,
      mode: ProcessStartMode.normal,
    );
    _processus = processus;
    surStatut(
      etape > 0
          ? 'Direct en démarrage, secours $etape…'
          : 'Direct en démarrage…',
    );
    void ligne(String brut) {
      final propre = expurgerJournalDirect(brut, _secrets).trim();
      if (propre.isEmpty) return;
      _dernierJournal = propre;
      if (!propre.contains('frame=')) {
        _lignesErreur.add(propre);
        if (_lignesErreur.length > 20) _lignesErreur.removeAt(0);
      }
      final progression = BureauProgressionDirect.depuisLigne(propre);
      if (progression != null && progression.images > 0) {
        final avance =
            _progression == null || progression.images > _progression!.images;
        _progression = progression;
        if (avance) _progressionLe = DateTime.now();
        if (progression.preuveEnvoi && progression.octets > _octetsMax) {
          _octetsMax = progression.octets;
          _preuveLe = DateTime.now();
        }
        if (progression.preuveEnvoi) {
          surStatut(
            'Direct en cours · ${progression.debitKbps.round()} kbit/s · '
            '${(progression.octets / 1024).round()} Kio envoyés',
          );
        } else if (configReelle.destinations.length > 1 &&
            progression.duree > Duration.zero) {
          // Tee sans taille rapportée, échec esclave fatal.
          // Images avancées, débit cible estimé seulement.
          final debit = configReelle.qualite.debitKbps + 128;
          final octets = progression.duree.inMilliseconds * debit ~/ 8;
          _progression = BureauProgressionDirect(
            images: progression.images,
            fps: progression.fps,
            debitKbps: debit.toDouble(),
            duree: progression.duree,
            perdues: progression.perdues,
            octets: octets,
          );
          if (octets > _octetsMax) {
            _octetsMax = octets;
            _preuveLe = DateTime.now();
          }
          surStatut(
            'Direct en cours · $debit kbit/s estimé · '
            '${(octets / 1024).round()} Kio estimés, '
            'destinations multiples',
          );
        } else {
          surStatut(
            'Image reçue, débit 0. Preuve envoi attendue, '
            'aucun octet confirmé…',
          );
        }
      }
    }

    _sortie = processus.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(ligne, onError: (_) {});
    _erreur = processus.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(ligne, onError: (_) {});
    _surveillance?.cancel();
    _surveillance = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_surveiller(processus)),
    );
    unawaited(() async {
      final code = await processus.exitCode;
      _dernierCodeSortie = code;
      if (!identical(_processus, processus)) return;
      _processus = null;
      _surveillance?.cancel();
      if (_arretDemande) return;
      // Échec avant première image, replis ordonnés automatiques.
      final replis = replisDirect(configReelle);
      if (code != 0 && _progression == null && etape < replis.length) {
        surStatut('Démarrage refusé. Secours automatique…');
        try {
          await _demarrer(replis[etape], surStatut, etape: etape + 1);
        } catch (e) {
          surStatut(e.toString().replaceFirst('Bad state: ', ''));
        }
        return;
      }
      surStatut(
        code == 0
            ? 'Direct arrêté.'
            : messageErreurDirect(_lignesErreur, codeSortie: code),
      );
    }());
    // Succès seulement image, octets et débit confirmés.
    // Processus vivant sans preuve, jamais faux En cours.
    final limite = DateTime.now().add(const Duration(seconds: 35));
    while (!(_progression?.preuveEnvoi ?? false) &&
        DateTime.now().isBefore(limite)) {
      if (_processus == null) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (_processus == null) break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_progression?.preuveEnvoi ?? false) return;
    if (generation != _generation) {
      // Secours déjà lancé par sortie processus, attendre sa preuve.
      final limiteSecours = DateTime.now().add(const Duration(seconds: 35));
      while (!(_progression?.preuveEnvoi ?? false) &&
          DateTime.now().isBefore(limiteSecours)) {
        if (_processus == null) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (_progression?.preuveEnvoi ?? false) return;
      throw StateError(
        messageErreurDirect(_lignesErreur, codeSortie: _dernierCodeSortie),
      );
    }
    final actuel = _processus;
    final images = _progression?.images ?? 0;
    final lignes = List<String>.of(_lignesErreur);
    final code = _dernierCodeSortie;
    if (actuel != null) await _arreterProcessus(actuel);
    // Aucune image, secours suivant avant abandon.
    final replis = replisDirect(configReelle);
    if (images == 0 && etape < replis.length && !_arretDemande) {
      surStatut('Aucune image reçue. Secours automatique…');
      return _demarrer(replis[etape], surStatut, etape: etape + 1);
    }
    throw StateError(
      images > 0
          ? 'Direct sans débit. Image reçue, aucun octet confirmé '
                'vers la destination. Vérifier clé, serveur et réseau, '
                'puis relancer.'
          : lignes.isEmpty
          ? 'Direct sans image ni envoi confirmé. '
                'Vérifier source, clé et réseau, puis relancer.'
          : messageErreurDirect(lignes, codeSortie: code),
    );
  }

  Future<void> _surveiller(Process processus) async {
    if (!identical(_processus, processus) || _arretDemande) return;
    final config = _configActive;
    final surStatut = _surStatut;
    if (config == null || surStatut == null) return;
    final maintenant = DateTime.now();
    final decision = decisionSurveillanceDirect(
      config: config,
      depuisDemarrage: _demarreLe == null
          ? Duration.zero
          : maintenant.difference(_demarreLe!),
      depuisProgression: _progressionLe == null
          ? Duration.zero
          : maintenant.difference(_progressionLe!),
      progressionRecue: _progression != null,
      repliDejaTente: _repliTente,
      preuveRecue: _preuveLe != null,
      depuisPreuve: _preuveLe == null
          ? Duration.zero
          : maintenant.difference(_preuveLe!),
      debitKbps: _progression?.debitKbps ?? 0,
    );
    if (decision == BureauDecisionDirect.continuer) return;
    _surveillance?.cancel();
    if (decision == BureauDecisionDirect.relancerRepli) {
      surStatut('Aucune image reçue. Secours automatique…');
      await _arreterProcessus(processus);
      if (_arretDemande) return;
      final replis = replisDirect(config);
      if (replis.isEmpty) return;
      try {
        await _demarrer(replis.first, surStatut, etape: 1);
      } catch (e) {
        surStatut(e.toString().replaceFirst('Bad state: ', ''));
      }
      return;
    }
    surStatut(
      _progression == null
          ? 'Direct sans image. Arrêté, vérifier source puis relancer.'
          : _preuveLe == null
          ? 'Direct sans débit. Image reçue, aucun octet confirmé. '
                'Arrêté, vérifier clé, serveur et réseau, puis relancer.'
          : 'Direct débit zéro. Arrêté, vérifier réseau puis relancer.',
    );
    await _arreterProcessus(processus);
  }

  Future<void> _arreterProcessus(Process processus) async {
    if (identical(_processus, processus)) _processus = null;
    try {
      processus.stdin.write('q');
      await processus.stdin.flush();
      await processus.exitCode.timeout(const Duration(seconds: 5));
    } catch (_) {
      processus.kill(ProcessSignal.sigterm);
      try {
        await processus.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {
        processus.kill(ProcessSignal.sigkill);
      }
    } finally {
      await _sortie?.cancel();
      await _erreur?.cancel();
      _sortie = null;
      _erreur = null;
    }
  }

  Future<void> arreter() {
    final enCours = _operation;
    if (enCours != null) {
      // Arrêt demandé pendant démarrage, appliqué ensuite.
      return enCours.then((_) => arreter(), onError: (_) => arreter());
    }
    _arretDemande = true;
    final processus = _processus;
    if (processus == null) return Future<void>.value();
    _surveillance?.cancel();
    final operation = _arreterProcessus(processus).whenComplete(() {
      _secrets = const [];
      _configActive = null;
      _surStatut = null;
    });
    _operation = operation;
    return operation.whenComplete(() {
      if (identical(_operation, operation)) _operation = null;
    });
  }
}
