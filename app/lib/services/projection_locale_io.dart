import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'projection_locale_crypto.dart';

class DemandeLocaleRecue {
  final String titre;
  final String type;
  final String nomFichier;
  final String place;
  final bool direct;
  final String envoyeurNom;
  final String envoyeurRole;
  final String chemin;
  final int taille;
  final String priorite;
  final bool prechargement;
  final String clientUuid;
  const DemandeLocaleRecue({
    required this.titre,
    required this.type,
    required this.nomFichier,
    required this.place,
    required this.direct,
    required this.envoyeurNom,
    required this.envoyeurRole,
    required this.chemin,
    required this.taille,
    this.priorite = 'normale',
    this.prechargement = false,
    this.clientUuid = '',
  });
}

class _TransfertPartiel {
  _TransfertPartiel({required this.fichier, required this.manifeste});
  final File fichier;
  Map<String, dynamic> manifeste;
  int prochainIndex = 0;
  int taille = 0;
  bool termine = false;
  bool active = false;
  DateTime toucheLe = DateTime.now();
}

class InterfaceLocaleProjection {
  const InterfaceLocaleProjection({
    required this.nom,
    required this.adresse,
    required this.pointAcces,
  });

  final String nom;
  final String adresse;
  final bool pointAcces;

  String get libelle =>
      pointAcces ? 'Point d’accès régie · $adresse' : '$nom · $adresse';
}

/// Serveur local bureau, Wi-Fi église ou point d’accès régie.
/// QR éphémère cinq minutes, X25519, ChaCha20-Poly1305.
/// Aucun média ni métadonnée en clair sur le réseau.
/// Direct local jamais automatique, régie valide toujours.
class ServeurProjectionLocale {
  ServeurProjectionLocale({this.port = 47821});
  final int port;
  HttpServer? _serveur;
  AppairageLocalQr? _appairage;
  SessionLocaleChiffree? _session;
  List<InterfaceLocaleProjection> _interfaces = const [];
  final Map<String, _TransfertPartiel> _partiels = {};
  final Map<String, List<DateTime>> _tentatives = {};
  int _enCours = 0;

  String get endpoint => _appairage?.endpoint ?? _session?.endpoint ?? '';

  /// Ancien nom gardé, secret QR éphémère seulement.
  String get jeton => _appairage?.secret ?? '';
  AppairageLocalQr? get appairage => _appairage;
  List<InterfaceLocaleProjection> get interfaces => _interfaces;
  bool get appaire => _session != null && !_session!.expire;

  static const _limites = <String, int>{
    'photo': 25 * 1024 * 1024,
    'image': 25 * 1024 * 1024,
    'video': 500 * 1024 * 1024,
    'pdf': 50 * 1024 * 1024,
    'presentation': 50 * 1024 * 1024,
  };
  static const _extensions = <String, List<String>>{
    'photo': ['.jpg', '.jpeg', '.png', '.webp', '.heic'],
    'image': ['.jpg', '.jpeg', '.png', '.webp'],
    'video': ['.mp4', '.mov', '.webm', '.m4v'],
    'pdf': ['.pdf'],
    'presentation': ['.pptx', '.ppt', '.odp', '.key'],
  };

  bool _privee(String adresse) {
    final parties = adresse.split('.').map(int.tryParse).toList();
    if (parties.length != 4 || parties.any((p) => p == null)) return false;
    return parties[0] == 10 ||
        (parties[0] == 172 && parties[1]! >= 16 && parties[1]! <= 31) ||
        (parties[0] == 192 && parties[1] == 168) ||
        (parties[0] == 169 && parties[1] == 254);
  }

