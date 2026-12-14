import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/activites.dart';
import '../models/enseignement_audio.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/logo_app.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/vitrine_esc.dart';
import 'lecteur_enseignement_screen.dart';

/// Visiteur public, maquette exacte.
/// Code église, activités publiques, calendrier public,
/// enseignements publics. Aucun membre, aucune finance,
/// aucune carte, aucune messagerie.
class VisiteurPublicScreen extends StatefulWidget {
  const VisiteurPublicScreen({super.key, this.codeInitial});

  final String? codeInitial;

  @override
  State<VisiteurPublicScreen> createState() => _VisiteurPublicScreenState();
}

class _VisiteurPublicScreenState extends State<VisiteurPublicScreen> {
  final _codeController = TextEditingController();
  bool _chargement = false;
  String? _erreur;
  Map<String, dynamic>? _donnees;
  String _code = '';

  @override
  void initState() {
    super.initState();
    final code = widget.codeInitial?.trim() ?? '';
    if (code.isNotEmpty) {
      _codeController.text = code.toUpperCase();
      WidgetsBinding.instance.addPostFrameCallback((_) => _ouvrir());
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _ouvrir() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _erreur = 'Code église requis.');
      return;
    }
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final donnees = await context.read<AppState>().api.getVisiteurPublic(
        code,
      );
      if (!mounted) return;
      setState(() {
        _code = code;
        _donnees = donnees;
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurSimple(e));
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  List<Map<String, dynamic>> _cartes(String cle) =>
      ((_donnees?[cle] as List<dynamic>?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  void _ecouter(EnseignementAudio enseignement, Map<String, dynamic> brut) {
    final api = context.read<AppState>().api;
    final urlExterne = '${brut['url_audio'] ?? ''}'.trim();
    final url =
        enseignement.aAudio
            ? api.urlAudioPublic(_code, enseignement.id)
            : urlExterne;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => LecteurEnseignementScreen(
              enseignement: enseignement,
              urlAudio: url,
              urlTelechargement: url,
            ),
      ),
    );
  }

  Future<void> _ouvrirVideo(Map<String, dynamic> brut) async {
    final url = Uri.tryParse('${brut['url_video'] ?? ''}'.trim());
    if (url == null) return;
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final donnees = _donnees;
    final eglise =
        donnees?['eglise'] is Map
            ? Map<String, dynamic>.from(donnees!['eglise'] as Map)
            : const <String, dynamic>{};
    final activites = _cartes('activites').map(Activite.fromJson).toList();
    final enseignementsBruts = _cartes('enseignements');
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Row(
          children: [
            LogoAccueilMaquette(child: LogoApp(taille: 38)),
            SizedBox(width: 9),
            Text('Découvrir'),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const MaquetteTitreEcran(titre: 'Découvrir une église'),
            ChampEsc(
              controller: _codeController,
              libelle: 'Code église',
              aide: 'ESC-0000',
              capitalisation: TextCapitalization.characters,
              action: TextInputAction.done,
              onSubmitted: (_) => _ouvrir(),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _chargement ? null : _ouvrir,
              style: FilledButton.styleFrom(
                backgroundColor: MaquetteTokens.bleu,
                minimumSize: const Size(44, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(_chargement ? 'Ouverture…' : 'Ouvrir'),
            ),
            if (_erreur != null) ...[
              const SizedBox(height: 12),
              Text(
                _erreur!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: PaletteEsc.rouge,
                ),
              ),
            ],
            if (donnees != null) ...[
              const SizedBox(height: 24),
              MaquetteNomUneLigne(
                texte: '${eglise['nom'] ?? ''}',
                style: MaquetteTokens.texte(taille: 22, poids: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  eglise['ville'],
                  eglise['pays'],
                  eglise['code'],
                ].where((v) => v != null && '$v'.trim().isNotEmpty).join(' · '),
                style: MaquetteTokens.texte(
                  taille: 14,
                  couleur: MaquetteTokens.gris,
                ),
              ),
              const SizedBox(height: 24),
              const MaquetteTitreSection(titre: 'Activités publiques'),
              if (activites.isEmpty)
                const EtatVideEsc(message: 'Aucune activité publique.')
              else
                for (final activite in activites)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.calendar_month_outlined,
                      color: PaletteEsc.bleu,
                    ),
                    title: Text(activite.titre),
                    subtitle: Text(
                      [
                        formatDate(activite.date),
                        if ((activite.lieu ?? '').isNotEmpty) activite.lieu!,
                        if ((activite.responsable ?? '').isNotEmpty)
                          activite.responsable!,
                      ].join(' · '),
                    ),
                  ),
              const SizedBox(height: 20),
              const MaquetteTitreSection(titre: 'Calendrier public'),
              if (activites.isEmpty)
                const EtatVideEsc(message: 'Aucune date publique.')
              else
                for (final activite in activites)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(formatDate(activite.date)),
                    subtitle: Text(activite.titre),
                  ),
              const SizedBox(height: 20),
              const MaquetteTitreSection(titre: 'Enseignements publics'),
              if (enseignementsBruts.isEmpty)
                const EtatVideEsc(message: 'Aucun enseignement public.')
              else
                for (final brut in enseignementsBruts)
                  Builder(
                    builder: (context) {
                      final enseignement = EnseignementAudio.fromJson(brut);
                      final aVideo =
                          '${brut['url_video'] ?? ''}'.trim().isNotEmpty;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.headphones_outlined,
                          color: PaletteEsc.bleu,
                        ),
                        title: Text(enseignement.titre),
                        subtitle: Text(
                          [
                            if ((enseignement.orateur ?? '').isNotEmpty)
                              enseignement.orateur!,
                            formatDateSeule(
                              parseDate(enseignement.datePredication),
                            ),
                            if (enseignement.dureeLisible.isNotEmpty)
                              enseignement.dureeLisible,
                          ].join(' · '),
                        ),
                        trailing:
                            aVideo
                                ? IconButton(
                                  tooltip: 'Vidéo',
                                  onPressed: () => _ouvrirVideo(brut),
                                  icon: const Icon(Icons.play_circle_outline),
                                )
                                : null,
                        onTap:
                            enseignement.aAudio ||
                                    '${brut['url_audio'] ?? ''}'
                                        .trim()
                                        .isNotEmpty
                                ? () => _ecouter(enseignement, brut)
                                : null,
                      );
                    },
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
