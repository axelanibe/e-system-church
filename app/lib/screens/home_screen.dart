import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/bouton_messagerie_entete.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_clair.dart';
import '../widgets/selecteur_eglise_entete.dart';
import '../widgets/short_drawer.dart';
import 'assistant_fidele_screen.dart';
import 'bible_fidele_screen.dart';
import 'ecole_biblique_screen.dart';
import 'dashboard_screen.dart';
import 'messagerie_liste_screen.dart';
import 'modules_screen.dart';
import 'finances_screen.dart';
import 'membres_screen.dart';

/// Coquille principale après connexion : 5 destinations.
/// Écrans larges (≥ 900 px) : rail latéral ; écrans étroits : barre
/// inférieure de 5 libellés courts. Réseau et Annonces ne sont plus
/// des onglets : « Annonces récentes » a fusionné avec la
/// modale, le raccourci « Annonce » de l'accueil ouvre la
/// modale, qui montre les annonces récentes. « Mes annexes »
/// ne s'affiche plus sur le tableau de bord : accès unique
/// par le tiroir. La Messagerie n'est plus
/// un onglet (décision d'Axel, 30 nov. 2026) : elle s'ouvre
/// seulement par le bouton en en-tête. L'en-tête clair est
/// au-dessus de l'écran. Le tiroir court ne montre que l'église
/// courante, « Changer d'église » ouvre l'écran dédié « Mes églises »
/// (paginé et cherchable), et il ne garde que trois sections
/// (maquette Charismatic, 6 déc. 2026) : Réseau & publications
/// (Mes annexes, Annonces récentes), Outils
/// (Notifications) et Compte (Réglages, À propos de
/// e-System Church). L’Assistant n’est plus dans le tiroir :
/// il flotte sur l’accueil seulement, sans arrière-fond
/// (bouton flottant transparent ci-dessous).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  /// Conversations de messagerie non lues, pour la pastille du
  /// bouton Messagerie en en-tête (maquette ESC, T3). Même calcul
  /// local que la carte d'accueil (MessagerieLectureService, sans
  /// route serveur).
  int _messagesNonLus = 0;

  /// Demande d’onglet pour MembresScreen (tableau de bord : Liste
  /// ou Check-in Enfants). Le numéro de série change à chaque
  /// demande, pour que deux demandes du même onglet soient vues.
  final ValueNotifier<DemandeOngletMembres?> _demandeOngletMembres =
      ValueNotifier(null);
  int _serieDemandeMembres = 0;

  @override
  void initState() {
    super.initState();
    _chargerNonLus();
  }

  @override
  void dispose() {
    _demandeOngletMembres.dispose();
    super.dispose();
  }

  Future<void> _chargerNonLus() async {
    final api = context.read<AppState>().api;
    try {
      await MessagerieLectureService.instance.charger();
      final conversations = await api.getConversationsMessagerie();
      if (!mounted) return;
      setState(
        () => _messagesNonLus = MessagerieLectureService.instance
            .compterConversationsNonLues(conversations),
      );
    } catch (_) {
      // Sans messagerie lisible, pas de badge.
    }
  }

  /// Aller à un onglet, puis rafraîchir la pastille : en quittant la
  /// messagerie, les lectures viennent d'être marquées.
  void _aller(int index) {
    setState(() => _index = index);
    _chargerNonLus();
  }

  /// Aller à Membres sur l’onglet demandé (0 Liste, 5 Check-in
  /// Enfants) : la demande part avant le changement d’onglet, pour
  /// que MembresScreen, recréé par la bascule, la voie dès son
  /// initState.
  void _allerMembres(int onglet) {
    _demandeOngletMembres.value =
        (onglet: onglet, serie: _serieDemandeMembres++);
    _aller(2);
  }

  static const _titles = [
    'Accueil administrateur',
    'Bible et école biblique',
    'Membres et familles',
    'Finances',
    'Services',
  ];

  // Tailles de titre par onglet (maquette, écrans 19, 1, 2, 21).
  static const _taillesTitre = [19.0, 19.0, 23.0, 21.0, 19.0];

  /// Chaque écran reçoit une clé liée à l'église active : après une
  /// bascule d'église, HomeScreen reste monté et les écrans garderaient
  /// sinon leur Future d'avant (données de l'église précédente). La clé
  /// changeante recrée l'écran, donc son chargement, sans refaire la
  /// navigation. Vaut pour les 4 écrans à Future en initState
  /// (Accueil, Bible, Membres, Finances, Modules).
  /// Écran Bible et école (5e onglet, maquette, 6 déc. 2026) :
  /// la Bible est un écran sans Scaffold propre : on l'habille
  /// ici. L'école biblique, qui a sa propre barre, s'ouvre par le
  /// bouton de la barre.
  Widget _ecranBible(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bible et école biblique'),
        actions: [
          IconButton(
            icon: const Icon(Icons.school_outlined),
            tooltip: 'École biblique',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Theme(
                  data: AppTheme.themeAdmin(Theme.of(context)),
                  child: const EcoleBibliqueScreen(),
                ),
              ),
            ),
          ),
        ],
      ),
      body: const BibleFideleScreen(),
    );
  }

  Widget _screenFor(int index, String? egliseId) {
    final cle = ValueKey(egliseId);
    switch (index) {
      case 0:
        return DashboardScreen(
            key: cle,
            onAller: (i) => _aller(i),
            onAllerMembres: _allerMembres);
      case 1:
        // Bible : contenu indépendant de l'église, pas de clé.
        return _ecranBible(context);
      case 2:
        return MembresScreen(key: cle, demandeOnglet: _demandeOngletMembres);
      case 3:
        return FinancesScreen(key: cle);
      case 4:
        return ModulesScreen(key: cle, sansAppBar: true);
      default:
        return DashboardScreen(
            key: cle,
            onAller: (i) => _aller(i),
            onAllerMembres: _allerMembres);
    }
  }

  /// Ouvrir la Messagerie, seule entrée restante (bouton en
  /// en-tête, décision d'Axel, 30 nov. 2026) : la page poussée
  /// n'hérite pas du thème local de la coquille, elle est donc
  /// enveloppée dans le thème admin ici.
  void _ouvrirMessagerie() {
    final themeAdmin = AppTheme.themeAdmin(Theme.of(context));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: themeAdmin,
          child: const MessagerieListeScreen(),
        ),
      ),
    ).then((_) => _chargerNonLus());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final wide = MediaQuery.of(context).size.width >= 900;

    // Libellés courts, une ligne : « Accueil », « Bible »,
    // « Membres », « Finances », « Services ». Les titres complets
    // restent dans _titles. Chaque module est joignable par le tiroir, une
    // seule entrée par fonctionnalité, jamais par une grille.
    // Maquette Charismatic (6 déc. 2026) : Accueil maison
    // (Icons.home), Services tableau de bord (Icons.dashboard).
    const destinations = [
      NavigationDestination(
          icon: IconeLucide(nom: 'home'),
          selectedIcon: IconeLucide(nom: 'home'),
          label: 'Accueil'),
      NavigationDestination(
          icon: IconeLucide(nom: 'book-open'),
          selectedIcon: IconeLucide(nom: 'book-open'),
          label: 'Bible'),
      NavigationDestination(
          icon: IconeLucide(nom: 'users'),
          selectedIcon: IconeLucide(nom: 'users'),
          label: 'Membres'),
      NavigationDestination(
          icon: IconeLucide(nom: 'wallet'),
          selectedIcon: IconeLucide(nom: 'wallet'),
          label: 'Finances'),
      NavigationDestination(
          icon: IconeLucide(nom: 'layout-dashboard'),
          selectedIcon: IconeLucide(nom: 'layout-dashboard'),
          label: 'Services'),
    ];

    // Tous les modules sont affichés pour toutes les églises (règle
    // du 11/11/2026) : plus de destination masquée.
    final courant = _index.clamp(0, _titles.length - 1);

    // Maquette ESC, correction des écarts (1er déc. 2026) : le
    // thème admin descend dans les 5 onglets (fond #F8F6FC,
    // pastille or #E5A910, titres violet #2D0A5E). L'espace
    // membre garde son propre thème.
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      drawer: TiroirCourt(
        onAller: (i) => _aller(i),
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: courant,
              onDestinationSelected: (i) => _aller(i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon,
                    label: Text(d.label),
                  ),
              ],
            ),
          Expanded(
            child: Column(
              children: [
                EnTeteClair(
                  titre: _titles[courant],
                  tailleTitre: _taillesTitre[courant],
                  // Maquette Charismatic OS, en-tête admin : sélecteur
                  // d'église mère et annexe, nom, code et ville de
                  // l'église active. Il ouvre « Mes églises », qui
                  // fait la bascule : la bascule et le bouton
                  // Messagerie ne sont pas touchés.
                  selecteur: const SelecteurEgliseEnTete(),
                  // Maquette ESC (T3 en-tête) : bouton Messagerie en
                  // en-tête sur les 5 onglets, seule entrée de la,
                  // Messagerie (décision d'Axel, 30 nov. 2026).
                  actions: [
                    BoutonMessagerieEnTete(
                      nonLus: _messagesNonLus,
                      onPressed: _ouvrirMessagerie,
                    ),
                  ],
                  // Maquette ESC (T1 couleurs) : fond et bordure de
                  // l'espace admin, l'espace membre garde ses défauts.
                  couleurFond: PaletteAdmin.fond,
                  couleurBordure: PaletteAdmin.bordure,
                  // Maquette : sous-titre 12,5 px EXPL sur Membres
                  // (« Registre des membres et des familles. ») et
                  // sur Finances (« Contributions, caisse et clôtures
                  // de l'église. ») ; les autres onglets n'en ont pas.
                  sousTitre: courant == 2
                      ? 'Registre des membres et des familles.'
                      : courant == 3
                          ? 'Contributions, caisse et clôtures de l’église.'
                          : null,
                  leading: Builder(
                    builder: (context) => IconButton(
                      icon: const IconeLucide(nom: 'menu'),
                      tooltip: 'Menu',
                      onPressed: () =>
                          Scaffold.of(context).openDrawer(),
                    ),
                  ),
                ),
                // T13, D04 : abonnement expiré, bandeau persistant.
                if (state.lectureSeule) const BandeauLectureSeule(),
                Expanded(child: _screenFor(courant, state.church?.id)),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : BarreDuBas(
              destinations: destinations,
              selectedIndex: courant,
              onDestinationSelected: (i) => _aller(i),
            ),
      // Assistant flottant (maquette, 6 déc. 2026) : accueil
      // seulement, sans arrière-fond, aucun cercle, aucun
      // panneau, juste l’icône question et aide en violet
      // (28 px, ombre légère pour rester lisible). Il ouvre
      // la même vue Assistant que le tiroir ouvrait avant.
      // Les écrans poussés ont leur propre coque, ils ne le
      // voient pas : il ne flotte que sur l’accueil.
      floatingActionButton: courant == 0
          ? FloatingActionButton.small(
              tooltip: 'Assistant',
              // Le thème met un fond or sur les boutons
              // flottants : ici fond transparent, aucune
              // élévation, juste l’icône.
              backgroundColor: Colors.transparent,
              elevation: 0,
              focusElevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              disabledElevation: 0,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder:
                        (_) => Theme(
                          data: AppTheme.themeAdmin(Theme.of(context)),
                          child: const AssistantFideleScreen(),
                        ),
                  ),
                );
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Ombre portée de la maquette (drop-shadow 0 1 px
                  // 2 px, noir 35 %) : copie floue et décalée de
                  // l'icône derrière elle, pour rester lisible.
                  Transform.translate(
                    offset: const Offset(0, 1),
                    child: ImageFiltered(
                      imageFilter:
                          ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                      child: const IconeLucide(
                        nom: 'message-circle-question',
                        taille: 28,
                        couleur: Color(0x591A1423),
                      ),
                    ),
                  ),
                  const IconeLucide(
                    nom: 'message-circle-question',
                    taille: 28,
                    couleur: PaletteAdmin.violet,
                  ),
                ],
              ),
            )
          : null,
      ),
    );
  }
}
