import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/badge_menu_fidele.dart';
import '../services/messagerie_lecture_service.dart';
import '../services/route_fragment.dart';
import '../state/app_state.dart';
import '../maquette/composants.dart';
import '../widgets/common_widgets.dart';
import '../widgets/route_introuvable.dart';
import 'liste_notifications_screen.dart';
import 'bible_fidele_screen.dart';
import 'carte_fidele_screen.dart';
import 'fidele_home_screen.dart';
import 'menu_fidele_screen.dart';
import 'messagerie_liste_screen.dart';
import 'recherche_globale_screen.dart';

/// Coquille membre, lot 1. Cinq onglets, Accueil, Bible, Carte,
/// Clavardage, Menu. Aucun hamburger, aucun bouton flottant.
/// Messagerie dans l'onglet Clavardage seul, pastille réelle sur
/// l'onglet. En-tête blanc, nom entier, cloche, recherche pilule.
/// L'assistant vit dans le Menu et dans la recherche. Écrans
/// larges, rail latéral, mêmes destinations, libellé actif seul.
class FideleShell extends StatefulWidget {
  const FideleShell({
    super.key,
    this.ongletInitial = 0,
    this.maintenant,
    this.pontRoute,
  });

  final PontRouteFragment? pontRoute;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  /// Onglet affiché à l'ouverture. 0 Accueil, 1 Bible, 2 Carte,
  /// 3 Clavardage, 4 Menu. Sert les notifications push.
  final int ongletInitial;

  @override
  State<FideleShell> createState() => _FideleShellState();
}

class _FideleShellState extends State<FideleShell> {
  final _navKey = GlobalKey<NavigatorState>();
  final _cleMenu = GlobalKey<MenuFideleScreenState>();
  late final PontRouteFragment _pont;
  void Function()? _arreterEcoute;
  bool _interieur = false;
  bool _applicationFragment = false;
  bool _ignorerFermetureEcran = false;
  String? _ecranMenu;
  late int _index;
  late final int _indexInitialRoute;
  int _messagesNonLus = 0;
  int _notifications = 0;

  /// Badge total réel du Menu, heures libres Prière plus
  /// témoignages en attente. Seul total hors Menu, sur
  /// l'avatar pilule ou rail, masqué à zéro. Aucun badge
  /// de groupe dans le Menu. Ligne Prière garde le sien.
  int _badgeMenu = 0;

