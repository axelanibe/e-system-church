import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import 'activites_screen.dart';
import 'attestations_screen.dart';
import 'cultes_direct_screen.dart';
import 'departements_screen.dart';
import 'gouvernance_screen.dart';
import 'messages_admin_screen.dart';
import 'pastoral_screen.dart';
import 'patrimoine_screen.dart';
import 'prieres_screen.dart';
import 'rapports_culte_activite_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'serviteurs_screen.dart';
import 'temoignages_screen.dart';

/// Modules de l'église (maquette, écran 21) : 13 cartes, les 13 de la
/// maquette, moins « Identité de l'église » (retirée de Services,
/// 6 déc. 2026, accès par le nom de l'église), en dernière
/// position, « Activités » (V1, migration 039), après « Cultes en
/// direct », et « Témoignages » (lot 3c, migration 041), après
/// « Prières », moins « Rapports d'annexe » (rapports dans la fiche
/// annexe, 6 déc. 2026) et « Bible et école » (carte sur l'accueil,
/// 6 déc. 2026) : la maquette ne parle d'aucune carte Activités,
/// c'est le placement retenu. La carte « Messagerie » ajoutée par la
/// tranche T-Msg-1 a été retirée (design couleurs messagerie,
/// 16 nov. 2026) : la messagerie est désormais un onglet de la barre
/// du bas, une seule entrée par fonction, jamais de doublon avec la
/// barre du bas (Accueil, Membres, Finances, Modules, Messagerie) ni
/// avec la connexion, qui est l'entrée de l'application, ni avec
/// l'espace fidèle, périmètre étanche.
/// T5b : section « Modules épinglés » en tête (Cultes en direct,
/// Suivi pastoral, Prières, liste fixe fidèle à la maquette, sans
/// bascule d'épinglage par l'utilisateur), puis les autres cartes
/// regroupées en 3 groupes de la maquette, plus un champ de recherche
/// qui filtre épinglés et groupes. Refonte Charismatic OS : un module
/// épinglé n'apparaît qu'une fois, en tête, jamais aussi dans son
/// groupe (Cultes en direct, Suivi pastoral et Prières étaient en
/// double). Aucun module supprimé, les sections restent. La carte « Mes annexes » a été
/// retirée de la grille (décision d'Axel, 30 nov. 2026, 14 h 40) :
/// elle part au tiroir (tranche T6) ; entre-temps elle reste joignable
/// par la section Mes annexes du tableau de bord. La carte « Rapports
/// de culte » (T3) va dans « Cultes, vie & formation ».
/// « Bible et école » a quitté la grille (maquette, 6 déc. 2026) :
/// la carte vit sur l'accueil, entre À traiter et Mon réseau.
/// La carte « Messages admin » ouvre MessagesAdminScreen, l'écran
/// dédié de l'administration (contrat : `MessagesAdminScreen`,
/// constructeur par défaut).
/// Cibles d'un groupe sans les modules épinglés : un module épinglé
/// n'apparaît qu'une fois, dans « Modules épinglés », jamais aussi
/// dans son groupe. Aucun module supprimé, les groupes gardent leurs
/// autres cartes, la recherche filtre toujours les deux.
List<String> ciblesGroupeSansEpingle(
  List<String> cibles,
  List<String> epingles,
) => [
  for (final c in cibles)
    if (!epingles.contains(c)) c,
];

class ModulesScreen extends StatefulWidget {
  /// Aller à un onglet de la barre du bas (0 Accueil, 1 Membres,
  /// 2 Finances, 3 Modules). La Messagerie n'est plus un onglet
  /// (décision d'Axel, 30 nov. 2026) : elle s'ouvre par le bouton
  /// en en-tête. Sans [onAller], une carte d'onglet revient
  /// simplement à l'écran précédent.
  final void Function(int index)? onAller;

  /// [sansAppBar] : intégré comme onglet (barre du bas), sans sa propre
  /// barre, l'en-tête clair de HomeScreen donne déjà le titre.
  final bool sansAppBar;

  const ModulesScreen({super.key, this.onAller, this.sansAppBar = false});

  @override
  State<ModulesScreen> createState() => _ModulesScreenState();
}

