import 'package:flutter/foundation.dart';

/// Vrai sur iOS natif seulement. Le web sur iPhone reste web.
/// iOS, aucun prix, aucun achat, aucune carte, aucun Offrir.
bool get surIosNatif => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Vrai sur Android natif seulement. Le web sur Android reste web.
/// Android, aucun prix, aucun achat, aucune carte, aucun Offrir.
/// Décision Axel Play Store, statut seulement.
bool get surAndroidNatif =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Mobile natif sans achat, iOS et Android. Statut, usage,
/// échéance, support et annulation seulement. Le site garde
/// les paiements PayPal.
bool get surMobileSansAchat =>
    surIosNatif || (androidSansAchatForcePourTest ?? surAndroidNatif);

/// Tests achat site seulement, Android simulé avec achat.
/// Jamais utilisé en production.
bool? androidSansAchatForcePourTest;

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
