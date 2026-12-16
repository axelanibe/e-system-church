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
  const _Evenement(
    this.titre,
    this.date,
    this.type, {
    this.theme,
    this.orateur,
    this.dirigeant,
    this.lieu,
  });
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
    final state = context.read<AppState>();
    final api = state.api;
    final cultes =
        state.isMembre ? await api.getMesCultes() : await api.getCultes();
    final activites =
        state.isMembre ? await api.getMesActivites() : await api.getActivites();
    final liste = <_Evenement>[
      for (final c in cultes)
        if (DateTime.tryParse(c.dateHeure) != null)
          _Evenement(
            c.titre,
            DateTime.parse(c.dateHeure),
            'Culte',
            theme: c.theme,
            orateur: c.orateur,
            dirigeant: c.moderateur,
            lieu: c.lieu,
          ),
      for (final a in activites)
        if (DateTime.tryParse(a.dateHeure) != null)
          _Evenement(
            a.titre,
            DateTime.parse(a.dateHeure),
            'Activité',
            dirigeant: a.responsable,
            lieu: a.lieu,
          ),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return liste;
  }

  static const _mois = [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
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
          final visibles =
              tous.where((e) {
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
                      valeur: 'tous',
                      libelle: 'Tous',
                    ),
                    for (final mois in moisPresents)
                      OptionFiltreMaquette<String>(
                        valeur: 'm$mois',
                        libelle: _mois[mois - 1],
                      ),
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
                      valeur: 'tous',
                      libelle: 'Tous',
                    ),
                    for (final type in types)
                      OptionFiltreMaquette<String>(
                        valeur: 't$type',
                        libelle: type,
                      ),
                  ],
                  onChanged: (v) => setState(() => _filtre = v),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (valeur, libelle) in [
                    (tous.length, 'Activités'),
                    (moisPresents.length, 'Mois'),
                    (types.length, 'Types'),
                  ])
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '$valeur',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: PaletteEsc.bleu,
                            ),
                          ),
                          Text(libelle),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (visibles.isEmpty)
                const EmptyState(
                  icon: Icons.calendar_month_outlined,
                  message: 'Rien ici',
                )
              else
                for (var i = 0; i < visibles.length; i++) ...[
                  if (i == 0 ||
                      visibles[i].date.month != visibles[i - 1].date.month ||
                      visibles[i].date.year != visibles[i - 1].date.year)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
                      child: Text(
                        '${_mois[visibles[i].date.month - 1]} ${visibles[i].date.year}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: PaletteEsc.surface,
                      child: Text(
                        '${visibles[i].date.day}',
                        style: const TextStyle(
                          color: PaletteEsc.bleu,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(visibles[i].titre, maxLines: 2),
                    subtitle: Text(
                      [
                        '${visibles[i].date.hour} h ${visibles[i].date.minute.toString().padLeft(2, '0')}',
                        if ((visibles[i].lieu ?? '').isNotEmpty)
                          visibles[i].lieu!,
                        if ((visibles[i].theme ?? '').isNotEmpty)
                          visibles[i].theme!,
                        if ((visibles[i].orateur ?? '').isNotEmpty)
                          visibles[i].orateur!,
                        if ((visibles[i].dirigeant ?? '').isNotEmpty)
                          'Dirigeant, ${visibles[i].dirigeant!}',
                      ].join(' · '),
                      maxLines: 3,
                    ),
                  ),
                ],
            ],
          );
        },
      ),
    );
  }
}
