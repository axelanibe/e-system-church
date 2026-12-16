import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';

/// Calendrier annuel, intérieur smart compact.
/// Chiffres, recherche, filtres Mois et Type cumulables,
/// année filtrable, ligne courte, détail au toucher.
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
  final _recherche = TextEditingController();
  String _requete = '';
  int? _mois;
  String? _type;
  int? _annee;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  void _recharger() => setState(() => _future = _charger());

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

  static const _moisNoms = [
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

  String _heure(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')} h ${d.minute.toString().padLeft(2, '0')}';

  void _detail(_Evenement e) {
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
                    e.titre,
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
                        icone: 'calendar-days',
                        titre:
                            '${e.date.day} ${_moisNoms[e.date.month - 1]} ${e.date.year}',
                        sousTitre: _heure(e.date),
                      ),
                      if ((e.lieu ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'map-pin',
                          titre: 'Lieu',
                          sousTitre: e.lieu,
                        ),
                      if ((e.theme ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'book-open',
                          titre: 'Thème',
                          sousTitre: e.theme,
                        ),
                      if ((e.orateur ?? '').isNotEmpty)
                        LigneMaquette(
                          icone: 'mic',
                          titre: 'Orateur',
                          sousTitre: e.orateur,
                        ),
                      LigneMaquette(
                        icone: 'user-check',
                        titre: 'Qui gère',
                        sousTitre:
                            (e.dirigeant ?? '').isNotEmpty
                                ? 'Dirigeant · ${e.dirigeant}'
                                : 'Responsable de culte',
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
          if (snap.hasError) {
            return AppError(
              message: 'Calendrier non lisible.',
              onRetry: _recharger,
            );
          }
          final tous = snap.data ?? const <_Evenement>[];
          final maintenant = DateTime.now();
          final visibles =
              tous.where((e) {
                if (_mois != null && e.date.month != _mois) return false;
                if (_type != null && e.type != _type) return false;
                if (_annee != null && e.date.year != _annee) return false;
                if (_requete.isNotEmpty &&
                    !normaliserSansAccentsMaquette(
                      '${e.titre} ${e.theme ?? ''} ${e.orateur ?? ''} '
                      '${e.dirigeant ?? ''} ${e.lieu ?? ''} ${e.type}',
                    ).contains(normaliserSansAccentsMaquette(_requete))) {
                  return false;
                }
                return true;
              }).toList();
          final moisPresents = <int>[];
          final types = <String>[];
          final annees = <int>[];
          for (final e in tous) {
            if (!moisPresents.contains(e.date.month)) {
              moisPresents.add(e.date.month);
            }
            if (!types.contains(e.type)) types.add(e.type);
            if (!annees.contains(e.date.year)) annees.add(e.date.year);
          }
          moisPresents.sort();
          annees.sort();
          return RefreshIndicator(
            color: PaletteEsc.bleu,
            onRefresh: () async => _recharger(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _ChiffresC([
                  (
                    '${tous.where((e) => e.date.month == maintenant.month && e.date.year == maintenant.year).length}',
                    'Ce mois',
                  ),
                  ('${tous.where((e) => e.type == 'Culte').length}', 'Cultes'),
                  (
                    '${tous.where((e) => e.type == 'Activité').length}',
                    'Activités',
                  ),
                ]),
                const SizedBox(height: 12),
                RechercheMaquette(
                  controller: _recherche,
                  hint: 'Rechercher',
                  libelleAccessible: 'Rechercher un événement',
                  onChanged: (v) => setState(() => _requete = v.trim()),
                ),
                const SizedBox(height: 12),
                PaireFiltresDeroulantsMaquette<int?, String?>(
                  premier: DescripteurFiltreMaquette<int?>(
                    libelle: 'Mois',
                    hintRecherche: 'Rechercher un mois',
                    valeur: _mois,
                    valeurParDefaut: null,
                    options: [
                      const OptionFiltreMaquette<int?>(
                        valeur: null,
                        libelle: 'Tous',
                      ),
                      for (final mois in moisPresents)
                        OptionFiltreMaquette<int?>(
                          valeur: mois,
                          libelle: _moisNoms[mois - 1],
                        ),
                    ],
                    onChanged: (v) => setState(() => _mois = v),
                  ),
                  second: DescripteurFiltreMaquette<String?>(
                    libelle: 'Type',
                    hintRecherche: 'Rechercher un type',
                    valeur: _type,
                    valeurParDefaut: null,
                    options: [
                      const OptionFiltreMaquette<String?>(
                        valeur: null,
                        libelle: 'Tous',
                      ),
                      for (final type in types)
                        OptionFiltreMaquette<String?>(
                          valeur: type,
                          libelle: type,
                        ),
                    ],
                    onChanged: (v) => setState(() => _type = v),
                  ),
                ),
                const SizedBox(height: 8),
                FiltreDeroulantMaquette<int?>(
                  descripteur: DescripteurFiltreMaquette<int?>(
                    libelle: 'Année',
                    hintRecherche: 'Rechercher une année',
                    valeur: _annee,
                    valeurParDefaut: null,
                    options: [
                      const OptionFiltreMaquette<int?>(
                        valeur: null,
                        libelle: 'Toutes',
                      ),
                      for (final annee in annees)
                        OptionFiltreMaquette<int?>(
                          valeur: annee,
                          libelle: '$annee',
                        ),
                    ],
                    onChanged: (v) => setState(() => _annee = v),
                  ),
                ),
                const SizedBox(height: 12),
                if (visibles.isEmpty)
                  const EtatVideMaquette(message: 'Aucun événement.')
                else
                  ListeMaquette(
                    enfants: [
                      for (var i = 0; i < visibles.length; i++) ...[
                        if (i == 0 ||
                            visibles[i].date.month !=
                                visibles[i - 1].date.month ||
                            visibles[i].date.year !=
                                visibles[i - 1].date.year)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                            child: Text(
                              '${_moisNoms[visibles[i].date.month - 1]} '
                              '${visibles[i].date.year}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: PaletteEsc.texte,
                              ),
                            ),
                          ),
                        LigneMaquette(
                          debut: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: PaletteEsc.surface,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${visibles[i].date.day}',
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: PaletteEsc.bleu,
                                ),
                              ),
                            ),
                          ),
                          titre: visibles[i].titre,
                          sousTitre: [
                            _heure(visibles[i].date),
                            if ((visibles[i].lieu ?? '').isNotEmpty)
                              visibles[i].lieu!,
                          ].join(' · '),
                          valeur: visibles[i].type,
                          separateur: i < visibles.length - 1,
                          onTap: () => _detail(visibles[i]),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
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
