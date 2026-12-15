import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/member.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';
import 'cotisations_admin_screen.dart';
import 'impression_cartes_screen.dart';

/// Impression, maquette. Entrée séparée Membres gardée et
/// segment Impression gardé, même contenu, aucune fusion.
/// Recherche, Cartes et impression, sélection cochée, trois
/// points tout cocher ou décocher, Imprimer en entête.
/// Sélection enregistrée automatiquement, aucun Enregistrer doublé.
class CartesMembresScreen extends StatefulWidget {
  final bool integre;

  const CartesMembresScreen({super.key, this.integre = false});

  @override
  State<CartesMembresScreen> createState() => CartesMembresScreenState();
}

class CartesMembresScreenState extends State<CartesMembresScreen> {
  late Future<List<Member>> _future;
  final _recherche = TextEditingController();
  String _filtre = '';
  final Set<String> _selection = {};
  List<Member> _tous = const [];

  @override
  void initState() {
    super.initState();
    _selection.addAll(context.read<PreferencesLocales>().selectionCartes);
    _future = _chargerToutes();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<List<Member>> _chargerToutes() async {
    const limite = 100;
    final toutes = <Member>[];
    var total = 0;
    do {
      final page = await context.read<AppState>().api.getMembers(
        limit: limite,
        offset: toutes.length,
      );
      total = page.total;
      toutes.addAll(page.membres);
    } while (toutes.length < total && toutes.isNotEmpty);
    _tous = toutes;
    return toutes;
  }

  Future<void> _persisterSelection() async {
    await context.read<PreferencesLocales>().definirSelectionCartes(_selection);
  }

  List<Member> get _choisis =>
      _selection.isEmpty
          ? _tous
          : _tous.where((m) => _selection.contains(m.id)).toList();

  /// Trois points impression, maquette.
  Future<void> ouvrirOptionsImpression() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Membres, impression',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                LigneMaquette(
                  icone: 'check',
                  titre: 'Tout cocher',
                  onTap: () => Navigator.of(sheetContext).pop('cocher'),
                ),
                LigneMaquette(
                  icone: 'check',
                  titre: 'Tout décocher',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('decocher'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (!mounted || choix == null) return;
    setState(() {
      if (choix == 'cocher') {
        _selection
          ..clear()
          ..addAll(_tous.map((m) => m.id));
      } else {
        _selection.clear();
      }
    });
    await _persisterSelection();
  }

  /// Imprimer entête, feuille de choix maquette.
  Future<void> ouvrirImpression() async {
    if (_tous.isEmpty) {
      final membres = await _future;
      if (!mounted) return;
      _tous = membres;
    }
    if (!mounted) return;
    final choix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(
                    'Imprimer',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                LigneMaquette(
                  icone: 'users',
                  titre: 'Liste des membres',
                  onTap: () => Navigator.of(sheetContext).pop('liste'),
                ),
                LigneMaquette(
                  icone: 'id-card',
                  titre: 'Cartes de membres',
                  onTap: () => Navigator.of(sheetContext).pop('cartes'),
                ),
                LigneMaquette(
                  icone: 'wallet',
                  titre: 'Cotisations',
                  separateur: false,
                  onTap: () => Navigator.of(sheetContext).pop('cotisations'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
    );
    if (!mounted || choix == null) return;
    if (choix == 'cotisations') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CotisationsAdminScreen()),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImpressionCartesScreen(membres: _choisis, mode: choix),
      ),
    );
  }

  List<Member> _filtrees(List<Member> membres) {
    final q = normaliserSansAccentsMaquette(_filtre);
    if (q.isEmpty) return membres;
    return membres
        .where(
          (m) => normaliserSansAccentsMaquette(
            '${m.fullName} ${m.matricule} ${m.fonction ?? ''} '
            '${m.department ?? ''}',
          ).contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar:
            widget.integre
                ? null
                : AppBarMaquette(
                  title: const Text('Membres'),
                  actions: [
                    BoutonIconeEnteteMaquette(
                      icone: 'more-horizontal',
                      tooltip: 'Options, Membres, impression',
                      onPressed: ouvrirOptionsImpression,
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: BoutonIconeEnteteMaquette(
                        icone: 'printer',
                        tooltip: 'Imprimer',
                        bleu: true,
                        onPressed: ouvrirImpression,
                      ),
                    ),
                  ],
                ),
        body:
            !state.isAdmin
                ? const EtatVideMaquette(message: 'Accès réservé.')
                : FutureBuilder<List<Member>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const AppLoading();
                    }
                    if (snapshot.hasError) {
                      return AppError(
                        message: snapshot.error.toString(),
                        onRetry:
                            () => setState(() => _future = _chargerToutes()),
                      );
                    }
                    final membres = _filtrees(snapshot.data!);
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
                      children: [
                        RechercheMaquette(
                          controller: _recherche,
                          libelleAccessible: 'Rechercher un membre',
                          onChanged: (v) => setState(() => _filtre = v.trim()),
                        ),
                        TitreSectionMaquette(
                          titre: 'Cartes et impression',
                          etiquette: '${_selection.length}',
                          haut: 8,
                        ),
                        if (membres.isEmpty)
                          const EtatVideMaquette(message: 'Aucun membre')
                        else
                          ListeMaquette(
                            enfants: [
                              for (var i = 0; i < membres.length; i++)
                                _ligne(
                                  membres[i],
                                  separateur: i < membres.length - 1,
                                ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
      ),
    );
  }

  Widget _ligne(Member membre, {required bool separateur}) {
    final coche = _selection.contains(membre.id);
    return LigneMaquette(
      debut: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: coche ? PaletteEsc.bleu : PaletteEsc.blanc,
              shape: BoxShape.circle,
              border: Border.all(
                color: coche ? PaletteEsc.bleu : PaletteEsc.ligne,
                width: 2,
              ),
            ),
            child:
                coche
                    ? const Center(
                      child: IconeLucide(
                        nom: 'check',
                        taille: 16,
                        couleur: PaletteEsc.blanc,
                      ),
                    )
                    : null,
          ),
          const SizedBox(width: 12),
          AvatarMembreEsc(membre: membre, rayon: 20),
        ],
      ),
      titre: membre.fullName,
      sousTitre: [
        if ((membre.fonction ?? '').trim().isNotEmpty &&
            membre.fonction!.trim() != 'Aucun')
          membre.fonction!.trim(),
        if ((membre.department ?? '').trim().isNotEmpty)
          membre.department!.trim(),
      ].join(', '),
      separateur: separateur,
      onTap: () async {
        setState(() {
          coche ? _selection.remove(membre.id) : _selection.add(membre.id);
        });
        await _persisterSelection();
      },
    );
  }
}
