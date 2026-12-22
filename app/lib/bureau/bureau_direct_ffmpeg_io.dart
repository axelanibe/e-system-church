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
  }) async {
    if (_processus != null) return;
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
    final configReelle = BureauConfigDirect(
      source: config.source,
      qualite: config.qualite,
      destinations: config.destinations,
      camera: config.camera,
      micro: config.micro,
      titreProgramme: config.titreProgramme,
      encodeur: encodeur,
      captureProgramme: config.captureProgramme,
    );
    _secrets = [
      for (final d in config.destinations) ...[d.cle, d.url],
    ];
    _progression = null;
    _dernierJournal = '';
    _lignesErreur.clear();
    final processus = await Process.start(
      executable,
      argumentsFfmpegDirect(configReelle),
      runInShell: false,
      mode: ProcessStartMode.normal,
    );
    _processus = processus;
    surStatut('Direct en démarrage…');
    void ligne(String brut) {
      final propre = expurgerJournalDirect(brut, _secrets).trim();
      if (propre.isEmpty) return;
      _dernierJournal = propre;
      // Garder causes, pas seulement dernière ligne.
      // Stats exclues, clés déjà expurgées.
      if (!propre.contains('frame=')) {
        _lignesErreur.add(propre);
        if (_lignesErreur.length > 20) _lignesErreur.removeAt(0);
      }
      final progression = BureauProgressionDirect.depuisLigne(propre);
      if (progression != null) {
        _progression = progression;
        surStatut('Direct en cours · ${progression.debitKbps.round()} kbit/s');
      }
    }

    _sortie = processus.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(ligne);
    _erreur = processus.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(ligne);
    unawaited(() async {
      final code = await processus.exitCode;
      if (identical(_processus, processus)) {
        _processus = null;
        surStatut(
          code == 0
              ? 'Direct arrêté.'
              : 'Direct interrompu. ${_lignesErreur.join(' ')}',
        );
      }
    }());
    // Laisser FFmpeg signaler une erreur immédiate, clé ou capture.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (_processus == null) {
      throw StateError(
        _lignesErreur.isEmpty
            ? 'Direct refusé par FFmpeg.'
            : _lignesErreur.join(' '),
      );
    }
  }

  Future<void> arreter() async {
    final processus = _processus;
    if (processus == null) return;
    _processus = null;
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
      _secrets = const [];
    }
  }
}
