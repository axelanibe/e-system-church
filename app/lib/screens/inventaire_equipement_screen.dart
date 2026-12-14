import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/gouvernance.dart';
import '../state/app_state.dart';
import '../utils/organes_eglise.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';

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

  void _refresh() => setState(
      () => _future = context.read<AppState>().api.getEquipements());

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
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Équipement'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nom,
                decoration: const InputDecoration(labelText: 'Nom')),
            DropdownButtonFormField<String>(
              initialValue: departement,
              decoration: const InputDecoration(labelText: 'Département'),
              items: [
                for (final d in organesParDefaut)
                  DropdownMenuItem(value: d, child: Text(d)),
              ],
              onChanged: (v) => setLocal(() {
                departement = v ?? departement;
                if (departement != 'Musical et choral') partie = null;
              }),
            ),
            if (departement == 'Musical et choral')
              DropdownButtonFormField<String>(
                initialValue: partie,
                decoration: const InputDecoration(labelText: 'Partie'),
                items: const [
                  DropdownMenuItem(value: 'musique', child: Text('Musique')),
                  DropdownMenuItem(value: 'chorale', child: Text('Chorale')),
                  DropdownMenuItem(value: 'son', child: Text('Son')),
                ],
                onChanged: (v) => setLocal(() => partie = v),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true),
                child: const Text('Ajouter')),
          ],
        ),
      ),
    );
    if (ok == true && nom.text.trim().isNotEmpty && mounted) {
      await context.read<AppState>().api.createEquipement(
          nom: nom.text.trim(), departement: departement, partie: partie);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: const Text('Équipement'),
        actions: [
          IconButton(icon: const Icon(Icons.add, size: 22),
              tooltip: 'Ajouter', onPressed: _ajouter),
        ],
      ),
      body: FutureBuilder<List<Equipement>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final tous = snap.data ?? const <Equipement>[];
          final departements = <String>[];
          for (final e in tous) {
            if (!departements.contains(e.departement)) {
              departements.add(e.departement);
            }
          }
          final visibles = tous.where((e) {
            if (_etat != null && e.etat != _etat) return false;
            if (_departement != null && e.departement != _departement) {
              return false;
            }
            if (_requete.isNotEmpty &&
                !normaliserSansAccentsMaquette(
                        '${e.nom} ${e.departement} ${e.partie ?? ''} '
                        '${e.responsable ?? ''} ${e.etatLibelle}')
                    .contains(normaliserSansAccentsMaquette(_requete))) {
              return false;
            }
            return true;
          }).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(children: [
                for (final e in _etats.entries)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _etat = e.key),
                      child: Column(children: [
                        Text('${tous.where((x) => x.etat == e.key).length}',
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold,
                                color: PaletteEsc.bleu)),
                        Text(e.value, style: const TextStyle(fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              RecherchePiluleEsc(
                controller: _recherche,
                hint: 'Rechercher un équipement',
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
                        valeur: null, libelle: 'Tous'),
                    for (final entree in _etats.entries)
                      OptionFiltreMaquette<String?>(
                          valeur: entree.key, libelle: entree.value),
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
                        valeur: null, libelle: 'Tous'),
                    for (final departement in departements)
                      OptionFiltreMaquette<String?>(
                          valeur: departement, libelle: departement),
                  ],
                  onChanged: (v) => setState(() => _departement = v),
                ),
              ),
              const SizedBox(height: 12),
              if (visibles.isEmpty)
                const EmptyState(icon: Icons.inventory_2_outlined,
                    message: 'Aucun équipement.')
              else
                for (final e in visibles)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.nom, maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${e.departement}${e.partie != null ? ' · ${e.partie}' : ''} · ${e.quantite}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: TextButton(
                      onPressed: () async {
                        await context.read<AppState>().api
                            .setEquipementEtat(e.id, e.etatSuivant);
                        _refresh();
                      },
                      child: Text(e.etatLibelle),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
