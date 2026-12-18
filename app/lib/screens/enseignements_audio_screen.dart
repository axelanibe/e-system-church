import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../models/enseignement_audio.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../maquette/tokens.dart';
import '../widgets/vitrine_esc.dart';
import '../config/icones_lucide.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import 'abonnement_screen.dart';
import 'messagerie_signalement.dart';
import 'lecteur_enseignement_screen.dart';

/// Enseignements audio (lot 9). L'église publie, le membre écoute
/// et télécharge. Blanc et bleu, retour en mot, aucune flèche,
/// boutons de 44 px minimum.
///
/// Accès membre : liste des publiés seulement, le serveur filtre.
/// Admin et responsable de culte : quota, publication, file en
/// attente. Modération et suppression : admin seul, le serveur
/// refuse les autres rôles.
class EnseignementsAudioScreen extends StatefulWidget {
  const EnseignementsAudioScreen({super.key});

  @override
  State<EnseignementsAudioScreen> createState() =>
      _EnseignementsAudioScreenState();
}

class _EnseignementsAudioScreenState extends State<EnseignementsAudioScreen> {
  late Future<EnseignementsAudioPage> _donneesFuture;
  bool _actionEnCours = false;
  final _rechercheController = TextEditingController();
  String _recherche = '';
  String _filtre = 'tous';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  bool get _surIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool _correspond(EnseignementAudio e) {
    final q = _recherche.trim().toLowerCase();
    if (q.isEmpty) return true;
    return e.titre.toLowerCase().contains(q) ||
        (e.orateur ?? '').toLowerCase().contains(q);
  }

