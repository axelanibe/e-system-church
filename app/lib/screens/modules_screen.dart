import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dialog_helpers.dart';
import 'activites_screen.dart';
import 'attestations_screen.dart';
import 'bible_fidele_screen.dart';
import 'cultes_direct_screen.dart';
import 'departements_screen.dart';
import 'ecole_biblique_screen.dart';
import 'gouvernance_screen.dart';
import 'identite_institutionnelle_screen.dart';
import 'messages_admin_screen.dart';
import 'pastoral_screen.dart';
import 'patrimoine_screen.dart';
import 'prieres_screen.dart';
import 'rapports_culte_activite_screen.dart';
import 'rapports_recus_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'serviteurs_screen.dart';
import 'temoignages_screen.dart';

/// Modules de l'église (maquette, écran 21) : 16 cartes, les 13 de la
/// maquette plus « Identité institutionnelle » (phase 2), en dernière
/// position, « Activités » (V1, migration 039), après « Cultes en
/// direct », et « Témoignages » (lot 3c, migration 041), après
/// « Prières » : la maquette ne parle d'aucune carte Activités,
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
/// La carte « Bible et école » ouvre les vrais écrans Bible de la T9 :
/// la lecture d'abord, l'école biblique par le bouton de la barre.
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
      Icons.groups_outlined,
    ),
    (
      'cultes',
      'Cultes en direct',
      'Conducteur chronométré, transposition, portes',
      Icons.schedule_outlined,
    ),
    (
      'activites',
      'Activités',
      'Sorties, réunions, formations.',
      Icons.event_outlined,
    ),
    (
      'pastoral',
      'Suivi pastoral',
      'Radar, parcours, visites, accompagnements',
      Icons.track_changes_outlined,
    ),
    (
      'serviteurs',
      'Serviteurs',
      'Affectations et planning.',
      Icons.handshake_outlined,
    ),
    (
      'bible',
      'Bible et école',
      'Lecture, cours et progression.',
      Icons.menu_book_outlined,
    ),
    (
      'gouvernance',
      'Gouvernance',
      'Mandats, procès-verbaux, documents.',
      Icons.verified_outlined,
    ),
    (
      'patrimoine',
      'Patrimoine',
      'Biens, salles et maintenance.',
      Icons.home_work_outlined,
    ),
    (
      'prieres',
      'Prières',
      'Demandes de prière des membres',
      Icons.favorite_outline,
    ),
    (
      'temoignages',
      'Témoignages',
      'Témoignages des membres, modérés par l’église.',
      Icons.mic_outlined,
    ),
    (
      'rapports',
      'Rapports d’annexe',
      'Bilans reçus des annexes.',
      Icons.description_outlined,
    ),
    (
      'rapportsCulte',
      'Rapports de culte',
      'Comptes rendus de cultes et d’activités.',
      Icons.assignment_outlined,
    ),
    (
      'rendezVous',
      'Rendez-vous',
      'Demandes et créneaux pastoraux.',
      Icons.event_available_outlined,
    ),
    (
      'attestations',
      'Attestations d’actes',
      'Baptêmes, mariages et attestations.',
      Icons.badge_outlined,
    ),
    (
      'messages',
      'Messages admin',
      'Messages de l’administration aux églises',
      Icons.message_outlined,
    ),
    (
      'identite',
      'Identité institutionnelle',
      'Logo, coordonnées et modèles hérités.',
      Icons.account_balance_outlined,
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
      ['departements', 'cultes', 'activites', 'bible', 'rapportsCulte'],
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
        'rapports',
        'messages',
        'identite',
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
    (String, String, String, IconData) module,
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
      case 'bible':
        // La Bible est un écran sans Scaffold propre : on l'habille
        // ici, comme dans l'accueil fidèle. L'école biblique, qui a
        // sa propre barre, s'ouvre par le bouton de la barre.
        _pousser(
          context,
          Scaffold(
            appBar: AppBar(
              title: const Text('Bible et école biblique'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.school_outlined),
                  tooltip: 'École biblique',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Theme(
                        data: themeAdmin,
                        child: const EcoleBibliqueScreen(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            body: const BibleFideleScreen(),
          ),
        );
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
      case 'rapports':
        _pousser(context, const RapportsRecusScreen());
      case 'rapportsCulte':
        _pousser(context, const RapportsCulteActiviteScreen());
      case 'rendezVous':
        _pousser(context, const RendezVousAdminScreen());
      case 'attestations':
        _pousser(context, const AttestationsScreen());
      case 'identite':
        _pousser(context, const IdentiteInstitutionnelleScreen());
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
      // Un seul défilement : recherche, épinglés et groupes dans le
      // même CustomScrollView, sans défilement imbriqué. E5. La vue
      // n'a pas de titre propre (maquette, écran 21) : le titre
      // vient de l'en-tête clair de la coquille.
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Maquette, écran 21 : 2 colonnes, sur mobile comme sur
          // bureau (correction écarts web20 : 3 colonnes sur bureau
          // avant).
          const crossAxisCount = 2;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: PaletteAdmin.bordure),
                    borderRadius:
                        BorderRadius.circular(AppRadii.lg),
                  ),
                  child: searchField(
                    controller: _rechercheController,
                    onChanged: (v) => setState(
                      () => _query = v.trim().toLowerCase(),
                    ),
                    label: 'Rechercher un module',
                    // Maquette ESC (T2 icônes) : SVG recherche.
                    iconePrefixe: const IconeAdmin(nom: 'recherche'),
                    dansCarte: true,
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
                    enfant: _grille(crossAxisCount, epingles),
                  ),
                ),
              for (final (titre, modules) in groupes)
                if (modules.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _carteSection(
                      context,
                      titre,
                      enfant: _grille(crossAxisCount, modules),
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
          );
        },
      ),
    );
  }

  /// Carte blanche d'une section (maquette, écran 21) : bordure
  /// #E7E1F2, rayon 16, padding 14, titre 11 px majuscules.
  /// Le titre des épinglés est violet, celui des groupes est atténué.
  Widget _carteSection(
    BuildContext context,
    String titre, {
    Widget? pastille,
    required Widget enfant,
  }) {
    final epingles = pastille != null;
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
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: epingles
                        ? PaletteAdmin.violet
                        : PaletteAdmin.texteAttenue,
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

  /// Grille de cartes d'un groupe (ou des épinglés), dans la carte
  /// blanche de la section (maquette, écran 21 : 2 colonnes,
  /// écart 10 px).
  Widget _grille(
    int crossAxisCount,
    List<(String, String, String, IconData)> modules,
  ) {
    return GridView.count(
      crossAxisCount: crossAxisCount,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Tuiles avec icône (maquette Charismatic OS) : 1,6 en
      // 2 colonnes.
      childAspectRatio: 1.6,
      children: [
        for (final (cible, titre, description, icone) in modules)
          _carteModule(
            context,
            cible,
            titre,
            description,
            icone,
          ),
      ],
    );
  }

  /// Une tuile de la grille (maquette Charismatic OS) : fond
  /// #F8F6FC, bordure #E7E1F2, rayon 12, padding 10, icône dans
  /// une pastille douce à gauche du nom 12,5 px gras violet,
  /// description 11 px atténuée.
  Widget _carteModule(
    BuildContext context,
    String cible,
    String titre,
    String description,
    IconData icone,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: PaletteAdmin.fond,
        border: Border.all(color: PaletteAdmin.bordure),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: () => _ouvrir(context, cible),
        child: Padding(
          // Maquette, écran 21 : 10 px.
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: PaletteAdmin.surfaceDouce,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      icone,
                      size: 18,
                      color: PaletteAdmin.violet,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      // Maquette, écran 21 : 12,5 px.
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: PaletteAdmin.violet,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  // Maquette, écran 21 : 11 px.
                  style: const TextStyle(
                    fontSize: 11,
                    color: PaletteAdmin.texteAttenue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
