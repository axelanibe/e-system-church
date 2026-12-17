import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../services/journal_service.dart';
import '../state/app_state.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../widgets/vitrine_esc.dart';
import 'journal_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Sermon vivant. Note structurée du culte, versets, décisions,
/// prières et actions. Enregistrée sur l'appareil seulement,
/// donc hors ligne. Aucune note envoyée au serveur.
/// Limites honnêtes. Dictée vocale intégrée absente, micro du
/// clavier seulement. Envoi direct à la cellule absent côté
/// serveur, partage par la feuille système seulement.
/// Onglets Prédication et Journal gardés. Liste Mes notes
/// réelle, dates affichées, toucher rouvre la note structurée.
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

  /// Cartes ouvertes. Note ouverte au départ, reste plié.
  final Set<String> _ouvertes = {'note'};

  static const _icones = {
    'versets': 'book-open',
    'note': 'pencil',
    'decisions': 'circle-check',
    'prieres': 'heart',
    'actions': 'calendar-check',
  };

  /// Change après une restauration, le Journal intégré se relit.
  int _revisionJournal = 0;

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
    for (final c in _champs.values) {
      c.addListener(_rafraichir);
    }
    _prefill();
    _charger();
  }

  void _rafraichir() {
    if (mounted) setState(() {});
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
      _ouvertes
        ..clear()
        ..addAll(
          _champs.entries
              .where((e) => e.value.text.isNotEmpty)
              .map((e) => e.key),
        );
      if (_ouvertes.isEmpty) _ouvertes.add('note');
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
    setState(() => _ouvertes.add('note'));
    _focusNote.requestFocus();
    showSuccess(context, 'Dictée, micro du clavier.');
  }

  /// Carte pliable blanche, bordure fine, icône bleue.
  /// Pliée, aperçu une ligne et coche si remplie.
  Widget _carte(String titre, String cle, {int lignes = 2}) {
    final controleur = _champs[cle]!;
    final ouverte = _ouvertes.contains(cle);
    final texte = controleur.text.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.ligne),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap:
                () => setState(
                  () => ouverte ? _ouvertes.remove(cle) : _ouvertes.add(cle),
                ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.bleuPale,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: _icones[cle]!,
                        taille: 18,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (!ouverte && texte.isNotEmpty)
                          Text(
                            texte.replaceAll('\n', ' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (texte.isNotEmpty) ...[
                    const Icon(
                      Icons.check_circle,
                      size: 18,
                      color: PaletteEsc.bleu,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    ouverte
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 22,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ],
              ),
            ),
          ),
          if (ouverte) ...[
            const Divider(height: 1, color: PaletteEsc.ligne),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: TextField(
                controller: controleur,
                focusNode: cle == 'note' ? _focusNote : null,
                minLines: lignes,
                maxLines: 10,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  height: 1.35,
                  color: PaletteEsc.texte,
                ),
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
        ],
      ),
    );
  }

  /// Bouton proportionné, 44 px, même style smart.
  Widget _bouton(
    String icone,
    String libelle, {
    required bool principal,
    VoidCallback? onPressed,
    bool chargement = false,
  }) {
    final fond = principal ? PaletteEsc.bleu : PaletteEsc.boutonSecondaire;
    final couleur = principal ? PaletteEsc.blanc : PaletteEsc.texte;
    return SizedBox(
      height: 44,
      child: FilledButton(
        onPressed: chargement ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: fond,
          foregroundColor: couleur,
          disabledBackgroundColor: fond.withValues(alpha: 0.45),
          disabledForegroundColor: couleur,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (chargement)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: couleur,
                ),
              )
            else
              IconeLucide(nom: icone, taille: 18, couleur: couleur),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                libelle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: couleur,
                ),
              ),
            ),
          ],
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
    final jour = DateTime.now();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        // En-tête unique, aucun titre doublé avec l'onglet.
        // Menu trois points, sauvegarder et restaurer mes notes.
        appBar: AppBarMaquette(
          actions: [
            MenuSauvegardeNotes(
              apresRestauration: () {
                setState(() => _revisionJournal++);
                _charger();
              },
            ),
          ],
          bottom: const TabBar(
            tabs: [Tab(text: 'Notes'), Tab(text: 'Journal')],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      size: 20,
                      color: PaletteEsc.bleu,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Sermon vivant',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.texte,
                        ),
                      ),
                    ),
                    Text(
                      '${jour.day}/${jour.month}/${jour.year}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: PaletteEsc.blanc,
                    border: Border.all(color: PaletteEsc.ligne),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 2, 14, 2),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: PaletteEsc.bleuPale,
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: IconeLucide(
                            nom: 'flame',
                            taille: 18,
                            couleur: PaletteEsc.bleu,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _titre,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: PaletteEsc.texte,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Thème',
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
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _carte('Versets', 'versets'),
                _carte('Note', 'note', lignes: 3),
                _carte('Décisions', 'decisions'),
                _carte('Prières', 'prieres'),
                _carte('Actions', 'actions'),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      flex: 10,
                      child: _bouton(
                        'mic',
                        'Dictée',
                        principal: false,
                        onPressed: _dictee,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 10,
                      child: _bouton(
                        'send',
                        'Cellule',
                        principal: false,
                        onPressed: _partager,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 13,
                      child: _bouton(
                        'save',
                        'Enregistrer',
                        principal: true,
                        chargement: _enCours,
                        onPressed: _enCours ? null : _enregistrer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Text(
                      'Mes notes',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: PaletteEsc.bleuPale,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_notes.length}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: PaletteEsc.bleu,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_notes.isEmpty)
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
                          'Aucune note.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  ChampRechercheEsc(
                    controller: _recherche,
                    aide: 'Rechercher',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  if (visibles.isEmpty)
                    const EtatVideEsc(message: 'Aucune note.')
                  else
                    for (var i = 0; i < visibles.length; i++)
                      LignePlateEsc(
                        icone: 'note',
                        titre:
                            visibles[i].titre.isEmpty
                                ? 'Note'
                                : visibles[i].titre,
                        sousTitre:
                            '${visibles[i].updatedAt.day}/${visibles[i].updatedAt.month}/${visibles[i].updatedAt.year} · ${visibles[i].texte.replaceAll('\n', ' ')}',
                        separateur: i < visibles.length - 1,
                        onTap: () => _ouvrirNote(visibles[i]),
                      ),
                ],
              ],
            ),
            JournalScreen(integre: true, revision: _revisionJournal),
          ],
        ),
      ),
    );
  }
}