  @override
  void initState() {
    super.initState();
    _pont = widget.pontRoute ?? pontRouteFragment;
    final fragmentInitial = _pont.lire();
    final route = RouteFragment.analyser(fragmentInitial);
    if (widget.ongletInitial == 0 &&
        route != null &&
        route.role == RoleRouteFragment.fidele) {
      _index = route.onglet;
      _ecranMenu = route.ecranMenu;
    } else {
      _index = widget.ongletInitial;
    }
    _indexInitialRoute = _index;
    _arreterEcoute = _pont.ecouter(_surFragment);
    if (widget.ongletInitial == 0 &&
        fragmentRouteNonVide(fragmentInitial) &&
        (route == null || route.role != RoleRouteFragment.fidele)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        signalerRouteIntrouvable(context);
        _ecrireRoute();
      });
    }
    _chargerCompteurs();
  }

  @override
  void dispose() {
    _arreterEcoute?.call();
    super.dispose();
  }

  RouteFragment get _routeActuelle => RouteFragment(
    role: RoleRouteFragment.fidele,
    onglet: _index,
    ecranMenu: _index == 4 ? _ecranMenu : null,
  );

  void _ecrireRoute() {
    if (_applicationFragment) return;
    // Écriture URL jamais bloquante pour la navigation.
    try {
      _pont.ecrire(_routeActuelle);
    } catch (_) {}
  }

  void _surFragment(String fragment) {
    final route = RouteFragment.analyser(fragment);
    if (!mounted) return;
    if (route == null || route.role != RoleRouteFragment.fidele) {
      if (fragmentRouteNonVide(fragment)) {
        signalerRouteIntrouvable(context);
        _ecrireRoute();
      }
      return;
    }
    if (route == _routeActuelle) return;
    _applicationFragment = true;
    try {
      if (route.onglet != _index) {
        if (_ecranMenu != null) _ignorerFermetureEcran = true;
        _ecranMenu = route.ecranMenu;
        _aller(route.onglet, ecrire: false);
      } else if (route.onglet == 4 && route.ecranMenu != null) {
        _ecranMenu = route.ecranMenu;
        _cleMenu.currentState?.ouvrirRoute(route.ecranMenu!, notifier: false);
      } else if (_ecranMenu != null) {
        _ecranMenu = null;
        _navKey.currentState?.popUntil((r) => r.isFirst);
      }
    } finally {
      _applicationFragment = false;
    }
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
      final badge = await chargerBadgeMenuFidele(api);
      if (!mounted) return;
      setState(() => _badgeMenu = badge.total);
    } catch (_) {
      // Pas de badge plutôt qu'un total incomplet ; l'écran Menu
      // affiche le message simple et le bouton Réessayer.
      if (mounted) setState(() => _badgeMenu = 0);
    }
    try {
      final elements = await chargerNotifications(context.read<AppState>());
      if (!mounted) return;
      setState(() => _notifications = compteurNotifications(elements));
    } catch (_) {
      // Sans éléments lisibles, pas de pastille.
    }
  }

  Widget _ecranPour(int index) => switch (index) {
    1 => const BibleFideleScreen(),
    2 => const CarteFideleScreen(),
    3 => const MessagerieListeScreen(sansAppBar: true, avecFilEglise: true),
    4 => MenuFideleScreen(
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
    ),
    _ => FideleHomeScreen(onAllerOnglet: _aller, maintenant: widget.maintenant),
  };

  void _aller(int index, {bool ecrire = true}) {
    setState(() {
      _index = index;
      if (index != 4 || ecrire) _ecranMenu = null;
    });
    if (ecrire) _ecrireRoute();
    // Pilule figée : onglet remplacé dans le navigateur intérieur,
    // écrans poussés vidés, pilule et en-tête jamais déplacés.
    _navKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'onglet-fidele'),
        builder: (_) => _ecranPour(index),
      ),
      (_) => false,
    );
    _chargerCompteurs();
  }

  void _accueil() => _aller(0);

  void _ouvrir(Widget ecran) {
    final theme = AppTheme.themeMembre(Theme.of(context));
    _navKey.currentState
        ?.push(
          MaterialPageRoute<void>(
            builder: (_) => Theme(data: theme, child: ecran),
          ),
        )
        .then((_) => _chargerCompteurs());
  }

  void _routeInterieure(bool interieur) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _interieur != interieur) {
        setState(() => _interieur = interieur);
      }
    });
  }

  /// Avatar Menu du rail large, même badge total que la pilule.
  Widget _avatarMenu(String nom, String? photoUrl, bool actif) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MaquetteAvatar(nom: nom, photoUrl: photoUrl, taille: 36, actif: actif),
        if (_badgeMenu > 0)
          Positioned(
            top: -6,
            right: -10,
            child: MaquettePastille(valeur: _badgeMenu),
          ),
      ],
    );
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
        icon: IconeLucide(nom: 'messenger', taille: 22),
        selectedIcon: IconeLucide(nom: 'messenger', taille: 22),
        label: 'Clavardage',
      ),
      NavigationDestination(
        icon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        selectedIcon: IconeLucide(nom: 'layout-dashboard', taille: 24),
        label: 'Menu',
      ),
    ];

    final courant = _index.clamp(0, destinations.length - 1);

    final nom = state.user?.fullName ?? 'Membre';
    final eglise = state.church;
    final sousTitre = [
      if ((eglise?.commune ?? eglise?.city ?? '').isNotEmpty)
        eglise?.commune ?? eglise?.city,
    ].join(' · ');

    return Theme(
      data: AppTheme.themeMembre(Theme.of(context)),
      child: PopScope(
        canPop: !_interieur,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _navKey.currentState?.maybePop();
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          extendBody: true,
          backgroundColor: PaletteEsc.surface,
          body: Row(
            children: [
              if (wide)
                NavigationRail(
                  selectedIndex: courant,
                  onDestinationSelected: _aller,
                  labelType: NavigationRailLabelType.selected,
                  destinations: [
                    for (var i = 0; i < destinations.length; i++)
                      NavigationRailDestination(
                        icon: i == destinations.length - 1
                                ? _avatarMenu(nom, state.user?.photoUrl, false)
                                : destinations[i].icon,
                        selectedIcon: i == destinations.length - 1
                                ? _avatarMenu(nom, state.user?.photoUrl, true)
                                : destinations[i].selectedIcon,
                        label: Text(destinations[i].label),
                      ),
                  ],
                ),
              Expanded(
                child: Column(
                  children: [
                    MaquetteEntete(
                      nom: eglise?.nomAffiche ?? 'e-System Church',
                      sousTitre: sousTitre,
                      actions: [
                        MaquetteActionEntete(
                          icone: 'bell',
                          libelle: 'Notifications',
                          badge: _notifications,
                          onTap: () =>
                              _ouvrir(const ListeNotificationsScreen()),
                        ),
                      ],
                      onRecherche: () =>
                          _ouvrir(const RechercheGlobaleScreen()),
                      afficherRecherche: false,
                      logoUrl: eglise?.logoUrl,
                      logoBaseUrl: state.apiBaseUrl,
                      onLogo: _accueil,
                    ),
                    if (state.lectureSeule) const BandeauLectureSeule(),
                    Expanded(
                      child: Padding(
                        // Intérieur poussé : contenu au-dessus pilule fixe.
                        padding: EdgeInsets.only(
                          bottom: !wide && _interieur ? 78 : 0,
                        ),
                        child: Navigator(
                          key: _navKey,
                          observers: [_ObservateurInterieur(_routeInterieure)],
                          onGenerateRoute: (_) => MaterialPageRoute<void>(
                                settings: const RouteSettings(
                                  name: 'onglet-fidele',
                                ),
                                builder: (_) => _ecranPour(_indexInitialRoute),
                              ),
                        ),
                      ),
                    ),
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
                    const MaquetteOnglet(icone: 'book-open', libelle: 'Bible'),
                      const MaquetteOnglet(icone: 'id-card', libelle: 'Carte'),
                      MaquetteOnglet(
                        icone: 'messenger',
                        libelle: 'Clavardage',
                        badge: _messagesNonLus,
                      ),
                    ],
                    indexActif: courant,
                    onTap: _aller,
                    avatarNom: nom,
                    avatarPhotoUrl: state.user?.photoUrl,
                    avatarBadge: _badgeMenu,
                  ),
        ),
      ),
    );
  }
}

class _ObservateurInterieur extends NavigatorObserver {
  _ObservateurInterieur(this.onChange);
  final ValueChanged<bool> onChange;
  void _signaler(Route<dynamic>? route) =>
      onChange(route != null && !route.isFirst);
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _signaler(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _signaler(previousRoute);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _signaler(newRoute);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _signaler(previousRoute);
}
