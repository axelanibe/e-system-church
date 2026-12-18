import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Vrai seulement quand le navigateur déclare l'appareil hors ligne.
/// `navigator.onLine` faux est une preuve, vrai n'en est pas une.
bool get appareilHorsLigne {
  try {
    final navigateur = globalContext.getProperty<JSObject>('navigator'.toJS);
    final enLigne = navigateur.getProperty<JSBoolean?>('onLine'.toJS);
    return enLigne != null && !enLigne.toDart;
  } catch (_) {
    return false;
  }
}
