import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_admin.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/bouton_messagerie_entete.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_clair.dart';
import '../widgets/selecteur_eglise_entete.dart';
import '../widgets/short_drawer.dart';
import 'dashboard_screen.dart';
import 'messagerie_liste_screen.dart';
import 'modules_screen.dart';
import 'finances_screen.dart';
import 'membres_screen.dart';

/// Coquille principale après connexion : 4 destinations.
/// Écrans larges (≥ 900 px) : rail latéral ; écrans étroits : barre
/// inférieure de 4 libellés courts. Réseau et Annonces ne sont plus
/// des onglets : ils restent accessibles par le tableau de bord
/// (« Mes annexes », « Annonces récentes »), qui les montre
/// directement, sans déplacement inutile. La Messagerie n'est plus
/// un onglet (décision d'Axel, 30 nov. 2026) : elle s'ouvre
/// seulement par le bouton en en-tête. L'en-tête clair est
/// au-dessus de l'écran. Le tiroir court ne montre que l'église
/// courante, « Changer d'église » ouvre l'écran dédié « Mes églises »
/// (paginé et cherchable), et il ne garde que deux sections
/// (maquette, écran 20) : Outils (Notifications, Paiements
/// automatiques, File hors ligne, Qualité et bascule) et Compte
/// (Mon abonnement, Réglages, À propos de e-System Church).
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

  @override
  void initState() {
    super.initState();
    _chargerNonLus();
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

  static const _titles = [
    'Accueil administrateur',
    'Membres et familles',
    'Finances',
    'Modules de l’église',
  ];

  // Tailles de titre par onglet (maquette, écrans 19, 1, 2, 21).
  static const _taillesTitre = [19.0, 23.0, 21.0, 19.0];

  /// Chaque écran reçoit une clé liée à l'église active : après une
  /// bascule d'église, HomeScreen reste monté et les écrans garderaient
  /// sinon leur Future d'avant (données de l'église précédente). La clé
  /// changeante recrée l'écran, donc son chargement, sans refaire la
  /// navigation. Vaut pour les 4 écrans à Future en initState
  /// (Accueil, Membres, Finances, Modules).
  Widget _screenFor(int index, String? egliseId) {
    final cle = ValueKey(egliseId);
    switch (index) {
      case 0:
        return DashboardScreen(
            key: cle, onAller: (i) => _aller(i));
      case 1:
        return MembresScreen(key: cle);
      case 2:
        return FinancesScreen(key: cle);
      case 3:
        return ModulesScreen(key: cle, sansAppBar: true);
      default:
        return DashboardScreen(
            key: cle, onAller: (i) => _aller(i));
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

    // Libellés courts, une ligne : « Accueil », « Membres »,
    // « Finances », « Modules ». Les titres complets restent dans
    // _titles. Chaque module est joignable par le tiroir, une
    // seule entrée par fonctionnalité, jamais par une grille.
    // Maquette ESC (T2 icônes) : un SVG par destination, même
    // icône sélectionnée ou non, la couleur vient du thème.
    const destinations = [
      NavigationDestination(
          icon: IconeAdmin(nom: 'grille'),
          selectedIcon: IconeAdmin(nom: 'grille'),
          label: 'Accueil'),
      NavigationDestination(
          icon: IconeAdmin(nom: 'membres'),
          selectedIcon: IconeAdmin(nom: 'membres'),
          label: 'Membres'),
      NavigationDestination(
          icon: IconeAdmin(nom: 'portefeuille'),
          selectedIcon: IconeAdmin(nom: 'portefeuille'),
          label: 'Finances'),
      NavigationDestination(
          icon: IconeAdmin(nom: 'cube'),
          selectedIcon: IconeAdmin(nom: 'cube'),
          label: 'Modules'),
    ];

    // Tous les modules sont affichés pour toutes les églises (règle
    // du 11/11/2026) : plus de destination masquée.
    final courant = _index.clamp(0, _titles.length - 1);

    // Maquette ESC, correction des écarts (1er déc. 2026) : le
    // thème admin descend dans les 4 onglets (fond #F8F6FC,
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
                  // en-tête sur les 4 onglets, seule entrée de la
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
                  sousTitre: courant == 1
                      ? 'Registre des membres et des familles.'
                      : courant == 2
                          ? 'Contributions, caisse et clôtures de l’église.'
                          : null,
                  leading: Builder(
                    builder: (context) => IconButton(
                      icon: const IconeAdmin(nom: 'menu'),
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
      ),
    );
  }
}
