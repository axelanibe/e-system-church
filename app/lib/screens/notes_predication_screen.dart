import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../services/journal_service.dart';
import '../state/app_state.dart';
import '../widgets/bouton_smart_fidele.dart';
import 'journal_screen.dart';
import '../widgets/common_widgets.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Sermon vivant. Note structurée du culte, versets, décisions,
/// prières et actions. Enregistrée sur l'appareil seulement,
/// donc hors ligne. Aucune note envoyée au serveur.
/// Limites honnêtes. Dictée vocale intégrée absente, micro du
/// clavier seulement. Envoi direct à la cellule absent côté
/// serveur, partage par la feuille système seulement.
class NotesPredicationScreen extends StatefulWidget {
  const NotesPredicationScreen({super.key});
  @override
  State<NotesPredicationScreen> createState() => _State();
}

class _State extends State<NotesPredicationScreen> {
  final _titre = TextEditingController();
  final _versets = TextEditingController();
  final _texte = TextEditingController();
  final _decisions = TextEditingController();
  final _prieres = TextEditingController();
  final _actions = TextEditingController();
  final _recherche = TextEditingController();
  final _focusNote = FocusNode();
  List<NoteJournal> _notes = [];
  bool _enCours = false;

  static const _sections = [
    ('Versets', 'versets'),
    ('Note', 'note'),
    ('Décisions', 'decisions'),
    ('Prières', 'prieres'),
    ('Actions', 'actions'),
  ];

  Map<String, TextEditingController> get _champs => {
    'versets': _versets,
    'note': _texte,
    'decisions': _decisions,
    'prieres': _prieres,
    'actions': _actions,
  };

  @override
  void initState() {
    super.initState();
    _prefill();
    _charger();
  }

  Future<void> _charger() async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null) return;
    final notes = await JournalService().lire(userId);
    if (!mounted) return;
    setState(
      () => _notes = notes.where((n) => n.categorie == 'predication').toList(),
    );
  }

  Future<void> _prefill() async {
    try {
      final cultes = await context.read<AppState>().api.getCultes();
      final jour = DateTime.now();
      for (final c in cultes) {
        final d = DateTime.tryParse(c.dateHeure);
        if (d != null &&
            d.year == jour.year &&
            d.month == jour.month &&
            d.day == jour.day) {
          if (!mounted) return;
          setState(() {
            _titre.text = [
              if ((c.theme ?? '').isNotEmpty) c.theme!,
              if ((c.orateur ?? '').isNotEmpty) c.orateur!,
              '${d.day}/${d.month}/${d.year}',
            ].join(' · ');
          });
          return;
        }
      }
    } catch (_) {
      // Aucun culte du jour lisible, titre libre.
    }
  }

  @override
  void dispose() {
    for (final c in [
      _titre,
      _versets,
      _texte,
      _decisions,
      _prieres,
      _actions,
      _recherche,
    ]) {
      c.dispose();
    }
    _focusNote.dispose();
    super.dispose();
  }

  String _composer() {
    final parties = <String>[];
    for (final (titre, cle) in _sections) {
      final valeur = _champs[cle]!.text.trim();
      if (valeur.isNotEmpty) parties.add('$titre\n$valeur');
    }
    return parties.join('\n\n');
  }

  void _ouvrirNote(NoteJournal note) {
    setState(() {
      _titre.text = note.titre;
      for (final c in _champs.values) {
        c.clear();
      }
      // Relecture des sections enregistrées, texte libre en Note.
      var cleCourante = 'note';
      for (final ligne in note.texte.split('\n')) {
        final section = _sections.where((s) => s.$1 == ligne.trim());
        if (section.isNotEmpty) {
          cleCourante = section.first.$2;
        } else {
          final champ = _champs[cleCourante]!;
          champ.text = champ.text.isEmpty ? ligne : '${champ.text}\n$ligne';
        }
      }
      for (final c in _champs.values) {
        c.text = c.text.trim();
      }
    });
  }

  Future<void> _enregistrer() async {
    final userId = context.read<AppState>().user?.id;
    final texte = _composer();
    if (userId == null || texte.isEmpty) return;
    setState(() => _enCours = true);
    try {
      await JournalService().ajouter(
        userId,
        titre: _titre.text.trim(),
        texte: texte,
        categorie: 'predication',
      );
      if (!mounted) return;
      showSuccess(context, 'Enregistré sur le téléphone');
      await _charger();
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _partager() async {
    final texte = _composer();
    if (texte.isEmpty) return;
    final titre = _titre.text.trim();
    await SharePlus.instance.share(
      ShareParams(
        text: titre.isEmpty ? texte : '$titre\n\n$texte',
        subject: titre.isEmpty ? 'Sermon vivant' : titre,
      ),
    );
  }

  void _dictee() {
    _focusNote.requestFocus();
    showSuccess(
      context,
      'Dictée, micro du clavier.',
    );
  }

  Widget _champ(
    String libelle,
    TextEditingController controleur, {
    int lignes = 3,
    FocusNode? focus,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controleur,
        focusNode: focus,
        minLines: lignes,
        maxLines: lignes + 6,
        decoration: InputDecoration(
          labelText: libelle,
          alignLabelWithHint: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requete = _recherche.text.trim().toLowerCase();
    final visibles =
        requete.isEmpty
            ? _notes
            : _notes
                .where(
                  (n) =>
                      n.titre.toLowerCase().contains(requete) ||
                      n.texte.toLowerCase().contains(requete),
                )
                .toList();
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Notes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'notes', label: Text('Notes')),
              ButtonSegment(value: 'journal', label: Text('Journal')),
            ],
            selected: const {'notes'},
            onSelectionChanged: (choix) {
              if (choix.first == 'journal') {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const JournalScreen(),
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              Icon(Icons.check_circle, size: 18, color: PaletteEsc.bleu),
              SizedBox(width: 6),
              Text('Enregistré sur le téléphone'),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titre,
            decoration: const InputDecoration(labelText: 'Thème'),
          ),
          const SizedBox(height: 12),
          _champ('Versets', _versets, lignes: 2),
          _champ('Sermon vivant', _texte, lignes: 7, focus: _focusNote),
          _champ('Décisions', _decisions),
          _champ('Prières', _prieres),
          _champ('Actions de la semaine', _actions),
          Row(
            children: [
              Expanded(
                child: BoutonSmartFidele(
                  icone: 'mic',
                  label: 'Dictée',
                  style: BoutonSmartStyle.secondaire,
                  onPressed: _dictee,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BoutonSmartFidele(
                  icone: 'send',
                  label: 'Cellule',
                  style: BoutonSmartStyle.secondaire,
                  onPressed: _partager,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          BoutonSmartFidele(
            icone: 'save',
            label: 'Enregistrer',
            chargement: _enCours,
            onPressed: _enCours ? null : _enregistrer,
          ),
          const SizedBox(height: 24),
          Text(
            'Notes (${_notes.length})',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Rechercher',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          if (visibles.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Aucune note'),
            )
          else
            for (final note in visibles)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  note.titre.isEmpty ? 'Sans titre' : note.titre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  note.texte.replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _ouvrirNote(note),
              ),
        ],
      ),
    );
  }
}
