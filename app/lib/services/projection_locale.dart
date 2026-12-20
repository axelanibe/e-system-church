// Transport local même Wi-Fi, qualité originale, aucun internet.
// Bureau écoute, tablette envoie les octets directs au logiciel.
// Web, aucun serveur local, repli internet secours.
export 'projection_locale_stub.dart'
    if (dart.library.io) 'projection_locale_io.dart';
