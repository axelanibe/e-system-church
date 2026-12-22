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
  List<String> _secrets = const [];
  Future<void>? _operation;
  Timer? _surveillance;
  BureauConfigDirect? _configActive;
  void Function(String statut)? _surStatut;
  DateTime? _demarreLe;
  DateTime? _progressionLe;
  bool _repliTente = false;
  bool _arretDemande = false;

  bool get enCours => _processus != null;
  BureauProgressionDirect? get progression => _progression;
  String get dernierJournal => _dernierJournal;

  Future<String?> localiser() async {
    if (!Platform.isWindows) return null;
    final dossier = File(Platform.resolvedExecutable).parent.path;
    final candidats = [
      '$dossier\\ffmpeg\\ffmpeg.exe',
      '$dossier\\ffmpeg.exe',
      if ((Platform.environment['ESC_FFMPEG_PATH'] ?? '').isNotEmpty)
        Platform.environment['ESC_FFMPEG_PATH']!,
    ];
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

  Future<bool> _testerEncodeur(String executable, String encodeur) async {
    try {
      final resultat = await _executer(executable, [
        '-hide_banner',
        '-loglevel',
        'error',
        '-f',
        'lavfi',
        '-i',
        'testsrc2=size=640x360:rate=30',
        '-t',
        '1',
        '-c:v',
        encodeur,
        '-b:v',
        '1500k',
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

  Future<String> encodeurDisponible() async {
    if (_encodeur != null) return _encodeur!;
    final executable = await localiser();
    if (executable == null) return '';
    for (final encodeur in ['h264_mf', 'libopenh264']) {
      if (await _testerEncodeur(executable, encodeur)) {
        _encodeur = encodeur;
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
    bool repli = false,
  }) async {
    final executable = await localiser();
    if (executable == null) {
      throw StateError(
        'Moteur FFmpeg absent. Réinstaller le logiciel complet.',
      );
    }
    final encodeur = await encodeurDisponible();
    if (encodeur.isEmpty) {
      throw StateError('Encodeur H.264 Windows indisponible.');
    }
    final configReelle = config.copie(encodeur: encodeur);
    _configActive = configReelle;
    _surStatut = surStatut;
    _repliTente = repli;
    _arretDemande = false;
    _secrets = [
      for (final d in config.destinations) ...[d.cle, d.url],
    ];
    _progression = null;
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
      repli
          ? 'Direct en démarrage, capture de secours…'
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
        surStatut('Direct en cours · ${progression.debitKbps.round()} kbit/s');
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
      if (!identical(_processus, processus)) return;
      _processus = null;
      _surveillance?.cancel();
      if (_arretDemande) return;
      // Échec immédiat capture programme, un repli automatique.
      if (code != 0 &&
          _progression == null &&
          decisionSurveillanceDirect(
                config: configReelle,
                depuisDemarrage: const Duration(seconds: 99),
                depuisProgression: Duration.zero,
                progressionRecue: false,
                repliDejaTente: _repliTente,
              ) ==
              BureauDecisionDirect.relancerRepli) {
        surStatut('Capture programme refusée. Repli automatique…');
        try {
          await _demarrer(
            configReelle.copie(captureProgramme: 'gdigrab'),
            surStatut,
            repli: true,
          );
        } catch (e) {
          surStatut(e.toString().replaceFirst('Bad state: ', ''));
        }
        return;
      }
      surStatut(
        code == 0
            ? 'Direct arrêté.'
            : 'Direct interrompu. ${_lignesErreur.join(' ')}',
      );
    }());
    // Succès seulement première image reçue. Processus vivant
    // sans image, watchdog décide, aucun faux En cours.
    final limite = DateTime.now().add(const Duration(seconds: 8));
    while (_progression == null &&
        identical(_processus, processus) &&
        DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_progression == null && _processus == null && !_repliTente) {
      // Repli éventuel déjà relancé par sortie processus.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (_processus != null) return;
      throw StateError(
        _lignesErreur.isEmpty
            ? 'Direct refusé par FFmpeg.'
            : _lignesErreur.join(' '),
      );
    }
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
    );
    if (decision == BureauDecisionDirect.continuer) return;
    _surveillance?.cancel();
    if (decision == BureauDecisionDirect.relancerRepli) {
      surStatut('Aucune image reçue. Capture de secours…');
      await _arreterProcessus(processus);
      if (_arretDemande) return;
      try {
        await _demarrer(
          config.copie(captureProgramme: 'gdigrab'),
          surStatut,
          repli: true,
        );
      } catch (e) {
        surStatut(e.toString().replaceFirst('Bad state: ', ''));
      }
      return;
    }
    surStatut(
      _progression == null
          ? 'Direct sans image. Arrêté, vérifier source puis relancer.'
          : 'Direct figé. Arrêté, vérifier source puis relancer.',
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