class _ModulesScreenState extends State<ModulesScreen> {
  static const _modules = [
    (
      'departements',
      'Départements',
      'Familles, cellules, enfants & jeunesse',
      'users-round',
    ),
    (
      'cultes',
      'Cultes en direct',
      'Conducteur chronométré & portes',
      'video',
    ),
    (
      'activites',
      'Activités',
      'Sorties, réunions, formations.',
      'calendar-days',
    ),
    (
      'pastoral',
      'Suivi pastoral',
      'Visites, radars et accompagnements',
      'heart-handshake',
    ),
    (
      'serviteurs',
      'Serviteurs',
      'Affectations et planning.',
      'calendar-check',
    ),
    (
      'gouvernance',
      'Gouvernance',
      'Mandats, procès-verbaux, documents.',
      'scale',
    ),
    (
      'patrimoine',
      'Patrimoine',
      'Biens, salles et maintenance.',
      'building-2',
    ),
    (
      'prieres',
      'Prières',
      'Demandes de prière des membres',
      'flame',
    ),
    (
      'temoignages',
      'Témoignages',
      'Témoignages modérés par l’église',
      'message-square-heart',
    ),
    (
      'rapportsCulte',
      'Rapports de culte',
      'Comptes rendus de cultes et d’activités.',
      'file-text',
    ),
    (
      'rendezVous',
      'Rendez-vous',
      'Demandes et créneaux pastoraux.',
      'clock',
    ),
    (
      'attestations',
      'Actes & certificats',
      'Baptêmes, mariages et attestations.',
      'award',
    ),
    (
      'messages',
      'Messages admin',
      'Messages de l’administration aux églises',
      'send',
    ),
  ];

  /// Modules épinglés de la maquette, moins « Mes annexes »
  /// (décision d'Axel, 30 nov. 2026, 14 h 40). Liste fixe.
  static const _epingles = ['cultes', 'pastoral', 'prieres'];

  /// Les 3 groupes de la maquette. Chaque carte existante y est
  /// rangée ; « Rapports de culte » (T3) va dans « Cultes, vie &
  /// formation », « Attestations d’actes » correspond aux « Actes &
  /// certificats » de la maquette.
  static const _groupes = [
    (
      'Cultes, vie & formation',
      ['departements', 'cultes', 'activites', 'rapportsCulte'],
    ),
    (
      'Suivi & accompagnement',
      ['pastoral', 'serviteurs', 'prieres', 'temoignages', 'rendezVous'],
    ),
    (
      'Administration & annexes',
      [
        'gouvernance',
        'patrimoine',
        'attestations',
        'messages',
      ],
    ),
  ];

  static final _parCible = {
    for (final m in _modules) m.$1: m,
  };

  final _rechercheController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  bool _correspond(
    (String, String, String, String) module,
  ) {
    if (_query.isEmpty) return true;
    return module.$2.toLowerCase().contains(_query) ||
        module.$3.toLowerCase().contains(_query);
  }

