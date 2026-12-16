import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/gouvernance.dart';
import '../state/app_state.dart';
import '../utils/organes_eglise.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';

/// Inventaire équipement par département et état. Compteurs en
/// tête, filtre intelligent, état changé en un toucher et
/// enregistré aussitôt, plus en haut à droite.
class InventaireEquipementScreen extends StatefulWidget {
  const InventaireEquipementScreen({super.key});
  @override
  State<InventaireEquipementScreen> createState() => _State();
}

class _State extends State<InventaireEquipementScreen> {
  late Future<List<Equipement>> _future;
  String? _etat;
  String? _departement;
  final _recherche = TextEditingController();
  String _requete = '';
  static const _etats = {
    'bon_etat': 'Bon état',
    'en_reparation': 'En réparation',
    'inutilisable': 'Inutilisable',
  };

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getEquipements();
  }

  void _refresh() =>
      setState(() => _future = context.read<AppState>().api.getEquipements());

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _ajouter() async {
    final nom = TextEditingController();
    var departement = 'Musical et choral';
    String? partie;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setLocal) => AlertDialog(
                  title: const Text('Équipement'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nom,
                        decoration: const InputDecoration(labelText: 'Nom'),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: departement,
                        decoration: const InputDecoration(
                          labelText: 'Département',
                        ),
                        items: [
                          for (final d in organesParDefaut)
                            DropdownMenuItem(value: d, child: Text(d)),
                        ],
                        onChanged:
                            (v) => setLocal(() {
                              departement = v ?? departement;
                              if (departement != 'Musical et choral') {
                                partie = null;
                              }
                            }),
                      ),
                      if (departement == 'Musical et choral')
                        DropdownButtonFormField<String>(
                          initialValue: partie,
                          decoration: const InputDecoration(
                            labelText: 'Partie',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'musique',
                              child: Text('Musique'),
                            ),
                            DropdownMenuItem(
                              value: 'chorale',
                              child: Text('Chorale'),
                            ),
                            DropdownMenuItem(value: 'son', child: Text('Son')),
                          ],
                          onChanged: (v) => setLocal(() => partie = v),
                        ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Ajouter'),
                    ),
                  ],
                ),
          ),
    );
    if (ok == true && nom.text.trim().isNotEmpty && mounted) {
      await context.read<AppState>().api.createEquipement(
        nom: nom.text.trim(),
        departement: departement,
        partie: partie,
      );
      _refresh();
    }
  }

  Future<void> _changerEtat(Equipement e) async {
    await context.read<AppState>().api.setEquipementEtat(e.id, e.etatSuivant);
    _refresh();
  }

  void _detail(Equipement e) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PaletteEsc.blanc,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    e.nom,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListeMaquette(
                    bas: 0,
                    enfants: [
                      LigneMaquette(
                        icone: 'users-round',
                        titre: 'Département',
                        sousTitre: e.departement,
                      ),
                      if ((e.partie ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'tag',
                          titre: 'Partie',
                          sousTitre: e.partie,
                        ),
                      LigneMaquette(
                        icone: 'check',
                        titre: 'État',
                        sousTitre: e.etatLibelle,
                      ),
                      LigneMaquette(
                        icone: 'user-check',
                        titre: 'Qui gère',
                        sousTitre:
                            (e.responsable ?? '').isNotEmpty
                                ? e.responsable!
                                : 'Responsable absent',
                        separateur: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Équipement'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: BoutonCreationPlus(tooltip: 'Ajouter', onPressed: _ajouter),
          ),
        ],
      ),
      body: FutureBuilder<List<Equipement>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snap.hasError) {
            return AppError(
              message: 'Équipement non lisible.',
              onRetry: _refresh,
            );
          }
          final tous = snap.data ?? const <Equipement>[];
          final departements = <String>[];
          for (final e in tous) {
            if (!departements.contains(e.departement)) {
              departements.add(e.departement);
            }
          }
          final visibles =
              tous.where((e) {
                if (_etat != null && e.etat != _etat) return false;
                if (_departement != null && e.departement != _departement) {
                  return false;
                }
                if (_requete.isNotEmpty &&
                    !normaliserSansAccentsMaquette(
                      '${e.nom} ${e.departement} ${e.partie ?? ''} '
                      '${e.responsable ?? ''} ${e.etatLibelle}',
                    ).contains(normaliserSansAccentsMaquette(_requete))) {
                  return false;
                }
                return true;
              }).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _ChiffresC([
                for (final e in _etats.entries)
                  ('${tous.where((x) => x.etat == e.key).length}', e.value),
              ]),
              const SizedBox(height: 12),
              RechercheMaquette(
                controller: _recherche,
                hint: 'Rechercher',
                libelleAccessible: 'Rechercher un équipement',
                onChanged: (v) => setState(() => _requete = v.trim()),
              ),
              const SizedBox(height: 12),
              PaireFiltresDeroulantsMaquette<String?, String?>(
                premier: DescripteurFiltreMaquette<String?>(
                  libelle: 'État',
                  hintRecherche: 'Rechercher un état',
                  valeur: _etat,
                  valeurParDefaut: null,
                  options: [
                    const OptionFiltreMaquette<String?>(
                      valeur: null,
                      libelle: 'Tous',
                    ),
                    for (final entree in _etats.entries)
                      OptionFiltreMaquette<String?>(
                        valeur: entree.key,
                        libelle: entree.value,
                      ),
                  ],
                  onChanged: (v) => setState(() => _etat = v),
                ),
                second: DescripteurFiltreMaquette<String?>(
                  libelle: 'Département',
                  hintRecherche: 'Rechercher un département',
                  valeur: _departement,
                  valeurParDefaut: null,
                  options: [
                    const OptionFiltreMaquette<String?>(
                      valeur: null,
                      libelle: 'Tous',
                    ),
                    for (final departement in departements)
                      OptionFiltreMaquette<String?>(
                        valeur: departement,
                        libelle: departement,
                      ),
                  ],
                  onChanged: (v) => setState(() => _departement = v),
                ),
              ),
              const SizedBox(height: 12),
              if (visibles.isEmpty)
                const EtatVideMaquette(message: 'Aucun équipement.')
              else
                ListeMaquette(
                  enfants: [
                    for (var i = 0; i < visibles.length; i++)
                      LigneMaquette(
                        icone: 'hard-drive',
                        titre: visibles[i].nom,
                        sousTitre:
                            '${visibles[i].departement}${visibles[i].partie != null ? ' · ${visibles[i].partie}' : ''}',
                        valeur: '× ${visibles[i].quantite}',
                        separateur: i < visibles.length - 1,
                        onTap: () => _detail(visibles[i]),
                        fin: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => _changerEtat(visibles[i]),
                              child: Text(visibles[i].etatLibelle),
                            ),
                            _TroisPointsC(
                              actions: const [('detail', 'Détail')],
                              onChoix: (_) => _detail(visibles[i]),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Chiffres compacts du groupe C. Trois cartes blanches au plus,
/// chiffre d'abord, libellé court dessous. Aide locale, aucun
/// composant partagé créé sans accord.
class _ChiffresC extends StatelessWidget {
  const _ChiffresC(this.entrees);

  final List<(String, String)> entrees;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$1,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      entrees[i].$2,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Trois points du groupe C. Surplus d'actions seulement,
/// action principale visible hors du menu.
class _TroisPointsC extends StatelessWidget {
  const _TroisPointsC({required this.actions, required this.onChoix});

  final List<(String, String)> actions;
  final ValueChanged<String> onChoix;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Plus d’actions',
      padding: EdgeInsets.zero,
      icon: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: PaletteEsc.surface,
          shape: BoxShape.circle,
        ),
        child: const Center(
          child: IconeLucide(
            nom: 'more-horizontal',
            taille: 22,
            couleur: PaletteEsc.texte,
          ),
        ),
      ),
      onSelected: onChoix,
      itemBuilder:
          (context) => [
            for (final action in actions)
              PopupMenuItem<String>(value: action.$1, child: Text(action.$2)),
          ],
    );
  }
}
