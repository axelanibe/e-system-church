/// Commande FFmpeg direct, pure et testable.
/// Aucune clé dans les journaux, expurgation obligatoire.
enum BureauSourceDirect { programme, camera, ecran, test }

enum BureauQualiteDirect {
  hd720(1280, 720, 4000, '720p'),
  hd1080(1920, 1080, 6000, '1080p');

  const BureauQualiteDirect(
    this.largeur,
    this.hauteur,
    this.debitKbps,
    this.libelle,
  );
  final int largeur;
  final int hauteur;
  final int debitKbps;
  final String libelle;
}

class BureauDestinationDirect {
  const BureauDestinationDirect({
    required this.plateforme,
    required this.serveur,
    required this.cle,
  });

  final String plateforme;
  final String serveur;
  final String cle;

  String get url {
    final base = serveur.trim();
    final separateur = base.endsWith('/') ? '' : '/';
    return '$base$separateur${cle.trim()}';
  }

  bool get valide {
    final uri = Uri.tryParse(serveur.trim());
    final boucleLocale =
        uri != null &&
        uri.scheme == 'rtmp' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost');
    return uri != null &&
        (uri.scheme == 'rtmps' || boucleLocale) &&
        uri.host.isNotEmpty &&
        cle.trim().isNotEmpty &&
        !cle.contains(RegExp(r'[\s?#]')) &&
        !serveur.contains(RegExp(r'[\s?#|]'));
  }
}

class BureauConfigDirect {
  const BureauConfigDirect({
    required this.source,
    required this.qualite,
    required this.destinations,
    this.camera = '',
    this.micro = '',
    this.volumeMicro = 1,
    this.volumeSortie = 1,
    this.titreProgramme = 'e-System Church · Programme direct',
    this.encodeur = 'h264_mf',
    this.captureProgramme = 'gfxcapture',
    this.encodeurLogiciel = false,
    this.cameraSansContrainte = false,
  });

  final BureauSourceDirect source;
  final BureauQualiteDirect qualite;
  final List<BureauDestinationDirect> destinations;
  final String camera;
  final String micro;

  /// Volumes table de son, 0 à 1,5, appliqués FFmpeg.
  final double volumeMicro;
  final double volumeSortie;
  final String titreProgramme;
  final String encodeur;
  final String captureProgramme;

  /// h264_mf logiciel, secours matériel refusé.
  final bool encodeurLogiciel;

  /// Caméra format natif, secours taille refusée.
  final bool cameraSansContrainte;

  BureauConfigDirect copie({
    String? encodeur,
    String? captureProgramme,
    double? volumeMicro,
    double? volumeSortie,
    bool? encodeurLogiciel,
    bool? cameraSansContrainte,
  }) => BureauConfigDirect(
    source: source,
    qualite: qualite,
    destinations: destinations,
    camera: camera,
    micro: micro,
    volumeMicro: volumeMicro ?? this.volumeMicro,
    volumeSortie: volumeSortie ?? this.volumeSortie,
    titreProgramme: titreProgramme,
    encodeur: encodeur ?? this.encodeur,
    captureProgramme: captureProgramme ?? this.captureProgramme,
    encodeurLogiciel: encodeurLogiciel ?? this.encodeurLogiciel,
    cameraSansContrainte: cameraSansContrainte ?? this.cameraSansContrainte,
  );
}

/// Décision watchdog direct, pure et testable.
/// Aucune image au démarrage, ou images figées ensuite.
enum BureauDecisionDirect { continuer, relancerRepli, arreterFige }

