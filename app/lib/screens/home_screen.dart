import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/maquette.dart';
import '../services/messagerie_lecture_service.dart';
import '../services/route_fragment.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/coquille_web_ordinateur.dart';
import '../widgets/route_introuvable.dart';
import 'abonnement_screen.dart';
import 'annexes_screen.dart';
import 'bible_fidele_screen.dart';
import 'cartes_membres_screen.dart';
import 'gouvernance_screen.dart';
import 'mes_eglises_screen.dart';
import 'pastoral_screen.dart';
import 'prieres_screen.dart';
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
  EtatCompteursWeb _etatCompteurs = EtatCompteursWeb.chargement;
  EtatCompteursWeb _etatPresences = EtatCompteursWeb.chargement;
  int _generationCompteurs = 0;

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
    final generation = ++_generationCompteurs;
    final api = context.read<AppState>().api;
    if (mounted && _etatCompteurs != EtatCompteursWeb.chargement) {
      setState(() {
        _etatCompteurs = EtatCompteursWeb.chargement;
        _etatPresences = EtatCompteursWeb.chargement;
      });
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
      final elements = await chargerNotifications(context.read<AppState>());
      if (!mounted || generation != _generationCompteurs) return;
      _notifications = compteurNotifications(elements);
    } catch (_) {
      erreur = true;
    }
    try {
      final stats = await api.getStatsGlobales();
      if (!mounted || generation != _generationCompteurs) return;
      _presences = stats.presencesMois;
      _etatPresences = EtatCompteursWeb.succes;
    } catch (_) {
      erreur = true;
      _etatPresences = EtatCompteursWeb.erreur;
    }
    if (!mounted || generation != _generationCompteurs) return;
    setState(
      () => _etatCompteurs = erreur
          ? EtatCompteursWeb.erreur
          : EtatCompteursWeb.succes,
    );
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

  List<DestinationWeb> _destinationsWeb(String type) {
    return switch (type) {
      'mouvement' => const [
        DestinationWeb(index: 0, icone: 'home', libelle: 'Vision'),
        DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
        DestinationWeb(index: 2, icone: 'calendar', libelle: 'Réunions'),
        DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
        DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
        DestinationWeb(index: 5, icone: 'layout-dashboard', libelle: 'Menu'),
      ],
      'cellule' => const [
        DestinationWeb(index: 0, icone: 'home', libelle: 'Réunion'),
        DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
        DestinationWeb(index: 2, icone: 'calendar', libelle: 'Présences'),
        DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
        DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
        DestinationWeb(index: 5, icone: 'layout-dashboard', libelle: 'Menu'),
      ],
      'association' => const [
        DestinationWeb(index: 0, icone: 'home', libelle: 'Supervision'),
        DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
        DestinationWeb(index: 2, icone: 'calendar', libelle: 'Réunions'),
        DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
        DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
        DestinationWeb(
          index: 5,
          icone: 'layout-dashboard',
          libelle: 'Bureau national',
        ),
      ],
      _ => const [
        DestinationWeb(index: 0, icone: 'home', libelle: 'Accueil'),
        DestinationWeb(index: 2, icone: 'calendar', libelle: 'Cultes'),
        DestinationWeb(index: 5, icone: 'layout-dashboard', libelle: 'Menu'),
        DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
        DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
        DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
      ],
    };
  }

  List<ActionRailWeb> _actionsWeb(AppState state) {
    final type = state.church?.typeOrganisation ?? 'eglise';
    final peutScanner =
        !state.lectureSeule &&
        (state.isAdmin ||
            state.role == 'responsable_culte' ||
            state.role == 'accueil_culte');
    final scanner = ActionRailWeb(
      icone: 'scan-line',
      libelle: type == 'cellule' ? 'Présence' : 'Scanner les présences',
      detail: type == 'cellule' ? 'Prochaine réunion' : null,
      principale: true,
      onTap: peutScanner ? () => _allerCultes(1, scanner: true) : null,
      raisonDesactivee: peutScanner
          ? null
          : 'Votre rôle ne permet pas le scan des présences.',
    );
    final messagerie = ActionRailWeb(
      icone: 'message-circle',
      libelle: 'Messagerie',
      badge: _etatCompteurs == EtatCompteursWeb.succes ? _messagesNonLus : 0,
      onTap: () => _ouvrir(const MessagerieListeScreen()),
    );
    final bureau = ActionRailWeb(
      icone: 'scroll-text',
      libelle: 'Bureau et accès',
      detail: 'Mandats, nominations, documents',
      onTap: () => _ouvrir(const GouvernanceScreen()),
    );
    final stockage = ActionRailWeb(
      icone: 'wallet',
      libelle: 'Stockage',
      detail: type == 'cellule' ? 'Cellule gratuite, packs séparés' : null,
      onTap: () => _ouvrir(const AbonnementScreen()),
    );
    return switch (type) {
      'mouvement' => [
        ActionRailWeb(
          icone: 'book-open',
          libelle: 'Formation',
          detail: 'Parcours et suivi pastoral',
          principale: true,
          onTap: () => _ouvrir(const PastoralScreen()),
        ),
        ActionRailWeb(
          icone: 'users',
          libelle: 'Cellules rattachées',
          onTap: () => _ouvrir(const AnnexesScreen()),
        ),
        bureau,
        messagerie,
        stockage,
      ],
      'cellule' => [
        scanner,
        ActionRailWeb(
          icone: 'heart-handshake',
          libelle: 'Prière',
          onTap: () => _ouvrir(const PrieresScreen()),
        ),
        stockage,
        bureau,
        messagerie,
      ],
      'association' => [
        ActionRailWeb(
          icone: 'users',
          libelle: 'Satellites',
          detail: 'Rapports et suivi du réseau',
          principale: true,
          onTap: () => _ouvrir(const AnnexesScreen()),
        ),
        bureau,
        stockage,
        messagerie,
      ],
      _ => [scanner, bureau, messagerie, stockage],
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final disposition = dispositionWeb(MediaQuery.of(context).size.width);
    final telephone = disposition == DispositionWeb.telephone;
    final church = state.church;
    final courant = _index.clamp(0, 5);
    final sousTitre = [
      if ((church?.commune ?? '').trim().isNotEmpty) church!.commune!.trim(),
      if ((church?.commune ?? '').trim().isEmpty &&
          (church?.city ?? '').trim().isNotEmpty)
        church!.city!.trim(),
      if ((church?.code ?? '').isNotEmpty) church!.code,
    ].join(' · ');

    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        extendBody: true,
        // Surface maquette partout, cartes blanches dessus.
        backgroundColor: MaquetteTokens.surface,
        body: CoquilleWebOrdinateur(
          disposition: disposition,
          nomOrganisation: church?.nomAffiche ?? 'e-System Church',
          typeOrganisation: church?.organisation.libelle ?? 'Église',
          nomMembre: state.user?.fullName ?? 'Membre',
          destinations: _destinationsWeb(church?.typeOrganisation ?? 'eglise'),
          indexActif: courant,
          onDestination: _aller,
          actions: _actionsWeb(state),
          indicateurs: [
            IndicateurWeb(
              icone: 'check',
              valeur: '$_presences',
              libelle: 'Présences du mois',
              etat: _etatPresences,
            ),
          ],
          etatCompteurs: _etatCompteurs,
          onReessayerCompteurs: _chargerCompteurs,
          onRecherche: () => _ouvrir(const RechercheGlobaleScreen()),
          logoUrl: church?.logoUrl,
          logoBaseUrl: state.apiBaseUrl,
          photoMembreUrl: state.user?.photoUrl,
          notifications: _etatCompteurs == EtatCompteursWeb.succes
              ? _notifications
              : 0,
          onLogo: _accueil,
          onChanger: () => _ouvrir(const MesEglisesScreen()),
          onNotifications: () => _ouvrir(const ListeNotificationsScreen()),
          onQr: () => _ouvrir(const CartesMembresScreen()),
          centre: Column(
            children: [
              if (telephone)
                MaquetteEntete(
                  nom: church?.nomAffiche ?? 'e-System Church',
                  sousTitre: sousTitre,
                  actions: telephone
                      ? [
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
                            badge: _etatCompteurs == EtatCompteursWeb.succes
                                ? _messagesNonLus
                                : 0,
                            onTap: () => _ouvrir(const MessagerieListeScreen()),
                          ),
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
                  logoUrl: church?.logoUrl,
                  logoBaseUrl: state.apiBaseUrl,
                  onLogo: _accueil,
                ),
              if (state.lectureSeule) const BandeauLectureSeule(),
              Expanded(child: _screenFor(courant, church?.id)),
            ],
          ),
        ),
        bottomNavigationBar: !telephone
            ? null
            : MaquettePilule(
                onglets: [
                  MaquetteOnglet(
                    icone: 'home',
                    libelle: switch (church?.typeOrganisation) {
                      'mouvement' => 'Vision',
                      'cellule' => 'Réunion',
                      'association' => 'Supervision',
                      _ => 'Accueil',
                    },
                  ),
                  const MaquetteOnglet(icone: 'users', libelle: 'Membres'),
                  MaquetteOnglet(
                    icone: 'calendar-pilule',
                    libelle: switch (church?.typeOrganisation) {
                      'cellule' => 'Présences',
                      'mouvement' || 'association' => 'Réunions',
                      _ => 'Cultes',
                    },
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
