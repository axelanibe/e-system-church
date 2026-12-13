import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/gouvernance.dart';
import '../state/app_state.dart';
import '../utils/organes_eglise.dart';
import '../widgets/common_widgets.dart';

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
  FiltreIntelligent _filtre = const FiltreIntelligent();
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
      appBar: AppBar(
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
          final visibles = _filtre.actif
              ? tous.where((e) =>
                  _etats[e.etat] == _filtre.choix ||
                  e.departement == _filtre.choix).toList()
              : tous;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(children: [
                for (final e in _etats.entries)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(
                          () => _filtre = _filtre.choisir(e.value)),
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
              if (_filtre.actif)
                Align(alignment: Alignment.centerLeft,
                    child: Chip(label: Text(_filtre.choix!),
                        onDeleted: () =>
                            setState(() => _filtre = _filtre.retirer()))),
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
