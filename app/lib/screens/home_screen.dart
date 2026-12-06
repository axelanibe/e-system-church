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
import '../widgets/short_drawer.dart';
import 'assistant_fidele_screen.dart';
import 'bible_fidele_screen.dart';
import 'dashboard_screen.dart';
import 'ecole_biblique_screen.dart';
import 'finances_screen.dart';
import 'membres_screen.dart';
import 'messagerie_liste_screen.dart';
import 'modules_screen.dart';
import 'notifications_screen.dart';

/// Coquille principale après connexion : 5 destinations.
/// Écrans larges (≥ 900 px) : rail latéral ; écrans étroits : barre
/// inférieure de 5 libellés courts. Réseau et Annonces ne sont plus
/// des onglets : « Annonces récentes » a fusionné avec la
/// modale, le raccourci « Annonce » de l'accueil ouvre la
/// modale, qui montre les annonces récentes. « Mes annexes »
/// ne s'affiche plus sur le tableau de bord : accès unique
/// par le tiroir. La Messagerie n'est plus
/// un onglet (décision d'Axel, 30 nov. 2026) : elle s'ouvre
/// seulement par le bouton en en-tête. L'en-tête sobre est
/// au-dessus de l'écran : hamburger, monogramme ESC, nom de
/// l'église, Messagerie et cloche, sans titre d'écran. Le
/// tiroir court ne montre que l'église courante, « Changer
/// d'église » ouvre l'écran dédié « Mes églises »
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

  /// Ouvrir les Notifications, comme le tiroir court : la page
  /// poussée n'hérite pas du thème local de la coquille, elle est
  /// donc enveloppée dans le thème admin ici.
  void _ouvrirNotifications() {
    final themeAdmin = AppTheme.themeAdmin(Theme.of(context));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: themeAdmin,
          child: const NotificationsScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final wide = MediaQuery.of(context).size.width >= 900;

    // Libellés courts, une ligne : « Accueil », « Bible »,
    // « Membres », « Finances », « Services ». Chaque module est
    // joignable par le tiroir, une seule entrée par
    // fonctionnalité, jamais par une grille.
    // Maquette Charismatic (6 déc. 2026) : Accueil maison
    // (Icons.home), Services tableau de bord (Icons.dashboard).
    const destinations = [
      NavigationDestination(
          icon: IconeLucide(nom: 'home', taille: 20),
          selectedIcon: IconeLucide(nom: 'home', taille: 20),
          label: 'Accueil'),
      NavigationDestination(
          icon: IconeLucide(nom: 'book-open', taille: 20),
          selectedIcon: IconeLucide(nom: 'book-open', taille: 20),
          label: 'Bible'),
      NavigationDestination(
          icon: IconeLucide(nom: 'users', taille: 20),
          selectedIcon: IconeLucide(nom: 'users', taille: 20),
          label: 'Membres'),
      NavigationDestination(
          icon: IconeLucide(nom: 'wallet', taille: 20),
          selectedIcon: IconeLucide(nom: 'wallet', taille: 20),
          label: 'Finances'),
      NavigationDestination(
          icon: IconeLucide(nom: 'layout-dashboard', taille: 20),
          selectedIcon: IconeLucide(nom: 'layout-dashboard', taille: 20),
          label: 'Services'),
    ];

    // Tous les modules sont affichés pour toutes les églises (règle
    // du 11/11/2026) : plus de destination masquée.
    final courant = _index.clamp(0, destinations.length - 1);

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
                // En-tête sobre (maquette Charismatic OS, point 1,
                // modèle Facebook) : blanc, hamburger en pastille,
                // monogramme ESC, nom de l'église en petites
                // capitales sur une ligne, Messagerie et cloche.
                // Pas de titre d'écran, pas de sous-titre, pas de
                // sélecteur d'église : le sélecteur vit dans le
                // tiroir (« Changer d'église »). Les titres
                // d'écran vivent dans le contenu de chaque écran.
                Container(
                  padding:
                      const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: PaletteAdmin.bordure),
                    ),
                  ),
                  child: Row(
                    children: [
                      Builder(
                        builder: (context) => InkWell(
                          onTap: () =>
                              Scaffold.of(context).openDrawer(),
                          borderRadius: BorderRadius.circular(
                              AppRadii.md),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: PaletteAdmin.fond,
                              border: Border.all(
                                  color: PaletteAdmin.bordure),
                              borderRadius: BorderRadius.circular(
                                  AppRadii.md),
                            ),
                            child: const IconeLucide(
                              nom: 'menu',
                              taille: 20,
                              couleur: PaletteAdmin.violet,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: PaletteAdmin.violet,
                          shape: BoxShape.circle,
                        ),
                        child: const Text(
                          'ESC',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            (state.church?.name ?? 'e-System Church')
                                .toUpperCase(),
                            maxLines: 1,
                            style: const TextStyle(
                              color: PaletteAdmin.violet,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                      BoutonMessagerieEnTete(
                        nonLus: _messagesNonLus,
                        onPressed: _ouvrirMessagerie,
                      ),
                      IconButton(
                        onPressed: _ouvrirNotifications,
                        icon: const IconeLucide(
                          nom: 'bell',
                          taille: 22,
                          couleur: PaletteAdmin.violet,
                        ),
                        tooltip: 'Notifications',
                      ),
                    ],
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
