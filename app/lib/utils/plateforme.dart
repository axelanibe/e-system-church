import 'package:flutter/foundation.dart';

/// Vrai sur iOS natif seulement. Le web sur iPhone reste web.
/// iOS, aucun prix, aucun achat, aucune carte, aucun Offrir.
bool get surIosNatif => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Plateforme déclarée au serveur à chaque appel API.
/// iOS natif seulement vaut `ios`. Le web sur iPhone vaut `web`.
String get plateformeClient {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    TargetPlatform.android => 'android',
    TargetPlatform.macOS => 'macos',
    TargetPlatform.windows => 'windows',
    TargetPlatform.linux => 'linux',
    TargetPlatform.fuchsia => 'fuchsia',
  };
}
