import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';

import '../models/qr_presence.dart';

/// Résultat invitation, jamais une preuve de présence.
/// Le QR signé reste seul geste de pointage.
enum ResultatInvitation {
  dansZone,
  horsZone,
  baliseTrouvee,
  baliseAbsente,
  refus,
  indisponible,
  nonConfigure,
}

class ReponseInvitation {
  const ReponseInvitation(this.resultat, {this.distanceMetres, this.rssi});

  final ResultatInvitation resultat;
  final double? distanceMetres;
  final int? rssi;
}

/// Distance locale entre deux points, mètres, formule haversine.
/// Aucun envoi serveur, aucun stockage de la position membre.
double distanceMetres(
  double latitudeA,
  double longitudeA,
  double latitudeB,
  double longitudeB,
) {
  const rayonTerre = 6371000.0;
  double radians(double degres) => degres * math.pi / 180;
  final dLat = radians(latitudeB - latitudeA);
  final dLon = radians(longitudeB - longitudeA);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(radians(latitudeA)) *
          math.cos(radians(latitudeB)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return rayonTerre * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

/// Balise iBeacon lue dans une annonce Bluetooth.
/// Données fabricant Apple, identifiant 0x004C.
/// Format, type 0x02, longueur 0x15, UUID 16 octets,
/// majeur 2 octets, mineur 2 octets, puissance 1 octet.
class BaliseLue {
  const BaliseLue({required this.uuid, required this.majeur, this.mineur});

  final String uuid;
  final int majeur;
  final int? mineur;
}

/// Lit une annonce iBeacon, null si autre annonce.
BaliseLue? lireIBeacon(Map<int, List<int>> donneesFabricant) {
  final octets = donneesFabricant[0x004C];
  if (octets == null || octets.length < 23) return null;
  if (octets[0] != 0x02 || octets[1] != 0x15) return null;
  String hex(int debut, int fin) =>
      octets
          .sublist(debut, fin)
          .map((o) => o.toRadixString(16).padLeft(2, '0'))
          .join();
  final uuid =
      '${hex(2, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 12)}-${hex(12, 18)}';
  final majeur = (octets[18] << 8) | octets[19];
  final mineur = (octets[20] << 8) | octets[21];
  return BaliseLue(uuid: uuid, majeur: majeur, mineur: mineur);
}

/// Vrai si la balise lue est celle de l'église.
/// Majeur absent côté réglages, tout majeur accepté.
/// Mineur toujours libre, plusieurs balises possibles.
bool baliseCorrespond(BaliseLue lue, InvitationPresence config) {
  final attendu = config.baliseUuid?.trim().toLowerCase();
  if (attendu == null || attendu.isEmpty) return false;
  if (lue.uuid.toLowerCase() != attendu) return false;
  return config.baliseMajeur == null || lue.majeur == config.baliseMajeur;
}

/// Position unique, injectable pour les tests.
/// Retourne latitude et longitude, usage local immédiat.
typedef PositionUnique =
    Future<({double latitude, double longitude})?> Function();

/// Recherche balise, injectable pour les tests.
/// Retourne le RSSI le plus fort, null si absente.
typedef RechercheBalise = Future<int?> Function(InvitationPresence config);

/// Invitation présence GPS et Bluetooth, premier plan seulement.
/// Rien ne démarre sans toucher du membre.
/// Aucun arrière-plan, aucun suivi, aucune position envoyée.
class InvitationPresenceService {
  InvitationPresenceService({
    FlutterSecureStorage? stockage,
    PositionUnique? positionUnique,
    RechercheBalise? rechercheBalise,
  }) : _stockage = stockage ?? const FlutterSecureStorage(),
       _positionUnique = positionUnique,
       _rechercheBalise = rechercheBalise;

  final FlutterSecureStorage _stockage;
  final PositionUnique? _positionUnique;
  final RechercheBalise? _rechercheBalise;

  static const _cleCache = 'invitation_presence_config';
  static const _canalIos = MethodChannel('e_system_church/balise_entree');

  /// Cache local membre, coordonnées église et balise seulement.
  Future<void> mettreEnCache(InvitationPresence config) async {
    try {
      await _stockage.write(key: _cleCache, value: jsonEncode(config.toJson()));
    } catch (_) {
      // Cache facultatif, invitation en ligne reste possible.
    }
  }

  Future<InvitationPresence?> lireCache(String culteId) async {
    try {
      final brut = await _stockage.read(key: _cleCache);
      if (brut == null || brut.isEmpty) return null;
      final config = InvitationPresence.fromJson(
        Map<String, dynamic>.from(jsonDecode(brut) as Map),
      );
      return config.culteId == culteId ? config : null;
    } catch (_) {
      return null;
    }
  }

  /// GPS, une position après toucher, distance locale.
  /// Refus permission, réponse refus, scan QR immédiat côté écran.
  Future<ReponseInvitation> verifierZone(InvitationPresence config) async {
    if (!config.gpsConfigure) {
      return const ReponseInvitation(ResultatInvitation.nonConfigure);
    }
    try {
      final position = await (_positionUnique?.call() ?? _positionReelle());
      if (position == null) {
        return const ReponseInvitation(ResultatInvitation.refus);
      }
      final distance = distanceMetres(
        position.latitude,
        position.longitude,
        config.latitude!,
        config.longitude!,
      );
      // Position membre jetée ici, jamais stockée ni envoyée.
      return ReponseInvitation(
        distance <= config.rayonMetres
            ? ResultatInvitation.dansZone
            : ResultatInvitation.horsZone,
        distanceMetres: distance,
      );
    } on _RefusPermission {
      return const ReponseInvitation(ResultatInvitation.refus);
    } catch (_) {
      return const ReponseInvitation(ResultatInvitation.indisponible);
    }
  }

  Future<({double latitude, double longitude})?> _positionReelle() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const _RefusPermission();
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    // Pendant utilisation seulement demandée par le système.
    // Jamais arrière-plan, jamais suivi continu.
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const _RefusPermission();
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 12),
      ),
    );
    return (latitude: position.latitude, longitude: position.longitude);
  }

  /// Bluetooth, recherche courte après toucher, premier plan.
  /// Signal trouvé, invitation scanner seulement.
  Future<ReponseInvitation> chercherBalise(InvitationPresence config) async {
    if (!config.baliseConfiguree) {
      return const ReponseInvitation(ResultatInvitation.nonConfigure);
    }
    try {
      final rssi =
          await (_rechercheBalise?.call(config) ?? _rechercheReelle(config));
      if (rssi == null) {
        return const ReponseInvitation(ResultatInvitation.baliseAbsente);
      }
      return ReponseInvitation(
        rssi >= config.baliseSeuilRssi
            ? ResultatInvitation.baliseTrouvee
            : ResultatInvitation.baliseAbsente,
        rssi: rssi,
      );
    } on PlatformException catch (e) {
      final refus =
          e.code == 'refus' ||
          (e.message?.toLowerCase().contains('permission') ?? false);
      return ReponseInvitation(
        refus ? ResultatInvitation.refus : ResultatInvitation.indisponible,
      );
    } catch (_) {
      return const ReponseInvitation(ResultatInvitation.indisponible);
    }
  }

  Future<int?> _rechercheReelle(InvitationPresence config) async {
    // iOS, CoreLocation natif, CoreBluetooth ne livre pas
    // les annonces iBeacon. Premier plan, pendant utilisation.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final rssi = await _canalIos.invokeMethod<int>('chercher', {
        'uuid': config.baliseUuid,
        'majeur': config.baliseMajeur,
        'seuil_rssi': config.baliseSeuilRssi,
        'duree_secondes': 8,
      });
      return rssi;
    }
    if (!await FlutterBluePlus.isSupported) return null;
    final etat = await FlutterBluePlus.adapterState.first.timeout(
      const Duration(seconds: 3),
      onTimeout: () => BluetoothAdapterState.unknown,
    );
    if (etat != BluetoothAdapterState.on) {
      throw PlatformException(
        code: 'indisponible',
        message: 'Bluetooth éteint ou indisponible.',
      );
    }
    int? meilleur;
    final trouve = Completer<void>();
    final abonnement = FlutterBluePlus.onScanResults.listen((resultats) {
      for (final resultat in resultats) {
        final lue = lireIBeacon(resultat.advertisementData.manufacturerData);
        if (lue != null && baliseCorrespond(lue, config)) {
          if (meilleur == null || resultat.rssi > meilleur!) {
            meilleur = resultat.rssi;
          }
          if (meilleur! >= config.baliseSeuilRssi && !trouve.isCompleted) {
            trouve.complete();
          }
        }
      }
    });
    try {
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 8),
        continuousUpdates: true,
        // Android, iBeacon exige localisation précise système.
        // Permission pendant utilisation, aucun suivi ensuite.
        androidUsesFineLocation: true,
      );
      await trouve.future.timeout(const Duration(seconds: 8), onTimeout: () {});
    } finally {
      await abonnement.cancel();
      await FlutterBluePlus.stopScan();
    }
    return meilleur;
  }
}

class _RefusPermission implements Exception {
  const _RefusPermission();
}