BureauDecisionDirect decisionSurveillanceDirect({
  required BureauConfigDirect config,
  required Duration depuisDemarrage,
  required Duration depuisProgression,
  required bool progressionRecue,
  required bool repliDejaTente,
  bool preuveRecue = true,
  Duration depuisPreuve = Duration.zero,
  double debitKbps = 1,
}) {
  // Image sans octet confirmé, destination en cause.
  // Repli capture inutile, arrêt erreur claire après délai.
  if (progressionRecue && !preuveRecue) {
    return depuisDemarrage >= const Duration(seconds: 10)
        ? BureauDecisionDirect.arreterFige
        : BureauDecisionDirect.continuer;
  }
  // Débit retombé zéro après preuve, arrêt reprise possible.
  if (preuveRecue &&
      debitKbps <= 0 &&
      depuisPreuve >= const Duration(seconds: 10)) {
    return BureauDecisionDirect.arreterFige;
  }
  final seuil = progressionRecue
      ? const Duration(seconds: 20)
      : const Duration(seconds: 15);
  final silence = progressionRecue ? depuisProgression : depuisDemarrage;
  if (silence < seuil) return BureauDecisionDirect.continuer;
  final repliPossible =
      config.source == BureauSourceDirect.programme &&
      config.captureProgramme != 'gdigrab' &&
      !repliDejaTente;
  return repliPossible
      ? BureauDecisionDirect.relancerRepli
      : BureauDecisionDirect.arreterFige;
}

String _echapperFiltre(String valeur) => valeur
    .replaceAll('\\', '\\\\')
    .replaceAll(':', '\\:')
    .replaceAll("'", "\\'")
    .replaceAll('[', '\\[')
    .replaceAll(']', '\\]')
    .replaceAll(',', '\\,');

// Tee analyse deux fois, échappement double obligatoire.
// Simple, fifo_options fuit vers flv, Option not found.
String _echapperTee(String valeur) =>
    valeur.replaceAll('\\', '\\\\').replaceAll('|', '\\|');

List<String> argumentsFfmpegDirect(BureauConfigDirect config) {
  final destinations = config.destinations.where((d) => d.valide).toList();
  if (destinations.isEmpty) {
    throw ArgumentError('Destination RTMPS valide requise.');
  }
  final args = <String>[
    '-hide_banner',
    '-loglevel',
    'info',
    '-stats_period',
    '1',
  ];
  switch (config.source) {
    case BureauSourceDirect.programme:
      if (config.captureProgramme == 'gdigrab') {
        args.addAll([
          '-f',
          'gdigrab',
          '-framerate',
          '30',
          '-draw_mouse',
          '0',
          '-i',
          'title=${config.titreProgramme}',
        ]);
      } else {
        args.addAll([
          '-f',
          'lavfi',
          '-i',
          'gfxcapture=window_title=${_echapperFiltre(config.titreProgramme)}'
              ':max_framerate=30:capture_cursor=0',
        ]);
      }
    case BureauSourceDirect.camera:
      if (config.camera.trim().isEmpty) {
        throw ArgumentError('Caméra requise.');
      }
      args.addAll(['-f', 'dshow', '-rtbufsize', '100M']);
      if (!config.cameraSansContrainte) {
        args.addAll([
          '-framerate',
          '30',
          '-video_size',
          '${config.qualite.largeur}x${config.qualite.hauteur}',
        ]);
      }
      args.addAll(['-i', 'video=${config.camera.trim()}']);
    case BureauSourceDirect.test:
      args.addAll([
        '-f',
        'lavfi',
        '-i',
        'testsrc2=size=${config.qualite.largeur}x${config.qualite.hauteur}:rate=30',
      ]);
    case BureauSourceDirect.ecran:
      args.addAll([
        '-f',
        'lavfi',
        '-i',
        'ddagrab=output_idx=0:framerate=30:draw_mouse=0',
      ]);
  }
  if (config.micro.trim().isNotEmpty) {
    args.addAll(['-f', 'dshow', '-i', 'audio=${config.micro.trim()}']);
  } else {
    args.addAll([
      '-f',
      'lavfi',
      '-i',
      'anullsrc=channel_layout=stereo:sample_rate=44100',
    ]);
  }
  final largeur = config.qualite.largeur;
  final hauteur = config.qualite.hauteur;
  final materiel =
      config.source == BureauSourceDirect.ecran ||
      (config.source == BureauSourceDirect.programme &&
          config.captureProgramme != 'gdigrab');
  final filtreVideo =
      '[0:v]${materiel ? 'hwdownload,format=bgra,' : ''}fps=30,'
      'scale=$largeur:$hauteur:force_original_aspect_ratio=decrease,'
      'pad=$largeur:$hauteur:(ow-iw)/2:(oh-ih)/2,setsar=1,format=yuv420p[v]';
  final volume =
      (config.volumeMicro.clamp(0, 1.5) * config.volumeSortie.clamp(0, 1.5))
          .toStringAsFixed(3);
  final filtreAudio =
      '[1:a]volume=$volume,aresample=44100:async=1:first_pts=0,'
      'aformat=sample_fmts=fltp:channel_layouts=stereo[a]';
  args.addAll([
    '-filter_complex',
    '$filtreVideo;$filtreAudio',
    '-map',
    '[v]',
    '-map',
    '[a]',
    '-r',
    '30',
    '-c:v',
    config.encodeur,
    if (config.encodeur == 'h264_mf' && config.encodeurLogiciel) ...[
      '-hw_encoding',
      '0',
    ],
    '-b:v',
    '${config.qualite.debitKbps}k',
    // Aucun minrate, MediaFoundation peut le refuser.
    '-maxrate',
    '${config.qualite.debitKbps}k',
    '-bufsize',
    '${config.qualite.debitKbps * 2}k',
    '-g',
    '60',
    '-keyint_min',
    '60',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'aac',
    '-b:a',
    '128k',
    '-ar',
    '44100',
    '-ac',
    '2',
  ]);
  if (destinations.length == 1) {
    // Sortie directe, taille et débit réels rapportés.
    // Tee rapporte size N/A, débit zéro trompeur.
    args.addAll([
      '-f',
      'flv',
      '-flvflags',
      'no_duration_filesize',
      destinations.single.url,
    ]);
  } else {
    final tee = destinations
        .map(
          (d) =>
              // Aucun onfail ignore, aucun fifo masquant.
              // Échec destination visible, arrêt erreur claire.
              '[f=flv:flvflags=no_duration_filesize]${_echapperTee(d.url)}',
        )
        .join('|');
    args.addAll(['-f', 'tee', tee]);
  }
  return args;
}

