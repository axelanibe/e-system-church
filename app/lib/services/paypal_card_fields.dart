/// Champs carte hébergés PayPal, web seulement.
/// Hors web, aucun numéro, aucune expiration, aucun CVC
/// ne sont saisis dans Flutter.
library;
export 'paypal_card_fields_stub.dart'
    if (dart.library.js_interop) 'paypal_card_fields_web.dart';
