import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/creation_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import 'invitation_groupe_screen.dart';
import 'member_detail_screen.dart';

/// Segments Familles et Cellules, maquette. Recherche, liste
/// plate, détail carte et Qui gère. Création en entête Membres,
/// aucun flottant dans les listes.

Future<void> creerFamilleMaquette(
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
      dialogTextField(controller: nomController, label: 'Nom *'),
      ChampMembreChoisirCreer(
        membres: copieMembres,
        valeur: chefId,
        onChanged: (v) => chefId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => copieMembres.add(m),
        label: 'Chef',
      ),
      dialogTextField(controller: adresseController, label: 'Adresse'),
      dialogTextField(
        controller: telephoneController,
        label: 'Téléphone',
        keyboardType: TextInputType.phone,
      ),
    ],
    estValide: () => nomController.text.trim().length >= 2,
    messageInvalide: 'Entrez un nom de famille.',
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

Future<void> creerCelluleMaquette(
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
      dialogTextField(controller: nomController, label: 'Nom *'),
      dialogTextField(controller: quartierController, label: 'Quartier'),
      ChampMembreChoisirCreer(
        membres: copieMembres,
        valeur: responsableId,
        onChanged: (v) => responsableId = v,
        onCreerMembre: creerMembreSurPlace(api),
        onMembreCree: (m) => copieMembres.add(m),
        label: 'Responsable',
      ),
      dialogTextField(controller: jourController, label: 'Jour de réunion'),
      dialogTextField(controller: heureController, label: 'Heure de réunion'),
    ],
    estValide: () => nomController.text.trim().length >= 2,
    messageInvalide: 'Entrez un nom de cellule.',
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