  void _pousser(BuildContext context, Widget ecran) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ecran),
    );
  }

  /// Ouvre la vraie fonctionnalité du module [cible].
  void _ouvrir(BuildContext context, String cible) {
    // Écrans partagés avec l'espace membre (Témoignages, École
    // biblique) : enveloppés ici seulement, sur le chemin admin,
    // l'espace membre garde son thème (correction écarts web20).
    final themeAdmin = AppTheme.themeAdmin(Theme.of(context));
    switch (cible) {
      case 'departements':
        _pousser(context, const DepartementsScreen());
      case 'cultes':
        _pousser(context, const CultesDirectScreen());
      case 'activites':
        _pousser(context, const ActivitesScreen());
      case 'pastoral':
        _pousser(context, const PastoralScreen());
      case 'serviteurs':
        _pousser(context, const ServiteursScreen());
      case 'gouvernance':
        _pousser(context, const GouvernanceScreen());
      case 'patrimoine':
        _pousser(context, const PatrimoineScreen());
      case 'prieres':
        _pousser(context, const PrieresScreen());
      case 'temoignages':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Theme(
              data: themeAdmin,
              child: const TemoignagesScreen(),
            ),
          ),
        );
      case 'messages':
        // Écran admin de messages dédié (maquette, écran 31).
        _pousser(context, const MessagesAdminScreen());
      case 'rapportsCulte':
        _pousser(context, const RapportsCulteActiviteScreen());
      case 'rendezVous':
        _pousser(context, const RendezVousAdminScreen());
      case 'attestations':
        _pousser(context, const AttestationsScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final epingles = [
      for (final cible in _epingles)
        if (_parCible[cible] != null && _correspond(_parCible[cible]!))
          _parCible[cible]!,
    ];
    final groupes = [
      for (final (titre, cibles) in _groupes)
        (
          titre,
          [
            for (final cible
                in ciblesGroupeSansEpingle(cibles, _epingles))
              if (_parCible[cible] != null &&
                  _correspond(_parCible[cible]!))
                _parCible[cible]!,
          ],
        ),
    ];
    final aucunResultat = _query.isNotEmpty &&
        epingles.isEmpty &&
        groupes.every((g) => g.$2.isEmpty);
    return Scaffold(
      appBar: widget.sansAppBar
          ? null
          : AppBar(title: const Text('Modules de l’église')),
      // Un seul défilement : titre, recherche, épinglés et groupes
      // dans le même CustomScrollView, sans défilement imbriqué. E5.
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: CustomScrollView(
            slivers: [
              // Titre dans le contenu (point 1), 17 px violet gras.
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    'Services',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: PaletteAdmin.violet,
                    ),
                  ),
                ),
              ),
              // Recherche en champ blanc seul (point 9), pas dans
              // une carte.
              SliverToBoxAdapter(
                child: searchField(
                  controller: _rechercheController,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                  label: 'Rechercher un module',
                  // Maquette ESC (T2 icônes) : SVG recherche, 16 px.
                  iconePrefixe: const IconeLucide(
                    nom: 'search',
                    taille: 16,
                  ),
                ),
              ),
              if (epingles.isNotEmpty)
                SliverToBoxAdapter(
                  child: _carteSection(
                    context,
                    'Modules épinglés',
                    pastille: const Text(
                      'Accès rapide',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: PaletteAdmin.ambre,
                      ),
                    ),
                    enfant: _grille(epingles),
                  ),
                ),
              for (final (titre, modules) in groupes)
                if (modules.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _carteSection(
                      context,
                      titre,
                      enfant: _grille(modules),
                    ),
                  ),
              if (aucunResultat)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 24, 16, 16),
                    child: EmptyState(
                      icon: Icons.search_off_outlined,
                      message: 'Aucun module ne correspond à votre recherche.',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Carte blanche d'une section (maquette) : bordure
  /// #E7E1F2, rayon 16, padding 14, titre 12 px majuscules violet
  /// pour tous les groupes, épinglés comme les autres.
  Widget _carteSection(
    BuildContext context,
    String titre, {
    Widget? pastille,
    required Widget enfant,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: PaletteAdmin.bordure),
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  titre.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: PaletteAdmin.violet,
                  ),
                ),
              ),
              if (pastille != null) ...[
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: PaletteAdmin.orClair,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: pastille,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          enfant,
        ],
      ),
    );
  }

  /// Lignes pleine largeur d'un groupe (ou des épinglés), dans la
  /// carte blanche de la section (point 9 : une seule colonne,
  /// marge 12 px entre les lignes, plus de grille 2 colonnes).
  Widget _grille(List<(String, String, String, String)> modules) {
    return Column(
      children: [
        for (var i = 0; i < modules.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _carteModule(
            context,
            modules[i].$1,
            modules[i].$2,
            modules[i].$3,
            modules[i].$4,
          ),
        ],
      ],
    );
  }

  /// Une ligne pleine largeur (maquette) : carte blanche, pastille
  /// 40x40 #F3EEFA avec icône 18 px violette, nom 12,5 px gras
  /// violet, description 11 px, flèche chevron-right 16 px à droite.
  Widget _carteModule(
    BuildContext context,
    String cible,
    String titre,
    String description,
    String icone,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: PaletteAdmin.bordure),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: () => _ouvrir(context, cible),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: PaletteAdmin.surfaceDouce,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: IconeLucide(
                  nom: icone,
                  taille: 18,
                  couleur: PaletteAdmin.violet,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: PaletteAdmin.violet,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PaletteAdmin.texteAttenue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const IconeLucide(
                nom: 'chevron-right',
                taille: 16,
                couleur: PaletteAdmin.texteAttenue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
