import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/journal_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'journal_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Notes de prédication liées au culte du jour, thème, orateur et
/// date préremplis. Journal personnel privé, même écran, deux
/// onglets sobres. Notes sur l'appareil seulement.
class NotesPredicationScreen extends StatefulWidget {
  const NotesPredicationScreen({super.key});
  @override
  State<NotesPredicationScreen> createState() => _State();
}

class _State extends State<NotesPredicationScreen> {
  final _titre = TextEditingController();
  final _texte = TextEditingController();
  bool _prefait = false;
  List<NoteJournal> _notes = const [];

  @override
  void initState() {
    super.initState();
    _prefill();
    _chargerNotes();
  }

  Future<void> _chargerNotes() async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null) return;
    final notes = await JournalService().lire(userId);
    if (!mounted) return;
    setState(() => _notes =
        notes.where((n) => n.categorie == 'predication').toList());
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
            _prefait = true;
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
    _titre.dispose();
    _texte.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null || _texte.text.trim().isEmpty) return;
    await JournalService().ajouter(
      userId,
      titre: _titre.text.trim(),
      texte: _texte.text.trim(),
      categorie: 'predication',
    );
    if (!mounted) return;
    _texte.clear();
    await _chargerNotes();
    if (!mounted) return;
    showSuccess(context, 'Note enregistrée.');
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar: AppBarMaquette(
          title: const Text('Notes'),
          actions: [
            BoutonEnregistrerPetit(onPressed: _enregistrer),
            const SizedBox(width: 14),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Prédication'),
              Tab(text: 'Journal'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
              children: [
                TextField(
                  controller: _titre,
                  decoration: const InputDecoration(labelText: 'Thème'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _texte,
                  minLines: 8,
                  maxLines: 16,
                  decoration: const InputDecoration(
                    labelText: 'Note',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_prefait) const SizedBox.shrink(),
                const SizedBox(height: 20),
                const TitreSectionEsc(titre: 'Mes notes'),
                if (_notes.isEmpty)
                  const EtatVideEsc(message: 'Aucune note')
                else
                  for (var i = 0; i < _notes.length; i++)
                    LignePlateEsc(
                      icone: 'note',
                      titre: _notes[i].titre.isEmpty
                          ? 'Note'
                          : _notes[i].titre,
                      sousTitre:
                          '${_notes[i].updatedAt.day}/${_notes[i].updatedAt.month}/${_notes[i].updatedAt.year}',
                      separateur: i < _notes.length - 1,
                      onTap: () => setState(() {
                        _titre.text = _notes[i].titre;
                        _texte.text = _notes[i].texte;
                      }),
                    ),
              ],
            ),
            const JournalScreen(),
          ],
        ),
      ),
    );
  }
}
