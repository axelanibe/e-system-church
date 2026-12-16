
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../config/app_theme.dart';
import '../models/temoignage.dart';
import '../state/app_state.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Page de publication (lot 3c) : un seul compositeur, zone de texte
/// et un seul média au choix, photo ou vidéo dans la galerie, audio
/// par fichier. Le témoignage part en attente de validation par
/// l'admin de l'église, jamais direct dans le fil. Texte seul accepté,
/// sans média. Modèle : Connexion Prophétique
/// (lib/temoignages.dart, CreationTemoignagePage), adapté : pas
/// d'enregistrement audio dans l'appli en V1 (audio par fichier
/// seulement — le magnétophone viendra avec les messages vocaux),
/// pas de compression photo (le serveur vérifie le type réel dans les
/// octets et refuse ce qui dépasse les plafonds).
class CreationTemoignageScreen extends StatefulWidget {
  const CreationTemoignageScreen({
    super.key,
    this.sansAppBar = false,
    this.onEnregistre,
  });

  /// Intégré dans l'onglet Enregistrer de Témoignages.
  final bool sansAppBar;
  final VoidCallback? onEnregistre;

  @override
  State<CreationTemoignageScreen> createState() =>
      _CreationTemoignageScreenState();
}

/// Un média choisi pour le témoignage : un seul à la fois, photo,
/// vidéo ou audio, avec sa durée quand elle est connue.
class _MediaTemoignage {
  const _MediaTemoignage({
    required this.nom,
    required this.octets,
    required this.type,
    required this.mime,
    this.duree,
  });

  final String nom;
  final Uint8List octets;
  final String type; // photo | video | audio
  final String mime;
  final Duration? duree;
}

class _CreationTemoignageScreenState extends State<CreationTemoignageScreen> {
  final _texteControleur = TextEditingController();
  final _demandeurControleur = TextEditingController();
  _MediaTemoignage? _media;
  bool _publicationEnCours = false;

  bool get _peutPublier =>
      !_publicationEnCours &&
      (_demandeurControleur.text.trim().isNotEmpty ||
          _texteControleur.text.trim().isNotEmpty ||
          _media != null);

  @override
  void dispose() {
    _texteControleur.dispose();
    _demandeurControleur.dispose();
    super.dispose();
  }

  String _mimeDepuisNom(String nom) {
    switch (nom.split('.').last.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'mp3':
        return 'audio/mpeg';
      case 'ogg':
        return 'audio/ogg';
      case 'wav':
        return 'audio/wav';
      default:
        return 'audio/mp4';
    }
  }

  String _typeDepuisMime(String mime) {
    if (mime.startsWith('image/')) return 'photo';
    if (mime.startsWith('video/')) return 'video';
    return 'audio';
  }

  /// Durée d'une vidéo, null quand elle ne peut pas être lue ou quand
  /// le chemin local est indisponible (web) : la vidéo est alors
  /// acceptée, le serveur ne vérifie pas la durée.
  Future<Duration?> _dureeVideo(String? chemin) async {
    if (chemin == null || chemin.isEmpty) return null;
    final controleur = VideoPlayerController.networkUrl(Uri.file(chemin));
    try {
      await controleur.initialize().timeout(const Duration(seconds: 10));
      return controleur.value.duration;
    } catch (_) {
      return null;
    } finally {
      await controleur.dispose();
    }
  }

  /// Durée d'un audio, null quand il ne peut pas être lu : il est
  /// alors refusé, comme un fichier abîmé.
  Future<Duration?> _dureeAudio(Uint8List octets, String mime) async {
    final lecteur = AudioPlayer();
    try {
      await lecteur
          .setAudioSource(
            AudioSource.uri(Uri.dataFromBytes(octets, mimeType: mime)),
          )
          .timeout(const Duration(seconds: 10));
      return lecteur.duration;
    } catch (_) {
      return null;
    } finally {
      await lecteur.dispose();
    }
  }

  void _erreur(String message) {
    if (mounted) showApiError(context, message);
  }

