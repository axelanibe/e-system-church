import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../services/journal_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mon journal : notes privées du fidèle, sur l'appareil
/// seulement, jamais envoyées. Liste plate, recherche, édition
/// directe en un clic. Catégories : notes, rêves, messages
/// préparés. Sauvegarde et restauration dans le menu trois
/// points, aucun libellé technique visible.
/// Intégré sous l'onglet Journal de Notes, aucun en-tête propre.
/// Seul, son en-tête unique porte le même menu trois points.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, this.integre = false, this.revision = 0});

  /// Vrai dans l'onglet Journal de Notes. En-tête unique du parent.
  final bool integre;

  /// Change après une restauration depuis l'en-tête du parent.
  final int revision;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final _service = JournalService();
  late Future<List<NoteJournal>> _future;
  String? _userId;
  final _recherche = TextEditingController();
  String _filtreTexte = '';
  String _categorie = 'toutes';

  static const _categories = [
    ('toutes', 'Toutes'),
    ('note', 'Notes'),
    ('reve', 'Rêves'),
    ('message_prepare', 'Messages'),
    ('predication', 'Prédications'),
  ];

  static String libelleCategorie(String categorie) => switch (categorie) {
    'reve' => 'Rêve',
    'message_prepare' => 'Message préparé',
    'predication' => 'Prédication',
    _ => 'Note',
  };

  @override
  void initState() {
    super.initState();
    _userId = context.read<AppState>().user?.id;
    _future = _charger();
  }

  Future<List<NoteJournal>> _charger() {
    final userId = _userId;
    if (userId == null) return Future.value([]);
    return _service.lire(userId);
  }

  void _refresh() => setState(() => _future = _charger());

  @override
  void didUpdateWidget(JournalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _refresh();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  List<NoteJournal> _filtrees(List<NoteJournal> notes) {
    final q = _filtreTexte.toLowerCase();
    return notes.where((note) {
      if (_categorie != 'toutes' && note.categorie != _categorie) {
        return false;
      }
      if (q.isEmpty) return true;
      return note.titre.toLowerCase().contains(q) ||
          note.texte.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _ouvrirEditeur([NoteJournal? note]) async {
    final userId = _userId;
    if (userId == null) return;
    final change = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => _EditeurNote(
              service: _service,
              userId: userId,
              note: note,
              categorieInitiale:
                  note?.categorie ??
                  (_categorie == 'toutes' ? 'note' : _categorie),
            ),
      ),
    );
    if (change == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final corps = FutureBuilder<List<NoteJournal>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: messageErreurSimple(snapshot.error!),
            onRetry: _refresh,
          );
        }
        final toutes = snapshot.data ?? [];
        final notes = _filtrees(toutes);
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: () => _ouvrirEditeur(),
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteEsc.bleu,
                    foregroundColor: PaletteEsc.blanc,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconeLucide(
                        nom: 'plus',
                        taille: 18,
                        couleur: PaletteEsc.blanc,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Nouvelle entrée',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PaletteEsc.blanc,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (toutes.isNotEmpty) ...[
                const SizedBox(height: 12),
                ChampRechercheEsc(
                  controller: _recherche,
                  aide: 'Rechercher',
                  onChanged: (v) => setState(() => _filtreTexte = v.trim()),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (valeur, libelle) in _categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(libelle),
                            selected: _categorie == valeur,
                            selectedColor: PaletteEsc.bleu,
                            backgroundColor: PaletteEsc.surface,
                            side: BorderSide.none,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              fontWeight:
                                  _categorie == valeur
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                              color:
                                  _categorie == valeur
                                      ? PaletteEsc.blanc
                                      : PaletteEsc.texte,
                            ),
                            onSelected:
                                (_) => setState(() => _categorie = valeur),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (notes.isEmpty)
                Container(
                  decoration: BoxDecoration(
                    color: PaletteEsc.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: const Row(
                    children: [
                      IconeLucide(
                        nom: 'note',
                        taille: 20,
                        couleur: PaletteEsc.texteSecondaire,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Aucune entrée.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (var i = 0; i < notes.length; i++)
                  LignePlateEsc(
                    icone: 'pencil',
                    titre:
                        notes[i].titre.isEmpty ? 'Sans titre' : notes[i].titre,
                    sousTitre:
                        '${libelleCategorie(notes[i].categorie)} · '
                        '${formatDate(notes[i].updatedAt)}'
                        '${notes[i].texte.isEmpty ? '' : ' · ${notes[i].texte}'}',
                    separateur: i < notes.length - 1,
                    onTap: () => _ouvrirEditeur(notes[i]),
                  ),
            ],
          ),
        );
      },
    );
    if (widget.integre) return corps;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        title: const Text('Journal'),
        actions: [MenuSauvegardeNotes(apresRestauration: _refresh)],
      ),
      body: corps,
    );
  }
}

/// Menu trois points. Sauvegarder et restaurer mes notes.
/// Fonction gardée, aucun libellé technique visible.
class MenuSauvegardeNotes extends StatelessWidget {
  const MenuSauvegardeNotes({super.key, this.apresRestauration});

