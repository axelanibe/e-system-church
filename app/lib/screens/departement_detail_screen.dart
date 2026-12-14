import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../models/serviteurs.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'invitation_groupe_screen.dart';
import 'member_detail_screen.dart';

/// Détail d'un département, lot 3. Responsable réel ou vide
/// honnête, membres réels, programme de service réel, présences de
/// service réelles. Ajout d'un membre par petit bouton flottant
/// bas droite. Aucun responsable inventé.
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
    return DepartementVue(
      nom: widget.departement,
      pole: poleDuDepartement(widget.departement) ?? 'Autres départements',
    );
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
      var departementId = vue.id;
      if (departementId == null) {
        final cree = await api.createDepartement(
          nom: vue.nom,
          description: 'Pôle : ${vue.pole}',
        );
        departementId = cree.id;
      }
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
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
          if (state.canManageMembers)
            IconButton(
              tooltip: 'Invitation',
              icon: const Icon(Icons.person_add_outlined, size: 22),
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
        ],
      ),
      body: ZoneBoutonFlottantMaquette(
        tooltip: 'Ajouter un membre au département',
        visible: state.canManageMembers && _donnees != null,
        onPressed: _ajouterMembre,
        child: _corps(),
      ),
    );
  }

  Widget _corps() {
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
    final confirmees =
        passees.where((l) => l.planning.statut == 'confirme').length;
    final absences = passees.where((l) => l.planning.statut == 'absent').length;

    Widget ligneProgramme(
      ({PlanningServiteur planning, Member? membre}) ligne,
      bool separateur,
    ) {
      return LignePlateEsc(
        icone: 'calendar-check',
        titre: ligne.membre?.fullName ?? 'Serviteur non renseigné',
        sousTitre: [
          dateSeuleLisible(ligne.planning.dateService),
          if ((ligne.planning.roleService ?? '').trim().isNotEmpty)
            ligne.planning.roleService!.trim(),
          ligne.planning.statutLabel,
        ].join(' · '),
        separateur: separateur,
      );
    }

    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 176),
        children: [
          Text(
            [
              if (widget.code.isNotEmpty) widget.code,
              vue.pole,
              pluriel(membres.length, 'membre'),
            ].join(' · '),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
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
            const EtatVideEsc(message: 'Aucun membre dans ce département.')
          else
            for (var i = 0; i < membres.length; i++)
              LigneMembreEsc(
                membre: membres[i],
                separateur: i < membres.length - 1,
                onTap: () async {
                  final change = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => MemberDetailScreen(member: membres[i]),
                    ),
                  );
                  if (change == true && mounted) {
                    widget.onChangement?.call();
                    await _charger();
                  }
                },
              ),
          const TitreSectionEsc(titre: 'Programme'),
          if (aVenir.isEmpty)
            const EtatVideEsc(message: 'Aucun service programmé.')
          else
            for (var i = 0; i < aVenir.length; i++)
              ligneProgramme(aVenir[i], i < aVenir.length - 1),
          const TitreSectionEsc(titre: 'Présences de service'),
          if (passees.isEmpty)
            const EtatVideEsc(message: 'Aucune présence de service passée.')
          else ...[
            Text(
              '$confirmees confirmé${confirmees > 1 ? 's' : ''} · '
              '$absences absence${absences > 1 ? 's' : ''}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < passees.length; i++)
              ligneProgramme(passees[i], i < passees.length - 1),
          ],
        ],
      ),
    );
  }
}
