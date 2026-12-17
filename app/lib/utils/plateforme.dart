import 'package:flutter/foundation.dart';

/// Vrai sur iOS natif seulement. Le web sur iPhone reste web.
/// iOS, aucun prix, aucun achat, aucune carte, aucun Offrir.
bool get surIosNatif => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