  final VoidCallback? apresRestauration;

  Future<void> _sauvegarder(BuildContext context) async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null) return;
    try {
      final octets = await JournalService().exporterJson(userId);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(octets),
              name: 'mes-notes-e-system-church.json',
              mimeType: 'application/json',
            ),
          ],
          subject: 'Mes notes',
        ),
      );
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  Future<void> _restaurer(BuildContext context) async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final bytes = result.files.single.bytes;
      if (bytes == null) return;
      final nombre = await JournalService().importerJson(userId, bytes);
      if (!context.mounted) return;
      showSuccess(
        context,
        nombre == 0
            ? 'Rien à restaurer, vos notes sont déjà là.'
            : '$nombre note${nombre > 1 ? 's' : ''} restaurée${nombre > 1 ? 's' : ''}.',
      );
      apresRestauration?.call();
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: PopupMenuButton<String>(
        tooltip: 'Plus d’actions',
        color: PaletteEsc.blanc,
        padding: EdgeInsets.zero,
        icon: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: PaletteEsc.boutonSecondaire,
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Icon(Icons.more_horiz, size: 22, color: PaletteEsc.texte),
          ),
        ),
        onSelected: (choix) {
          if (choix == 'sauvegarder') {
            _sauvegarder(context);
          } else if (choix == 'restaurer') {
            _restaurer(context);
          }
        },
        itemBuilder:
            (context) => const [
              PopupMenuItem(
                value: 'sauvegarder',
                child: Text('Sauvegarder mes notes'),
              ),
              PopupMenuItem(
                value: 'restaurer',
                child: Text('Restaurer mes notes'),
              ),
            ],
      ),
    );
  }
}

/// Édition directe, un clic depuis la liste. Un seul bouton bleu,
/// Enregistrer, en bas. Suppression en trois points.
class _EditeurNote extends StatefulWidget {
  final JournalService service;
  final String userId;
  final NoteJournal? note;
  final String categorieInitiale;

  const _EditeurNote({
    required this.service,
    required this.userId,
    required this.note,
    required this.categorieInitiale,
  });

  @override
  State<_EditeurNote> createState() => _EditeurNoteState();
}

class _EditeurNoteState extends State<_EditeurNote> {
  late final _titreController = TextEditingController(
    text: widget.note?.titre ?? '',
  );
  late final _texteController = TextEditingController(
    text: widget.note?.texte ?? '',
  );
  late String _categorie = widget.categorieInitiale;
  bool _enregistrement = false;

  @override
  void dispose() {
    _titreController.dispose();
    _texteController.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final titre = _titreController.text.trim();
    final texte = _texteController.text.trim();
    if (titre.isEmpty && texte.isEmpty) {
      showApiError(context, 'Écrivez votre note.');
      return;
    }
    setState(() => _enregistrement = true);
    try {
      final note = widget.note;
      if (note == null) {
        await widget.service.ajouter(
          widget.userId,
          titre: titre,
          texte: texte,
          categorie: _categorie,
        );
      } else {
        await widget.service.modifier(
          widget.userId,
          note,
          titre: titre,
          texte: texte,
          categorie: _categorie,
        );
      }
      if (mounted) {
        showSuccess(context, 'Note enregistrée.');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  Future<void> _supprimer() async {
    final note = widget.note;
    if (note == null) return;
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement cette note ?',
    );
    if (!confirme) return;
    await widget.service.supprimer(widget.userId, note.id);
    if (mounted) {
      showSuccess(context, 'Note supprimée.');
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        title: Text(widget.note == null ? 'Nouvelle note' : 'Modifier la note'),
        actions: [
          if (widget.note != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: BoutonPointsSecondaire(
                tooltip: 'Supprimer',
                onPressed: _supprimer,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (valeur, libelle) in const [
                  ('note', 'Note'),
                  ('reve', 'Rêve'),
                  ('message_prepare', 'Message préparé'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(libelle),
                      selected: _categorie == valeur,
                      selectedColor: PaletteEsc.bleu,
                      backgroundColor: PaletteEsc.surface,
                      side: BorderSide.none,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontWeight:
                            _categorie == valeur
                                ? FontWeight.bold
                                : FontWeight.normal,
                        color:
                            _categorie == valeur
                                ? PaletteEsc.blanc
                                : PaletteEsc.texte,
                      ),
                      onSelected: (_) => setState(() => _categorie = valeur),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              border: Border.all(color: PaletteEsc.ligne),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _titreController,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
              decoration: const InputDecoration(
                hintText: 'Titre',
                hintStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 13),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              border: Border.all(color: PaletteEsc.ligne),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: TextField(
              controller: _texteController,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                height: 1.35,
                color: PaletteEsc.texte,
              ),
              minLines: 4,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: 'Écrire ici',
                hintStyle: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  color: PaletteEsc.texteSecondaire,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _enregistrement ? null : _enregistrer,
              style: FilledButton.styleFrom(
                backgroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.blanc,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _enregistrement ? 'Enregistrement…' : 'Enregistrer',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.blanc,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