  /// Un seul accès galerie : photo ou vidéo selon la sélection.
  Future<void> _choisirGalerie(String typeVoulu) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions:
            typeVoulu == 'photo'
                ? const ['jpg', 'jpeg', 'png', 'webp']
                : const ['mp4', 'mov', 'webm'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final fichier = result.files.single;
      final octets = fichier.bytes;
      if (octets == null || !mounted) return;
      final mime = _mimeDepuisNom(fichier.name);
      final type = _typeDepuisMime(mime);
      if (type == 'photo') {
        if (octets.length > tailleMaxPhotoTemoignage) {
          _erreur('Photo trop volumineuse : 5 Mo au plus.');
          return;
        }
      } else {
        if (octets.length > tailleMaxVideoTemoignage) {
          _erreur('Vidéo trop volumineuse : 25 Mo au plus.');
          return;
        }
        final duree = await _dureeVideo(fichier.path);
        if (!mounted) return;
        if (duree != null && duree > dureeMaxVideoTemoignage) {
          _erreur('Vidéo trop longue : 60 secondes au plus.');
          return;
        }
        setState(
          () =>
              _media = _MediaTemoignage(
                nom: fichier.name,
                octets: octets,
                type: 'video',
                mime: mime,
                duree: duree,
              ),
        );
        return;
      }
      if (!mounted) return;
      setState(
        () =>
            _media = _MediaTemoignage(
              nom: fichier.name,
              octets: octets,
              type: 'photo',
              mime: mime,
            ),
      );
    } catch (_) {
      _erreur('Impossible de choisir le média.');
    }
  }

  /// Audio par sélecteur de fichier, m4a, mp3, ogg ou wav.
  Future<void> _choisirAudio() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['m4a', 'mp3', 'ogg', 'wav'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final fichier = result.files.single;
      final octets = fichier.bytes;
      if (octets == null || !mounted) return;
      if (octets.length > tailleMaxAudioTemoignage) {
        _erreur('Audio trop volumineux : 10 Mo au plus.');
        return;
      }
      final mime = _mimeDepuisNom(fichier.name);
      final duree = await _dureeAudio(octets, mime);
      if (!mounted) return;
      if (duree == null) {
        _erreur('Impossible de lire cet audio.');
        return;
      }
      if (duree > dureeMaxAudioTemoignage) {
        _erreur('Audio trop long : 5 minutes au plus.');
        return;
      }
      setState(
        () =>
            _media = _MediaTemoignage(
              nom: fichier.name,
              octets: octets,
              type: 'audio',
              mime: mime,
              duree: duree,
            ),
      );
    } catch (_) {
      _erreur('Impossible de choisir l’audio.');
    }
  }

  Future<void> _publier() async {
    final contenu = _texteControleur.text.trim();
    final demandeur = _demandeurControleur.text.trim();
    final media = _media;
    if ((demandeur.isEmpty && contenu.isEmpty && media == null) ||
        _publicationEnCours) {
      return;
    }
    // Aucun champ demandeur côté serveur. Le nom saisi par le
    // responsable part en tête du texte, rien n'est perdu.
    final texte = [
      if (demandeur.isNotEmpty) 'Demandeur : $demandeur',
      if (contenu.isNotEmpty) contenu,
    ].join('\n\n');
    setState(() => _publicationEnCours = true);
    try {
      await context.read<AppState>().api.publierTemoignage(
        texte: texte.isEmpty ? null : texte,
        mediaOctets: media?.octets,
        mediaNom: media?.nom,
        mediaMime: media?.mime,
      );
      if (!mounted) return;
      showSuccess(context, 'Demande enregistrée.');
      if (widget.onEnregistre != null) {
        _demandeurControleur.clear();
        _texteControleur.clear();
        setState(() => _media = null);
        widget.onEnregistre!();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _publicationEnCours = false);
    }
  }

  String _tailleEtDuree(_MediaTemoignage media) {
    final taille =
        '${(media.octets.length / 1024 / 1024).toStringAsFixed(1)} Mo';
    final duree = media.duree;
    if (duree == null) return taille;
    final minutes = duree.inMinutes;
    final secondes = duree.inSeconds % 60;
    final texteDuree =
        minutes > 0
            ? '$minutes min ${secondes.toString().padLeft(2, '0')} s'
            : '$secondes s';
    return '$taille · $texteDuree';
  }

  Widget _boutonMedia(String icone, String libelle, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconeLucide(nom: icone, taille: 20, couleur: PaletteEsc.bleu),
                const SizedBox(width: 6),
                Text(
                  libelle,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texte,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = _media;
    final corps = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (!context.read<AppState>().isMembre) ...[
          TextField(
            controller: _demandeurControleur,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Demandeur',
              hintText: 'Nom du demandeur',
              border: OutlineInputBorder(),
              filled: true,
              fillColor: PaletteEsc.blanc,
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _texteControleur,
          maxLines: 6,
          minLines: 3,
          maxLength: longueurMaxTexteTemoignage,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Contenu du témoignage, facultatif',
            hintText: 'Écris le témoignage',
            border: OutlineInputBorder(),
            filled: true,
            fillColor: PaletteEsc.blanc,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _boutonMedia('image', 'Photo', () => _choisirGalerie('photo')),
            const SizedBox(width: 8),
            _boutonMedia('video', 'Vidéo', () => _choisirGalerie('video')),
            const SizedBox(width: 8),
            _boutonMedia('mic', 'Audio', _choisirAudio),
          ],
        ),
        if (media != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (media.type == 'photo')
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(media.octets, fit: BoxFit.cover),
                  ),
                Row(
                  children: [
                    IconeLucide(
                      nom:
                          media.type == 'audio'
                              ? 'mic'
                              : media.type == 'video'
                              ? 'video'
                              : 'image',
                      taille: 22,
                      couleur: PaletteEsc.bleu,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            media.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte,
                            ),
                          ),
                          Text(
                            _tailleEtDuree(media),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _media = null),
                      child: const Text('Retirer'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _peutPublier ? _publier : null,
            style: FilledButton.styleFrom(
              backgroundColor: PaletteEsc.bleu,
              foregroundColor: PaletteEsc.blanc,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              _publicationEnCours ? 'Envoi…' : 'Envoyer ma demande',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
    if (widget.sansAppBar) return corps;
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Enregistrer'),
      ),
      body: corps,
    );
  }
}
