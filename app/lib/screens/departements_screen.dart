import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'departement_detail_screen.dart';

/// Segment Départements du lot 3. Seize départements groupés par
/// quatre pôles, recherche pilule grise, lignes plates. Nom,
/// responsable réel ou vide honnête, nombre de membres réel,
/// prochain service réel ou rien. Aucun flottant, aucun bleu.
class DepartementsSegment extends StatefulWidget {
  final DonneesMembres donnees;
  final VoidCallback onChangement;

  const DepartementsSegment({
    super.key,
    required this.donnees,
    required this.onChangement,
  });

  @override
  State<DepartementsSegment> createState() => _DepartementsSegmentState();
}

class _DepartementsSegmentState extends State<DepartementsSegment> {
  final _recherche = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final donnees = widget.donnees;
    final vues =
        departementsFusionnes(donnees.departements)
            .where(
              (vue) =>
                  _requete.isEmpty ||
                  vue.nom.toLowerCase().contains(_requete) ||
                  vue.pole.toLowerCase().contains(_requete),
            )
            .toList();
    final poles = <String>[];
    for (final vue in vues) {
      if (!poles.contains(vue.pole)) poles.add(vue.pole);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        RecherchePiluleEsc(
          controller: _recherche,
          hint: 'Rechercher un département',
          onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
        ),
        if (vues.isEmpty) ...[
          const SizedBox(height: 24),
          const EtatVideEsc(
            message: 'Aucun département ne correspond à la recherche.',
          ),
        ],
        for (final pole in poles) ...[
          TitreSectionEsc(titre: pole),
          for (final vue in vues.where((v) => v.pole == pole))
            _ligne(context, donnees, vue),
        ],
      ],
    );
  }

  Widget _ligne(
    BuildContext context,
    DonneesMembres donnees,
    DepartementVue vue,
  ) {
    final membres = membresDuDepartement(donnees, vue);
    final responsable = donnees.nomMembre(vue.responsableMemberId);
    final prochain = prochainService(donnees, vue);
    final index = departementsFusionnes(
      donnees.departements,
    ).indexWhere((v) => v.nom == vue.nom);
    final code = 'D-${(index + 1).toString().padLeft(2, '0')}';
    return LignePlateEsc(
      icone: 'users-round',
      titre: vue.nom,
      sousTitre: [
        if (responsable != null)
          'Responsable : $responsable'
        else
          'Sans responsable désigné',
        pluriel(membres.length, 'membre'),
        if (prochain != null)
          'Prochain service le ${dateSeuleLisible(prochain)}',
      ].join(' · '),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder:
                (_) => DepartementDetailScreen(
                  departement: vue.nom,
                  code: code,
                  donnees: donnees,
                  onChangement: widget.onChangement,
                ),
          ),
        );
      },
    );
  }
}

/// Écran Départements poussé, même segment, retour visible. Le
/// Menu ne le propose plus, les départements vivent dans Membres.
class DepartementsScreen extends StatefulWidget {
  const DepartementsScreen({super.key});

  @override
  State<DepartementsScreen> createState() => _DepartementsScreenState();
}

class _DepartementsScreenState extends State<DepartementsScreen> {
  late Future<DonneesMembres> _future;

  @override
  void initState() {
    super.initState();
    _future = chargerDonneesMembres(context.read<AppState>().api);
  }

  void _rafraichir() {
    setState(() {
      _future = chargerDonneesMembres(context.read<AppState>().api);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar: AppBar(title: const Text('Départements')),
        body: FutureBuilder<DonneesMembres>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const AppLoading();
            }
            if (snapshot.hasError) {
              return AppError(
                message: snapshot.error.toString(),
                onRetry: _rafraichir,
              );
            }
            return DepartementsSegment(
              donnees: snapshot.data!,
              onChangement: _rafraichir,
            );
          },
        ),
      ),
    );
  }
}
