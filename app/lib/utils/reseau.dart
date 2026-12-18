// État réseau de l'appareil, quand la plateforme le déclare.
// Import conditionnel : sur le web, `navigator.onLine` du navigateur.
// Hors web, inconnu vaut faux, internet n'est jamais accusé sans preuve.
export 'reseau_stub.dart' if (dart.library.js_interop) 'reseau_web.dart';