/// Famille ou tribu, choix maquette, fonctions gardées.
Future<void> creerFamilleOuTribuMaquette(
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
            LigneMaquette(
              icone: 'users',
              titre: 'Famille',
              onTap: () => Navigator.of(sheetContext).pop('famille'),
            ),
            LigneMaquette(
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
    await creerFamilleMaquette(context, membres, onChangement);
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
          builder:
              (_) => InvitationGroupeScreen(
                typeGroupe: 'tribu',
                nomGroupe: nom.text.trim(),
              ),
        ),
      );
    },
  );
}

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
    final donnees = widget.donnees;
    final requete = normaliserSansAccentsMaquette(_requete);
    final familles =
        donnees.familles
            .where(
              (f) =>
                  requete.isEmpty ||
                  normaliserSansAccentsMaquette(
                    '${f.nom} ${donnees.nomMembre(f.chefFamilleId) ?? ''}',
                  ).contains(requete),
            )
            .toList()
          ..sort((a, b) => a.nom.compareTo(b.nom));
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
      children: [
        RechercheMaquette(
          controller: _recherche,
          libelleAccessible: 'Rechercher une famille',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const TitreSectionMaquette(titre: 'Familles', haut: 8),
        if (familles.isEmpty)
          const EtatVideMaquette(message: 'Aucune famille')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < familles.length; i++)
                LigneMaquette(
                  icone: 'users',
                  titre: familles[i].nom,
                  separateur: i < familles.length - 1,
                  sousTitre:
                      'Famille, '
                      '${pluriel(membresDeLaFamille(donnees, familles[i]).length, 'membre')}, '
                      '${donnees.nomMembre(familles[i].chefFamilleId) ?? 'Responsable absent'}',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder:
                            (_) => FamilleDetailScreen(
                              famille: familles[i],
                              donnees: donnees,
                              onChangement: widget.onChangement,
                            ),
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}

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
    final donnees = widget.donnees;
    final requete = normaliserSansAccentsMaquette(_requete);
    final cellules =
        donnees.cellules
            .where(
              (c) =>
                  requete.isEmpty ||
                  normaliserSansAccentsMaquette(
                    '${c.nom} ${c.quartier ?? ''} '
                    '${donnees.nomMembre(c.responsableMemberId) ?? ''}',
                  ).contains(requete),
            )
            .toList()
          ..sort((a, b) => a.nom.compareTo(b.nom));
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
      children: [
        RechercheMaquette(
          controller: _recherche,
          libelleAccessible: 'Rechercher une cellule',
          onChanged: (v) => setState(() => _requete = v.trim()),
        ),
        const TitreSectionMaquette(titre: 'Cellules', haut: 8),
        if (cellules.isEmpty)
          const EtatVideMaquette(message: 'Aucune cellule')
        else
          ListeMaquette(
            enfants: [
              for (var i = 0; i < cellules.length; i++)
                LigneMaquette(
                  icone: 'hand',
                  titre: cellules[i].nom,
                  separateur: i < cellules.length - 1,
                  sousTitre: [
                    pluriel(
                      membresDeLaCellule(donnees, cellules[i]).length,
                      'membre',
                    ),
                    if ((cellules[i].jourReunion ?? '').trim().isNotEmpty)
                      [
                        cellules[i].jourReunion!.trim(),
                        if ((cellules[i].heureReunion ?? '').trim().isNotEmpty)
                          cellules[i].heureReunion!.trim(),
                      ].join(', '),
                    donnees.nomMembre(cellules[i].responsableMemberId) ??
                        'Responsable absent',
                  ].join(', '),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder:
                            (_) => CelluleDetailScreen(
                              cellule: cellules[i],
                              donnees: donnees,
                              onChangement: widget.onChangement,
                            ),
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}

/// Carte résumé détail, lignes nom et valeur, maquette.
Widget carteResumeMaquette(List<(String, String)> lignes) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    decoration: BoxDecoration(
      color: PaletteEsc.blanc,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        for (var i = 0; i < lignes.length; i++)
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration:
                i < lignes.length - 1
                    ? const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: PaletteEsc.ligne),
                      ),
                    )
                    : null,
            child: Row(
              children: [
                Text(
                  lignes[i].$1,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    lignes[i].$2,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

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
  DonneesMembres? _donnees;
  Famille? _famille;

  DonneesMembres get donnees => _donnees ?? widget.donnees;
  Famille get famille => _famille ?? widget.famille;

  Future<void> _recharger() async {
    try {
      final chargees = await chargerDonneesMembres(
        context.read<AppState>().api,
      );
      if (!mounted) return;
      setState(() {
        _donnees = chargees;
        for (final f in chargees.familles) {
          if (f.id == widget.famille.id) _famille = f;
        }
      });
    } catch (_) {
      // Liste déjà affichée gardée, aucune donnée inventée.
    }
  }

  Future<void> _nommerChef() async {
    final candidats =
        donnees.membres.where((m) => m.id != famille.chefFamilleId).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: famille.chefFamilleId == null ? 'Nommer un chef' : 'Remplacer',
      membres: candidats,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    try {
      await context.read<AppState>().api.updateFamille(
        famille.id,
        nom: famille.nom,
        chefFamilleId: membre.id,
      );
      if (!mounted) return;
      showSuccess(context, 'Chef nommé.');
      widget.onChangement();
      await _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquerChef() async {
    try {
      await context.read<AppState>().api.updateFamille(
        famille.id,
        nom: famille.nom,
        effacerChef: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Chef révoqué.');
      widget.onChangement();
      await _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimer() async {
    final confirme = await confirmDelete(
      context,
      'Supprimer la famille « ${famille.nom} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteFamille(famille.id);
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
    final membres = membresDeLaFamille(donnees, famille);
    final chef = donnees.nomMembre(famille.chefFamilleId);
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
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
            BoutonIconeEnteteMaquette(
              icone: 'user-plus',
              tooltip: 'Invitation',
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
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                icon: const IgnorePointer(
                  child: BoutonIconeEnteteMaquette(
                    icone: 'more-horizontal',
                    tooltip: 'Plus d’actions',
                    onPressed: null,
                  ),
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
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          carteResumeMaquette([
            ('Famille', famille.nom),
            ('Chef', chef ?? 'Responsable absent'),
            ('Membres', pluriel(membres.length, 'membre')),
            if ((famille.adresse ?? '').trim().isNotEmpty)
              ('Adresse', famille.adresse!.trim()),
            if ((famille.telephone ?? '').trim().isNotEmpty)
              ('Téléphone', famille.telephone!.trim()),
          ]),
          QuiGereMaquette(
            entiteNom: famille.nom,
            responsableNom: chef,
            roleLibelle: 'Chef de famille',
            peutGerer: !state.lectureSeule,
            onNommer: _nommerChef,
            onRemplacer: _nommerChef,
            onRevoquer: _revoquerChef,
            onHistorique:
                () => ouvrirHistoriqueCorrection(
                  context,
                  entite: 'famille',
                  id: famille.id,
                  titre: 'Historique, ${famille.nom}',
                ),
          ),
          const TitreSectionMaquette(titre: 'Membres'),
          if (membres.isEmpty)
            const EtatVideMaquette(message: 'Aucun membre')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < membres.length; i++)
                  LigneMembreEsc(
                    membre: membres[i].membre,
                    sousTitre: membres[i].role,
                    separateur: i < membres.length - 1,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder:
                              (_) =>
                                  MemberDetailScreen(member: membres[i].membre),
                        ),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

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
  Cellule? _cellule;

  DonneesMembres get donnees => _donnees ?? widget.donnees;
  Cellule get cellule => _cellule ?? widget.cellule;

  Future<void> _recharger() async {
    try {
      final chargees = await chargerDonneesMembres(
        context.read<AppState>().api,
      );
      if (!mounted) return;
      setState(() {
        _donnees = chargees;
        for (final c in chargees.cellules) {
          if (c.id == widget.cellule.id) _cellule = c;
        }
      });
    } catch (_) {
      // Liste déjà affichée gardée, aucune donnée inventée.
    }
  }

  Future<void> _nommerResponsable() async {
    final candidats =
        donnees.membres
            .where((m) => m.id != cellule.responsableMemberId)
            .toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre:
          cellule.responsableMemberId == null
              ? 'Nommer un responsable'
              : 'Remplacer',
      membres: candidats,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    try {
      await context.read<AppState>().api.updateCellule(
        cellule.id,
        nom: cellule.nom,
        responsableMemberId: membre.id,
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable nommé.');
      widget.onChangement();
      await _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquerResponsable() async {
    try {
      await context.read<AppState>().api.updateCellule(
        cellule.id,
        nom: cellule.nom,
        effacerResponsable: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable révoqué.');
      widget.onChangement();
      await _recharger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _ajouterMembre() async {
    final deja = membresDeLaCellule(donnees, cellule).map((m) => m.id).toSet();
    final candidats =
        donnees.membres.where((m) => !deja.contains(m.id)).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Ajouter à ${cellule.nom}',
      membres: candidats,
      messageVide: 'Tous les membres sont déjà dans cette cellule.',
    );
    if (membre == null || !mounted) return;
    try {
      await context.read<AppState>().api.ajouterMembreCellule(
        memberId: membre.id,
        celluleId: cellule.id,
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
      'Supprimer définitivement la cellule « ${cellule.nom} » ?',
    );
    if (!confirme || !mounted) return;
    try {
      await context.read<AppState>().api.deleteCellule(cellule.id);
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
    final membres = membresDeLaCellule(donnees, cellule);
    final responsable = donnees.nomMembre(cellule.responsableMemberId);
    final programme = [
      if ((cellule.jourReunion ?? '').trim().isNotEmpty)
        cellule.jourReunion!.trim(),
      if ((cellule.heureReunion ?? '').trim().isNotEmpty)
        cellule.heureReunion!.trim(),
    ].join(', ');
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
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
            BoutonIconeEnteteMaquette(
              icone: 'user-plus',
              tooltip: 'Invitation',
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
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                icon: const IgnorePointer(
                  child: BoutonIconeEnteteMaquette(
                    icone: 'more-horizontal',
                    tooltip: 'Plus d’actions',
                    onPressed: null,
                  ),
                ),
                onSelected: (choix) {
                  if (choix == 'ajouter') _ajouterMembre();
                  if (choix == 'supprimer') _supprimer();
                },
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(
                        value: 'ajouter',
                        child: Text('Ajouter un membre'),
                      ),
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          carteResumeMaquette([
            ('Responsable', responsable ?? 'Responsable absent'),
            if (programme.isNotEmpty) ('Programme', programme),
            if ((cellule.quartier ?? '').trim().isNotEmpty)
              ('Quartier', cellule.quartier!.trim()),
            ('Membres', pluriel(membres.length, 'membre')),
          ]),
          QuiGereMaquette(
            entiteNom: cellule.nom,
            responsableNom: responsable,
            roleLibelle: 'Responsable',
            peutGerer: !state.lectureSeule,
            onNommer: _nommerResponsable,
            onRemplacer: _nommerResponsable,
            onRevoquer: _revoquerResponsable,
            onHistorique:
                () => ouvrirHistoriqueCorrection(
                  context,
                  entite: 'cellule',
                  id: cellule.id,
                  titre: 'Historique, ${cellule.nom}',
                ),
          ),
          const TitreSectionMaquette(titre: 'Membres'),
          if (membres.isEmpty)
            const EtatVideMaquette(message: 'Aucun membre')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < membres.length; i++)
                  LigneMembreEsc(
                    membre: membres[i],
                    separateur: i < membres.length - 1,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder:
                              (_) => MemberDetailScreen(member: membres[i]),
                        ),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Écran Familles et Cellules poussé, compatibilité anciens appels.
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
    final state = context.watch<AppState>();
    final cellules = widget.ongletUnique == 1;
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar:
            widget.masquerCreation
                ? null
                : AppBarMaquette(
                  automaticallyImplyLeading: false,
                  leadingWidth: 84,
                  leading: const RetourMotMaquette(),
                  title: Text(cellules ? 'Cellules' : 'Familles'),
                  actions: [
                    if (!state.lectureSeule)
                      FutureBuilder<DonneesMembres>(
                        future: _future,
                        builder:
                            (context, snapshot) => Padding(
                              padding: const EdgeInsets.only(right: 14),
                              child: BoutonCreationEnteteMaquette(
                                libelleCourt: cellules ? 'Cellule' : 'Famille',
                                tooltip:
                                    cellules
                                        ? 'Nouvelle cellule'
                                        : 'Nouvelle famille',
                                onPressed:
                                    snapshot.hasData
                                        ? () =>
                                            cellules
                                                ? creerCelluleMaquette(
                                                  context,
                                                  snapshot.data!.membres,
                                                  _rafraichir,
                                                )
                                                : creerFamilleOuTribuMaquette(
                                                  context,
                                                  snapshot.data!.membres,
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
