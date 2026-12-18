import 'route_fragment_modele.dart';

/// Hors web, aucune URL à synchroniser.
class _PontRouteFragmentStub implements PontRouteFragment {
  const _PontRouteFragmentStub();

  @override
  String lire() => '';

  @override
  void ecrire(RouteFragment route, {bool remplacer = false}) {}

  @override
  void effacer() {}

  @override
  void Function() ecouter(void Function(String fragment) surChangement) =>
      () {};
}

PontRouteFragment creerPontRouteFragment() => const _PontRouteFragmentStub();

void desactiverHistoriqueFlutter() {}
