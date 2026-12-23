import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/bienvenue_adresse.dart';

class StatutBienvenueArrierePlan {
  const StatutBienvenueArrierePlan({
    this.supporte = false,
    this.actif = false,
    this.permissionArrierePlan = false,
    this.permissionNotifications = false,
    this.zones = 0,
    this.message = '',
  });

  final bool supporte;
  final bool actif;
  final bool permissionArrierePlan;
  final bool permissionNotifications;
  final int zones;
  final String message;

  factory StatutBienvenueArrierePlan.fromMap(
    Map<dynamic, dynamic>? map,
  ) => StatutBienvenueArrierePlan(
    supporte: map?['supporte'] as bool? ?? false,
    actif: map?['actif'] as bool? ?? false,
    permissionArrierePlan: map?['permission_arriere_plan'] as bool? ?? false,
    permissionNotifications: map?['permission_notifications'] as bool? ?? false,
    zones: (map?['zones'] as num?)?.toInt() ?? 0,
    message: map?['message'] as String? ?? '',
  );
}

/// Géofence native consentie Android iOS.
/// Aucun suivi continu, notification locale, QR seulement au toucher.
class BienvenueArrierePlanService {
  const BienvenueArrierePlanService([
    this._canal = const MethodChannel(
      'ci.esystemchurch.esystem_church/bienvenue_arriere_plan',
    ),
  ]);

  final MethodChannel _canal;

  bool get plateformeMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<StatutBienvenueArrierePlan> statut() async {
    if (!plateformeMobile) {
      return const StatutBienvenueArrierePlan(
        message: 'Arrière-plan disponible Android et iOS seulement.',
      );
    }
    try {
      final map = await _canal.invokeMapMethod<dynamic, dynamic>('statut');
      return StatutBienvenueArrierePlan.fromMap(map);
    } on MissingPluginException {
      return const StatutBienvenueArrierePlan(
        message: 'Arrière-plan indisponible sur cet appareil.',
      );
    } on PlatformException catch (e) {
      return StatutBienvenueArrierePlan(
        supporte: true,
        message: e.message ?? 'Arrière-plan indisponible.',
      );
    }
  }

  Future<StatutBienvenueArrierePlan> activer(List<ZoneBienvenue> zones) async {
    if (!plateformeMobile) return statut();
    final limite = defaultTargetPlatform == TargetPlatform.iOS ? 20 : 100;
    try {
      final map = await _canal.invokeMapMethod<dynamic, dynamic>('activer', {
        'zones': zones.take(limite).map((z) => z.versNatif()).toList(),
      });
      return StatutBienvenueArrierePlan.fromMap(map);
    } on PlatformException catch (e) {
      return StatutBienvenueArrierePlan(
        supporte: true,
        message: e.message ?? 'Activation refusée.',
      );
    } on MissingPluginException {
      return statut();
    }
  }

  Future<StatutBienvenueArrierePlan> desactiver() async {
    if (!plateformeMobile) return statut();
    try {
      final map = await _canal.invokeMapMethod<dynamic, dynamic>('desactiver');
      return StatutBienvenueArrierePlan.fromMap(map);
    } on PlatformException catch (e) {
      return StatutBienvenueArrierePlan(
        supporte: true,
        message: e.message ?? 'Désactivation impossible.',
      );
    } on MissingPluginException {
      return statut();
    }
  }

  Future<String?> egliseNotificationEnAttente() async {
    if (!plateformeMobile) return null;
    try {
      return await _canal.invokeMethod<String>('egliseNotificationEnAttente');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
