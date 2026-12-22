import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/activites.dart';
import '../models/enseignement_audio.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/organes_eglise.dart';
import 'register_screen.dart';
import '../config/icones_lucide.dart';
import 'login_plateforme_screen.dart';
import 'lecteur_enseignement_screen.dart';
import '../widgets/carte_accueil_eglises.dart';

/// Découvrir, visiteur public. Code église seul, activités
/// publiques en une seule liste, aucun doublon calendrier,
/// carte églises consenties après activités, enseignements
/// publics. Aucun membre, aucune finance, aucune messagerie.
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
    final code = normaliserCodeEntree(_codeController.text);
    _codeController.text = code;
    final type = typeCodeEntree(code);
    if (type == TypeCodeEntree.fidele) {
      setState(() => _erreur = 'Code fidèle. Utilise Rejoindre avec un code.');
      return;
    }
    if (type == TypeCodeEntree.annexe) {
      setState(() => _erreur = 'Code tutelle. Utilise Rejoindre avec un code.');
      return;
    }
    if (type != TypeCodeEntree.eglise) {
      setState(() => _erreur = 'Code inconnu, vérifie le code reçu.');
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
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Code inconnu, vérifie le code reçu.');
      }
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

  Widget _section(String titre, List<Widget> lignes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 2, 9),
          child: Text(
            titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: PaletteEsc.blanc,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: lignes),
        ),
      ],
    );
  }

  Widget _ligne({
    required String icone,
    required String titre,
    String? sousTitre,
    Widget? fin,
    VoidCallback? onTap,
    bool separateur = true,
  }) {
    return Column(
      children: [
        Material(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.bleuPale,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: icone,
                        taille: 20,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          titre,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (sousTitre != null && sousTitre.isNotEmpty)
                          Text(
                            sousTitre,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (fin != null) fin,
                ],
              ),
            ),
          ),
        ),
        if (separateur)
          const Padding(
            padding: EdgeInsets.only(left: 69),
            child: Divider(height: 1, color: PaletteEsc.ligne),
          ),
      ],
    );
  }

  Widget _vide(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 14.5,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ),
    );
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
      backgroundColor: PaletteEsc.surface,
      body: SafeArea(
        child: Column(
          children: [
            const BarreRetourConnexion(titre: 'Découvrir'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CarteConnexionMaquette(
                          auth: false,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ChampTexteConnexion(
                                controller: _codeController,
                                libelle: 'Code église',
                                aide: 'ESC-0000',
                                action: TextInputAction.done,
                                onSubmitted: (_) => _ouvrir(),
                              ),
                              if (_erreur != null)
                                ErreurConnexionMaquette(message: _erreur!),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        BoutonConnexionMaquette(
                          libelle: _chargement ? 'Ouverture…' : 'Ouvrir',
                          onPressed: _chargement ? null : _ouvrir,
                        ),
                        if (donnees != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: PaletteEsc.blanc,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: PaletteEsc.bleu,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Center(
                                    child: IconeLucide(
                                      nom: 'church',
                                      taille: 22,
                                      couleur: PaletteEsc.blanc,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${eglise['nom'] ?? ''}',
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                          color: PaletteEsc.texte,
                                        ),
                                      ),
                                      Text(
                                        [
                                              eglise['ville'],
                                              eglise['pays'],
                                              eglise['code'],
                                            ]
                                            .where(
                                              (v) =>
                                                  v != null &&
                                                  '$v'.trim().isNotEmpty,
                                            )
                                            .join(' · '),
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 12.5,
                                          color: PaletteEsc.texteSecondaire,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _section('Activités publiques', [
                            if (activites.isEmpty)
                              _vide('Aucune activité publique.')
                            else
                              for (var i = 0; i < activites.length; i++)
                                _ligne(
                                  icone: 'calendar',
                                  titre: activites[i].titre,
                                  sousTitre: [
                                    formatDate(activites[i].date),
                                    if ((activites[i].lieu ?? '').isNotEmpty)
                                      activites[i].lieu!,
                                    if ((activites[i].responsable ?? '')
                                        .isNotEmpty)
                                      activites[i].responsable!,
                                  ].join(' · '),
                                  separateur: i < activites.length - 1,
                                ),
                          ]),
                          const CarteAccueilEglises(public: true),
                          _section('Enseignements publics', [
                            if (enseignementsBruts.isEmpty)
                              _vide('Aucun enseignement public.')
                            else
                              for (
                                var i = 0;
                                i < enseignementsBruts.length;
                                i++
                              )
                                Builder(
                                  builder: (context) {
                                    final brut = enseignementsBruts[i];
                                    final enseignement =
                                        EnseignementAudio.fromJson(brut);
                                    final aVideo =
                                        '${brut['url_video'] ?? ''}'
                                            .trim()
                                            .isNotEmpty;
                                    final ecoutable =
                                        enseignement.aAudio ||
                                        '${brut['url_audio'] ?? ''}'
                                            .trim()
                                            .isNotEmpty;
                                    return _ligne(
                                      icone: 'headphones',
                                      titre: enseignement.titre,
                                      sousTitre: [
                                        if ((enseignement.orateur ?? '')
                                            .isNotEmpty)
                                          enseignement.orateur!,
                                        formatDateSeule(
                                          parseDate(
                                            enseignement.datePredication,
                                          ),
                                        ),
                                        if (enseignement
                                            .dureeLisible
                                            .isNotEmpty)
                                          enseignement.dureeLisible,
                                      ].join(' · '),
                                      fin:
                                          aVideo
                                              ? IconButton(
                                                tooltip: 'Vidéo',
                                                onPressed:
                                                    () => _ouvrirVideo(brut),
                                                icon: const IconeLucide(
                                                  nom: 'play',
                                                  taille: 22,
                                                  couleur: PaletteEsc.bleu,
                                                ),
                                              )
                                              : null,
                                      onTap:
                                          ecoutable
                                              ? () =>
                                                  _ecouter(enseignement, brut)
                                              : null,
                                      separateur:
                                          i < enseignementsBruts.length - 1,
                                    );
                                  },
                                ),
                          ]),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