/// Replis démarrage ordonnés, cumulatifs, disposition intacte.
/// Capture secours, caméra native, encodeur logiciel.
List<BureauConfigDirect> replisDirect(BureauConfigDirect config) {
  final replis = <BureauConfigDirect>[];
  var actuel = config;
  if (config.source == BureauSourceDirect.programme &&
      config.captureProgramme != 'gdigrab') {
    actuel = actuel.copie(captureProgramme: 'gdigrab');
    replis.add(actuel);
  }
  if (config.source == BureauSourceDirect.camera &&
      !config.cameraSansContrainte) {
    actuel = actuel.copie(cameraSansContrainte: true);
    replis.add(actuel);
  }
  if (config.encodeur == 'h264_mf' && !config.encodeurLogiciel) {
    actuel = actuel.copie(encodeurLogiciel: true);
    replis.add(actuel);
  }
  return replis;
}

/// Erreur direct claire, cause nommée, code gardé.
/// Lignes déjà expurgées, aucune clé affichée.
String messageErreurDirect(List<String> lignes, {int? codeSortie}) {
  final joint = lignes.join(' ').toLowerCase();
  final cause = switch (joint) {
    _ when joint.contains('certificate') || joint.contains('tls') =>
      'Connexion sécurisée refusée. Vérifier date ordinateur, '
          'antivirus et réseau, puis relancer.',
    _
        when joint.contains('connection refused') ||
            joint.contains('connection timed out') ||
            joint.contains('network is unreachable') ||
            joint.contains('name or service not known') ||
            joint.contains('failed to resolve') =>
      'Destination injoignable. Vérifier Internet, serveur et pare-feu, '
          'puis relancer.',
    _
        when joint.contains('server error') ||
            joint.contains('403') ||
            joint.contains('404') ||
            joint.contains('invalid') && joint.contains('stream') =>
      'Destination a refusé le direct. Vérifier clé et serveur '
          'de la plateforme, puis relancer.',
    _
        when joint.contains('window') ||
            joint.contains('gfxcapture') ||
            joint.contains('gdigrab') =>
      'Fenêtre programme introuvable. Rouvrir projection, '
          'puis relancer le direct.',
    _
        when joint.contains('dshow') ||
            joint.contains('directshow') ||
            joint.contains('device') =>
      'Caméra ou micro refusé. Fermer autre application, '
          'vérifier branchement, puis relancer.',
    _
        when joint.contains('mediafoundation') ||
            joint.contains('h264_mf') ||
            joint.contains('encoder') =>
      'Encodeur vidéo refusé. Relancer, secours logiciel automatique.',
    _ when joint.contains('option not found') =>
      'Commande direct incompatible. Mettre logiciel à jour, puis relancer.',
    _ =>
      'Direct refusé au démarrage. Vérifier source, clé, '
          'serveur et réseau, puis relancer.',
  };
  final detail = lignes.isEmpty ? '' : lignes.last.trim();
  final code = codeSortie == null ? '' : ' Code $codeSortie.';
  return detail.isEmpty ? '$cause$code' : '$cause$code Détail, $detail';
}

