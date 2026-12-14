import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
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
  String _filtre = 'tous';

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
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Calendrier'),
      ),
      body: FutureBuilder<List<_Evenement>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          final tous = snap.data ?? const <_Evenement>[];
          final visibles = tous.where((e) {
            if (_filtre == 'tous') return true;
            if (_filtre.startsWith('m')) {
              return e.date.month == int.tryParse(_filtre.substring(1));
            }
            return e.type == _filtre.substring(1);
          }).toList();
          final moisPresents = <int>[];
          final types = <String>[];
          for (final e in tous) {
            if (!moisPresents.contains(e.date.month)) {
              moisPresents.add(e.date.month);
            }
            if (!types.contains(e.type)) types.add(e.type);
          }
          moisPresents.sort();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              PaireFiltresDeroulantsMaquette<String, String>(
                premier: DescripteurFiltreMaquette<String>(
                  libelle: 'Mois',
                  hintRecherche: 'Rechercher un mois',
                  valeur: _filtre.startsWith('m') ? _filtre : 'tous',
                  valeurParDefaut: 'tous',
                  options: [
                    const OptionFiltreMaquette<String>(
                        valeur: 'tous', libelle: 'Tous'),
                    for (final mois in moisPresents)
                      OptionFiltreMaquette<String>(
                          valeur: 'm$mois', libelle: _mois[mois - 1]),
                  ],
                  onChanged: (v) => setState(() => _filtre = v),
                ),
                second: DescripteurFiltreMaquette<String>(
                  libelle: 'Type',
                  hintRecherche: 'Rechercher un type',
                  valeur: _filtre.startsWith('t') ? _filtre : 'tous',
                  valeurParDefaut: 'tous',
                  options: [
                    const OptionFiltreMaquette<String>(
                        valeur: 'tous', libelle: 'Tous'),
                    for (final type in types)
                      OptionFiltreMaquette<String>(
                          valeur: 't$type', libelle: type),
                  ],
                  onChanged: (v) => setState(() => _filtre = v),
                ),
              ),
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
