import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/creation_maquette.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'invitation_groupe_screen.dart';
import 'member_detail_screen.dart';

/// Segments Familles et Cellules. Même logique que Départements,
/// recherche pilule grise, lignes plates, détail avec les membres
/// dedans. Création par petit bouton flottant bas droite, au
/// dessus pilule, aucun ancien bouton de création.

Future<void> _creerFamille(
  BuildContext context,
  List<Member> membres,
  VoidCallback onChangement,
) async {
  final api = context.read<AppState>().api;
  final nomController = TextEditingController();
  final adresseController = TextEditingController();
  final telephoneController = TextEditingController();
  String? chefId;
  final copieMembres = [...membres];
  await ouvrirCreationMaquette(
    context: context,
    titre: 'Nouvelle famille',
    libelleEnregistrer: 'Créer la famille',
    champs: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: nomController,
        label: 'Nom de la famille *',
        aide: 'Ex. Famille Koné',
      ),
      ChampMembreChoisirCreer(
        membres: copieMembres,
        valeur: chefId,
        onChanged: (v) => chefId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => copieMembres.add(m),
        label: 'Responsable',
        aide:
            'Chef de famille : choisissez un membre de la base, '
            'ou créez-le sur place s’il n’y est pas encore.',
      ),
      dialogTextField(
        controller: adresseController,
        label: 'Adresse',
        aide: 'Ex. Cocody, rue des Jardins',
      ),
      dialogTextField(
        controller: telephoneController,
        label: 'Téléphone',
        keyboardType: TextInputType.phone,
        aide: '10 chiffres, ex. 07 07 07 07 07',
      ),
    ],
    estValide: () => nomController.text.trim().length >= 2,
    messageInvalide: 'Entrez un nom de famille (2 lettres au minimum).',
    onEnregistrer: () async {
      try {
        await api.createFamille(
          nom: nomController.text.trim(),
          chefFamilleId: chefId,
          adresse:
              adresseController.text.trim().isEmpty
                  ? null
                  : adresseController.text.trim(),
          telephone:
              telephoneController.text.trim().isEmpty
                  ? null
                  : telephoneController.text.trim(),
        );
        if (context.mounted) showSuccess(context, 'Famille créée.');
        onChangement();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

Future<void> _creerCellule(
  BuildContext context,
  List<Member> membres,
  VoidCallback onChangement,
) async {
  final api = context.read<AppState>().api;
  final nomController = TextEditingController();
  final quartierController = TextEditingController();
  final jourController = TextEditingController();
  final heureController = TextEditingController();
  String? responsableId;
  final copieMembres = [...membres];
  await ouvrirCreationMaquette(
    context: context,
    titre: 'Nouvelle cellule',
    libelleEnregistrer: 'Créer la cellule',
    champs: [
      mentionChampsObligatoires,
      dialogTextField(
        controller: nomController,
        label: 'Nom de la cellule *',
        aide: 'Ex. Cellule de Yopougon',
      ),
      dialogTextField(
        controller: quartierController,
        label: 'Quartier',
        aide: 'Ex. Yopougon Selmer',
      ),
      ChampMembreChoisirCreer(
        membres: copieMembres,
        valeur: responsableId,
        onChanged: (v) => responsableId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => copieMembres.add(m),
        label: 'Responsable',
        aide:
            'Qui anime cette cellule ? Choisissez un membre de la '
            'base, ou créez-le sur place s’il n’y est pas encore.',
      ),
      dialogTextField(
        controller: jourController,
        label: 'Jour de réunion',
        aide: 'Ex. Mercredi',
      ),
      dialogTextField(
        controller: heureController,
        label: 'Heure de réunion',
        aide: 'Ex. 18:30',
      ),
    ],
    estValide: () => nomController.text.trim().length >= 2,
    messageInvalide: 'Entrez un nom de cellule (2 lettres au minimum).',
    onEnregistrer: () async {
      try {
        await api.createCellule(
          nom: nomController.text.trim(),
          quartier:
              quartierController.text.trim().isEmpty
                  ? null
                  : quartierController.text.trim(),
          responsableMemberId: responsableId,
          jourReunion:
              jourController.text.trim().isEmpty
                  ? null
                  : jourController.text.trim(),
          heureReunion:
              heureController.text.trim().isEmpty
                  ? null
                  : heureController.text.trim(),
        );
        if (context.mounted) showSuccess(context, 'Cellule créée.');
        onChangement();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

Future<void> _creerFamilleOuTribu(
  BuildContext context,
  List<Member> membres,
  VoidCallback onChangement,
) async {
  final choix = await montrerFeuilleEsc<String>(
    context: context,
    titre: 'Créer',
    builder:
        (sheetContext) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LignePlateEsc(
              icone: 'users',
              titre: 'Famille',
              onTap: () => Navigator.of(sheetContext).pop('famille'),
            ),
            LignePlateEsc(
              icone: 'users-round',
              titre: 'Tribu',
              separateur: false,
              onTap: () => Navigator.of(sheetContext).pop('tribu'),
            ),
          ],
        ),
  );
  if (!context.mounted || choix == null) return;
  if (choix == 'famille') {
    await _creerFamille(context, membres, onChangement);
    return;
  }
  final nom = TextEditingController();
  await ouvrirCreationMaquette(
    context: context,
    titre: 'Invitation tribu',
    libelleEnregistrer: 'Continuer',
    champs: [dialogTextField(controller: nom, label: 'Nom de la tribu *')],
    estValide: () => nom.text.trim().isNotEmpty,
    messageInvalide: 'Entrez un nom de tribu.',
    fermerApresEnregistrement: false,
    onEnregistrer: () async {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => InvitationGroupeScreen(
            typeGroupe: 'tribu',
            nomGroupe: nom.text.trim(),
          ),
        ),
      );
    },
  );
}

/// Segment Familles, liste plate et détail.
class FamillesSegment extends StatefulWidget {
  final DonneesMembres donnees;
  final VoidCallback onChangement;
  final bool creationVisible;

  const FamillesSegment({
    super.key,
    required this.donnees,
    required this.onChangement,
    this.creationVisible = true,
  });

  @override
  State<FamillesSegment> createState() => _FamillesSegmentState();
}

class _FamillesSegmentState extends State<FamillesSegment> {
  final _recherche = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final donnees = widget.donnees;
    final familles =
        donnees.familles
            .where(
              (f) => _requete.isEmpty || f.nom.toLowerCase().contains(_requete),
            )
            .toList()
          ..sort((a, b) => a.nom.compareTo(b.nom));
    return ZoneBoutonFlottantMaquette(
      tooltip: 'Créer une famille ou une tribu',
      visible: widget.creationVisible && !state.lectureSeule,
      onPressed:
          () => _creerFamilleOuTribu(
            context,
            donnees.membres,
            widget.onChangement,
          ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
        children: [
          RecherchePiluleEsc(
            controller: _recherche,
            hint: 'Rechercher une famille',
            onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 16),
          if (familles.isEmpty)
            EtatVideEsc(
              message:
                  donnees.familles.isEmpty
                      ? 'Aucune famille.'
                      : 'Aucune famille ne correspond à la recherche.',
            )
          else
            for (final famille in familles)
              LignePlateEsc(
                icone: 'users',
                titre: famille.nom,
                sousTitre: [
                  if (donnees.nomMembre(famille.chefFamilleId) != null)
                    'Chef : ${donnees.nomMembre(famille.chefFamilleId)}'
                  else
                    'Sans chef désigné',
                  pluriel(
                    membresDeLaFamille(donnees, famille).length,
                    'membre',
                  ),
                  if ((famille.adresse ?? '').trim().isNotEmpty)
                    famille.adresse!.trim(),
                ].join(' · '),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder:
                          (_) => FamilleDetailScreen(
                            famille: famille,
                            donnees: donnees,
                            onChangement: widget.onChangement,
                          ),
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }
}

/// Segment Cellules, liste plate et détail.
class CellulesSegment extends StatefulWidget {
  final DonneesMembres donnees;
  final VoidCallback onChangement;
  final bool creationVisible;

  const CellulesSegment({
    super.key,
    required this.donnees,
    required this.onChangement,
    this.creationVisible = true,
  });

  @override
  State<CellulesSegment> createState() => _CellulesSegmentState();
}

class _CellulesSegmentState extends State<CellulesSegment> {
  final _recherche = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final donnees = widget.donnees;
    final cellules =
        donnees.cellules
            .where(
              (c) =>
                  _requete.isEmpty ||
                  c.nom.toLowerCase().contains(_requete) ||
                  (c.quartier ?? '').toLowerCase().contains(_requete),
            )
            .toList()
          ..sort((a, b) => a.nom.compareTo(b.nom));
    return ZoneBoutonFlottantMaquette(
      tooltip: 'Créer une cellule',
      visible: widget.creationVisible && !state.lectureSeule,
      onPressed:
          () => _creerCellule(context, donnees.membres, widget.onChangement),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
        children: [
          RecherchePiluleEsc(
            controller: _recherche,
            hint: 'Rechercher une cellule',
            onChanged: (v) => setState(() => _requete = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 16),
          if (cellules.isEmpty)
            EtatVideEsc(
              message:
                  donnees.cellules.isEmpty
                      ? 'Aucune cellule.'
                      : 'Aucune cellule ne correspond à la recherche.',
            )
          else
            for (final cellule in cellules)
              LignePlateEsc(
                icone: 'home',
                titre: cellule.nom,
                sousTitre: [
                  if ((cellule.quartier ?? '').trim().isNotEmpty)
                    cellule.quartier!.trim(),
                  if (donnees.nomMembre(cellule.responsableMemberId) != null)
                    donnees.nomMembre(cellule.responsableMemberId)!,
                  pluriel(
                    membresDeLaCellule(donnees, cellule).length,
                    'membre',
                  ),
                  if ((cellule.jourReunion ?? '').trim().isNotEmpty)
                    [
                      cellule.jourReunion!.trim(),
                      if ((cellule.heureReunion ?? '').trim().isNotEmpty)
                        'à ${cellule.heureReunion!.trim()}',
                    ].join(' '),
                ].join(' · '),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder:
                          (_) => CelluleDetailScreen(
                            cellule: cellule,
                            donnees: donnees,
                            onChangement: widget.onChangement,
                          ),
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }
}

/// Détail d'une famille, chef et membres réels dedans, suppression
/// en trois points. Retour visible, aucun bouton bleu.
class FamilleDetailScreen extends StatefulWidget {
  final Famille famille;
  final DonneesMembres donnees;
  final VoidCallback onChangement;

  const FamilleDetailScreen({
    super.key,
    required this.famille,
    required this.donnees,
    required this.onChangement,
  });

  @override
  State<FamilleDetailScreen> createState() => _FamilleDetailScreenState();
}

class _FamilleDetailScreenState extends State<FamilleDetailScreen> {
  Future<void> _supprimer() async {
    final confirme = await confirmDelete(
      context,
      'Supprimer la famille « ${widget.famille.nom} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteFamille(widget.famille.id);
      if (!mounted) return;
      showSuccess(context, 'Famille supprimée.');
      widget.onChangement();
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final famille = widget.famille;
    final membres = membresDeLaFamille(widget.donnees, famille);
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: NomUneLigne(
          texte: famille.nom,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        actions: [
          if (!state.lectureSeule) ...[
            IconButton(
              tooltip: 'Invitation',
              icon: const Icon(Icons.person_add_outlined, size: 22),
              onPressed:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => InvitationGroupeScreen(
                            typeGroupe: 'famille',
                            nomGroupe: famille.nom,
                            groupeId: famille.id,
                          ),
                    ),
                  ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                icon: const IgnorePointer(
                  child: BoutonPointsSecondaire(onPressed: null),
                ),
                onSelected: (choix) {
                  if (choix == 'supprimer') _supprimer();
                },
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(
                        value: 'supprimer',
                        child: Text('Supprimer la famille'),
                      ),
                    ],
              ),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          if ((famille.adresse ?? '').trim().isNotEmpty)
            LignePlateEsc(
              icone: 'map-pin',
              titre: famille.adresse!.trim(),
              separateur: false,
            ),
          if ((famille.telephone ?? '').trim().isNotEmpty)
            LignePlateEsc(
              icone: 'phone',
              titre: famille.telephone!.trim(),
              separateur: false,
            ),
          TitreSectionEsc(titre: 'Membres (${membres.length})'),
          if (membres.isEmpty)
            const EtatVideEsc(message: 'Aucun membre rattaché à cette famille.')
          else
            for (var i = 0; i < membres.length; i++)
              LigneMembreEsc(
                membre: membres[i].membre,
                sousTitre: membres[i].role,
                separateur: i < membres.length - 1,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder:
                          (_) => MemberDetailScreen(member: membres[i].membre),
                    ),
                  );
                },
              ),
        ],
      ),
    );
  }
}

/// Détail d'une cellule, responsable et membres réels dedans,
/// ajout d'un membre en un toucher par feuille, suppression en
/// trois points. Retour visible, aucun bouton bleu.
class CelluleDetailScreen extends StatefulWidget {
  final Cellule cellule;
  final DonneesMembres donnees;
  final VoidCallback onChangement;

  const CelluleDetailScreen({
    super.key,
    required this.cellule,
    required this.donnees,
    required this.onChangement,
  });

  @override
  State<CelluleDetailScreen> createState() => _CelluleDetailScreenState();
}

class _CelluleDetailScreenState extends State<CelluleDetailScreen> {
  DonneesMembres? _donnees;

  DonneesMembres get donnees => _donnees ?? widget.donnees;

  Future<void> _recharger() async {
    try {
      final chargees = await chargerDonneesMembres(
        context.read<AppState>().api,
      );
      if (mounted) setState(() => _donnees = chargees);
    } catch (_) {
      // La liste déjà affichée reste, sans donnée inventée.
    }
  }

  Future<void> _ajouterMembre() async {
    final deja =
        membresDeLaCellule(donnees, widget.cellule).map((m) => m.id).toSet();
    final candidats =
        donnees.membres.where((m) => !deja.contains(m.id)).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Ajouter à ${widget.cellule.nom}',
      membres: candidats,
      messageVide: 'Tous les membres sont déjà dans cette cellule.',
    );
    if (membre == null || !mounted) return;
    try {
      await context.read<AppState>().api.ajouterMembreCellule(
        memberId: membre.id,
        celluleId: widget.cellule.id,
      );
      if (!mounted) return;
      showSuccess(context, '${membre.fullName} ajouté à la cellule.');
      widget.onChangement();
      await _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimer() async {
    final confirme = await confirmDelete(
      context,
      'Supprimer définitivement la cellule « ${widget.cellule.nom} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteCellule(widget.cellule.id);
      if (!mounted) return;
      showSuccess(context, 'Cellule supprimée.');
      widget.onChangement();
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final cellule = widget.cellule;
    final membres = membresDeLaCellule(donnees, cellule);
    final responsable = donnees.nomMembre(cellule.responsableMemberId);
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: NomUneLigne(
          texte: cellule.nom,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        actions: [
          if (!state.lectureSeule) ...[
            IconButton(
              tooltip: 'Invitation',
              icon: const Icon(Icons.person_add_outlined, size: 22),
              onPressed:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => InvitationGroupeScreen(
                            typeGroupe: 'cellule',
                            nomGroupe: cellule.nom,
                            groupeId: cellule.id,
                          ),
                    ),
                  ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                icon: const IgnorePointer(
                  child: BoutonPointsSecondaire(onPressed: null),
                ),
                onSelected: (choix) {
                  if (choix == 'supprimer') _supprimer();
                },
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(
                        value: 'supprimer',
                        child: Text('Supprimer la cellule'),
                      ),
                    ],
              ),
            ),
          ],
        ],
      ),
      body: ZoneBoutonFlottantMaquette(
        tooltip: 'Ajouter un membre à la cellule',
        visible: !state.lectureSeule,
        onPressed: _ajouterMembre,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
        children: [
          if ((cellule.quartier ?? '').trim().isNotEmpty)
            LignePlateEsc(
              icone: 'map-pin',
              titre: cellule.quartier!.trim(),
              separateur: false,
            ),
          if ((cellule.jourReunion ?? '').trim().isNotEmpty)
            LignePlateEsc(
              icone: 'calendar-days',
              titre: [
                cellule.jourReunion!.trim(),
                if ((cellule.heureReunion ?? '').trim().isNotEmpty)
                  'à ${cellule.heureReunion!.trim()}',
              ].join(' '),
              separateur: false,
            ),
          const TitreSectionEsc(titre: 'Responsable'),
          if (responsable == null)
            const EtatVideEsc(message: 'Aucun responsable désigné.')
          else
            LignePlateEsc(
              icone: 'user-check',
              titre: responsable,
              separateur: false,
            ),
          TitreSectionEsc(titre: 'Membres (${membres.length})'),
          if (membres.isEmpty)
            const EtatVideEsc(message: 'Aucun membre dans cette cellule.')
          else
            for (var i = 0; i < membres.length; i++)
              LigneMembreEsc(
                membre: membres[i],
                separateur: i < membres.length - 1,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MemberDetailScreen(member: membres[i]),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Écran Familles et Cellules poussé, compatibilité des anciens
/// appels. [ongletUnique] 0 Familles, 1 Cellules.
/// [masquerCreation] cache le plus de création.
class FamillesScreen extends StatefulWidget {
  final bool masquerCreation;
  final int? ongletUnique;

  const FamillesScreen({
    super.key,
    this.masquerCreation = false,
    this.ongletUnique,
  });

  @override
  State<FamillesScreen> createState() => _FamillesScreenState();
}

class _FamillesScreenState extends State<FamillesScreen> {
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
    final cellules = widget.ongletUnique == 1;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar:
            widget.masquerCreation
                ? null
                : AppBarMaquette(
                  automaticallyImplyLeading: false,
                  leadingWidth: 84,
                  leading: const RetourMotMaquette(),
                  title: Text(cellules ? 'Cellules' : 'Familles'),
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
            final donnees = snapshot.data!;
            return cellules
                ? CellulesSegment(
                  donnees: donnees,
                  onChangement: _rafraichir,
                  creationVisible: !widget.masquerCreation,
                )
                : FamillesSegment(
                  donnees: donnees,
                  onChangement: _rafraichir,
                  creationVisible: !widget.masquerCreation,
                );
          },
        ),
      ),
    );
  }
}
