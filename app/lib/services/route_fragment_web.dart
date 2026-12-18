import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_web_plugins/flutter_web_plugins.dart';

import 'route_fragment_modele.dart';

/// Pont navigateur, fragment et historique seulement.
/// Chemin et requête gardés, invitation et réinitialisation intactes.
class _PontRouteFragmentWeb implements PontRouteFragment {
  JSObject get _fenetre => globalContext;
  JSObject get _emplacement => _fenetre.getProperty<JSObject>('location'.toJS);
  JSObject get _historique => _fenetre.getProperty<JSObject>('history'.toJS);

  @override
  String lire() =>
      _emplacement.getProperty<JSString?>('hash'.toJS)?.toDart ?? '';

  String _url(String fragment) {
    final chemin =
        _emplacement.getProperty<JSString?>('pathname'.toJS)?.toDart ?? '/';
    final requete =
        _emplacement.getProperty<JSString?>('search'.toJS)?.toDart ?? '';
    return '$chemin$requete$fragment';
  }

  // callMethodVarArgs obligatoire, callMethod tronque les arguments
  // au premier null, pushState recevait zéro argument et levait
  // une erreur JS avant l'ouverture des écrans Menu.
  @override
  void ecrire(RouteFragment route, {bool remplacer = false}) {
    if (lire() == route.fragment) return;
    _historique.callMethodVarArgs<JSAny?>(
      (remplacer ? 'replaceState' : 'pushState').toJS,
      [null, ''.toJS, _url(route.fragment).toJS],
    );
  }

  @override
  void effacer() {
    if (lire().isEmpty) return;
    _historique.callMethodVarArgs<JSAny?>('replaceState'.toJS, [
      null,
      ''.toJS,
      _url('').toJS,
    ]);
  }

  @override
  void Function() ecouter(void Function(String fragment) surChangement) {
    final rappel = ((JSAny? _) => surChangement(lire())).toJS;
    _fenetre.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'popstate'.toJS,
      rappel,
    );
    _fenetre.callMethod<JSAny?>(
      'addEventListener'.toJS,
      'hashchange'.toJS,
      rappel,
    );
    return () {
      _fenetre.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'popstate'.toJS,
        rappel,
      );
      _fenetre.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'hashchange'.toJS,
        rappel,
      );
    };
  }
}

PontRouteFragment creerPontRouteFragment() => _PontRouteFragmentWeb();

/// Le fragment manuel est seul maître de l'historique.
/// Évite les entrées doublées du Navigator nommé.
void desactiverHistoriqueFlutter() => setUrlStrategy(null);
