import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import 'a_traiter_screen.dart';
import 'bible_fidele_screen.dart';
import 'carte_fidele_screen.dart';
import 'fidele_home_screen.dart';
import 'menu_fidele_screen.dart';
import 'messagerie_liste_screen.dart';
import 'recherche_globale_screen.dart';

/// Coquille fidèle, lot 1. Cinq onglets, Accueil, Bible, Carte,
/// Clavardage, Menu. Aucun hamburger, aucun bouton flottant.
/// En-tête blanc, nom entier sur une ligne, messagerie et cloche
/// avec compteurs réels, recherche pilule pleine largeur.
/// L'assistant vit dans le Menu et dans la recherche. Écrans
/// larges, rail latéral avec les mêmes cinq destinations.
class FideleShell extends StatefulWidget {
  const FideleShell({super.key, this.ongletInitial = 0});

  /// Onglet affiché à l'ouverture. 0 Accueil, 1 Bible, 2 Carte,
  /// 3 Clavardage, 4 Menu. Sert les notifications push.
  final int ongletInitial;

  @override
  State<FideleShell> createState() => _FideleShellState();
}

class _FideleShellState extends State<FideleShell> {
  late int _index;
  int _messagesNonLus = 0;
  int _aTraiter = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.ongletInitial;
    _chargerCompteurs();
  }

  Future<void> _chargerCompteurs() async {
    final api = context.read<AppState>().api;
    try {
      await MessagerieLectureService.instance.charger();
      final conversations = await api.getConversationsMessagerie();
      if (!mounted) return;
      setState(
        () =>
            _messagesNonLus = MessagerieLectureService.instance
                .compterConversationsNonLues(conversations),
      );
    } catch (_) {
      // Sans messagerie lisible, pas de pastille.
    }
    try {
      final elements = await chargerATraiter(context.read<AppState>());
      if (!mounted) return;
      setState(() => _aTraiter = compteurATraiter(elements));
    } catch (_) {
      // Sans éléments lisibles, pas de pastille.
    }
  }

  void _aller(int index) {
    setState(() => _index = index);
    _chargerCompteurs();
  }

  void _ouvrir(Widget ecran) {
    final theme = AppTheme.themeMembre(Theme.of(context));
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => Theme(data: theme, child: ecran),
          ),
        )
        .then((_) => _chargerCompteurs());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final wide = MediaQuery.of(context).size.width >= 900;

    const destinations = [
      NavigationDestination(
        icon: IconeLucide(nom: 'home', taille: 24),
        selectedIcon: IconeLucide(nom: 'home', taille: 24),
        label: 'Accueil',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'book-open', taille: 24),
        selectedIcon: IconeLucide(nom: 'book-open', taille: 24),
        label: 'Bible',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'id-card', taille: 24),
        selectedIcon: IconeLucide(nom: 'id-card', taille: 24),
        label: 'Carte',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'message-circle', taille: 24),
        selectedIcon: IconeLucide(nom: 'message-circle', taille: 24),
        label: 'Clavardage',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        selectedIcon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        label: 'Menu',
      ),
    ];

    final courant = _index.clamp(0, destinations.length - 1);
    final ecran = switch (courant) {
      1 => const BibleFideleScreen(),
      2 => const CarteFideleScreen(),
      3 => const MessagerieListeScreen(sansAppBar: true, avecFilEglise: true),
      4 => const MenuFideleScreen(),
      _ => const FideleHomeScreen(),
    };

    final nom = state.user?.fullName ?? state.church?.name ?? 'e-System Church';

    return Theme(
      data: AppTheme.themeMembre(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        body: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: courant,
                onDestinationSelected: _aller,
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
                  EnTeteEsc(
                    nom: nom,
                    messagesNonLus: _messagesNonLus,
                    notificationsNonLues: _aTraiter,
                    onMessagerie: () => _ouvrir(const MessagerieListeScreen()),
                    // La cloche ouvre À traiter, annonces non
                    // lues avec leur vrai compteur.
                    onNotifications: () => _ouvrir(const ATraiterScreen()),
                    onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
                  ),
                  if (state.lectureSeule) const BandeauLectureSeule(),
                  Expanded(child: ecran),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar:
            wide
                ? null
                : BarreDuBas(
                  destinations: destinations,
                  selectedIndex: courant,
                  onDestinationSelected: _aller,
                ),
      ),
    );
  }
}