  Future<List<InterfaceLocaleProjection>> _lireInterfaces() async {
    final trouvees = <InterfaceLocaleProjection>[];
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final interface in interfaces) {
      for (final adresse in interface.addresses) {
        if (!_privee(adresse.address)) continue;
        final nom = interface.name;
        final pointAcces =
            adresse.address.startsWith('192.168.137.') ||
            nom.toLowerCase().contains('hotspot') ||
            nom.toLowerCase().contains('point d') ||
            nom.toLowerCase().contains('wi-fi direct') ||
            nom.toLowerCase().contains('wifi direct');
        trouvees.add(
          InterfaceLocaleProjection(
            nom: nom,
            adresse: adresse.address,
            pointAcces: pointAcces,
          ),
        );
      }
    }
    trouvees.sort((a, b) {
      if (a.pointAcces != b.pointAcces) return a.pointAcces ? -1 : 1;
      return a.adresse.compareTo(b.adresse);
    });
    return trouvees;
  }

  Future<bool> demarrer(
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    if (_serveur != null) {
      await renouvelerAppairage();
      return _appairage != null;
    }
    try {
      _serveur = await HttpServer.bind(InternetAddress.anyIPv4, port);
      _serveur!.idleTimeout = const Duration(minutes: 2);
      _serveur!.serverHeader = 'e-System Church local';
      _serveur!.listen(
        (requete) => unawaited(_traiter(requete, surDemande)),
        onError: (_) {},
      );
      await renouvelerAppairage();
      return _appairage != null;
    } catch (_) {
      await arreter();
      return false;
    }
  }

  Future<void> renouvelerAppairage({String? adresse}) async {
    _interfaces = await _lireInterfaces();
    if (_interfaces.isEmpty && adresse != '127.0.0.1') {
      _appairage = null;
      return;
    }
    final choisie =
        _interfaces.where((i) => i.adresse == adresse).firstOrNull ??
        (_interfaces.isEmpty
            ? const InterfaceLocaleProjection(
              nom: 'Boucle locale',
              adresse: '127.0.0.1',
              pointAcces: false,
            )
            : _interfaces.first);
    _appairage = AppairageLocalQr(
      endpoint: 'http://${choisie.adresse}:$port',
      sessionId: identifiantAleatoireLocal(),
      secret: secretAleatoireLocal(),
      expireLe: DateTime.now().add(const Duration(minutes: 5)),
    );
    _session = null;
    _partiels.clear();
  }

  bool _limiteTentatives(String ip) {
    final maintenant = DateTime.now();
    final liste =
        (_tentatives[ip] ?? [])
            .where((t) => maintenant.difference(t) < const Duration(minutes: 5))
            .toList();
    liste.add(maintenant);
    _tentatives[ip] = liste;
    return liste.length <= 12;
  }

  Future<void> _repondreJson(
    HttpRequest requete,
    int code,
    Map<String, dynamic> corps,
  ) async {
    requete.response.statusCode = code;
    requete.response.headers.contentType = ContentType.json;
    requete.response.headers.set(HttpHeaders.connectionHeader, 'keep-alive');
    requete.response.write(jsonEncode(corps));
    await requete.response.close();
  }

  Future<void> _traiter(
    HttpRequest requete,
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async {
    final ip = requete.connectionInfo?.remoteAddress.address ?? '';
    try {
      if (requete.method == 'GET' && requete.uri.path == '/sante') {
        await _repondreJson(requete, 200, {
          'ok': true,
          'protocole': 2,
          'appairage': _appairage != null && !_appairage!.expire,
        });
        return;
      }
      if (requete.method == 'POST' && requete.uri.path == '/appairage') {
        await _appairer(requete, ip);
        return;
      }
      if (requete.method == 'POST' && requete.uri.path == '/reprise') {
        await _etatReprise(requete, ip);
        return;
      }
      if (requete.method == 'POST' && requete.uri.path == '/demande') {
        await _recevoir(requete, ip, surDemande);
        return;
      }
      if (requete.method == 'POST' && requete.uri.path == '/activer') {
        await _activer(requete, surDemande);
        return;
      }
      await _repondreJson(requete, 404, {'erreur': 'introuvable'});
    } catch (_) {
      try {
        await _repondreJson(requete, 400, {'erreur': 'demande_invalide'});
      } catch (_) {}
    }
  }

  Future<void> _appairer(HttpRequest requete, String ip) async {
    final appairage = _appairage;
    if (appairage == null || appairage.expire || !_limiteTentatives(ip)) {
      await _repondreJson(requete, 403, {'erreur': 'appairage_expire'});
      return;
    }
    final octets = await requete.fold<BytesBuilder>(BytesBuilder(copy: false), (
      b,
      morceau,
    ) {
      b.add(morceau);
      if (b.length > 8192) throw const FormatException('Trop grand.');
      return b;
    });
    final json =
        jsonDecode(utf8.decode(octets.takeBytes())) as Map<String, dynamic>;
    final sessionId = '${json['session'] ?? ''}';
    final publiqueClient = '${json['cle_publique'] ?? ''}';
    final preuve = '${json['preuve'] ?? ''}';
    if (sessionId != appairage.sessionId || publiqueClient.isEmpty) {
      await _repondreJson(requete, 403, {'erreur': 'appairage_refuse'});
      return;
    }
    final valide = await verifierPreuveAppairageLocal(
      preuve: preuve,
      secret: appairage.secret,
      sessionId: sessionId,
      clePubliqueClient: publiqueClient,
      clePubliqueServeur: '',
      role: 'client-init',
    );
    final paire = await PaireLocaleEphemere.creer();
    if (!valide) {
      await _repondreJson(requete, 403, {'erreur': 'appairage_refuse'});
      return;
    }
    final cle = await paire.deriverCleSession(
      clePubliqueDistante: publiqueClient,
      sessionId: sessionId,
      secretQr: appairage.secret,
    );
    final expire = DateTime.now().add(const Duration(hours: 6));
    _session = SessionLocaleChiffree(
      endpoint: appairage.endpoint,
      sessionId: sessionId,
      cle: cle,
      expireLe: expire,
    );
    final preuveServeur = await preuveAppairageLocal(
      secret: appairage.secret,
      sessionId: sessionId,
      clePubliqueClient: publiqueClient,
      clePubliqueServeur: paire.clePublique,
      role: 'serveur',
    );
    // QR consommé, rejeu appairage impossible.
    _appairage = null;
    await _repondreJson(requete, 200, {
      'session': sessionId,
      'cle_publique': paire.clePublique,
      'preuve': preuveServeur,
      'expire': expire.toUtc().toIso8601String(),
    });
  }

  Future<void> _etatReprise(HttpRequest requete, String ip) async {
    final session = _session;
    if (session == null || session.expire) {
      await _repondreJson(requete, 403, {'erreur': 'session_refusee'});
      return;
    }
    final octets = await requete.fold<BytesBuilder>(BytesBuilder(copy: false), (
      b,
      morceau,
    ) {
      b.add(morceau);
      if (b.length > 8192) throw const FormatException('Trop grand.');
      return b;
    });
    final json =
        jsonDecode(utf8.decode(octets.takeBytes())) as Map<String, dynamic>;
    final sessionId = '${json['session'] ?? ''}';
    final requeteId = '${json['requete'] ?? ''}';
    final valide =
        sessionId == session.sessionId &&
        await verifierPreuveRepriseLocale(
          preuve: '${json['preuve'] ?? ''}',
          cle: session.cle,
          sessionId: sessionId,
          requeteId: requeteId,
        );
    if (!valide) {
      await _repondreJson(requete, 403, {'erreur': 'reprise_refusee'});
      return;
    }
    final partiel = _partiels[requeteId];
    await _repondreJson(requete, 200, {
      'prochain_index': partiel?.prochainIndex ?? 0,
      'taille_recue': partiel?.taille ?? 0,
      'termine': partiel?.termine ?? false,
    });
  }

  Future<void> _activer(
    HttpRequest requete,
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async {
    final session = _session;
    final sessionId = requete.headers.value('x-projection-session') ?? '';
    final requeteId = requete.headers.value('x-projection-requete') ?? '';
    final partiel = _partiels[requeteId];
    if (session == null ||
        session.expire ||
        sessionId != session.sessionId ||
        partiel == null ||
        !partiel.termine) {
      await requete.drain<void>();
      await _repondreJson(requete, 409, {'erreur': 'non_precharge'});
      return;
    }
    if (partiel.active) {
      await requete.drain<void>();
      await _repondreJson(requete, 200, {'ok': true, 'doublon': true});
      return;
    }
    final octets = await requete.fold<BytesBuilder>(BytesBuilder(copy: false), (
      b,
      morceau,
    ) {
      b.add(morceau);
      if (b.length > 65536) throw const FormatException('Trop grand.');
      return b;
    });
    final decodeur = DecodeurCadresLocaux();
    final cadres = decodeur.ajouter(octets.takeBytes());
    if (cadres.length != 1 || cadres.single.type != 3 || decodeur.incomplet) {
      await _repondreJson(requete, 400, {'erreur': 'activation_invalide'});
      return;
    }
    final clair = await dechiffrerCadreLocal(
      cle: session.cle,
      sessionId: sessionId,
      requeteId: requeteId,
      cadre: cadres.single,
    );
    final manifeste = jsonDecode(utf8.decode(clair)) as Map<String, dynamic>;
    if ('${manifeste['client_uuid'] ?? requeteId}' != requeteId) {
      await _repondreJson(requete, 400, {'erreur': 'activation_invalide'});
      return;
    }
    partiel.manifeste = manifeste;
    partiel.active = true;
    _emettreDemande(partiel, requeteId, surDemande);
    await _repondreJson(requete, 200, {'ok': true, 'doublon': false});
  }

  void _emettreDemande(
    _TransfertPartiel partiel,
    String requeteId,
    void Function(DemandeLocaleRecue demande) surDemande,
  ) {
    final manifeste = partiel.manifeste;
    surDemande(
      DemandeLocaleRecue(
        titre: '${manifeste['titre'] ?? ''}',
        type: '${manifeste['type'] ?? ''}',
        nomFichier: '${manifeste['nom_fichier'] ?? ''}',
        place: '${manifeste['place'] ?? 'plein_ecran'}',
        direct: false,
        envoyeurNom: '${manifeste['nom'] ?? ''}',
        envoyeurRole: '${manifeste['role'] ?? ''}',
        chemin: partiel.fichier.path,
        taille: partiel.taille,
        priorite: '${manifeste['priorite'] ?? 'normale'}',
        prechargement: manifeste['prechargement'] == true,
        clientUuid: '${manifeste['client_uuid'] ?? requeteId}',
      ),
    );
  }

  Future<void> _recevoir(
    HttpRequest requete,
    String ip,
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async {
    final session = _session;
    final sessionId = requete.headers.value('x-projection-session') ?? '';
    final requeteId = requete.headers.value('x-projection-requete') ?? '';
    if (session == null ||
        session.expire ||
        sessionId != session.sessionId ||
        requeteId.isEmpty ||
        requeteId.length > 80 ||
        _enCours >= 3) {
      await _repondreJson(requete, 403, {'erreur': 'session_refusee'});
      return;
    }
    final existant = _partiels[requeteId];
    if (existant?.termine == true) {
      await requete.drain<void>();
      await _repondreJson(requete, 200, {'ok': true, 'deja_recu': true});
      return;
    }
    _enCours++;
    IOSink? sortie;
    _TransfertPartiel? partiel = existant;
    try {
      final decodeur = DecodeurCadresLocaux();
      var termine = false;
      // Déchiffrement parallèle borné, écriture ordre strict.
      // Lecture réseau continue pendant calcul des cadres.
      final cadres = <(CadreLocalChiffre, Future<List<int>>)>[];
      Future<void> traiterCadre(
        CadreLocalChiffre cadre,
        Future<List<int>> clairFuture,
      ) async {
        final courant = partiel;
        if (courant != null && cadre.index < courant.prochainIndex) {
          await clairFuture.catchError((_) => <int>[]);
          return;
        }
        final attendu = partiel?.prochainIndex ?? 0;
        if (cadre.index != attendu) {
          throw const FormatException('Ordre cadre invalide.');
        }
        final clair = await clairFuture;
        if (cadre.type == 0) {
          if (partiel != null) throw const FormatException('Manifeste.');
          final manifeste =
              jsonDecode(utf8.decode(clair)) as Map<String, dynamic>;
          final type = '${manifeste['type'] ?? ''}';
          final nom = '${manifeste['nom_fichier'] ?? ''}';
          final point = nom.lastIndexOf('.');
          final ext = point < 0 ? '' : nom.substring(point).toLowerCase();
          if (!_limites.containsKey(type) ||
              !_extensions[type]!.contains(ext)) {
            throw const FormatException('Format refusé.');
          }
          final dossier = Directory(
            '${Directory.systemTemp.path}/esystem-projection-tablette',
          );
          await dossier.create(recursive: true);
          final fichier = File(
            '${dossier.path}/${DateTime.now().microsecondsSinceEpoch}$ext',
          );
          partiel = _TransfertPartiel(fichier: fichier, manifeste: manifeste);
          _partiels[requeteId] = partiel!;
          sortie = fichier.openWrite();
        } else if (cadre.type == 1) {
          if (partiel == null) {
            throw const FormatException('Manifeste absent.');
          }
          sortie ??= partiel!.fichier.openWrite(mode: FileMode.append);
          final type = '${partiel!.manifeste['type']}';
          if (partiel!.taille + clair.length > _limites[type]!) {
            throw const FormatException('Fichier trop grand.');
          }
          sortie!.add(clair);
          partiel!.taille += clair.length;
        } else if (cadre.type == 2) {
          if (partiel == null) {
            throw const FormatException('Fin sans média.');
          }
          final fin = jsonDecode(utf8.decode(clair)) as Map<String, dynamic>;
          await sortie?.flush();
          await sortie?.close();
          sortie = null;
          // AEAD, index, session et requête déjà vérifiés cadre par cadre.
          // Ancienne empreinte globale acceptée, jamais recalculée.
          if (fin['taille'] != partiel!.taille) {
            throw const FormatException('Taille média invalide.');
          }
          termine = true;
        } else {
          throw const FormatException('Type cadre invalide.');
        }
        partiel!.prochainIndex = cadre.index + 1;
        partiel!.toucheLe = DateTime.now();
      }

      await for (final morceau in requete.timeout(
        const Duration(seconds: 45),
      )) {
        for (final cadre in decodeur.ajouter(morceau)) {
          final clair = _lancerDechiffrement(
            session.cle,
            sessionId,
            requeteId,
            cadre,
          );
          // Erreur consommée dans traiterCadre, ordre gardé.
          cadres.add((cadre, clair));
          if (cadres.length >= 3) {
            final (premier, futur) = cadres.removeAt(0);
            await traiterCadre(premier, futur);
          }
        }
      }
      while (cadres.isNotEmpty) {
        final (premier, futur) = cadres.removeAt(0);
        await traiterCadre(premier, futur);
      }
      if (!termine || partiel == null || decodeur.incomplet) {
        // Coupure gardée, reprise au prochain cadre.
        await sortie?.flush();
        await sortie?.close();
        sortie = null;
        await _repondreJson(requete, 409, {
          'erreur': 'transfert_incomplet',
          'prochain_index': partiel?.prochainIndex ?? 0,
        });
        return;
      }
      final recu = partiel;
      if (recu == null) return;
      recu.termine = true;
      if (recu.manifeste['prechargement'] != true && !recu.active) {
        recu.active = true;
        _emettreDemande(recu, requeteId, surDemande);
      }
      await _repondreJson(requete, 200, {'ok': true});
    } catch (_) {
      try {
        await sortie?.flush();
        await sortie?.close();
      } catch (_) {}
      // Partiel gardé pour reprise, sauf manifeste/format invalide
      // avant création fichier. Nettoyage à expiration session.
      await _repondreJson(requete, 409, {
        'erreur': 'transfert_a_reprendre',
        'prochain_index': partiel?.prochainIndex ?? 0,
      });
    } finally {
      _enCours--;
    }
  }

  Future<void> arreter() async {
    await _serveur?.close(force: true);
    _serveur = null;
    _appairage = null;
    _session = null;
    _partiels.clear();
    _tentatives.clear();
  }
}

Future<String?> ecrireFichierTemporaire(
  String nomFichier,
  Uint8List octets,
) async {
  final dossier = Directory(
    '${Directory.systemTemp.path}/esystem-projection-tablette',
  );
  await dossier.create(recursive: true);
  final propre = nomFichier.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final chemin =
      '${dossier.path}/${DateTime.now().microsecondsSinceEpoch}-$propre';
  await File(chemin).writeAsBytes(octets, flush: true);
  return chemin;
}

Future<Uint8List?> lireFichierLocal(String? chemin) async {
  if (chemin == null || chemin.isEmpty) return null;
  try {
    final fichier = File(chemin);
    if (!await fichier.exists()) return null;
    return await fichier.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<List<int>> _lancerDechiffrement(
  List<int> cle,
  String sessionId,
  String requeteId,
  CadreLocalChiffre cadre,
) =>
    Isolate.run(() => _dechiffrerCadreIsolat(cle, sessionId, requeteId, cadre));

Future<List<int>> _dechiffrerCadreIsolat(
  List<int> cle,
  String sessionId,
  String requeteId,
  CadreLocalChiffre cadre,
) => dechiffrerCadreLocal(
  cle: cle,
  sessionId: sessionId,
  requeteId: requeteId,
  cadre: cadre,
);

Uint8List? lireFichierLocalSync(String? chemin) {
  if (chemin == null || chemin.isEmpty) return null;
  try {
    final fichier = File(chemin);
    if (!fichier.existsSync()) return null;
    return fichier.readAsBytesSync();
  } catch (_) {
    return null;
  }
}
