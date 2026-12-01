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
/// qui filtre épinglés et groupes. La carte « Mes annexes » a été
/// retirée de la grille (décision d'Axel, 30 nov. 2026, 14 h 40) :
/// elle part au tiroir (tranche T6) ; entre-temps elle reste joignable
/// par la section Mes annexes du tableau de bord. La carte « Rapports
/// de culte » (T3) va dans « Cultes, vie & formation ».
/// La carte « Bible et école » ouvre les vrais écrans Bible de la T9 :
/// la lecture d'abord, l'école biblique par le bouton de la barre.
/// La carte « Messages admin » ouvre MessagesAdminScreen, l'écran
/// dédié de l'administration (contrat : `MessagesAdminScreen`,
/// constructeur par défaut).
class ModulesScreen extends StatefulWidget {
  /// Aller à un onglet de la barre du bas (0 Accueil, 1 Membres,
  /// 2 Finances, 3 Modules, 4 Messagerie). Sans [onAller], une carte d'onglet revient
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
                      builder: (_) => const EcoleBibliqueScreen(),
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
        _pousser(context, const TemoignagesScreen());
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
            for (final cible in cibles)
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
      // Un seul défilement : en-tête, recherche, épinglés et groupes
      // dans le même CustomScrollView, sans défilement imbriqué. E5.
      body: LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth > 600 ? 3 : 2;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tous les modules',
                        // Maquette, écran 21 : 16 px.
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Une carte par fonction : touchez un module pour ouvrir '
                        'son écran.',
                        // Maquette, écran 21 : 12,5 px.
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: searchField(
                  controller: _rechercheController,
                  onChanged: (v) => setState(
                    () => _query = v.trim().toLowerCase(),
                  ),
                  label: 'Rechercher un module',
                  // Maquette ESC (T2 icônes) : SVG recherche.
                  iconePrefixe: const IconeAdmin(nom: 'recherche'),
                ),
              ),
              if (epingles.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _titreSection(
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
                  ),
                ),
                _grille(crossAxisCount, epingles),
              ],
              for (final (titre, modules) in groupes)
                if (modules.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _titreSection(context, titre),
                  ),
                  _grille(crossAxisCount, modules),
                ],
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

  /// Titre de section, avec une pastille facultative à droite
  /// (ex. « Accès rapide » des épinglés).
  Widget _titreSection(BuildContext context, String titre, {Widget? pastille}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Text(
            titre,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
          ),
          if (pastille != null) ...[
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: PaletteAdmin.orClair,
                borderRadius: BorderRadius.circular(999),
              ),
              child: pastille,
            ),
          ],
        ],
      ),
    );
  }

  /// Grille de cartes d'un groupe (ou des épinglés).
  Widget _grille(
    int crossAxisCount,
    List<(String, String, String, IconData)> modules,
  ) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverGrid.count(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 9,
        crossAxisSpacing: 9,
        // Cartes compactes, à la hauteur de leur contenu
        // (icône, titre, description) : 1,25 en 2 colonnes,
        // 2,0 en 3 colonnes. L'ancien 0,82 laissait un grand
        // vide blanc sous chaque module.
        childAspectRatio: crossAxisCount == 2 ? 1.25 : 2.0,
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
      ),
    );
  }

  /// Une carte de la grille, blanche et conforme à la maquette
  /// écran 21.
  Widget _carteModule(
    BuildContext context,
    String cible,
    String titre,
    String description,
    IconData icone,
  ) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _ouvrir(context, cible),
        child: Padding(
          // Maquette, écran 21 (.modcard) : 10 px.
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icone,
                    color: PaletteAdmin.or,
                    size: 19,
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right,
                    color: PaletteAdmin.or,
                    size: 15,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Zone de titre de hauteur fixe (2 lignes de 13 px) : le
              // sous-titre commence à la même hauteur d'une carte à
              // l'autre, titres et chevrons alignés. E10.
              SizedBox(
                height: 32,
                child: Text(
                  titre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  // Maquette, écran 21 (.modcard .mt) : 13 px.
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  // Maquette, écran 21 (.modcard .md) : 11 px.
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
