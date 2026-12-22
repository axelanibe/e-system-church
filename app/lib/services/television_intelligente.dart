import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'television_locale.dart';

/// Télévision découverte sur le réseau local.
/// Aucun identifiant réseau brut n'est journalisé côté serveur.
class TelevisionDecouverte {
  final String id;
  final String nom;
  final String description;
  final String protocole;
  final bool connectee;
  final int? volume;
  final String fabricant;
  final String modele;
  final Set<String> capacites;
  final String limite;

  const TelevisionDecouverte({
    required this.id,
    required this.nom,
    this.description = '',
    this.protocole = 'Chromecast',
    this.connectee = false,
    this.volume,
    this.fabricant = '',
    this.modele = '',
    this.capacites = capacitesTelevisionCast,
    this.limite = '',
  });

  bool peut(String capacite) => capacites.contains(capacite);

  TelevisionDecouverte copier({
    bool? connectee,
    int? volume,
    Set<String>? capacites,
    String? limite,
  }) => TelevisionDecouverte(
    id: id,
    nom: nom,
    description: description,
    protocole: protocole,
    connectee: connectee ?? this.connectee,
    volume: volume ?? this.volume,
    fabricant: fabricant,
    modele: modele,
    capacites: capacites ?? this.capacites,
    limite: limite ?? this.limite,
  );

  factory TelevisionDecouverte.fromMap(Map<dynamic, dynamic> map) =>
      TelevisionDecouverte(
        id: '${map['id'] ?? ''}',
        nom: '${map['nom'] ?? 'Télévision'}',
        description: '${map['description'] ?? ''}',
        protocole: '${map['protocole'] ?? 'Chromecast'}',
        connectee: map['connectee'] == true,
        volume: (map['volume'] as num?)?.round(),
        fabricant: '${map['fabricant'] ?? ''}',
        modele: '${map['modele'] ?? ''}',
        capacites: map['capacites'] is Iterable
            ? {for (final capacite in map['capacites'] as Iterable) '$capacite'}
            : capacitesTelevisionCast,
        limite: '${map['limite'] ?? ''}',
      );
}

const capacitesTelevisionCast = <String>{
  'envoi_image',
  'envoi_video',
  'envoi_audio',
  'pause',
  'volume',
  'ecran_noir',
};

class EtatTelevisionIntelligente {
  final bool disponible;
  final String raison;
  final bool connectee;
  final String televisionId;
  final String televisionNom;
  final bool lecture;
  final int? volume;
  final String protocole;
  final Set<String> capacites;
  final String limite;

