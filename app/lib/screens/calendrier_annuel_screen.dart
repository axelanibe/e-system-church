import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/organes_eglise.dart';
import '../widgets/common_widgets.dart';

/// Calendrier annuel : événements de l'année par mois, thème,
/// orateur, dirigeant. Filtre intelligent Mois ou Type, un choix
/// retire les autres options, puce retirable.
class CalendrierAnnuelScreen extends StatefulWidget {
  const CalendrierAnnuelScreen({super.key});
  @override
  State<CalendrierAnnuelScreen> createState() => _State();
}

class _Evenement {
  final String titre;
  final DateTime date;
  final String type;
  final String? theme;
  final String? orateur;
  final String? dirigeant;
  final String? lieu;
  const _Evenement(this.titre, this.date, this.type,
      {this.theme, this.orateur, this.dirigeant, this.lieu});
}

class _State extends State<CalendrierAnnuelScreen> {
  late Future<List<_Evenement>> _future;
  FiltreIntelligent _filtre = const FiltreIntelligent();

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<List<_Evenement>> _charger() async {
    final api = context.read<AppState>().api;
    final cultes = await api.getCultes();
    final activites = await api.getActivites();
    final liste = <_Evenement>[
      for (final c in cultes)
        if (DateTime.tryParse(c.dateHeure) != null)
          _Evenement(c.titre, DateTime.parse(c.dateHeure), 'Culte',
              theme: c.theme, orateur: c.orateur,
              dirigeant: c.moderateur, lieu: c.lieu),
      for (final a in activites)
        if (DateTime.tryParse(a.dateHeure) != null)
          _Evenement(a.titre, DateTime.parse(a.dateHeure), 'Activité',
              dirigeant: a.responsable, lieu: a.lieu),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return liste;
  }

  static const _mois = [
    'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet',
    'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Calendrier')),
      body: FutureBuilder<List<_Evenement>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final tous = snap.data ?? const <_Evenement>[];
          final visibles = _filtre.actif
              ? tous.where((e) =>
                  e.type == _filtre.choix ||
                  _mois[e.date.month - 1] == _filtre.choix).toList()
              : tous;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (_filtre.actif)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    label: Text(_filtre.choix!),
                    onDeleted: () =>
                        setState(() => _filtre = _filtre.retirer()),
                  ),
                )
              else
                Wrap(spacing: 8, children: [
                  for (final o in _filtre.optionsVisibles(
                      const ['Culte', 'Activité']))
                    ChoiceChip(
                      label: Text(o),
                      selected: false,
                      onSelected: (_) =>
                          setState(() => _filtre = _filtre.choisir(o)),
                    ),
                  for (final m in _mois)
                    if (tous.any((e) => _mois[e.date.month - 1] == m))
                      ChoiceChip(
                        label: Text(m),
                        selected: false,
                        onSelected: (_) =>
                            setState(() => _filtre = _filtre.choisir(m)),
                      ),
                ]),
              const SizedBox(height: 12),
              if (visibles.isEmpty)
                const EmptyState(
                    icon: Icons.calendar_month_outlined,
                    message: 'Aucun événement.')
              else
                for (final e in visibles)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: PaletteEsc.surface,
                      child: Text('${e.date.day}',
                          style: const TextStyle(
                              color: PaletteEsc.bleu,
                              fontWeight: FontWeight.bold)),
                    ),
                    title: Text(e.titre, maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      '${_mois[e.date.month - 1]} ${e.date.year}',
                      if ((e.theme ?? '').isNotEmpty) e.theme!,
                      if ((e.orateur ?? '').isNotEmpty) e.orateur!,
                      if ((e.dirigeant ?? '').isNotEmpty) e.dirigeant!,
                      if ((e.lieu ?? '').isNotEmpty) e.lieu!,
                    ].join(' · '), maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
            ],
          );
        },
      ),
    );
  }
}
