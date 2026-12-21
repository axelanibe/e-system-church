import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Télévision découverte sur le réseau local.
/// Aucun identifiant réseau brut n'est journalisé côté serveur.
class TelevisionDecouverte {
  final String id;
  final String nom;
  final String description;
  final String protocole;
  final bool connectee;
  final int? volume;

  const TelevisionDecouverte({
    required this.id,
    required this.nom,
    this.description = '',
    this.protocole = 'Chromecast',
    this.connectee = false,
    this.volume,
  });

  factory TelevisionDecouverte.fromMap(Map<dynamic, dynamic> map) =>
      TelevisionDecouverte(
        id: '${map['id'] ?? ''}',
        nom: '${map['nom'] ?? 'Télévision'}',
        description: '${map['description'] ?? ''}',
        protocole: '${map['protocole'] ?? 'Chromecast'}',
        connectee: map['connectee'] == true,
        volume: (map['volume'] as num?)?.round(),
      );
}

class EtatTelevisionIntelligente {
  final bool disponible;
  final String raison;
  final bool connectee;
  final String televisionId;
  final String televisionNom;
  final bool lecture;
  final int? volume;

  const EtatTelevisionIntelligente({
    required this.disponible,
    this.raison = '',
    this.connectee = false,
    this.televisionId = '',
    this.televisionNom = '',
    this.lecture = false,
    this.volume,
  });

  factory EtatTelevisionIntelligente.fromMap(Map<dynamic, dynamic> map) =>
      EtatTelevisionIntelligente(
        disponible: map['disponible'] == true,
        raison: '${map['raison'] ?? ''}',
        connectee: map['connectee'] == true,
        televisionId: '${map['television_id'] ?? ''}',
        televisionNom: '${map['television_nom'] ?? ''}',
        lecture: map['lecture'] == true,
        volume: (map['volume'] as num?)?.round(),
      );
}

class ContenuTelevision {
  final String type;
  final String titre;
  final String mime;
  final Uint8List octets;

  const ContenuTelevision({
    required this.type,
    required this.titre,
    required this.mime,
    required this.octets,
  });
}

abstract interface class ServiceTelevisionIntelligente {
  Future<EtatTelevisionIntelligente> etat();
  Future<List<TelevisionDecouverte>> rechercher();
  Future<EtatTelevisionIntelligente> connecter(String televisionId);
  Future<void> envoyer(ContenuTelevision contenu);
  Future<void> pauseLecture(bool pause);
  Future<void> volume(int valeur);
  Future<void> deconnecter();
  Future<void> revoquer();
}

/// Pont natif Android Google Cast.
/// Web, iOS et bureau répondent honnêtement indisponible.
/// Aucun faux succès n'est fabriqué dans Dart.
class ServiceTelevisionIntelligenteNatif
    implements ServiceTelevisionIntelligente {
  static const _canal = MethodChannel(
    'ci.esystemchurch.esystem_church/television_intelligente',
  );

  const ServiceTelevisionIntelligenteNatif();

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  EtatTelevisionIntelligente get _indisponible =>
      const EtatTelevisionIntelligente(
        disponible: false,
        raison:
            'Contrôle direct disponible sur Android. '
            'Utilisez la régie HDMI sur cet appareil.',
      );

  Future<T?> _appel<T>(String methode, [Object? arguments]) async {
    if (!_android) return null;
    final delai = switch (methode) {
      'rechercher' => const Duration(seconds: 12),
      'connecter' => const Duration(seconds: 35),
      _ => const Duration(seconds: 5),
    };
    try {
      return await _canal.invokeMethod<T>(methode, arguments).timeout(delai);
    } on MissingPluginException {
      return null;
    } on TimeoutException {
      if (methode == 'etat') return null;
      throw StateError(
        methode == 'rechercher'
            ? 'Recherche télévision trop longue. Vérifiez le Wi-Fi.'
            : 'Connexion télévision trop longue. Utilisez la régie HDMI.',
      );
    }
  }

  @override
  Future<EtatTelevisionIntelligente> etat() async {
    final brut = await _appel<Map<dynamic, dynamic>>('etat');
    return brut == null
        ? _indisponible
        : EtatTelevisionIntelligente.fromMap(brut);
  }

  @override
  Future<List<TelevisionDecouverte>> rechercher() async {
    final brut = await _appel<List<dynamic>>('rechercher');
    if (brut == null) return const [];
    return [
      for (final e in brut)
        if (e is Map) TelevisionDecouverte.fromMap(e),
    ];
  }

  @override
  Future<EtatTelevisionIntelligente> connecter(String televisionId) async {
    final brut = await _appel<Map<dynamic, dynamic>>('connecter', {
      'id': televisionId,
    });
    if (brut == null) throw StateError(_indisponible.raison);
    return EtatTelevisionIntelligente.fromMap(brut);
  }

  @override
  Future<void> envoyer(ContenuTelevision contenu) async {
    if (!_android) throw StateError(_indisponible.raison);
    await _canal.invokeMethod<void>('envoyer', {
      'type': contenu.type,
      'titre': contenu.titre,
      'mime': contenu.mime,
      'octets': contenu.octets,
    });
  }

  @override
  Future<void> pauseLecture(bool pause) async {
    if (!_android) throw StateError(_indisponible.raison);
    await _canal.invokeMethod<void>('pauseLecture', {'pause': pause});
  }

  @override
  Future<void> volume(int valeur) async {
    if (!_android) throw StateError(_indisponible.raison);
    await _canal.invokeMethod<void>('volume', {'valeur': valeur.clamp(0, 100)});
  }

  @override
  Future<void> deconnecter() async {
    if (!_android) return;
    await _canal.invokeMethod<void>('deconnecter');
  }

  @override
  Future<void> revoquer() async {
    if (!_android) return;
    await _canal.invokeMethod<void>('revoquer');
  }
}
