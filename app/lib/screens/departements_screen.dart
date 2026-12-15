import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/creation_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/membres_esc.dart';
import 'departement_detail_screen.dart';
import 'enfants_screen.dart';
import 'fonctions_replacees_screen.dart';

/// Création département, maquette. Nom, responsable, description.
/// Responsable choisi dans les membres réels de l'église.
Future<void> creerDepartementMaquette(
  BuildContext context,
  DonneesMembres donnees,
  VoidCallback onChangement,
) async {
  final api = context.read<AppState>().api;
  final nomController = TextEditingController();
  final descriptionController = TextEditingController();
  String? responsableId;
  final copieMembres = [...donnees.membres];
  await ouvrirCreationMaquette(
    context: context,
    titre: 'Nouveau département',
    libelleEnregistrer: 'Créer le département',
    champs: [
      mentionChampsObligatoires,
      dialogTextField(controller: nomController, label: 'Nom *'),
      ChampMembreChoisirCreer(
        membres: copieMembres,
        valeur: responsableId,
        onChanged: (v) => responsableId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => copieMembres.add(m),
        label: 'Responsable',
      ),
      dialogTextField(controller: descriptionController, label: 'Description'),
    ],
    estValide: () => nomController.text.trim().length >= 2,
    messageInvalide: 'Entrez un nom de département.',
    onEnregistrer: () async {
      try {
        final description = descriptionController.text.trim();
        await api.createDepartement(
          nom: nomController.text.trim(),
          description: description.isEmpty ? null : description,
          responsableMemberId: responsableId,
        );
        if (context.mounted) showSuccess(context, 'Département créé.');
        onChangement();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

/// Segment Départements, maquette. Recherche, catégorie déroulante
/// bleue, liste plate. Nom, nombre réel, responsable réel ou
/// absent. Aucun flottant, création en entête Membres.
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

  String _icone(String nom) {
    final n = normaliserSansAccentsMaquette(nom);
    if (n.contains('ecodim')) return 'baby';
    if (n.contains('musical') || n.contains('choral')) return 'mic';
    if (n.contains('accueil')) return 'heart-handshake';
    if (n.contains('secretariat')) return 'file-text';
    if (n.contains('jeunesse')) return 'sparkles';
    if (n.contains('social')) return 'heart';
    if (n.contains('financier')) return 'wallet';
    if (n.contains('priere')) return 'hand';
    if (n.contains('conseil') || n.contains('college')) return 'users-round';
    if (n.contains('logistique') || n.contains('patrimoine')) {
      return 'building-2';
    }
    if (n.contains('communication')) return 'megaphone';
    if (n.contains('formation')) return 'book-open';
    if (n.contains('evangelisation')) return 'send';
    if (n.contains('femmes')) return 'users';
    return 'users-round';
  }

  @override
  Widget build(BuildContext context) {
    final donnees = widget.donnees;
    final toutes = departementsFusionnes(donnees.departements);
    final categories = <String>[];
    for (final vue in toutes) {
      if (!categories.contains(vue.pole)) categories.add(vue.pole);
    }
    final requete = normaliserSansAccentsMaquette(_requete);
    final vues =
        toutes
            .where(
              (vue) =>
                  (_categorie == null || vue.pole == _categorie) &&
                  (requete.isEmpty ||
                      normaliserSansAccentsMaquette(
                        '${vue.nom} ${vue.pole} '
                        '${donnees.nomMembre(vue.responsableMemberId) ?? ''}',
                      ).contains(requete)),
            )
            .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
      children: [
        RechercheMaquette(
          controller: _recherche,
          libelleAccessible: 'Rechercher un département',
          onChanged: (v) => setState(() => _requete = v.trim()),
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
                valeur: null,
                libelle: 'Tous',
              ),
              for (final categorie in categories)
                OptionFiltreMaquette<String?>(
                  valeur: categorie,
                  libelle: categorie,
                ),
            ],
            onChanged: (v) => setState(() => _categorie = v),
          ),
        ),
        const TitreSectionMaquette(titre: 'Départements', haut: 8),
        ListeMaquette(
          bas: 0,
          enfants: [
            LigneMaquette(
              icone: 'users',
              titre: 'Serviteurs',
              sousTitre: 'Serviteurs et planning des services',
              separateur: false,
              onTap:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ServiteursScreen(),
                    ),
                  ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (vues.isEmpty)
          const EtatVideMaquette(message: 'Aucun département')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < vues.length; i++)
                _ligne(donnees, vues[i], separateur: i < vues.length - 1),
            ],
          ),
      ],
    );
  }

  Widget _ligne(
    DonneesMembres donnees,
    DepartementVue vue, {
    required bool separateur,
  }) {
    final membres = membresDuDepartement(donnees, vue);
    final responsable = donnees.nomMembre(vue.responsableMemberId);
    final index = departementsFusionnes(
      donnees.departements,
    ).indexWhere((v) => v.nom == vue.nom);
    final code = 'D-${(index + 1).toString().padLeft(2, '0')}';
    final estEcodim = normaliserSansAccentsMaquette(vue.nom) == 'ecodim';
    return LigneMaquette(
      icone: _icone(vue.nom),
      titre: vue.nom,
      separateur: separateur,
      sousTitre:
          '${pluriel(membres.length, 'membre')}, '
          '${responsable ?? 'Responsable absent'}',
      onTap: () {
        if (estEcodim) {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const EnfantsScreen()));
          return;
        }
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

/// Écran Départements poussé, même segment, retour en mot,
/// création en entête seulement.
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
    final state = context.watch<AppState>();
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: AppBarMaquette(
          automaticallyImplyLeading: false,
          leadingWidth: 84,
          leading: const RetourMotMaquette(),
          title: const Text('Départements'),
          actions: [
            if (state.canManageMembers)
              FutureBuilder<DonneesMembres>(
                future: _future,
                builder:
                    (context, snapshot) => Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: BoutonCreationEnteteMaquette(
                        libelleCourt: 'Département',
                        tooltip: 'Nouveau département',
                        onPressed:
                            snapshot.hasData
                                ? () => creerDepartementMaquette(
                                  context,
                                  snapshot.data!,
                                  _rafraichir,
                                )
                                : null,
                      ),
                    ),
              ),
          ],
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
