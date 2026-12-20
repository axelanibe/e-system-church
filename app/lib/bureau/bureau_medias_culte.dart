import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'bureau_projection_modele.dart';

/// Médias église locaux, hors ligne. Chemins gardés sur cet
/// ordinateur seulement, aucun envoi serveur sans accord.

const extensionsPhoto = <String>{'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'};
const extensionsVideo = <String>{
  'mp4',
  'm4v',
  'mov',
  'webm',
  'mkv',
  'avi',
  'wmv',
};

String extensionMedia(String chemin) {
  final nom = chemin.split(RegExp(r'[/\\]')).last;
  final point = nom.lastIndexOf('.');
  return point < 0 ? '' : nom.substring(point + 1).toLowerCase();
}

bool estPhotoMedia(String chemin) =>
    extensionsPhoto.contains(extensionMedia(chemin));

bool estVideoMedia(String chemin) =>
    extensionsVideo.contains(extensionMedia(chemin));

bool estMediaAccepte(String chemin) =>
    estPhotoMedia(chemin) || estVideoMedia(chemin);

String nomMedia(String chemin) => chemin.split(RegExp(r'[/\\]')).last;

class BureauMediaLocal {
  const BureauMediaLocal({required this.chemin, this.taille = 0});

  final String chemin;
  final int taille;

  String get nom => nomMedia(chemin);
  bool get video => estVideoMedia(chemin);

  BureauDiapo versDiapo() => BureauDiapo(
    type: video ? BureauDiapoType.video : BureauDiapoType.photo,
    titre: nom,
    cheminMedia: chemin,
    dureeSecondes: video ? 0 : 8,
  );

  Map<String, dynamic> toJson() => {'chemin': chemin, 'taille': taille};

  factory BureauMediaLocal.fromJson(Map<String, dynamic> json) =>
      BureauMediaLocal(
        chemin: json['chemin']?.toString() ?? '',
        taille: (json['taille'] as num?)?.toInt() ?? 0,
      );
}

/// Image suivante décodée avant son tour, transition sans attente.
/// Vidéo non préchargée, mémoire et stabilité d'abord.
Future<void> preparerImageProjection(
  BuildContext context,
  BureauDiapo diapo,
) async {
  if (kIsWeb ||
      diapo.type != BureauDiapoType.photo ||
      diapo.cheminMedia.isEmpty) {
    return;
  }
  try {
    await precacheImage(FileImage(File(diapo.cheminMedia)), context);
  } catch (_) {}
}

/// Rendu plein écran photo ou vidéo, aperçu et télévision.
class BureauRenduMedia extends StatelessWidget {
  const BureauRenduMedia({
    super.key,
    required this.diapo,
    this.qualite = BureauQualiteProjection.auto,
  });

  final BureauDiapo diapo;
  final BureauQualiteProjection qualite;

  @override
  Widget build(BuildContext context) {
    if (diapo.type == BureauDiapoType.video) {
      return _RenduVideo(diapo: diapo);
    }
    if (kIsWeb || diapo.cheminMedia.isEmpty) {
      return _mediaIndisponible(diapo.titre);
    }
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final largeurDecode = qualite.largeurDecodePhoto(
            largeurEcranPhysique: (contraintes.maxWidth * dpr).round(),
          );
          final fichier = File(diapo.cheminMedia);
          return Stack(
            fit: StackFit.expand,
            children: [
              // Fond flou même image, aucun étirement image principale.
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Image.file(
                  fichier,
                  fit: BoxFit.cover,
                  cacheWidth: 320,
                  errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
                ),
              ),
              const ColoredBox(color: Color(0x66000000)),
              Image.file(
            fichier,
            key: const ValueKey('sortie-photo'),
            fit: BoxFit.contain,
            alignment: Alignment.center,
            // Auto écran physique, Max source, aucun faux natif.
            cacheWidth: largeurDecode <= 0 ? null : largeurDecode,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _mediaIndisponible(diapo.titre),
              ),
            ],
          );
        },
      ),
    );
  }
}

Widget _mediaIndisponible(String titre) => ColoredBox(
  color: const Color(0xFF07162E),
  child: Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.perm_media_rounded,
            color: Color(0xFF7FB2FF),
            size: 44,
          ),
          const SizedBox(height: 12),
          Text(
            titre.isEmpty ? 'Média introuvable' : titre,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Fichier local introuvable sur cet ordinateur.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFD7E5FF), fontSize: 14),
          ),
        ],
      ),
    ),
  ),
);

class _RenduVideo extends StatefulWidget {
  const _RenduVideo({required this.diapo});

  final BureauDiapo diapo;

  @override
  State<_RenduVideo> createState() => _RenduVideoState();
}

class _RenduVideoState extends State<_RenduVideo> {
  VideoPlayerController? _controleur;
  bool _erreur = false;

  @override
  void initState() {
    super.initState();
    _demarrer();
  }

  @override
  void didUpdateWidget(_RenduVideo ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.diapo.cheminMedia != widget.diapo.cheminMedia) {
      _demarrer();
    } else {
      _appliquer();
    }
  }

  Future<void> _demarrer() async {
    final ancien = _controleur;
    _controleur = null;
    await ancien?.dispose();
    if (kIsWeb || widget.diapo.cheminMedia.isEmpty) {
      if (mounted) setState(() => _erreur = true);
      return;
    }
    final controleur = VideoPlayerController.file(
      File(widget.diapo.cheminMedia),
    );
    _controleur = controleur;
    try {
      await controleur.initialize();
      await _appliquer();
      if (mounted) setState(() => _erreur = false);
    } catch (_) {
      if (mounted) setState(() => _erreur = true);
    }
  }

  Future<void> _appliquer() async {
    final controleur = _controleur;
    if (controleur == null || !controleur.value.isInitialized) return;
    await controleur.setLooping(widget.diapo.mediaBoucle);
    await controleur.setVolume(widget.diapo.mediaVolume);
    if (widget.diapo.mediaLecture) {
      await controleur.play();
    } else {
      await controleur.pause();
    }
  }

  @override
  void dispose() {
    _controleur?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controleur = _controleur;
    if (_erreur) return _mediaIndisponible(widget.diapo.titre);
    if (controleur == null || !controleur.value.isInitialized) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFF7FB2FF)),
        ),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio:
              controleur.value.aspectRatio == 0
                  ? 16 / 9
                  : controleur.value.aspectRatio,
          child: VideoPlayer(controleur, key: const ValueKey('sortie-video')),
        ),
      ),
    );
  }
}