  const EtatTelevisionIntelligente({
    required this.disponible,
    this.raison = '',
    this.connectee = false,
    this.televisionId = '',
    this.televisionNom = '',
    this.lecture = false,
    this.volume,
    this.protocole = 'Chromecast',
    this.capacites = capacitesTelevisionCast,
    this.limite = '',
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
        protocole: '${map['protocole'] ?? 'Chromecast'}',
        capacites: map['capacites'] is Iterable
            ? {for (final capacite in map['capacites'] as Iterable) '$capacite'}
            : capacitesTelevisionCast,
        limite: '${map['limite'] ?? ''}',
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

class DemandeAppairageTelevision {
  final bool codeRequis;
  final int longueurCode;
  final String message;
  final EtatTelevisionIntelligente? etat;

  const DemandeAppairageTelevision({
    this.codeRequis = false,
    this.longueurCode = 8,
    this.message = '',
    this.etat,
  });
}

abstract interface class ServiceTelevisionIntelligente {
  Future<EtatTelevisionIntelligente> etat();
  Future<List<TelevisionDecouverte>> rechercher();
  Future<DemandeAppairageTelevision> demanderAppairage(String televisionId);
  Future<EtatTelevisionIntelligente> confirmerCodeTelevision(
    String televisionId,
    String code,
  );
  Future<EtatTelevisionIntelligente> connecter(String televisionId);
  Future<void> envoyer(ContenuTelevision contenu);
  Future<void> pauseLecture(bool pause);
  Future<void> volume(int valeur);
  Future<void> deconnecter();
  Future<void> revoquer();
  Future<void> ouvrirAirPlay();
}

/// Pont natif Android Google Cast et sélecteur AirPlay iOS.
/// DLNA, Roku et DIAL passent par le service local commun.
/// Aucun faux succès n'est fabriqué dans Dart.
class ServiceTelevisionIntelligenteNatif
    implements ServiceTelevisionIntelligente {
  static const _canal = MethodChannel(
    'ci.esystemchurch.esystem_church/television_intelligente',
  );

  const ServiceTelevisionIntelligenteNatif();

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  EtatTelevisionIntelligente get _indisponible =>
      const EtatTelevisionIntelligente(
        disponible: false,
        raison:
            'Recherche locale indisponible sur le web. '
            'Utilisez Android, iPhone ou la régie HDMI.',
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
  Future<DemandeAppairageTelevision> demanderAppairage(
    String televisionId,
  ) async => DemandeAppairageTelevision(
    message: 'Autorisez la demande sur la télévision si elle apparaît.',
    etat: await connecter(televisionId),
  );

  @override
  Future<EtatTelevisionIntelligente> confirmerCodeTelevision(
    String televisionId,
    String code,
  ) async => throw StateError(
    'Cette télévision ne demande pas de code. Autorisez sur son écran.',
  );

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

  @override
  Future<void> ouvrirAirPlay() async {
    if (!_ios) {
      throw StateError(
        'AirPlay disponible sur iPhone et iPad seulement. '
        'Utilisez DLNA, Roku ou la régie HDMI.',
      );
    }
    await _canal.invokeMethod<void>('ouvrirAirPlay');
  }
}

/// Combine Google Cast Android et découverte locale DLNA Roku DIAL.
/// Une même télévision n'apparaît qu'une fois, capacités fusionnées.
class ServiceTelevisionIntelligenteCombine
    implements ServiceTelevisionIntelligente {
  const ServiceTelevisionIntelligenteCombine();

  static final ServiceTelevisionIntelligente _locale =
      creerServiceTelevisionLocale();
  static const _natif = ServiceTelevisionIntelligenteNatif();
  static String _route = '';

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool _estLocale(String id) =>
      id.startsWith('dlna:') ||
      id.startsWith('roku:') ||
      id.startsWith('dial:');

  String _nomNormalise(String nom) =>
      nom.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  @override
  Future<EtatTelevisionIntelligente> etat() async {
    final locale = await _locale.etat();
    if (_route == 'locale' && locale.connectee) return locale;
    if (_android) {
      final natif = await _natif.etat();
      if (natif.connectee || _route == 'cast') return natif;
      if (locale.disponible) {
        return EtatTelevisionIntelligente(
          disponible: true,
          raison: natif.raison,
          protocole: locale.protocole,
          capacites: locale.capacites,
          limite: locale.limite,
        );
      }
      return natif;
    }
    return locale;
  }

  @override
  Future<List<TelevisionDecouverte>> rechercher() async {
    final resultats = await Future.wait<Object?>([
      _locale.rechercher().then<Object?>((v) => v).catchError((Object e) => e),
      if (_android)
        _natif.rechercher().then<Object?>((v) => v).catchError((Object e) => e),
    ]);
    final locales = resultats.first is List<TelevisionDecouverte>
        ? resultats.first as List<TelevisionDecouverte>
        : const <TelevisionDecouverte>[];
    final cast =
        resultats.length > 1 && resultats[1] is List<TelevisionDecouverte>
        ? resultats[1] as List<TelevisionDecouverte>
        : const <TelevisionDecouverte>[];
    if (locales.isEmpty && cast.isEmpty) {
      final erreurs = resultats.whereType<Object>().where(
        (e) => e is! List<TelevisionDecouverte>,
      );
      if (erreurs.isNotEmpty) throw erreurs.first;
      return const [];
    }
    final parNom = <String, TelevisionDecouverte>{};
    // TCL Roku d'abord, puis DLNA, puis Cast fusionné si même nom.
    for (final television in [...locales, ...cast]) {
      final cle = _nomNormalise(television.nom);
      final existante = parNom[cle];
      if (existante == null || cle.isEmpty) {
        parNom[cle.isEmpty ? television.id : cle] = television;
      } else {
        parNom[cle] = existante.copier(
          capacites: {...existante.capacites, ...television.capacites},
          limite: existante.limite,
        );
      }
    }
    final liste = parNom.values.toList();
    liste.sort((a, b) {
      int rang(TelevisionDecouverte t) => t.id.startsWith('roku:')
          ? 0
          : t.id.startsWith('dlna:')
          ? 1
          : t.id.startsWith('dial:')
          ? 3
          : 2;
      final comparaison = rang(a).compareTo(rang(b));
      return comparaison != 0
          ? comparaison
          : a.nom.toLowerCase().compareTo(b.nom.toLowerCase());
    });
    return liste;
  }

  @override
  Future<DemandeAppairageTelevision> demanderAppairage(
    String televisionId,
  ) async {
    _route = _estLocale(televisionId) ? 'locale' : 'cast';
    return _route == 'locale'
        ? _locale.demanderAppairage(televisionId)
        : _natif.demanderAppairage(televisionId);
  }

  @override
  Future<EtatTelevisionIntelligente> confirmerCodeTelevision(
    String televisionId,
    String code,
  ) async {
    _route = _estLocale(televisionId) ? 'locale' : 'cast';
    return _route == 'locale'
        ? _locale.confirmerCodeTelevision(televisionId, code)
        : _natif.confirmerCodeTelevision(televisionId, code);
  }

  @override
  Future<EtatTelevisionIntelligente> connecter(String televisionId) async {
    _route = _estLocale(televisionId) ? 'locale' : 'cast';
    final etat = _route == 'locale'
        ? await _locale.connecter(televisionId)
        : await _natif.connecter(televisionId);
    return etat;
  }

  ServiceTelevisionIntelligente get _actif =>
      _route == 'locale' ? _locale : _natif;

  @override
  Future<void> envoyer(ContenuTelevision contenu) => _actif.envoyer(contenu);

  @override
  Future<void> pauseLecture(bool pause) => _actif.pauseLecture(pause);

  @override
  Future<void> volume(int valeur) => _actif.volume(valeur);

  @override
  Future<void> deconnecter() async {
    await Future.wait([_locale.deconnecter(), _natif.deconnecter()]);
    _route = '';
  }

  @override
  Future<void> revoquer() async {
    await Future.wait([_locale.revoquer(), _natif.revoquer()]);
    _route = '';
  }

  @override
  Future<void> ouvrirAirPlay() => _natif.ouvrirAirPlay();
}
