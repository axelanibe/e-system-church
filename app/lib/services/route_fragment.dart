import 'route_fragment_modele.dart';
import 'route_fragment_stub.dart'
    if (dart.library.js_interop) 'route_fragment_web.dart'
    as implementation;

export 'route_fragment_modele.dart';

/// Pont réel du navigateur, inerte hors web.
final PontRouteFragment pontRouteFragment =
    implementation.creerPontRouteFragment();

void desactiverHistoriqueFlutter() =>
    implementation.desactiverHistoriqueFlutter();
