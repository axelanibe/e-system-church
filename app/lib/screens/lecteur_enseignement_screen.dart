import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/enseignement_audio.dart';
import '../utils/format.dart';

/// Lecteur d'un enseignement audio (lot 9). Blanc et bleu, retour
/// en mot, aucune flèche, boutons de 44 px minimum.
///
/// Arrière-plan, limite dite : just_audio est présent, mais aucun
/// plugin de lecture en arrière-plan (just_audio_background ou
/// audio_service) n'est installé dans l'application. L'écoute
/// continue donc application ouverte. L'écran le dit au membre.
class LecteurEnseignementScreen extends StatefulWidget {
  const LecteurEnseignementScreen({
    super.key,
    required this.enseignement,
    required this.urlAudio,
    required this.urlTelechargement,
  });

  final EnseignementAudio enseignement;

  /// Adresse d'écoute relayée par le serveur. Vide, état d'erreur.
  final String urlAudio;

  /// Adresse de téléchargement du fichier.
  final String urlTelechargement;

  @override
  State<LecteurEnseignementScreen> createState() =>
      _LecteurEnseignementScreenState();
}

class _LecteurEnseignementScreenState extends State<LecteurEnseignementScreen> {
  AudioPlayer? _lecteur;
  bool _erreur = false;
  double _vitesse = 1;

  @override
  void initState() {
    super.initState();
    if (widget.urlAudio.isEmpty) {
      _erreur = true;
      return;
    }
    _lecteur = AudioPlayer();
    _lecteur!
        .setAudioSource(AudioSource.uri(Uri.parse(widget.urlAudio)))
        .catchError((_) {
          if (mounted) setState(() => _erreur = true);
          return null;
        });
  }

  @override
  void dispose() {
    _lecteur?.dispose();
    super.dispose();
  }

  String _formater(Duration duree) {
    final heures = duree.inHours;
    final minutes = duree.inMinutes % 60;
    final secondes = duree.inSeconds % 60;
    final mm = heures > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
    final ss = secondes.toString().padLeft(2, '0');
    return heures > 0 ? '$heures:$mm:$ss' : '$mm:$ss';
  }

  Future<void> _telecharger() async {
    final uri = Uri.tryParse(widget.urlTelechargement);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _changerVitesse() {
    const vitesses = [1.0, 1.25, 1.5, 2.0, 0.75];
    final index = vitesses.indexOf(_vitesse);
    setState(() => _vitesse = vitesses[(index + 1) % vitesses.length]);
    _lecteur?.setSpeed(_vitesse);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.enseignement;
    final date = formatDateSeule(parseDate(e.datePredication));
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: PaletteEsc.bleu,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text(
                  'Retour',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: PaletteEsc.surface,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.headphones_outlined,
                  size: 44,
                  color: PaletteEsc.bleu,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              e.titre,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              [
                if (e.orateur != null && e.orateur!.isNotEmpty) e.orateur!,
                if (date != '—') date,
                if (e.dureeLisible.isNotEmpty) e.dureeLisible,
              ].join(' · '),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 32),
            if (_erreur)
              const Text(
                'Audio indisponible pour le moment. Réessayez plus tard.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  color: PaletteEsc.rouge,
                ),
              )
            else if (_lecteur != null)
              _controles(_lecteur!),
            const SizedBox(height: 32),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                onPressed: _telecharger,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Télécharger'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PaletteEsc.bleu,
                  side: const BorderSide(color: PaletteEsc.bordure),
                  minimumSize: const Size(44, 52),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Gardez l’application ouverte pendant l’écoute.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controles(AudioPlayer lecteur) {
    return Column(
      children: [
        StreamBuilder<Duration>(
          stream: lecteur.positionStream,
          builder: (context, snapshotPosition) {
            final position = snapshotPosition.data ?? Duration.zero;
            return StreamBuilder<Duration?>(
              stream: lecteur.durationStream,
              builder: (context, snapshotDuree) {
                final duree = snapshotDuree.data ?? Duration.zero;
                final maxMs = duree.inMilliseconds;
                return Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: PaletteEsc.bleu,
                        thumbColor: PaletteEsc.bleu,
                        inactiveTrackColor: PaletteEsc.boutonSecondaire,
                      ),
                      child: Slider(
                        value:
                            maxMs <= 0
                                ? 0
                                : position.inMilliseconds
                                    .clamp(0, maxMs)
                                    .toDouble(),
                        max: maxMs <= 0 ? 1 : maxMs.toDouble(),
                        onChanged:
                            maxMs <= 0
                                ? null
                                : (valeur) => lecteur.seek(
                                  Duration(milliseconds: valeur.round()),
                                ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formater(position),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                        Text(
                          _formater(duree),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _boutonRond(
              icone: Icons.replay_10_outlined,
              tooltip: 'Reculer de 15 secondes',
              onPressed: () async {
                final position = lecteur.position;
                final cible = position - const Duration(seconds: 15);
                await lecteur.seek(
                  cible < Duration.zero ? Duration.zero : cible,
                );
              },
            ),
            const SizedBox(width: 16),
            StreamBuilder<PlayerState>(
              stream: lecteur.playerStateStream,
              builder: (context, snapshot) {
                final enCours = snapshot.data?.playing ?? false;
                final termine =
                    snapshot.data?.processingState == ProcessingState.completed;
                return Material(
                  color: PaletteEsc.bleu,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      if (termine) {
                        await lecteur.seek(Duration.zero);
                        await lecteur.play();
                      } else if (enCours) {
                        await lecteur.pause();
                      } else {
                        await lecteur.play();
                      }
                    },
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: Icon(
                        enCours && !termine ? Icons.pause : Icons.play_arrow,
                        size: 36,
                        color: PaletteEsc.blanc,
                        semanticLabel: enCours ? 'Pause' : 'Écouter',
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 16),
            _boutonRond(
              icone: Icons.forward_10_outlined,
              tooltip: 'Avancer de 15 secondes',
              onPressed: () async {
                final duree = lecteur.duration ?? Duration.zero;
                final cible = lecteur.position + const Duration(seconds: 15);
                await lecteur.seek(cible > duree ? duree : cible);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: _changerVitesse,
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            foregroundColor: PaletteEsc.bleu,
          ),
          child: Text(
            'Vitesse ${_vitesse.toString().replaceAll('.', ',')}x',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _boutonRond({
    required IconData icone,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: PaletteEsc.boutonSecondaire,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icone, size: 26, color: PaletteEsc.texte),
          ),
        ),
      ),
    );
  }
}
