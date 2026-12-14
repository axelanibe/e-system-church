import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/maquette.dart';
import '../services/messagerie_lecture_service.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'bible_fidele_screen.dart';
import 'cultes_screen.dart';
import 'finances_screen.dart';
import 'liste_notifications_screen.dart';
import 'membres_screen.dart';
import 'messagerie_liste_screen.dart';
import 'recherche_globale_screen.dart';

/// Coquille mère et annexe, lot 1 maquette exacte.
/// En-tête fixe neuf, nom entier une ligne, trois actions,
/// recherche basse. Accueil et Menu neufs, composants maquette.
/// Pilule basse en verre transparent, avatar Menu en dernier.
/// Onglets Accueil, Membres, Cultes, Finances, Bible, Menu avatar.
/// Compteurs réels de l'API. Écrans larges, rail latéral gardé.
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
  int _presences = 0;

  final ValueNotifier<DemandeOngletMembres?> _demandeOngletMembres =
      ValueNotifier(null);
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
      final stats = await api.getStatsGlobales();
      if (!mounted) return;
      setState(() => _presences = stats.presencesMois);
    } catch (_) {
      // Sans statistiques lisibles, pas de pastille Cultes.
    }
  }

  void _aller(int index) {
    setState(() => _index = index);
    _chargerCompteurs();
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
        return MaquetteMenu(key: cle);
      default:
        return MaquetteAccueil(
          key: cle,
          maintenant: widget.maintenant,
          onAller: _aller,
          onAllerCultes: _allerCultes,
        );
    }
  }

  void _ouvrir(Widget ecran) {
    final theme = AppTheme.themeAdmin(Theme.of(context));
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (context) => Theme(data: theme, child: ecran),
          ),
        )
        .then((_) => _chargerCompteurs());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final wide = MediaQuery.of(context).size.width >= 900;
    final church = state.church;
    final courant = _index.clamp(0, 5);
    final sousTitre = [
      if ((church?.commune ?? '').trim().isNotEmpty) church!.commune!.trim(),
      if ((church?.commune ?? '').trim().isEmpty &&
          (church?.city ?? '').trim().isNotEmpty)
        church!.city!.trim(),
      if ((church?.code ?? '').isNotEmpty) church!.code,
    ].join(' · ');

    const destinationsRail = [
      ('home', 'Accueil'),
      ('users', 'Membres'),
      ('calendar', 'Cultes'),
      ('wallet', 'Finances'),
      ('book-open', 'Bible'),
      ('layout-dashboard', 'Menu'),
    ];

    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        extendBody: false,
        // Accueil mère sur fond blanc, pilule comprise.
        // Les autres onglets gardent la surface maquette.
        backgroundColor:
            courant == 0 ? MaquetteTokens.blanc : MaquetteTokens.surface,
        body: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: courant,
                onDestinationSelected: _aller,
                labelType: NavigationRailLabelType.selected,
                destinations: [
                  for (final destination in destinationsRail)
                    NavigationRailDestination(
                      icon: IconeLucide(nom: destination.$1, taille: 24),
                      selectedIcon: IconeLucide(
                        nom: destination.$1,
                        taille: 24,
                      ),
                      label: Text(destination.$2),
                    ),
                ],
              ),
            Expanded(
              child: Column(
                children: [
                  MaquetteEntete(
                    nom: church?.nomAffiche ?? 'e-System Church',
                    sousTitre: sousTitre,
                    actions: [
                      MaquetteActionEntete(
                        icone: 'scan-line',
                        libelle: 'Scanner les présences',
                        onTap: () => _allerCultes(1),
                      ),
                      MaquetteActionEntete(
                        icone: 'message-circle',
                        libelle: 'Messagerie',
                        badge: _messagesNonLus,
                        onTap: () => _ouvrir(const MessagerieListeScreen()),
                      ),
                      MaquetteActionEntete(
                        icone: 'bell',
                        libelle: 'Notifications',
                        badge: _notifications,
                        onTap: () => _ouvrir(const ListeNotificationsScreen()),
                      ),
                    ],
                    onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
                  ),
                  if (state.lectureSeule) const BandeauLectureSeule(),
                  Expanded(child: _screenFor(courant, church?.id)),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar:
            wide
                ? null
                : ColoredBox(
                  color: MaquetteTokens.blanc,
                  child: MaquettePilule(
                    onglets: [
                      const MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
                      const MaquetteOnglet(icone: 'users', libelle: 'Membres'),
                      MaquetteOnglet(
                        icone: 'calendar',
                        libelle: 'Cultes',
                        badge: _presences,
                      ),
                      const MaquetteOnglet(
                        icone: 'wallet',
                        libelle: 'Finances',
                      ),
                      const MaquetteOnglet(
                        icone: 'book-open',
                        libelle: 'Bible',
                      ),
                    ],
                    indexActif: courant,
                    onTap: _aller,
                    avatarNom:
                        state.user?.fullName ?? church?.nomAffiche ?? 'ESC',
                    avatarPhotoUrl: state.user?.photoUrl,
                  ),
                ),
      ),
    );
  }
}
