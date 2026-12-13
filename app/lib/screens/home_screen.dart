import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../widgets/app_bottom_bar.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/en_tete_esc.dart';
import 'bible_fidele_screen.dart';
import 'cultes_screen.dart';
import 'dashboard_screen.dart';
import 'finances_screen.dart';
import 'membres_screen.dart';
import 'menu_admin_screen.dart';
import 'messagerie_liste_screen.dart';
import 'liste_notifications_screen.dart';
import 'recherche_globale_screen.dart';
import 'rendez_vous_admin_screen.dart';

/// Coquille mère et annexe, lot 1. Six onglets, Accueil, Membres,
/// Cultes, Finances, Bible, Menu. Aucun hamburger, aucun bouton
/// flottant. En-tête blanc, nom entier sur une ligne, scan,
/// messagerie et cloche avec compteurs réels, recherche pilule.
/// L'assistant vit dans le Menu et dans la recherche. Écrans
/// larges, rail latéral, mêmes destinations, libellé actif seul.
class HomeScreen extends StatefulWidget {
  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  const HomeScreen({super.key, this.maintenant});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  int _messagesNonLus = 0;
  int _notifications = 0;
  int _rendezVousEnAttente = 0;

  final ValueNotifier<DemandeOngletMembres?> _demandeOngletMembres =
      ValueNotifier(null);
  int _serieDemandeMembres = 0;
  final ValueNotifier<DemandeSegmentCultes?> _demandeSegmentCultes =
      ValueNotifier(null);
  int _serieDemandeCultes = 0;

  @override
  void initState() {
    super.initState();
    _chargerCompteurs();
  }

  @override
  void dispose() {
    _demandeOngletMembres.dispose();
    _demandeSegmentCultes.dispose();
    super.dispose();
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
      final elements = await chargerNotifications(context.read<AppState>());
      if (!mounted) return;
      setState(() => _notifications = compteurNotifications(elements));
    } catch (_) {
      // Sans éléments lisibles, pas de pastille.
    }
    try {
      final rdv = await api.getRendezVousAdmin(statut: 'en_attente');
      if (!mounted) return;
      setState(() => _rendezVousEnAttente = rdv.length);
    } catch (_) {
      // Sans rendez-vous lisibles, pas de pastille.
    }
  }

  void _aller(int index) {
    setState(() => _index = index);
    _chargerCompteurs();
  }

  void _allerMembres(int onglet) {
    _demandeOngletMembres.value = (
      onglet: onglet,
      serie: _serieDemandeMembres++,
    );
    _aller(1);
  }

  void _allerCultes(int segment) {
    _demandeSegmentCultes.value = (
      segment: segment,
      serie: _serieDemandeCultes++,
    );
    _aller(2);
  }

  Widget _screenFor(int index, String? egliseId) {
    final cle = ValueKey(egliseId);
    switch (index) {
      case 1:
        return MembresScreen(key: cle, demandeOnglet: _demandeOngletMembres);
      case 2:
        return CultesScreen(key: cle, demandeSegment: _demandeSegmentCultes);
      case 3:
        return FinancesScreen(key: cle);
      case 4:
        return BibleFideleScreen(key: cle);
      case 5:
        return MenuAdminScreen(key: cle);
      default:
        return DashboardScreen(
          key: cle,
          maintenant: widget.maintenant,
          onAller: _aller,
          onAllerMembres: _allerMembres,
          onAllerCultes: _allerCultes,
        );
    }
  }

  void _ouvrir(Widget ecran) {
    final theme = AppTheme.themeAdmin(Theme.of(context));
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
        icon: IconeLucide(nom: 'users', taille: 24),
        selectedIcon: IconeLucide(nom: 'users', taille: 24),
        label: 'Membres',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'church', taille: 24),
        selectedIcon: IconeLucide(nom: 'church', taille: 24),
        label: 'Cultes',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'wallet', taille: 24),
        selectedIcon: IconeLucide(nom: 'wallet', taille: 24),
        label: 'Finances',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'book-open', taille: 24),
        selectedIcon: IconeLucide(nom: 'book-open', taille: 24),
        label: 'Bible',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        selectedIcon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        label: 'Menu',
      ),
    ];

    final courant = _index.clamp(0, destinations.length - 1);

    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        extendBody: true,
        backgroundColor: PaletteEsc.blanc,
        body: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: courant,
                onDestinationSelected: _aller,
                labelType: NavigationRailLabelType.selected,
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
                    nom: state.church?.nomAffiche ?? 'e-System Church',
                    messagesNonLus: _messagesNonLus,
                    notificationsNonLues: _notifications,
                    onScan: () => _allerCultes(1),
                    onMessagerie: () => _ouvrir(const MessagerieListeScreen()),
                    onRendezVous: () => _ouvrir(const RendezVousAdminScreen()),
                    rendezVousEnAttente: _rendezVousEnAttente,
                    onNotifications:
                        () => _ouvrir(const ListeNotificationsScreen()),
                    onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
                  ),
                  if (state.lectureSeule) const BandeauLectureSeule(),
                  Expanded(child: _screenFor(courant, state.church?.id)),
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
                  avatarMenu: ChurchAvatar(
                    church: state.church,
                    radius: 15,
                    couleurRepli: PaletteEsc.bleu,
                  ),
                ),
      ),
    );
  }
}