String expurgerJournalDirect(String texte, Iterable<String> secrets) {
  var propre = texte;
  for (final secret in secrets) {
    if (secret.trim().isEmpty) continue;
    propre = propre.replaceAll(secret.trim(), '•••');
    propre = propre.replaceAll(Uri.encodeComponent(secret.trim()), '•••');
  }
  propre = propre.replaceAllMapped(
    RegExp(r'rtmps?://[^\s\]]+', caseSensitive: false),
    (m) {
      final uri = Uri.tryParse(m.group(0)!);
      if (uri == null) return 'rtmps://•••';
      return '${uri.scheme}://${uri.host}/•••';
    },
  );
  return propre;
}

class BureauProgressionDirect {
  const BureauProgressionDirect({
    this.images = 0,
    this.fps = 0,
    this.debitKbps = 0,
    this.duree = Duration.zero,
    this.perdues = 0,
    this.octets = 0,
  });

  final int images;
  final double fps;
  final double debitKbps;
  final Duration duree;
  final int perdues;
  final int octets;

  /// Succès seulement image, octets et débit confirmés.
  bool get preuveEnvoi => images > 0 && octets > 0 && debitKbps > 0;

  static BureauProgressionDirect? depuisLigne(String ligne) {
    if (!ligne.contains('frame=')) return null;
    double nombre(String cle) {
      final m = RegExp('$cle=\\s*([0-9.]+)').firstMatch(ligne);
      return double.tryParse(m?.group(1) ?? '') ?? 0;
    }

    final temps = RegExp(r'time=(\d+):(\d+):(\d+(?:\.\d+)?)').firstMatch(ligne);
    final duree = temps == null
        ? Duration.zero
        : Duration(
            hours: int.parse(temps.group(1)!),
            minutes: int.parse(temps.group(2)!),
            milliseconds: (double.parse(temps.group(3)!) * 1000).round(),
          );
    final taille = RegExp(r'size=\s*([0-9.]+)\s*(B|KiB|MiB|GiB)')
        .firstMatch(ligne);
    final facteur = switch (taille?.group(2)) {
      'KiB' => 1024,
      'MiB' => 1024 * 1024,
      'GiB' => 1024 * 1024 * 1024,
      _ => 1,
    };
    return BureauProgressionDirect(
      images: nombre('frame').round(),
      fps: nombre('fps'),
      debitKbps: nombre('bitrate'),
      duree: duree,
      perdues: nombre('drop').round(),
      octets: ((double.tryParse(taille?.group(1) ?? '') ?? 0) * facteur)
          .round(),
    );
  }
}

class BureauAppareilsDirect {
  const BureauAppareilsDirect({
    this.cameras = const [],
    this.micros = const [],
  });

  final List<String> cameras;
  final List<String> micros;

  static BureauAppareilsDirect depuisSortieDshow(String sortie) {
    final cameras = <String>[];
    final micros = <String>[];
    var video = false;
    var audio = false;
    for (final ligne in sortie.split(RegExp(r'\r?\n'))) {
      final bas = ligne.toLowerCase();
      if (bas.contains('directshow video devices')) {
        video = true;
        audio = false;
        continue;
      }
      if (bas.contains('directshow audio devices')) {
        video = false;
        audio = true;
        continue;
      }
      final nom = RegExp(r'"([^"]+)"').firstMatch(ligne)?.group(1)?.trim();
      if (nom == null || nom.isEmpty || nom.startsWith('@device_')) continue;
      if (video && !cameras.contains(nom)) cameras.add(nom);
      if (audio && !micros.contains(nom)) micros.add(nom);
    }
    return BureauAppareilsDirect(cameras: cameras, micros: micros);
  }
}
