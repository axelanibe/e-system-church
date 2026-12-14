import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/enseignement_audio.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/vitrine_esc.dart';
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
      backgroundColor: PaletteEsc.blanc,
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
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _recharger,
                        child: const Text('Réessayer'),
                      ),
                    ),
                  ],
                ),
              );
            }
            final donnees = snapshot.data ?? const EnseignementsAudioPage();
            final enAttente = donnees.items.where((e) => e.enAttente).toList();
            final publies = donnees.items.where((e) => e.publie).toList();
            final retires = donnees.items.where((e) => e.retire).toList();
            return RefreshIndicator(
              color: PaletteEsc.bleu,
              onRefresh: () async => _recharger(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _retour(context),
                  const SizedBox(height: 8),
                  const Text(
                    'Enseignements',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  if (gestionnaire) ...[
                    const SizedBox(height: 16),
                    _carteQuota(donnees, admin: admin),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: donnees.stockageDisponible ? _publier : null,
                        icon: const Icon(Icons.add),
                        label: const Text('Publier un enseignement'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PaletteEsc.bleu,
                          minimumSize: const Size(44, 52),
                        ),
                      ),
                    ),
                    if (!donnees.stockageDisponible) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Publication fermée.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ],
                  if (enAttente.isNotEmpty) ...[
                    TitreSectionEsc(titre: 'À modérer (${enAttente.length})'),
                    for (final e in enAttente)
                      _ligne(
                        e,
                        actions:
                            admin
                                ? [
                                  _actionTexte(
                                    'Approuver',
                                    () => _moderer(e, 'publie'),
                                  ),
                                  _actionTexte(
                                    'Retirer',
                                    () => _moderer(e, 'retire'),
                                  ),
                                  _actionSupprimer(e),
                                ]
                                : const [],
                      ),
                  ],
                  const TitreSectionEsc(titre: 'Enseignements'),
                  if (publies.isEmpty)
                    const EtatVideEsc(message: 'Aucun enseignement.')
                  else
                    for (final e in publies)
                      _ligne(
                        e,
                        actions:
                            admin
                                ? [
                                  _actionTexte(
                                    e.public ? 'Membres' : 'Public',
                                    () => _visibilite(e),
                                  ),
                                  _actionTexte(
                                    'Retirer',
                                    () => _moderer(e, 'retire'),
                                  ),
                                  _actionSupprimer(e),
                                ]
                                : const [],
                      ),
                  if (retires.isNotEmpty) ...[
                    TitreSectionEsc(titre: 'Retirés (${retires.length})'),
                    for (final e in retires)
                      _ligne(
                        e,
                        actions:
                            admin
                                ? [
                                  _actionTexte(
                                    'Remettre',
                                    () => _moderer(e, 'publie'),
                                  ),
                                  _actionSupprimer(e),
                                ]
                                : const [],
                      ),
                  ],
                ],
              ),
            );
          },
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

  Widget _carteQuota(EnseignementsAudioPage donnees, {required bool admin}) {
    final quota = donnees.quota;
    final couleurJauge = quota.alerte80 ? PaletteEsc.rouge : PaletteEsc.bleu;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Espace enseignements',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 12),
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
            '${tailleAudioLisible(quota.utiliseOctets)} utilisés sur '
            '${tailleAudioLisible(quota.quotaOctets)}. '
            'Reste ${tailleAudioLisible(quota.restantOctets)}.',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          if (quota.packsOctets > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Base ${tailleAudioLisible(quota.baseOctets)}, '
              'packs ${tailleAudioLisible(quota.packsOctets)}.',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
          if (quota.alerte80) ...[
            const SizedBox(height: 8),
            const Text(
              'Espace presque plein.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.rouge,
              ),
            ),
          ],
          if (quota.limiteEgliseOctets != null) ...[
            const SizedBox(height: 8),
            Text(
              'Limite de cette église : '
              '${tailleAudioLisible(quota.limiteEgliseOctets!)}.',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ],
          for (final pack in quota.packsActifs)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Pack ${pack.tailleGo} Go actif'
                '${pack.totalFigeLisible.isEmpty ? '' : ' · ${pack.totalFigeLisible}'}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ),
          for (final pack in quota.packsEnAttente)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Pack ${pack.tailleGo} Go en attente de paiement. '
                'Total figé au paiement.',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ),
          if (admin && quota.cataloguePacks.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Packs d’espace',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
            for (final pack in quota.cataloguePacks)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pack ${pack.tailleGo} Go',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte,
                            ),
                          ),
                          Text(
                            pack.prixLisible,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed:
                          _actionEnCours ? null : () => _commanderPack(pack),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        foregroundColor: PaletteEsc.bleu,
                      ),
                      child: const Text('Choisir'),
                    ),
                  ],
                ),
              ),
          ],
          if (quota.detailEglises.length > 1) ...[
            const SizedBox(height: 16),
            const Text(
              'Églises du pool',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
            for (final eglise in quota.detailEglises)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${eglise.nom}${eglise.estMere ? ' (mère)' : ''} · '
                        '${tailleAudioLisible(eglise.utiliseOctets)}'
                        '${eglise.limiteOctets == null ? '' : ' sur limite ${tailleAudioLisible(eglise.limiteOctets!)}'}',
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
        ],
      ),
    );
  }

  /// Commande d'un pack d'espace, admin de la mère. Le total se
  /// fige au paiement, tout changement exige un nouveau paiement.
  /// La commande part en attente de paiement, rien n'est débité ici.
  Future<void> _commanderPack(PackCatalogue pack) async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              'Pack ${pack.tailleGo} Go',
              style: const TextStyle(fontSize: 17),
            ),
            content: Text(
              '${pack.prixLisible}. Le total se fige au paiement. '
              'Tout changement exige un nouveau paiement.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Commander'),
              ),
            ],
          ),
    );
    if (confirmer != true || !mounted) return;
    setState(() => _actionEnCours = true);
    try {
      await context.read<AppState>().api.commanderPackAudio(pack.tailleGo);
      if (mounted) {
        showSuccess(
          context,
          'Pack ${pack.tailleGo} Go en attente de paiement.',
        );
      }
      _recharger();
    } catch (erreur) {
      if (mounted) showApiError(context, erreur);
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  Future<void> _poserLimite(EglisePoolDetail eglise) async {
    final controller = TextEditingController(
      text:
          eglise.limiteOctets == null
              ? ''
              : (eglise.limiteOctets! / (1024 * 1024 * 1024))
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
      limiteOctets = (go * 1024 * 1024 * 1024).round();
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

  Widget _actionTexte(String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: _actionEnCours ? null : onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: PaletteEsc.bleu,
      ),
      child: Text(label),
    );
  }

  Widget _actionSupprimer(EnseignementAudio e) {
    return IconButton(
      tooltip: 'Supprimer',
      onPressed: _actionEnCours ? null : () => _supprimer(e),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: const Icon(Icons.delete_outline, color: PaletteEsc.rouge),
    );
  }

  Widget _ligne(EnseignementAudio e, {required List<Widget> actions}) {
    final date = formatDateSeule(parseDate(e.datePredication));
    final sousTitre = [
      if (e.orateur != null && e.orateur!.isNotEmpty) e.orateur!,
      if (date != '—') date,
      if (e.dureeLisible.isNotEmpty) e.dureeLisible,
      if (e.audioTailleOctets != null) tailleAudioLisible(e.audioTailleOctets!),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: PaletteEsc.blanc,
        child: InkWell(
          onTap: () => _ecouter(e),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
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
                  ],
                ),
                if (actions.isNotEmpty)
                  Wrap(alignment: WrapAlignment.end, children: actions),
              ],
            ),
          ),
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
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
