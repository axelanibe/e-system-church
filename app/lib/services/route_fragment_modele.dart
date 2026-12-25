/// Route web stable dans le fragment, sans donnée sensible.
///
/// Exemples, `#/membres/familles`, `#/fidele/clavardage`,
/// `#/plateforme/eglises`, `#/menu/parametres`.
/// Aucun identifiant de personne ou d'église, aucun jeton.
enum RoleRouteFragment { eglise, fidele, plateforme }

class RouteFragment {
  const RouteFragment({
    required this.role,
    required this.onglet,
    this.segment,
    this.ecranMenu,
  });

  final RoleRouteFragment role;

  /// Index dans la coquille du rôle.
  final int onglet;

  /// Segment principal, Membres, Cultes ou Finances.
  final int? segment;

  /// Écran ouvert depuis Menu, nom stable seulement.
  final String? ecranMenu;

  static const _ongletsEglise = [
    'accueil',
    'membres',
    'cultes',
    'finances',
    'bible',
    'menu',
  ];
  static const _segmentsMembres = [
    'tous',
    'departements',
    'familles',
    'cellules',
    'impression',
  ];
  static const _segmentsCultes = ['culte', 'presences', 'visiteurs'];
  static const _segmentsFinances = [
    'historique',
    'caisse',
    'depenses',
    'rapports',
  ];
  static const _ongletsFidele = [
    'accueil',
    'bible',
    'membre',
    'clavardage',
    'menu',
  ];
  static const _ongletsPlateforme = [
    'accueil',
    'eglises',
    'codes-promo',
    'factures',
    'assistance',
    'menu',
  ];

  static const ecransMenuEglise = {
    'profil',
    'recherche',
    'mon-eglise',
    'eglises-pres-de-moi',
    'conseil',
    'mes-annexes',
    'passer-sous-tutelle',
    'patrimoine',
    'personnel-paie',
    'priere',
    'temoignages',
    'activites',
    'projection',
    'culte',
    'calendrier',
    'enseignements',
    'abonnement',
    'offrir',
    'assistant',
    'parametres',
  };
  static const ecransMenuFidele = {
    'profil',
    'recherche',
    'mon-eglise',
    'eglises-pres-de-moi',
    'ma-cellule',
    'priere',
    'temoignages',
    'calendrier',
    'offrir',
    'assistant',
    'parametres',
  };
  static const ecransMenuPlateforme = {
    'parametres',
    'parametres/securite',
    'parametres/roles',
    'parametres/reglages',
    'parametres/a-propos',
    'parametres/langue',
  };

  String get chemin {
    final morceaux = <String>[];
    switch (role) {
      case RoleRouteFragment.eglise:
        morceaux.add(_ongletsEglise[onglet.clamp(0, 5)]);
        final segments = switch (onglet) {
          1 => _segmentsMembres,
          2 => _segmentsCultes,
          3 => _segmentsFinances,
          _ => null,
        };
        final segmentDefaut = onglet == 3 ? 3 : 0;
        if (segments != null && segment != null && segment != segmentDefaut) {
          morceaux.add(segments[segment!.clamp(0, segments.length - 1)]);
        }
      case RoleRouteFragment.fidele:
        morceaux
          ..add('fidele')
          ..add(_ongletsFidele[onglet.clamp(0, 4)]);
      case RoleRouteFragment.plateforme:
        morceaux
          ..add('plateforme')
          ..add(_ongletsPlateforme[onglet.clamp(0, 5)]);
    }
    if (ecranMenu != null && ecranMenu!.isNotEmpty) {
      morceaux.addAll(ecranMenu!.split('/'));
    }
    return '/${morceaux.join('/')}';
  }

  String get fragment => '#$chemin';

  /// Analyse stricte par liste blanche. Route inconnue ou rôle
  /// incompatible, null, la coquille réelle garde son accueil.
  static RouteFragment? analyser(String? brut) {
    if (brut == null) return null;
    var valeur = brut.trim();
    if (valeur.isEmpty) return null;
    if (valeur.startsWith('#')) valeur = valeur.substring(1);
    // Aucune requête, aucun identifiant libre dans le fragment.
    if (valeur.contains('?') || valeur.contains('=')) return null;
    final morceaux =
        valeur
            .split('/')
            .where((m) => m.isNotEmpty)
            .map((m) => m.toLowerCase())
            .toList();
    if (morceaux.isEmpty) return null;

    if (morceaux.first == 'fidele') {
      if (morceaux.length < 2) return null;
      final onglet = _ongletsFidele.indexOf(morceaux[1]);
      if (onglet < 0) return null;
      return _avecEcranMenu(
        RoleRouteFragment.fidele,
        onglet,
        morceaux.skip(2).toList(),
        ecransMenuFidele,
        indexMenu: 4,
      );
    }
    if (morceaux.first == 'plateforme') {
      if (morceaux.length < 2) return null;
      final onglet = _ongletsPlateforme.indexOf(morceaux[1]);
      if (onglet < 0) return null;
      return _avecEcranMenu(
        RoleRouteFragment.plateforme,
        onglet,
        morceaux.skip(2).toList(),
        ecransMenuPlateforme,
        indexMenu: 5,
      );
    }

    final onglet = _ongletsEglise.indexOf(morceaux.first);
    if (onglet < 0) return null;
    final reste = morceaux.skip(1).toList();
    if (onglet == 5) {
      return _avecEcranMenu(
        RoleRouteFragment.eglise,
        onglet,
        reste,
        ecransMenuEglise,
        indexMenu: 5,
      );
    }
    final segments = switch (onglet) {
      1 => _segmentsMembres,
      2 => _segmentsCultes,
      3 => _segmentsFinances,
      _ => null,
    };
    if (segments == null) {
      return reste.isEmpty
          ? RouteFragment(role: RoleRouteFragment.eglise, onglet: onglet)
          : null;
    }
    if (reste.isEmpty) {
      return RouteFragment(
        role: RoleRouteFragment.eglise,
        onglet: onglet,
        segment: onglet == 3 ? 3 : 0,
      );
    }
    if (reste.length != 1) return null;
    final segment = segments.indexOf(reste.single);
    if (segment < 0) return null;
    return RouteFragment(
      role: RoleRouteFragment.eglise,
      onglet: onglet,
      segment: segment,
    );
  }

  static RouteFragment? _avecEcranMenu(
    RoleRouteFragment role,
    int onglet,
    List<String> reste,
    Set<String> ecrans, {
    required int indexMenu,
  }) {
    if (reste.isEmpty) return RouteFragment(role: role, onglet: onglet);
    if (onglet != indexMenu) return null;
    final ecran = reste.join('/');
    if (!ecrans.contains(ecran)) return null;
    return RouteFragment(role: role, onglet: onglet, ecranMenu: ecran);
  }

  @override
  bool operator ==(Object other) =>
      other is RouteFragment &&
      other.role == role &&
      other.onglet == onglet &&
      other.segment == segment &&
      other.ecranMenu == ecranMenu;

  @override
  int get hashCode => Object.hash(role, onglet, segment, ecranMenu);

  @override
  String toString() => fragment;
}

/// Pont navigateur injectable pour les tests.
abstract interface class PontRouteFragment {
  String lire();
  void ecrire(RouteFragment route, {bool remplacer = false});
  void effacer();
  void Function() ecouter(void Function(String fragment) surChangement);
}