  Future<void> _telecharger(EnseignementAudio e) async {
    final uri = Uri.tryParse(
      context.read<AppState>().api.urlTelechargementEnseignement(e),
    );
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _signaler(EnseignementAudio e) {
    return ouvrirFeuilleSignalement(
      context,
      api: context.read<AppState>().api,
      targetType: 'enseignement',
      targetId: e.id,
    );
  }

  @override
  void initState() {
    super.initState();
    _donneesFuture = context.read<AppState>().api.getEnseignementsAudio();
  }

  void _recharger() {
    setState(() {
      _donneesFuture = context.read<AppState>().api.getEnseignementsAudio();
    });
  }

  Future<void> _publier() async {
    final publie = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const PublierEnseignementScreen()),
    );
    if (publie == true) _recharger();
  }

  void _ecouter(EnseignementAudio enseignement) {
    final api = context.read<AppState>().api;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => LecteurEnseignementScreen(
              enseignement: enseignement,
              urlAudio: api.urlAudioEnseignement(enseignement),
              urlTelechargement: api.urlTelechargementEnseignement(
                enseignement,
              ),
            ),
      ),
    );
  }

  Future<void> _moderer(EnseignementAudio e, String statut) async {
    if (_actionEnCours) return;
    setState(() => _actionEnCours = true);
    try {
      await context.read<AppState>().api.modererEnseignementAudio(e.id, statut);
      if (mounted) {
        showSuccess(
          context,
          statut == 'publie'
              ? 'Enseignement publié, visible des membres.'
              : 'Enseignement retiré, masqué aux membres.',
        );
      }
      _recharger();
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  Future<void> _visibilite(EnseignementAudio e) async {
    if (_actionEnCours) return;
    setState(() => _actionEnCours = true);
    try {
      final cible = e.public ? 'membres' : 'public';
      await context.read<AppState>().api.setVisibiliteEnseignementAudio(
        e.id,
        cible,
      );
      if (mounted) {
        showSuccess(
          context,
          cible == 'public' ? 'Enseignement public.' : 'Enseignement membres.',
        );
      }
      _recharger();
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  Future<void> _supprimer(EnseignementAudio e) async {
    final confirmer = await confirmDelete(
      context,
      'Supprimer définitivement « ${e.titre} » ? '
      'Le fichier audio sera aussi supprimé.',
    );
    if (!confirmer || !mounted) return;
    setState(() => _actionEnCours = true);
    try {
      await context.read<AppState>().api.supprimerEnseignementAudio(e.id);
      if (mounted) showSuccess(context, 'Enseignement supprimé.');
      _recharger();
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final gestionnaire = state.canManageMembers;
    final admin = state.isAdmin;
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      body: SafeArea(
        child: FutureBuilder<EnseignementsAudioPage>(
          future: _donneesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: PaletteEsc.bleu),
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _retour(context),
                    const SizedBox(height: 24),
                    const EtatVideEsc(message: 'Impossible de charger.'),
                    const SizedBox(height: 16),
                    BoutonSmartFidele(
                      icone: 'refresh-cw',
                      label: 'Réessayer',
                      onPressed: _recharger,
                    ),
                  ],
                ),
              );
            }
            final donnees = snapshot.data ?? const EnseignementsAudioPage();
            final enAttente =
                donnees.items
                    .where((e) => e.enAttente && _correspond(e))
                    .toList();
            final publies =
                donnees.items.where((e) => e.publie && _correspond(e)).toList();
            final retires =
                donnees.items.where((e) => e.retire && _correspond(e)).toList();
            return RefreshIndicator(
              color: PaletteEsc.bleu,
              onRefresh: () async => _recharger(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 102),
                children: [
                  Row(
                    children: [
                      _retour(context),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Enseignements',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      ),
                      if (gestionnaire) ...[
                        IconButton(
                          tooltip: 'Nouvel enseignement',
                          onPressed:
                              donnees.stockageDisponible ? _publier : null,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const IconeLucide(
                            nom: 'plus',
                            taille: 24,
                            couleur: PaletteEsc.texte,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Plus d’actions',
                          onPressed: () => _menuEnseignements(donnees, admin),
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const IconeLucide(
                            nom: 'more-horizontal',
                            taille: 24,
                            couleur: PaletteEsc.texte,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  RechercheMaquette(
                    controller: _rechercheController,
                    libelleAccessible: 'Rechercher un enseignement',
                    onChanged: (v) => setState(() => _recherche = v),
                  ),
                  const SizedBox(height: 10),
                  // Filtres sur une seule ligne défilante, compteurs
                  // ici seulement, jamais répétés en titre de section.
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _puce('tous', 'Tous', donnees.items.length),
                        const SizedBox(width: 8),
                        _puce('publies', 'Publiés', publies.length),
                        if (gestionnaire) ...[
                          const SizedBox(width: 8),
                          _puce('a_moderer', 'À modérer', enAttente.length),
                          const SizedBox(width: 8),
                          _puce('retires', 'Retirés', retires.length),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Titre de section seulement en vue Tous, sans
                  // compteur. Filtre choisi, la puce dit déjà tout.
                  if ((_filtre == 'tous' || _filtre == 'a_moderer') &&
                      (enAttente.isNotEmpty || _filtre == 'a_moderer')) ...[
                    if (_filtre == 'tous' && enAttente.isNotEmpty)
                      const _TitreSectionCompact(titre: 'À modérer'),
                    if (enAttente.isEmpty)
                      const _VideCompact(message: 'Aucun enseignement.'),
                    for (final e in enAttente)
                      _ligne(e, section: 'a_moderer', admin: admin),
                  ],
                  if (_filtre == 'tous' || _filtre == 'publies') ...[
                    if (_filtre == 'tous' &&
                        (enAttente.isNotEmpty || retires.isNotEmpty))
                      const _TitreSectionCompact(titre: 'Publiés'),
                    if (publies.isEmpty)
                      const _VideCompact(message: 'Aucun enseignement.'),
                    for (final e in publies)
                      _ligne(e, section: 'publies', admin: admin),
                  ],
                  if ((_filtre == 'tous' || _filtre == 'retires') &&
                      (retires.isNotEmpty || _filtre == 'retires')) ...[
                    if (_filtre == 'tous' && retires.isNotEmpty)
                      const _TitreSectionCompact(titre: 'Retirés'),
                    if (retires.isEmpty)
                      const _VideCompact(message: 'Aucun enseignement.'),
                    for (final e in retires)
                      _ligne(e, section: 'retires', admin: admin),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _puce(String valeur, String libelle, int nombre) {
    final choisi = _filtre == valeur;
    return Material(
      color: choisi ? PaletteEsc.bleu : MaquetteTokens.blanc,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _filtre = valeur),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            '$libelle · $nombre',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: choisi ? PaletteEsc.blanc : PaletteEsc.texteSecondaire,
            ),
          ),
        ),
      ),
    );
  }

  /// Stockage et création rangés en trois points.
  Future<void> _menuEnseignements(
    EnseignementsAudioPage donnees,
    bool admin,
  ) async {
    final quota = donnees.quota;
    final choix = await showModalBottomSheet<String>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enseignements',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LigneMaquette(
                    icone: 'plus',
                    titre: 'Nouvel enseignement',
                    onTap: () => Navigator.of(ctx).pop('nouveau'),
                  ),
                  LigneMaquette(
                    icone: 'hard-drive',
                    titre: 'Stockage partagé',
                    valeur:
                        '${tailleAudioLisible(quota.utiliseOctets)} / ${tailleAudioLisible(quota.poolActifOctets)}',
                    separateur: false,
                    onTap: () => Navigator.of(ctx).pop('stockage'),
                  ),
                ],
              ),
            ),
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'nouveau') {
      if (donnees.stockageDisponible) await _publier();
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: _carteStockage(donnees, admin: admin),
            ),
          ),
    );
  }

  Widget _retour(BuildContext context) {
    return Align(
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
    );
  }

  Widget _carteStockage(EnseignementsAudioPage donnees, {required bool admin}) {
    final quota = donnees.quota;
    final couleurJauge = quota.alerte80 ? PaletteEsc.rouge : PaletteEsc.bleu;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Stockage partagé',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              if (!_surIos && quota.estMere)
                TextButton(
                  onPressed:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AbonnementScreen(),
                        ),
                      ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: PaletteEsc.bleu,
                  ),
                  child: const Text('Augmenter'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: quota.partUtilisee,
              minHeight: 8,
              backgroundColor: PaletteEsc.boutonSecondaire,
              color: couleurJauge,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${tailleAudioLisible(quota.utiliseOctets)} sur '
            '${tailleAudioLisible(quota.poolActifOctets)}',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          for (final eglise in quota.detailEglises)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${eglise.nom} · ${tailleAudioLisible(eglise.utiliseOctets)}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  if (admin && quota.estMere && !eglise.estMere)
                    TextButton(
                      onPressed:
                          _actionEnCours ? null : () => _poserLimite(eglise),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        foregroundColor: PaletteEsc.bleu,
                      ),
                      child: const Text('Limite'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _poserLimite(EglisePoolDetail eglise) async {
    final controller = TextEditingController(
      text:
          eglise.limiteOctets == null
              ? ''
              : (eglise.limiteOctets! / octetsParGo)
                  .toStringAsFixed(1)
                  .replaceAll('.', ',')
                  .replaceAll(',0', ''),
    );
    final choix = await showDialog<String>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              'Limite de ${eglise.nom}',
              style: const TextStyle(fontSize: 17),
            ),
            content: TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Limite en Go',
                helperText: 'Vide, aucune limite propre.',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Annuler'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop('retirer'),
                child: const Text('Retirer la limite'),
              ),
              FilledButton(
                onPressed:
                    () => Navigator.of(dialogContext).pop(controller.text),
                child: const Text('Poser'),
              ),
            ],
          ),
    );
    controller.dispose();
    if (choix == null || !mounted) return;
    int? limiteOctets;
    if (choix != 'retirer' && choix.trim().isNotEmpty) {
      final go = double.tryParse(choix.trim().replaceAll(',', '.'));
      if (go == null || go <= 0) {
        showApiError(context, 'Limite illisible. Saisissez un nombre de Go.');
        return;
      }
      limiteOctets = (go * octetsParGo).round();
    }
    setState(() => _actionEnCours = true);
    try {
      await context.read<AppState>().api.poserLimiteAnnexeAudio(
        eglise.churchId,
        limiteOctets,
      );
      if (mounted) {
        showSuccess(
          context,
          limiteOctets == null
              ? 'Limite retirée pour ${eglise.nom}.'
              : 'Limite posée pour ${eglise.nom}.',
        );
      }
      _recharger();
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  /// Lecture seule visible. Télécharger, signaler et actions
  /// admin rangés en trois points.
  Widget _ligne(
    EnseignementAudio e, {
    required String section,
    required bool admin,
  }) {
    final date = formatDateSeule(parseDate(e.datePredication));
    final sousTitre = [
      if (e.orateur != null && e.orateur!.isNotEmpty) e.orateur!,
      if (date != '—') date,
      if (e.dureeLisible.isNotEmpty) e.dureeLisible,
      if (e.audioTailleOctets != null) tailleAudioLisible(e.audioTailleOctets!),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _ecouter(e),
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: PaletteEsc.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    color: PaletteEsc.bleu,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        e.titre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      if (sousTitre.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sousTitre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Plus d’actions',
                  icon: const IconeLucide(
                    nom: 'more-horizontal',
                    taille: 22,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                  onSelected: (v) {
                    switch (v) {
                      case 'telecharger':
                        _telecharger(e);
                      case 'signaler':
                        _signaler(e);
                      case 'approuver':
                      case 'remettre':
                        _moderer(e, 'publie');
                      case 'retirer':
                        _moderer(e, 'retire');
                      case 'visibilite':
                        _visibilite(e);
                      case 'supprimer':
                        _supprimer(e);
                    }
                  },
                  itemBuilder:
                      (_) => [
                        const PopupMenuItem(
                          value: 'telecharger',
                          child: Text('Télécharger'),
                        ),
                        const PopupMenuItem(
                          value: 'signaler',
                          child: Text('Signaler'),
                        ),
                        if (admin && section == 'a_moderer')
                          const PopupMenuItem(
                            value: 'approuver',
                            child: Text('Approuver'),
                          ),
                        if (admin && section == 'publies')
                          PopupMenuItem(
                            value: 'visibilite',
                            child: Text(e.public ? 'Membres' : 'Public'),
                          ),
                        if (admin && section != 'retires')
                          const PopupMenuItem(
                            value: 'retirer',
                            child: Text('Retirer'),
                          ),
                        if (admin && section == 'retires')
                          const PopupMenuItem(
                            value: 'remettre',
                            child: Text('Remettre'),
                          ),
                        if (admin)
                          const PopupMenuItem(
                            value: 'supprimer',
                            child: Text('Supprimer'),
                          ),
                      ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Titre de section compact, sans compteur doublé.
class _TitreSectionCompact extends StatelessWidget {
  final String titre;
  const _TitreSectionCompact({required this.titre});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
      child: Text(
        titre,
        maxLines: 1,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.texte,
        ),
      ),
    );
  }
}

/// Vide compact, une carte basse, aucun grand blanc.
class _VideCompact extends StatelessWidget {
  final String message;
  const _VideCompact({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
    );
  }
}

/// Publication d'un enseignement audio. Titre, orateur, date,
/// fichier MP3, M4A, OGG ou WAV, 50 Mo maximum. Aucune
/// compression dans l'application, la limite tient lieu de règle,
/// le serveur vérifie le format réel et le quota.
class PublierEnseignementScreen extends StatefulWidget {
  const PublierEnseignementScreen({super.key});

  @override
  State<PublierEnseignementScreen> createState() =>
      _PublierEnseignementScreenState();
}

class _PublierEnseignementScreenState extends State<PublierEnseignementScreen> {
  static const int _tailleMaxOctets = 50 * 1024 * 1024;

  final _titreController = TextEditingController();
  final _orateurController = TextEditingController();
  DateTime _date = DateTime.now();
  String? _nomFichier;
  Uint8List? _octets;
  int? _dureeSecondes;
  bool _envoiEnCours = false;
  String _visibilite = 'membres';

  @override
  void dispose() {
    _titreController.dispose();
    _orateurController.dispose();
    super.dispose();
  }

  String get _dateIso =>
      '${_date.year.toString().padLeft(4, '0')}-'
      '${_date.month.toString().padLeft(2, '0')}-'
      '${_date.day.toString().padLeft(2, '0')}';

  Future<void> _choisirDate() async {
    final choisie = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (choisie != null && mounted) setState(() => _date = choisie);
  }

  Future<void> _choisirFichier() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'm4a', 'ogg', 'wav'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final fichier = result.files.single;
      final octets = fichier.bytes;
      if (octets == null || !mounted) return;
      if (octets.length > _tailleMaxOctets) {
        showApiError(
          context,
          'Fichier trop lourd. 50 Mo maximum. '
          'Un MP3 voix à 64 kbit/s mono suffit pour un enseignement.',
        );
        return;
      }
      final duree = await _mesurerDuree(octets, fichier.name);
      if (!mounted) return;
      setState(() {
        _nomFichier = fichier.name;
        _octets = octets;
        _dureeSecondes = duree;
      });
    } catch (_) {
      if (mounted) {
        showApiError(context, 'Impossible de choisir le fichier audio.');
      }
    }
  }

  /// Durée mesurée sur le fichier choisi, comme les témoignages.
  /// Null quand la mesure échoue, la publication reste possible,
  /// le lecteur affichera la durée réelle à l'écoute.
  Future<int?> _mesurerDuree(Uint8List octets, String nom) async {
    final extension = nom.split('.').last.toLowerCase();
    final mime = switch (extension) {
      'm4a' => 'audio/x-m4a',
      'ogg' => 'audio/ogg',
      'wav' => 'audio/wav',
      _ => 'audio/mpeg',
    };
    final lecteur = AudioPlayer();
    try {
      await lecteur
          .setAudioSource(
            AudioSource.uri(Uri.dataFromBytes(octets, mimeType: mime)),
          )
          .timeout(const Duration(seconds: 15));
      final duree = lecteur.duration;
      return duree == null || duree.inSeconds <= 0 ? null : duree.inSeconds;
    } catch (_) {
      return null;
    } finally {
      await lecteur.dispose();
    }
  }

  Future<void> _envoyer() async {
    final titre = _titreController.text.trim();
    if (titre.length < 2) {
      showApiError(context, 'Le titre est requis.');
      return;
    }
    final octets = _octets;
    if (octets == null) {
      showApiError(context, 'Choisissez le fichier audio.');
      return;
    }
    setState(() => _envoiEnCours = true);
    try {
      final enseignement = await context
          .read<AppState>()
          .api
          .publierEnseignementAudio(
            titre: titre,
            datePredication: _dateIso,
            orateur: _orateurController.text.trim(),
            dureeSecondes: _dureeSecondes,
            audioBase64: base64Encode(octets),
            visibilite: _visibilite,
          );
      if (!mounted) return;
      showSuccess(
        context,
        enseignement.enAttente
            ? 'Enseignement déposé. Il attend la validation de l’admin.'
            : 'Enseignement publié, visible des membres.',
      );
      Navigator.of(context).pop(true);
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _envoiEnCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final octets = _octets;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 102),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed:
                    _envoiEnCours
                        ? null
                        : () => Navigator.of(context).maybePop(),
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
            const SizedBox(height: 8),
            const Text(
              'Publier un enseignement',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _titreController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Titre',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _orateurController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Orateur',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 56,
              child: OutlinedButton(
                onPressed: _choisirDate,
                style: OutlinedButton.styleFrom(
                  foregroundColor: PaletteEsc.texte,
                  side: const BorderSide(color: PaletteEsc.bordure),
                  alignment: Alignment.centerLeft,
                  minimumSize: const Size(44, 56),
                ),
                child: Text(
                  'Date : ${formatDateSeule(_date)}',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 56,
              child: OutlinedButton.icon(
                onPressed: _envoiEnCours ? null : _choisirFichier,
                icon: const Icon(Icons.audio_file_outlined),
                label: Text(
                  _nomFichier ?? 'Choisir le fichier audio',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PaletteEsc.bleu,
                  side: const BorderSide(color: PaletteEsc.bordure),
                  minimumSize: const Size(44, 56),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              octets == null
                  ? 'MP3, M4A, OGG ou WAV, 50 Mo maximum. '
                      'Un MP3 voix à 64 kbit/s mono suffit.'
                  : '${tailleAudioLisible(octets.length)}'
                      '${_dureeSecondes == null ? '' : ', durée mesurée'}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 24),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'membres', label: Text('Membres')),
                ButtonSegment(value: 'public', label: Text('Public')),
              ],
              selected: {_visibilite},
              onSelectionChanged:
                  _envoiEnCours
                      ? null
                      : (v) => setState(() => _visibilite = v.first),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _envoiEnCours ? null : _envoyer,
                style: FilledButton.styleFrom(
                  backgroundColor: PaletteEsc.bleu,
                  minimumSize: const Size(44, 52),
                ),
                child: Text(_envoiEnCours ? 'Publication en cours' : 'Publier'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
