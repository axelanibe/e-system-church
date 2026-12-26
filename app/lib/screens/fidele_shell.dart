import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../services/badge_menu_fidele.dart';
import '../services/messagerie_lecture_service.dart';
import '../services/route_fragment.dart';
import '../state/app_state.dart';
import '../maquette/composants.dart';
import '../widgets/common_widgets.dart';
import '../widgets/coquille_web_ordinateur.dart';
import '../widgets/route_introuvable.dart';
import 'liste_notifications_screen.dart';
import 'bible_fidele_screen.dart';
import 'carte_fidele_screen.dart';
import 'fidele_home_screen.dart';
import 'menu_fidele_screen.dart';
import 'mes_eglises_screen.dart';
import 'messagerie_liste_screen.dart';
import 'pastoral_screen.dart';
import 'prieres_screen.dart';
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
  EtatCompteursWeb _etatCompteurs = EtatCompteursWeb.chargement;
  int _generationCompteurs = 0;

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
    final generation = ++_generationCompteurs;
    final api = context.read<AppState>().api;
    if (mounted && _etatCompteurs != EtatCompteursWeb.chargement) {
      setState(() => _etatCompteurs = EtatCompteursWeb.chargement);
    }
    var erreur = false;
    try {
      await MessagerieLectureService.instance.charger();
      final conversations = await api.getConversationsMessagerie();
      if (!mounted || generation != _generationCompteurs) return;
      _messagesNonLus = MessagerieLectureService.instance
          .compterConversationsNonLues(conversations);
    } catch (_) {
      erreur = true;
    }
    try {
      final badge = await chargerBadgeMenuFidele(api);
      if (!mounted || generation != _generationCompteurs) return;
      _badgeMenu = badge.total;
    } catch (_) {
      erreur = true;
    }
    try {
      final elements = await chargerNotifications(context.read<AppState>());
      if (!mounted || generation != _generationCompteurs) return;
      _notifications = compteurNotifications(elements);
    } catch (_) {
      erreur = true;
    }
    if (!mounted || generation != _generationCompteurs) return;
    setState(
      () => _etatCompteurs = erreur
          ? EtatCompteursWeb.erreur
          : EtatCompteursWeb.succes,
    );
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final disposition = dispositionWeb(MediaQuery.of(context).size.width);
    final telephone = disposition == DispositionWeb.telephone;

    final courant = _index.clamp(0, 4);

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
          body: CoquilleWebOrdinateur(
            disposition: disposition,
            nomOrganisation: eglise?.nomAffiche ?? 'e-System Church',
            typeOrganisation: eglise?.organisation.libelle ?? 'Église',
            nomMembre: nom,
            destinations: [
              DestinationWeb(
                index: 0,
                icone: 'home',
                libelle: switch (eglise?.typeOrganisation) {
                  'mouvement' => 'Vision',
                  'cellule' => 'Réunion',
                  'association' => 'Supervision',
                  _ => 'Accueil',
                },
              ),
              const DestinationWeb(
                index: 1,
                icone: 'book-open',
                libelle: 'Bible',
              ),
              const DestinationWeb(
                index: 2,
                icone: 'id-card',
                libelle: 'Carte',
              ),
              DestinationWeb(
                index: 3,
                icone: 'messenger',
                libelle: 'Clavardage',
                badge: _etatCompteurs == EtatCompteursWeb.succes
                    ? _messagesNonLus
                    : 0,
              ),
              DestinationWeb(
                index: 4,
                icone: 'layout-dashboard',
                libelle: 'Menu',
                badge: _etatCompteurs == EtatCompteursWeb.succes
                    ? _badgeMenu
                    : 0,
              ),
            ],
            indexActif: courant,
            onDestination: _aller,
            actions: [
              ActionRailWeb(
                icone: 'heart-handshake',
                libelle: 'Prière',
                detail: eglise?.organisation.libelle ?? 'Église',
                principale: true,
                onTap: () => _ouvrir(const PrieresScreen()),
              ),
              if (eglise?.typeOrganisation == 'mouvement')
                ActionRailWeb(
                  icone: 'book-open',
                  libelle: 'Formation',
                  detail: 'Parcours et suivi pastoral',
                  onTap: () => _ouvrir(const PastoralScreen()),
                ),
            ],
            etatCompteurs: _etatCompteurs,
            onReessayerCompteurs: _chargerCompteurs,
            onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
            logoUrl: eglise?.logoUrl,
            logoBaseUrl: state.apiBaseUrl,
            photoMembreUrl: state.user?.photoUrl,
            notifications: _etatCompteurs == EtatCompteursWeb.succes
                ? _notifications
                : 0,
            onLogo: _accueil,
            onChanger: () => _ouvrir(const MesEglisesScreen()),
            onNotifications: () => _ouvrir(const ListeNotificationsScreen()),
            onQr: () => _aller(2),
            centre: Column(
              children: [
                if (telephone)
                  MaquetteEntete(
                    nom: eglise?.nomAffiche ?? 'e-System Church',
                    sousTitre: sousTitre,
                    actions: telephone
                        ? [
                            MaquetteActionEntete(
                              icone: 'bell',
                              libelle: 'Notifications',
                              badge: _etatCompteurs == EtatCompteursWeb.succes
                                  ? _notifications
                                  : 0,
                              onTap: () =>
                                  _ouvrir(const ListeNotificationsScreen()),
                            ),
                          ]
                        : const [],
                    onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
                    afficherRecherche: false,
                    logoUrl: eglise?.logoUrl,
                    logoBaseUrl: state.apiBaseUrl,
                    onLogo: _accueil,
                  ),
                if (state.lectureSeule) const BandeauLectureSeule(),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: telephone && _interieur ? 78 : 0,
                    ),
                    child: Navigator(
                      key: _navKey,
                      observers: [_ObservateurInterieur(_routeInterieure)],
                      onGenerateRoute: (_) => MaterialPageRoute<void>(
                        settings: const RouteSettings(name: 'onglet-fidele'),
                        builder: (_) => _ecranPour(_indexInitialRoute),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: !telephone
              ? null
              : MaquettePilule(
                  onglets: [
                    MaquetteOnglet(
                      icone: 'home',
                      libelle: switch (eglise?.typeOrganisation) {
                        'mouvement' => 'Vision',
                        'cellule' => 'Réunion',
                        'association' => 'Supervision',
                        _ => 'Accueil',
                      },
                    ),
                    const MaquetteOnglet(icone: 'book-open', libelle: 'Bible'),
                    const MaquetteOnglet(icone: 'id-card', libelle: 'Carte'),
                    MaquetteOnglet(
                      icone: 'messenger',
                      libelle: 'Clavardage',
                      badge: _etatCompteurs == EtatCompteursWeb.succes
                          ? _messagesNonLus
                          : 0,
                    ),
                  ],
                  indexActif: courant,
                  onTap: _aller,
                  avatarNom: nom,
                  avatarPhotoUrl: state.user?.photoUrl,
                  avatarBadge: _etatCompteurs == EtatCompteursWeb.succes
                      ? _badgeMenu
                      : 0,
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
