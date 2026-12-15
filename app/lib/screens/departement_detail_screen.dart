import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/membres_maquette.dart';
import '../models/member.dart';
import '../models/serviteurs.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import 'familles_screen.dart';
import 'invitation_groupe_screen.dart';
import 'member_detail_screen.dart';

/// Détail département, maquette. Carte résumé, Qui gère,
/// programme, membres, présences de service réelles.
/// Nommer, remplacer, révoquer le responsable, historique.
class DepartementDetailScreen extends StatefulWidget {
  final String departement;
  final String code;
  final DonneesMembres? donnees;
  final VoidCallback? onChangement;

  const DepartementDetailScreen({
    super.key,
    required this.departement,
    required this.code,
    this.donnees,
    this.onChangement,
  });

  @override
  State<DepartementDetailScreen> createState() =>
      _DepartementDetailScreenState();
}

class _DepartementDetailScreenState extends State<DepartementDetailScreen> {
  DonneesMembres? _donnees;
  String? _erreur;
  bool _chargement = true;

  @override
  void initState() {
    super.initState();
    _donnees = widget.donnees;
    if (_donnees == null) {
      _charger();
    } else {
      _chargement = false;
    }
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final donnees = await chargerDonneesMembres(context.read<AppState>().api);
      if (!mounted) return;
      setState(() {
        _donnees = donnees;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.toString();
        _chargement = false;
      });
    }
  }

  DepartementVue get _vue {
    final vues = departementsFusionnes(_donnees?.departements ?? const []);
    for (final vue in vues) {
      if (vue.nom == widget.departement) return vue;
    }
    return DepartementVue(nom: widget.departement, pole: 'Autres départements');
  }

  Future<String> _idDepartement(DepartementVue vue) async {
    if (vue.id != null) return vue.id!;
    final cree = await context.read<AppState>().api.createDepartement(
      nom: vue.nom,
      description: 'Pôle : ${vue.pole}',
    );
    return cree.id;
  }

  Future<void> _ajouterMembre() async {
    final donnees = _donnees;
    if (donnees == null) return;
    final vue = _vue;
    final deja = membresDuDepartement(donnees, vue).map((m) => m.id).toSet();
    final candidats =
        donnees.membres.where((m) => !deja.contains(m.id)).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre: 'Ajouter à ${vue.nom}',
      membres: candidats,
      messageVide: 'Tous les membres sont déjà dans ce département.',
    );
    if (membre == null || !mounted) return;
    try {
      final api = context.read<AppState>().api;
      final departementId = await _idDepartement(vue);
      await api.ajouterMembreDepartement(
        memberId: membre.id,
        departementId: departementId,
      );
      if (!mounted) return;
      showSuccess(context, '${membre.fullName} ajouté à ${vue.nom}.');
      widget.onChangement?.call();
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _nommerResponsable() async {
    final donnees = _donnees;
    if (donnees == null) return;
    final vue = _vue;
    final candidats =
        donnees.membres.where((m) => m.id != vue.responsableMemberId).toList()
          ..sort((a, b) => a.fullName.compareTo(b.fullName));
    final membre = await choisirMembreEsc(
      context: context,
      titre:
          vue.responsableMemberId == null
              ? 'Nommer un responsable'
              : 'Remplacer',
      membres: candidats,
      messageVide: 'Aucun membre.',
    );
    if (membre == null || !mounted) return;
    try {
      final api = context.read<AppState>().api;
      if (vue.id == null) {
        await api.createDepartement(
          nom: vue.nom,
          description: 'Pôle : ${vue.pole}',
          responsableMemberId: membre.id,
        );
      } else {
        await api.updateDepartement(
          vue.id!,
          nom: vue.nom,
          responsableMemberId: membre.id,
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Responsable nommé.');
      widget.onChangement?.call();
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _revoquerResponsable() async {
    final vue = _vue;
    if (vue.id == null) return;
    try {
      await context.read<AppState>().api.updateDepartement(
        vue.id!,
        nom: vue.nom,
        effacerResponsable: true,
      );
      if (!mounted) return;
      showSuccess(context, 'Responsable révoqué.');
      widget.onChangement?.call();
      await _charger();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: NomUneLigne(
          texte: widget.departement,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        actions: [
          if (state.canManageMembers) ...[
            BoutonIconeEnteteMaquette(
              icone: 'user-plus',
              tooltip: 'Invitation',
              onPressed:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => InvitationGroupeScreen(
                            typeGroupe: 'departement',
                            nomGroupe: widget.departement,
                            groupeId: _vue.id,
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
                },
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(
                        value: 'ajouter',
                        child: Text('Ajouter un membre'),
                      ),
                    ],
              ),
            ),
          ],
        ],
      ),
      body: _corps(state),
    );
  }

  Widget _corps(AppState state) {
    if (_chargement) return const AppLoading();
    if (_erreur != null) return AppError(message: _erreur!, onRetry: _charger);
    final donnees = _donnees!;
    final vue = _vue;
    final membres = membresDuDepartement(donnees, vue);
    final responsable = donnees.nomMembre(vue.responsableMemberId);
    final programme = programmeDepartement(donnees, vue);
    final aujourdhui = DateTime.now();
    final jour =
        '${aujourdhui.year}-${aujourdhui.month.toString().padLeft(2, '0')}-${aujourdhui.day.toString().padLeft(2, '0')}';
    final aVenir =
        programme
            .where((l) => l.planning.dateService.compareTo(jour) >= 0)
            .toList();
    final passees =
        programme
            .where((l) => l.planning.dateService.compareTo(jour) < 0)
            .toList()
          ..sort(
            (a, b) => b.planning.dateService.compareTo(a.planning.dateService),
          );
    final prochain = prochainService(donnees, vue);

    Widget ligneProgramme(
      ({PlanningServiteur planning, Member? membre}) ligne,
      bool separateur,
    ) {
      return LigneMaquette(
        icone: 'calendar-check',
        titre: ligne.membre?.fullName ?? 'Serviteur non renseigné',
        sousTitre: [
          dateSeuleLisible(ligne.planning.dateService),
          if ((ligne.planning.roleService ?? '').trim().isNotEmpty)
            ligne.planning.roleService!.trim(),
          ligne.planning.statutLabel,
        ].join(', '),
        separateur: separateur,
      );
    }

    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
        children: [
          carteResumeMaquette([
            ('Responsable', responsable ?? 'Responsable absent'),
            ('Membres', pluriel(membres.length, 'membre')),
            (
              'Programme',
              prochain == null
                  ? 'Aucun service programmé'
                  : dateSeuleLisible(prochain),
            ),
          ]),
          QuiGereMaquette(
            entiteNom: vue.nom,
            responsableNom: responsable,
            roleLibelle: 'Responsable',
            peutGerer: state.canManageMembers,
            onNommer: _nommerResponsable,
            onRemplacer: _nommerResponsable,
            onRevoquer: _revoquerResponsable,
            onHistorique:
                vue.id == null
                    ? null
                    : () => ouvrirHistoriqueCorrection(
                      context,
                      entite: 'departement',
                      id: vue.id!,
                      titre: 'Historique, ${vue.nom}',
                    ),
          ),
          const TitreSectionMaquette(titre: 'Programme'),
          if (aVenir.isEmpty)
            const EtatVideMaquette(message: 'Aucun service programmé')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < aVenir.length; i++)
                  ligneProgramme(aVenir[i], i < aVenir.length - 1),
              ],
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
                    onTap: () async {
                      final change = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder:
                              (_) => MemberDetailScreen(member: membres[i]),
                        ),
                      );
                      if (change == true && mounted) {
                        widget.onChangement?.call();
                        await _charger();
                      }
                    },
                  ),
              ],
            ),
          const TitreSectionMaquette(titre: 'Présences de service'),
          if (passees.isEmpty)
            const EtatVideMaquette(message: 'Aucune présence de service')
          else
            ListeMaquette(
              enfants: [
                for (var i = 0; i < passees.length; i++)
                  ligneProgramme(passees[i], i < passees.length - 1),
              ],
            ),
        ],
      ),
    );
  }
}
