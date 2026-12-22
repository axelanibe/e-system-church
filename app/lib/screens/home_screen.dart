import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/maquette.dart';
import '../services/messagerie_lecture_service.dart';
import '../services/route_fragment.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/route_introuvable.dart';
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
  final PontRouteFragment? pontRoute;

  const HomeScreen({super.key, this.maintenant, this.pontRoute});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final PontRouteFragment _pont;
  void Function()? _arreterEcoute;
  late int _index;
  int? _segment;
  final Map<int, int> _segments = {};
  String? _ecranMenu;
  final _cleMenu = GlobalKey<MaquetteMenuState>();
  bool _applicationFragment = false;
  bool _ignorerFermetureEcran = false;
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
    _pont = widget.pontRoute ?? pontRouteFragment;
    final fragmentInitial = _pont.lire();
    final route = RouteFragment.analyser(fragmentInitial);
    if (route != null && route.role == RoleRouteFragment.eglise) {
      _index = route.onglet;
      _segment = route.segment;
      if (route.segment != null) _segments[route.onglet] = route.segment!;
      _ecranMenu = route.ecranMenu;
    } else {
      _index = 0;
    }
    _arreterEcoute = _pont.ecouter(_surFragment);
    if (fragmentRouteNonVide(fragmentInitial) &&
        (route == null || route.role != RoleRouteFragment.eglise)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        signalerRouteIntrouvable(context);
        _ecrireRoute(remplacer: true);
      });
    }
    _chargerCompteurs();
  }

  @override
  void dispose() {
    _arreterEcoute?.call();
    _demandeOngletMembres.dispose();
    _demandeSegmentCultes.dispose();
    super.dispose();
  }

  RouteFragment get _routeActuelle => RouteFragment(
    role: RoleRouteFragment.eglise,
    onglet: _index,
    segment: _segment,
    ecranMenu: _index == 5 ? _ecranMenu : null,
  );

  void _ecrireRoute({bool remplacer = false}) {
    if (_applicationFragment) return;
    // Écriture URL jamais bloquante pour la navigation.
    try {
      _pont.ecrire(_routeActuelle, remplacer: remplacer);
    } catch (_) {}
  }

  void _surFragment(String fragment) {
    final route = RouteFragment.analyser(fragment);
    if (!mounted) return;
    if (route == null || route.role != RoleRouteFragment.eglise) {
      if (fragmentRouteNonVide(fragment)) {
        signalerRouteIntrouvable(context);
        _ecrireRoute(remplacer: true);
      }
      return;
    }
    if (route == _routeActuelle) return;
    _applicationFragment = true;
    try {
      final ecranPrecedent = _ecranMenu;
      setState(() {
        _index = route.onglet;
        _segment = route.segment;
        if (route.segment != null) {
          _segments[route.onglet] = route.segment!;
        }
        _ecranMenu = route.ecranMenu;
      });
      if (route.onglet == 5 && route.ecranMenu != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _cleMenu.currentState?.ouvrirRoute(
              route.ecranMenu!,
              notifier: false,
            );
          }
        });
      } else if (ecranPrecedent != null) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
      _chargerCompteurs();
    } finally {
      _applicationFragment = false;
    }
  }

  void _surSegment(int onglet, int segment) {
    if (_index != onglet) return;
    _segment = segment;
    _segments[onglet] = segment;
    _ecrireRoute();
  }

  Future<void> _chargerCompteurs() async {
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
    setState(() {
      _index = index;
      _segment = (index == 1 || index == 2 || index == 3)
              ? (_segments[index] ?? (index == 3 ? 3 : 0))
              : null;
      if (index != 5) _ecranMenu = null;
    });
    _ecrireRoute();
    _chargerCompteurs();
  }

  void _accueil() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _aller(0);
  }

  void _allerCultes(int segment, {bool scanner = false}) {
    _demandeSegmentCultes.value = (
      segment: segment,
      serie: _serieDemandeCultes++,
      scanner: scanner,
    );
    _segments[2] = segment;
    _aller(2);
  }

  Widget _screenFor(int index, String? egliseId) {
    final cle = ValueKey(egliseId);
    switch (index) {
      case 1:
        return MembresScreen(
          key: cle,
          demandeOnglet: _demandeOngletMembres,
          segmentInitial: _segment ?? 0,
          onSegmentChanged: (segment) => _surSegment(1, segment),
        );
      case 2:
        return CultesScreen(
          key: cle,
          segmentInitial: _segment ?? 0,
          demandeSegment: _demandeSegmentCultes,
          onSegmentChanged: (segment) => _surSegment(2, segment),
        );
      case 3:
        return FinancesScreen(
          key: cle,
          sectionInitiale: _segment,
          onSegmentChanged: (segment) => _surSegment(3, segment),
        );
      case 4:
        return BibleFideleScreen(key: cle);
      case 5:
        return MaquetteMenu(
          key: _cleMenu,
          ecranInitial: _ecranMenu,
          onOuvrirEcran: (ecran) {
            _ecranMenu = ecran;
            _ecrireRoute();
          },
          onFermerEcran: () {
            if (_ignorerFermetureEcran) {
              _ignorerFermetureEcran = false;
              return;
            }
            if (_applicationFragment) return;
            _ecranMenu = null;
            _ecrireRoute();
          },
        );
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
        resizeToAvoidBottomInset: false,
        extendBody: true,
        // Surface maquette partout, cartes blanches dessus.
        backgroundColor: MaquetteTokens.surface,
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
                      if (!state.lectureSeule &&
                          (state.isAdmin ||
                              state.role == 'responsable_culte' ||
                              state.role == 'accueil_culte'))
                        MaquetteActionEntete(
                          icone: 'scan-line',
                          libelle: 'Scanner les présences',
                          onTap: () => _allerCultes(1, scanner: true),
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
                    afficherRecherche: false,
                    logoUrl: church?.logoUrl,
                    logoBaseUrl: state.apiBaseUrl,
                    onLogo: _accueil,
                  ),
                  if (state.lectureSeule) const BandeauLectureSeule(),
                  Expanded(child: _screenFor(courant, church?.id)),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
                ? null
                : MaquettePilule(
                  onglets: [
                    const MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
                    const MaquetteOnglet(icone: 'users', libelle: 'Membres'),
                    MaquetteOnglet(
                      icone: 'calendar-pilule',
                      libelle: 'Cultes',
                      badge: _presences,
                    ),
                    const MaquetteOnglet(icone: 'wallet', libelle: 'Finances'),
                    const MaquetteOnglet(icone: 'book-open', libelle: 'Bible'),
                  ],
                  indexActif: courant,
                  onTap: _aller,
                avatarNom: state.user?.fullName ?? church?.nomAffiche ?? 'ESC',
                  avatarPhotoUrl: state.user?.photoUrl,
                ),
      ),
    );
  }
}
