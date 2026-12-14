import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/creation_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'departement_detail_screen.dart';

/// Segment Départements. Départements groupés par pôles, recherche
/// pilule grise, lignes plates. Nom, responsable réel ou vide
/// honnête, nombre de membres réel, prochain service réel ou rien.
/// Création par petit bouton flottant bas droite, au dessus pilule.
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
  String? _categorie;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _creerDepartement() async {
    final api = context.read<AppState>().api;
    final nomController = TextEditingController();
    final poleController = TextEditingController();
    await ouvrirCreationMaquette(
      context: context,
      titre: 'Nouveau département',
      libelleEnregistrer: 'Créer le département',
      champs: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: nomController,
          label: 'Nom du département *',
        ),
        dialogTextField(controller: poleController, label: 'Pôle'),
      ],
      estValide: () => nomController.text.trim().length >= 2,
      messageInvalide: 'Entrez un nom de département.',
      onEnregistrer: () async {
        try {
          final pole = poleController.text.trim();
          await api.createDepartement(
            nom: nomController.text.trim(),
            description: pole.isEmpty ? null : 'Pôle : $pole',
          );
          if (mounted) showSuccess(context, 'Département créé.');
          widget.onChangement();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final donnees = widget.donnees;
    final toutes = departementsFusionnes(donnees.departements);
    final categories = <String>[];
    for (final vue in toutes) {
      if (!categories.contains(vue.pole)) categories.add(vue.pole);
    }
    final vues = toutes
        .where((vue) =>
            (_categorie == null || vue.pole == _categorie) &&
            (_requete.isEmpty ||
                vue.nom.toLowerCase().contains(_requete) ||
                vue.pole.toLowerCase().contains(_requete)))
        .toList();
    final poles = <String>[];
    for (final vue in vues) {
      if (!poles.contains(vue.pole)) poles.add(vue.pole);
    }
    return ZoneBoutonFlottantMaquette(
      tooltip: 'Créer un département',
      visible: state.canManageMembers,
      onPressed: _creerDepartement,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
        children: [
          RecherchePiluleEsc(
            controller: _recherche,
            hint: 'Rechercher un département',
            onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          FiltreDeroulantMaquette<String?>(
            descripteur: DescripteurFiltreMaquette<String?>(
              libelle: 'Catégorie',
              hintRecherche: 'Rechercher une catégorie',
              valeur: _categorie,
              valeurParDefaut: null,
              options: [
                const OptionFiltreMaquette<String?>(
                    valeur: null, libelle: 'Tous'),
                for (final categorie in categories)
                  OptionFiltreMaquette<String?>(
                      valeur: categorie, libelle: categorie),
              ],
              onChanged: (v) => setState(() => _categorie = v),
            ),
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
      ),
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
        appBar: const AppBarMaquette(
          automaticallyImplyLeading: false,
          leadingWidth: 84,
          leading: RetourMotMaquette(),
          title: Text('Départements'),
        ),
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
