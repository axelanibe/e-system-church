import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'television_intelligente.dart';

ServiceTelevisionIntelligente creerServiceTelevisionLocale() =>
    ServiceTelevisionLocaleIo();

/// Appareil local résolu. Adresse gardée en mémoire seulement.
/// Aucun journal serveur ne reçoit adresse, nom ou contenu.
class AppareilTelevisionLocal {
  final TelevisionDecouverte television;
  final String hote;
  final Uri? description;
  final Uri? controleAvTransport;
  final Uri? controleRendu;
  final String applicationDial;
  final bool roku;
  final bool mediaAssistant;
  final bool playOnRokuAncien;
  final bool lecteurDlnaRoku;
  final String versionRoku;

  const AppareilTelevisionLocal({
    required this.television,
    required this.hote,
    this.description,
    this.controleAvTransport,
    this.controleRendu,
    this.applicationDial = '',
    this.roku = false,
    this.mediaAssistant = false,
    this.playOnRokuAncien = false,
    this.lecteurDlnaRoku = false,
    this.versionRoku = '',
  });
}

class ReponseSsdpTelevision {
  final Map<String, String> entetes;
  final String adresseSource;

  const ReponseSsdpTelevision(this.entetes, this.adresseSource);

  String get location => entetes['location'] ?? '';
  String get cible => entetes['st'] ?? entetes['nt'] ?? '';
  String get usn => entetes['usn'] ?? '';
  String get applicationDial => entetes['application-url'] ?? '';
}

class DescriptionDlnaTelevision {
  final String nom;
  final String fabricant;
  final String modele;
  final String udn;
  final Uri? controleAvTransport;
  final Uri? controleRendu;

  const DescriptionDlnaTelevision({
    required this.nom,
    required this.fabricant,
    required this.modele,
    required this.udn,
    this.controleAvTransport,
    this.controleRendu,
  });
}

bool estAdressePriveeTelevision(String hote) {
  final adresse = InternetAddress.tryParse(hote);
  if (adresse == null || adresse.type != InternetAddressType.IPv4) {
    return false;
  }
  final octets = adresse.rawAddress;
  if (octets.length != 4) return false;
  return octets[0] == 10 ||
      octets[0] == 127 ||
      (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) ||
      (octets[0] == 192 && octets[1] == 168) ||
      (octets[0] == 169 && octets[1] == 254);
}

ReponseSsdpTelevision? analyserReponseSsdpTelevision(
  String texte,
  String adresseSource,
) {
  if (!estAdressePriveeTelevision(adresseSource)) return null;
  final lignes = texte.split(RegExp(r'\r?\n'));
  if (lignes.isEmpty ||
      !(lignes.first.contains('200 OK') || lignes.first.startsWith('NOTIFY'))) {
    return null;
  }
  final entetes = <String, String>{};
  for (final ligne in lignes.skip(1)) {
    final index = ligne.indexOf(':');
    if (index <= 0) continue;
    final cle = ligne.substring(0, index).trim().toLowerCase();
    final valeur = ligne.substring(index + 1).trim();
    if (cle.isNotEmpty && valeur.length <= 2048) entetes[cle] = valeur;
  }
  final location = Uri.tryParse(entetes['location'] ?? '');
  if (location == null ||
      location.scheme != 'http' ||
      !estAdressePriveeTelevision(location.host) ||
      location.host != adresseSource) {
    return null;
  }
  return ReponseSsdpTelevision(entetes, adresseSource);
}

String _decoderXml(String valeur) => valeur
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&')
    .trim();

String echapperXmlTelevision(String valeur) => valeur
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _baliseXml(String xml, String nom) {
  final motif = RegExp(
    '<(?:[A-Za-z0-9_-]+:)?$nom(?:\\s[^>]*)?>(.*?)</(?:[A-Za-z0-9_-]+:)?$nom>',
    caseSensitive: false,
    dotAll: true,
  );
  final trouve = motif.firstMatch(xml);
  return trouve == null ? '' : _decoderXml(trouve.group(1) ?? '');
}

Uri? _urlControleSure(Uri description, String base, String controle) {
  if (controle.isEmpty) return null;
  final racine = base.isEmpty ? description : Uri.tryParse(base);
  if (racine == null) return null;
  final url = racine.resolve(controle);
  if (url.scheme != 'http' ||
      url.host != description.host ||
      !estAdressePriveeTelevision(url.host)) {
    return null;
  }
  return url;
}

DescriptionDlnaTelevision analyserDescriptionDlnaTelevision(
  String xml,
  Uri description,
) {
  if (xml.length > 512 * 1024 || xml.contains('<!ENTITY')) {
    throw const FormatException('Description télévision trop grande.');
  }
  final base = _baliseXml(xml, 'URLBase');
  Uri? avTransport;
  Uri? rendu;
  final services = RegExp(
    r'<(?:[A-Za-z0-9_-]+:)?service(?:\s[^>]*)?>(.*?)</(?:[A-Za-z0-9_-]+:)?service>',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(xml);
  for (final service in services) {
    final bloc = service.group(1) ?? '';
    final type = _baliseXml(bloc, 'serviceType');
    final controle = _baliseXml(bloc, 'controlURL');
    if (type.contains(':AVTransport:')) {
      avTransport = _urlControleSure(description, base, controle);
    } else if (type.contains(':RenderingControl:')) {
      rendu = _urlControleSure(description, base, controle);
    }
  }
  return DescriptionDlnaTelevision(
    nom: _baliseXml(xml, 'friendlyName'),
    fabricant: _baliseXml(xml, 'manufacturer'),
    modele: [
      _baliseXml(xml, 'modelName'),
      _baliseXml(xml, 'modelNumber'),
    ].where((e) => e.isNotEmpty).join(' '),
    udn: _baliseXml(xml, 'UDN'),
    controleAvTransport: avTransport,
    controleRendu: rendu,
  );
}

Map<String, String> analyserInfosRokuTelevision(String xml) {
  if (xml.length > 256 * 1024 || xml.contains('<!ENTITY')) {
    throw const FormatException('Informations Roku trop grandes.');
  }
  const champs = [
    'friendly-device-name',
    'user-device-name',
    'vendor-name',
    'model-name',
    'model-number',
    'software-version',
    'serial-number',
    'device-id',
    'is-tv',
  ];
  return {for (final champ in champs) champ: _baliseXml(xml, champ)};
}

Map<String, String> analyserApplicationsRokuTelevision(String xml) {
  if (xml.length > 512 * 1024 || xml.contains('<!ENTITY')) {
    throw const FormatException('Applications Roku trop grandes.');
  }
  final applications = <String, String>{};
  final motif = RegExp(
    r'<app\s+[^>]*id="([^"]+)"[^>]*>(.*?)</app>',
    caseSensitive: false,
    dotAll: true,
  );
  for (final trouve in motif.allMatches(xml)) {
    applications[trouve.group(1) ?? ''] = _decoderXml(trouve.group(2) ?? '');
  }
  return applications;
}

int _comparerVersion(String a, String b) {
  List<int> parties(String valeur) => valeur
      .split(RegExp(r'[^0-9]+'))
      .where((e) => e.isNotEmpty)
      .map(int.parse)
      .toList();
  final pa = parties(a);
  final pb = parties(b);
  for (var i = 0; i < max(pa.length, pb.length); i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// AirPlay Roku dépend modèle et Roku OS. Inconnu reste inconnu.
bool? airPlayRokuProbableTelevision({
  required String modele,
  required String version,
}) {
  final propre = modele.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (propre.isEmpty || version.isEmpty) return null;
  if (RegExp(r'^[AC][0-9]{4}').hasMatch(propre) ||
      RegExp(r'^C[0-9]{2}GB').hasMatch(propre) ||
      RegExp(r'^7[0-9]{4}').hasMatch(propre)) {
    return _comparerVersion(version, '9.4') >= 0;
  }
  if (RegExp(r'^[56][0-9]{3}').hasMatch(propre)) {
    return _comparerVersion(version, '10.0') >= 0;
  }
  return null;
}

String construireDidlTelevision({
  required String titre,
  required String mime,
  required Uri url,
  required int taille,
}) {
  final classe = mime.startsWith('video/')
      ? 'object.item.videoItem'
      : mime.startsWith('audio/')
      ? 'object.item.audioItem.musicTrack'
      : 'object.item.imageItem.photo';
  final protocole =
      'http-get:*:$mime:DLNA.ORG_OP=01;DLNA.ORG_CI=0;'
      'DLNA.ORG_FLAGS=01700000000000000000000000000000';
  return '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
      '<item id="1" parentID="0" restricted="1">'
      '<dc:title>${echapperXmlTelevision(titre)}</dc:title>'
      '<upnp:class>$classe</upnp:class>'
      '<res protocolInfo="${echapperXmlTelevision(protocole)}" size="$taille">'
      '${echapperXmlTelevision(url.toString())}</res></item></DIDL-Lite>';
}

String construireSoapTelevision(
  String service,
  String action,
  Map<String, String> arguments,
) {
  final corps = arguments.entries
      .map((e) => '<${e.key}>${echapperXmlTelevision(e.value)}</${e.key}>')
      .join();
  return '<?xml version="1.0" encoding="utf-8"?>'
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
      's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
      '<s:Body><u:$action xmlns:u="$service">$corps</u:$action>'
      '</s:Body></s:Envelope>';
}

Map<String, String> parametresRokuTelevision({
  required ContenuTelevision contenu,
  required Uri url,
}) {
  final type = contenu.mime.startsWith('audio/')
      ? 'a'
      : contenu.mime.startsWith('image/')
      ? 'p'
      : 'v';
  final extension = switch (contenu.mime) {
    'video/mp4' => 'mp4',
    'video/quicktime' => 'mov',
    'video/webm' => 'webm',
    'audio/mpeg' => 'mp3',
    'audio/mp4' => 'm4a',
    'audio/wav' || 'audio/x-wav' => 'wav',
    _ => '',
  };
  return {
    'u': url.toString(),
    't': type,
    if (type == 'v') 'videoName': contenu.titre,
    if (type == 'a') 'songName': contenu.titre,
    if (type == 'v' && extension.isNotEmpty) 'videoFormat': extension,
    if (type == 'a' && extension.isNotEmpty) 'songFormat': extension,
  };
}

Map<String, dynamic> demandeAppairageLgTelevision() => {
  'type': 'register',
  'id': 'register_0',
  'payload': {
    'forcePairing': false,
    'pairingType': 'PIN',
    'manifest': {
      'manifestVersion': 1,
      'appVersion': '1.0',
      'signed': {
        'created': '20261221',
        'appId': 'ci.esystemchurch.esystem_church',
        'vendorId': 'ci.esystemchurch',
        'localizedAppNames': {'': 'e-System Church'},
        'localizedVendorNames': {'': 'e-System Church'},
        'permissions': [
          'LAUNCH',
          'CLOSE',
          'CONTROL_AUDIO',
          'CONTROL_DISPLAY',
          'CONTROL_INPUT_MEDIA_PLAYBACK',
          'READ_RUNNING_APPS',
          'READ_TV_CURRENT_TIME',
        ],
        'serial': 'e-system-church-1',
      },
      'permissions': [
        'LAUNCH',
        'CLOSE',
        'CONTROL_AUDIO',
        'CONTROL_DISPLAY',
        'CONTROL_INPUT_MEDIA_PLAYBACK',
        'READ_RUNNING_APPS',
        'READ_TV_CURRENT_TIME',
      ],
    },
  },
};

Map<String, dynamic> confirmationCodeLgTelevision(String code) => {
  'type': 'request',
  'id': 'pin_0',
  'uri': 'ssap://pairing/setPin',
  'payload': {'pin': code},
};

bool estTelevisionLgTelevision(TelevisionDecouverte television) {
  final texte =
      '${television.fabricant} ${television.modele} ${television.nom} '
              '${television.description}'
          .toLowerCase();
  return texte.contains('lg electronics') ||
      texte.contains('webos') ||
      RegExp(r'(^|\s)lg(\s|$)').hasMatch(texte);
}

class ServiceTelevisionLocaleIo implements ServiceTelevisionIntelligente {
  ServiceTelevisionLocaleIo({
    @visibleForTesting List<AppareilTelevisionLocal>? appareilsTest,
  }) : _appareilsTest = appareilsTest;

  final List<AppareilTelevisionLocal>? _appareilsTest;
  final Map<String, AppareilTelevisionLocal> _appareils = {};
  AppareilTelevisionLocal? _connecte;
  bool _lecture = false;
  int? _volume;
  HttpServer? _serveur;
  RawDatagramSocket? _repondeurSsdp;
  ContenuTelevision? _contenuPublie;
  String _jetonContenu = '';
  String _hotePublie = '';
  String _hoteTelevisionAutorisee = '';
  DateTime? _jetonContenuExpire;
  final _aleatoire = Random.secure();
  int _verrousMulticast = 0;
  WebSocket? _socketAppairageLg;
  StreamSubscription<dynamic>? _abonnementAppairageLg;
  Completer<String>? _cleAppairageLg;
  String _televisionAppairageLg = '';
  static const _canalNatif = MethodChannel(
    'ci.esystemchurch.esystem_church/television_intelligente',
  );

  bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;
  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  Future<void> _verrouMulticast(bool actif) async {
    if (!_android) return;
    if (actif) {
      _verrousMulticast++;
      if (_verrousMulticast > 1) return;
    } else {
      if (_verrousMulticast == 0) return;
      _verrousMulticast--;
      if (_verrousMulticast > 0) return;
    }
    try {
      await _canalNatif.invokeMethod<void>('verrouMulticast', {'actif': actif});
    } catch (_) {}
  }

  String _idOpaque(String prefixe, String valeur) {
    final empreinte = sha256.convert(utf8.encode(valeur)).toString();
    return '$prefixe:${empreinte.substring(0, 24)}';
  }

  @override
  Future<EtatTelevisionIntelligente> etat() async {
    final connecte = _connecte;
    return EtatTelevisionIntelligente(
      disponible: true,
      raison: _ios
          ? 'Autorisation réseau local iOS requise à la recherche.'
          : '',
      connectee: connecte != null,
      televisionId: connecte?.television.id ?? '',
      televisionNom: connecte?.television.nom ?? '',
      lecture: _lecture,
      volume: _volume,
      protocole: connecte?.television.protocole ?? 'DLNA · Roku · DIAL',
      capacites: connecte?.television.capacites ?? const {},
      limite: connecte?.television.limite ?? '',
    );
  }

  Future<List<NetworkInterface>> _interfaces() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    return interfaces
        .where(
          (interface) => interface.addresses.any(
            (adresse) => estAdressePriveeTelevision(adresse.address),
          ),
        )
        .toList();
  }

  Future<List<ReponseSsdpTelevision>> _chercherSsdp() async {
    const cibles = [
      'urn:schemas-upnp-org:device:MediaRenderer:1',
      'urn:schemas-upnp-org:service:AVTransport:1',
      'roku:ecp',
      'urn:dial-multiscreen-org:service:dial:1',
    ];
    final reponses = <String, ReponseSsdpTelevision>{};
    await _verrouMulticast(true);
    final sockets = <RawDatagramSocket>[];
    final abonnements = <StreamSubscription<RawSocketEvent>>[];
    try {
      final interfaces = await _interfaces();
      if (interfaces.isEmpty) {
        throw StateError(
          'Aucun réseau local. Connectez le téléphone au Wi-Fi de la télévision.',
        );
      }
      for (final interface in interfaces) {
        for (final adresse in interface.addresses.where(
          (a) => estAdressePriveeTelevision(a.address),
        )) {
          try {
            final socket = await RawDatagramSocket.bind(
              adresse,
              0,
              reuseAddress: true,
            );
            socket.multicastHops = 2;
            sockets.add(socket);
            abonnements.add(
              socket.listen((evenement) {
                if (evenement != RawSocketEvent.read) return;
                final paquet = socket.receive();
                if (paquet == null || paquet.data.length > 8192) return;
                final reponse = analyserReponseSsdpTelevision(
                  utf8.decode(paquet.data, allowMalformed: true),
                  paquet.address.address,
                );
                if (reponse == null) return;
                final cle =
                    '${reponse.adresseSource}|${reponse.cible}|'
                    '${reponse.location}|${reponse.usn}';
                reponses[cle] = reponse;
              }, onError: (_) {}),
            );
          } catch (_) {
            // Une interface peut refuser multicast. Les autres continuent.
          }
        }
      }
      if (sockets.isEmpty) {
        throw StateError(
          _ios
              ? 'Réseau local refusé. Autorisez Réseau local dans Réglages iOS.'
              : 'Recherche locale impossible. Vérifiez le Wi-Fi.',
        );
      }
      final groupe = InternetAddress('239.255.255.250');
      for (final delai in const [0, 700, 1800]) {
        if (delai > 0) {
          await Future<void>.delayed(
            Duration(milliseconds: delai == 700 ? 700 : 1100),
          );
        }
        for (final cible in cibles) {
          final demande = utf8.encode(
            'M-SEARCH * HTTP/1.1\r\n'
            'HOST: 239.255.255.250:1900\r\n'
            'MAN: "ssdp:discover"\r\n'
            'MX: 2\r\n'
            'ST: $cible\r\n'
            'USER-AGENT: e-System-Church/1 UPnP/1.0\r\n\r\n',
          );
          for (final socket in sockets) {
            try {
              socket.send(demande, groupe, 1900);
            } catch (_) {}
          }
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 2600));
      return reponses.values.take(64).toList();
    } on SocketException {
      throw StateError(
        _ios
            ? 'Réseau local refusé. Autorisez Réseau local dans Réglages iOS.'
            : 'Recherche locale impossible. Vérifiez le Wi-Fi.',
      );
    } finally {
      for (final abonnement in abonnements) {
        await abonnement.cancel();
      }
      for (final socket in sockets) {
        socket.close();
      }
      await _verrouMulticast(false);
    }
  }

  Future<({int statut, String texte, HttpHeaders entetes})> _httpTexte(
    Uri url, {
    String methode = 'GET',
    String? corps,
    Map<String, String> entetes = const {},
    int tailleMax = 512 * 1024,
    Duration delai = const Duration(seconds: 5),
  }) async {
    if (url.scheme != 'http' || !estAdressePriveeTelevision(url.host)) {
      throw StateError('Adresse télévision locale invalide.');
    }
    final client = HttpClient()
      ..connectionTimeout = delai
      ..idleTimeout = delai;
    try {
      var requete = await client.openUrl(methode, url).timeout(delai);
      requete.followRedirects = false;
      requete.headers.set(HttpHeaders.userAgentHeader, 'e-System-Church/1');
      entetes.forEach(requete.headers.set);
      if (corps != null) {
        final octets = utf8.encode(corps);
        requete.contentLength = octets.length;
        requete.add(octets);
      }
      var reponse = await requete.close().timeout(delai);
      var redirections = 0;
      while (reponse.isRedirect && redirections < 3) {
        final location = reponse.headers.value(HttpHeaders.locationHeader);
        await reponse.drain<void>();
        if (location == null) break;
        final suivante = url.resolve(location);
        if (suivante.scheme != 'http' ||
            suivante.host != url.host ||
            !estAdressePriveeTelevision(suivante.host)) {
          throw StateError('Redirection télévision refusée.');
        }
        url = suivante;
        requete = await client.openUrl(methode, url).timeout(delai);
        requete.followRedirects = false;
        requete.headers.set(HttpHeaders.userAgentHeader, 'e-System-Church/1');
        entetes.forEach(requete.headers.set);
        if (corps != null) {
          final octets = utf8.encode(corps);
          requete.contentLength = octets.length;
          requete.add(octets);
        }
        reponse = await requete.close().timeout(delai);
        redirections++;
      }
      final tampon = BytesBuilder(copy: false);
      await for (final morceau in reponse.timeout(delai)) {
        tampon.add(morceau);
        if (tampon.length > tailleMax) {
          throw StateError('Réponse télévision trop grande.');
        }
      }
      return (
        statut: reponse.statusCode,
        texte: utf8.decode(tampon.takeBytes(), allowMalformed: true),
        entetes: reponse.headers,
      );
    } on TimeoutException {
      throw StateError('Télévision sans réponse. Vérifiez le même Wi-Fi.');
    } on SocketException {
      throw StateError('Télévision injoignable. Vérifiez le même Wi-Fi.');
    } finally {
      client.close(force: true);
    }
  }

  Future<AppareilTelevisionLocal?> _resoudreDlna(
    ReponseSsdpTelevision reponse,
  ) async {
    final location = Uri.parse(reponse.location);
    final resultat = await _httpTexte(location);
    if (resultat.statut < 200 || resultat.statut >= 300) return null;
    final description = analyserDescriptionDlnaTelevision(
      resultat.texte,
      location,
    );
    if (description.controleAvTransport == null) return null;
    final fabricant = description.fabricant;
    final nom = description.nom.isNotEmpty
        ? description.nom
        : fabricant.isNotEmpty
        ? '$fabricant télévision'
        : 'Télévision DLNA';
    final capacites = <String>{
      'dlna_direct',
      'envoi_image',
      'envoi_video',
      'envoi_audio',
      'pause',
      'ecran_noir',
      if (description.controleRendu != null) 'volume',
    };
    final television = TelevisionDecouverte(
      id: _idOpaque(
        'dlna',
        '${reponse.adresseSource}|${description.udn}|${reponse.usn}',
      ),
      nom: nom,
      description: [
        if (fabricant.isNotEmpty) fabricant,
        if (description.modele.isNotEmpty) description.modele,
      ].join(' · '),
      protocole: 'DLNA',
      fabricant: fabricant,
      modele: description.modele,
      capacites: capacites,
      limite: description.controleRendu == null
          ? 'Volume non annoncé par cette télévision.'
          : 'Formats acceptés selon la télévision.',
    );
    return AppareilTelevisionLocal(
      television: television,
      hote: reponse.adresseSource,
      description: location,
      controleAvTransport: description.controleAvTransport,
      controleRendu: description.controleRendu,
    );
  }

  Future<AppareilTelevisionLocal?> _resoudreRoku(
    String hote,
    List<ReponseSsdpTelevision> reponses,
  ) async {
    final base = Uri(scheme: 'http', host: hote, port: 8060);
    final infosReponse = await _httpTexte(base.resolve('/query/device-info'));
    if (infosReponse.statut < 200 || infosReponse.statut >= 300) return null;
    final infos = analyserInfosRokuTelevision(infosReponse.texte);
    Map<String, String> applications = const {};
    try {
      final reponseApps = await _httpTexte(base.resolve('/query/apps'));
      if (reponseApps.statut >= 200 && reponseApps.statut < 300) {
        applications = analyserApplicationsRokuTelevision(reponseApps.texte);
      }
    } catch (_) {}
    final mediaAssistant = applications.containsKey('782875');
    final lecteurDlna = applications.entries.any(
      (e) =>
          e.value.toLowerCase().contains('roku media player') ||
          e.value.toLowerCase() == 'media player',
    );
    final version = infos['software-version'] ?? '';
    final playAncien =
        applications.containsKey('15985') &&
        version.isNotEmpty &&
        _comparerVersion(version, '11.5') < 0;
    final fabricant = (infos['vendor-name'] ?? '').isNotEmpty
        ? infos['vendor-name']!
        : 'Roku';
    final modele = [
      infos['model-name'] ?? '',
      infos['model-number'] ?? '',
    ].where((e) => e.isNotEmpty).join(' ');
    final nomBrut = (infos['user-device-name'] ?? '').isNotEmpty
        ? infos['user-device-name']!
        : infos['friendly-device-name'] ?? '';
    final nom = nomBrut.isNotEmpty
        ? nomBrut
        : fabricant.toLowerCase().contains('tcl')
        ? 'TCL Roku TV'
        : 'Roku TV';
    final airPlay = airPlayRokuProbableTelevision(
      modele: infos['model-number'] ?? modele,
      version: version,
    );
    final dial = reponses.any(
      (r) => r.cible.contains('dial') && r.applicationDial.isNotEmpty,
    );
    final capacites = <String>{
      if (dial) 'dial',
      if (lecteurDlna) 'dlna_lecture',
      if (mediaAssistant || playAncien) ...[
        'envoi_video',
        'envoi_audio',
        'pause',
      ],
      if (playAncien) ...['envoi_image', 'ecran_noir'],
      if (airPlay == true) 'airplay',
    };
    final limites = <String>[
      if (mediaAssistant) 'Media Assistant reçoit vidéo et audio. Images via Roku Media Player, AirPlay ou HDMI.',
      if (!mediaAssistant && !playAncien)
        'Installez Media Assistant sur Roku pour vidéo et audio directs.',
      if (lecteurDlna) 'Verset et image prêts dans Roku Media Player, serveur e-System Church.',
      if (!lecteurDlna) 'Roku Media Player absent. Image directe non garantie.',
      if (airPlay == null) 'AirPlay à vérifier selon modèle exact et Roku OS.',
      if (airPlay == false) 'AirPlay non pris en charge par ce modèle.',
      'Activez Control by mobile apps sur Roku si envoi refusé.',
    ];
    final television = TelevisionDecouverte(
      id: _idOpaque(
        'roku',
        '$hote|${infos['serial-number']}|${infos['device-id']}',
      ),
      nom: nom,
      description: [
        fabricant,
        if (modele.isNotEmpty) modele,
        if (version.isNotEmpty) 'Roku OS $version',
      ].join(' · '),
      protocole: fabricant.toLowerCase().contains('tcl') ? 'TCL Roku' : 'Roku',
      fabricant: fabricant,
      modele: modele,
      capacites: capacites,
      limite: limites.join(' '),
    );
    return AppareilTelevisionLocal(
      television: television,
      hote: hote,
      description: base,
      applicationDial:
          reponses
              .where((r) => r.applicationDial.isNotEmpty)
              .map((r) => r.applicationDial)
              .firstOrNull ??
          '',
      roku: true,
      mediaAssistant: mediaAssistant,
      playOnRokuAncien: playAncien,
      lecteurDlnaRoku: lecteurDlna,
      versionRoku: version,
    );
  }

  Future<AppareilTelevisionLocal?> _resoudreDial(
    ReponseSsdpTelevision reponse,
  ) async {
    final location = Uri.parse(reponse.location);
    final resultat = await _httpTexte(location);
    if (resultat.statut < 200 || resultat.statut >= 300) return null;
    final description = analyserDescriptionDlnaTelevision(
      resultat.texte,
      location,
    );
    final application =
        resultat.entetes.value('application-url') ?? reponse.applicationDial;
    final nom = description.nom.isNotEmpty
        ? description.nom
        : 'Télévision DIAL';
    final television = TelevisionDecouverte(
      id: _idOpaque('dial', '${reponse.adresseSource}|${description.udn}'),
      nom: nom,
      description: [
        if (description.fabricant.isNotEmpty) description.fabricant,
        if (description.modele.isNotEmpty) description.modele,
        'DIAL',
      ].join(' · '),
      protocole: 'DIAL',
      fabricant: description.fabricant,
      modele: description.modele,
      capacites: const {'dial'},
      limite:
          'DIAL lance une application compatible. Envoi direct non garanti. '
          'Utilisez DLNA, AirPlay ou HDMI.',
    );
    return AppareilTelevisionLocal(
      television: television,
      hote: reponse.adresseSource,
      description: location,
      applicationDial: application,
    );
  }

  AppareilTelevisionLocal _fusionnerMemeHote(
    AppareilTelevisionLocal principal,
    AppareilTelevisionLocal autre,
  ) {
    final capacites = {
      ...principal.television.capacites,
      ...autre.television.capacites,
    };
    final protocole = principal.roku && autre.controleAvTransport != null
        ? '${principal.television.protocole} · DLNA'
        : principal.television.protocole;
    return AppareilTelevisionLocal(
      television: TelevisionDecouverte(
        id: principal.television.id,
        nom: principal.television.nom,
        description: principal.television.description,
        protocole: protocole,
        fabricant: principal.television.fabricant,
        modele: principal.television.modele,
        capacites: capacites,
        limite: autre.controleAvTransport != null && principal.roku
            ? 'DLNA direct détecté. Verset, chant, média et nom envoyables.'
            : principal.television.limite,
      ),
      hote: principal.hote,
      description: principal.description ?? autre.description,
      controleAvTransport:
          principal.controleAvTransport ?? autre.controleAvTransport,
      controleRendu: principal.controleRendu ?? autre.controleRendu,
      applicationDial: principal.applicationDial.isNotEmpty
          ? principal.applicationDial
          : autre.applicationDial,
      roku: principal.roku || autre.roku,
      mediaAssistant: principal.mediaAssistant || autre.mediaAssistant,
      playOnRokuAncien: principal.playOnRokuAncien || autre.playOnRokuAncien,
      lecteurDlnaRoku: principal.lecteurDlnaRoku || autre.lecteurDlnaRoku,
      versionRoku: principal.versionRoku.isNotEmpty
          ? principal.versionRoku
          : autre.versionRoku,
    );
  }

  @override
  Future<List<TelevisionDecouverte>> rechercher() async {
    final appareils = <AppareilTelevisionLocal>[];
    if (_appareilsTest != null) {
      appareils.addAll(_appareilsTest);
    } else {
      final reponses = await _chercherSsdp();
      final parHote = <String, List<ReponseSsdpTelevision>>{};
      for (final reponse in reponses) {
        parHote.putIfAbsent(reponse.adresseSource, () => []).add(reponse);
      }
      final taches = <Future<AppareilTelevisionLocal?>>[];
      for (final entree in parHote.entries.take(32)) {
        final hote = entree.key;
        final liste = entree.value;
        final estRoku = liste.any(
          (r) =>
              r.cible == 'roku:ecp' || Uri.tryParse(r.location)?.port == 8060,
        );
        if (estRoku) {
          taches.add(_resoudreRoku(hote, liste).catchError((_) => null));
        }
        final dlna = liste.where(
          (r) =>
              r.cible.contains('MediaRenderer') ||
              r.cible.contains('AVTransport'),
        );
        for (final reponse in dlna.take(3)) {
          taches.add(_resoudreDlna(reponse).catchError((_) => null));
        }
        final dial = liste.where((r) => r.cible.contains('dial'));
        if (!estRoku && dlna.isEmpty) {
          for (final reponse in dial.take(1)) {
            taches.add(_resoudreDial(reponse).catchError((_) => null));
          }
        }
      }
      final resolus = await Future.wait(taches);
      final parHoteResolu = <String, AppareilTelevisionLocal>{};
      for (final appareil in resolus.whereType<AppareilTelevisionLocal>()) {
        final existant = parHoteResolu[appareil.hote];
        if (existant == null) {
          parHoteResolu[appareil.hote] = appareil;
        } else if (appareil.roku && !existant.roku) {
          parHoteResolu[appareil.hote] = _fusionnerMemeHote(appareil, existant);
        } else {
          parHoteResolu[appareil.hote] = _fusionnerMemeHote(existant, appareil);
        }
      }
      appareils.addAll(parHoteResolu.values);
    }
    _appareils
      ..clear()
      ..addEntries(appareils.map((a) => MapEntry(a.television.id, a)));
    appareils.sort((a, b) {
      int rang(AppareilTelevisionLocal appareil) => appareil.roku
          ? 0
          : appareil.controleAvTransport != null
          ? 1
          : 2;
      final comparaison = rang(a).compareTo(rang(b));
      return comparaison != 0
          ? comparaison
          : a.television.nom.toLowerCase().compareTo(
              b.television.nom.toLowerCase(),
            );
    });
    return [for (final appareil in appareils) appareil.television];
  }

  Future<String> _adresseLocalePour(String hoteTelevision) async {
    if (hoteTelevision == '127.0.0.1') return hoteTelevision;
    final interfaces = await _interfaces();
    final adresses = [
      for (final interface in interfaces)
        for (final adresse in interface.addresses)
          if (estAdressePriveeTelevision(adresse.address)) adresse.address,
    ];
    if (adresses.isEmpty) {
      throw StateError('Aucune adresse Wi-Fi locale disponible.');
    }
    String prefixe(String adresse) => adresse.split('.').take(3).join('.');
    return adresses.firstWhere(
      (adresse) => prefixe(adresse) == prefixe(hoteTelevision),
      orElse: () => adresses.first,
    );
  }

  String get _uuidServeur {
    final graine = sha256
        .convert(utf8.encode('e-system-church-television-$_hotePublie'))
        .toString();
    return '${graine.substring(0, 8)}-${graine.substring(8, 12)}-'
        '4${graine.substring(13, 16)}-a${graine.substring(17, 20)}-'
        '${graine.substring(20, 32)}';
  }

  Uri get _basePubliee =>
      Uri(scheme: 'http', host: _hotePublie, port: _serveur!.port);

  Uri get _urlContenuPublie => _basePubliee.resolve('/contenu/$_jetonContenu');

  String _descriptionServeurDlna() =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<root xmlns="urn:schemas-upnp-org:device-1-0">'
      '<specVersion><major>1</major><minor>0</minor></specVersion>'
      '<URLBase>${echapperXmlTelevision(_basePubliee.toString())}</URLBase>'
      '<device><deviceType>urn:schemas-upnp-org:device:MediaServer:1</deviceType>'
      '<friendlyName>e-System Church</friendlyName>'
      '<manufacturer>e-System Church</manufacturer>'
      '<modelDescription>Projection église locale</modelDescription>'
      '<modelName>e-System Church</modelName>'
      '<modelNumber>1</modelNumber>'
      '<UDN>uuid:$_uuidServeur</UDN>'
      '<serviceList>'
      '<service><serviceType>urn:schemas-upnp-org:service:ContentDirectory:1</serviceType>'
      '<serviceId>urn:upnp-org:serviceId:ContentDirectory</serviceId>'
      '<SCPDURL>/cds/description.xml</SCPDURL>'
      '<controlURL>/cds/control</controlURL>'
      '<eventSubURL>/cds/event</eventSubURL></service>'
      '<service><serviceType>urn:schemas-upnp-org:service:ConnectionManager:1</serviceType>'
      '<serviceId>urn:upnp-org:serviceId:ConnectionManager</serviceId>'
      '<SCPDURL>/cm/description.xml</SCPDURL>'
      '<controlURL>/cm/control</controlURL>'
      '<eventSubURL>/cm/event</eventSubURL></service>'
      '</serviceList></device></root>';

  String _scpdVide(String actions) =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<scpd xmlns="urn:schemas-upnp-org:service-1-0">'
      '<specVersion><major>1</major><minor>0</minor></specVersion>'
      '<actionList>$actions</actionList>'
      '<serviceStateTable/></scpd>';

  String _resultatBrowse({bool racine = false}) {
    final contenu = _contenuPublie;
    final didl = racine || contenu == null
        ? '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
              'xmlns:dc="http://purl.org/dc/elements/1.1/" '
              'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
              '<container id="1" parentID="0" restricted="1" childCount="${contenu == null ? 0 : 1}">'
              '<dc:title>e-System Church</dc:title>'
              '<upnp:class>object.container.storageFolder</upnp:class>'
              '</container></DIDL-Lite>'
        : construireDidlTelevision(
            titre: contenu.titre,
            mime: contenu.mime,
            url: _urlContenuPublie,
            taille: contenu.octets.length,
          );
    final nombre = contenu == null ? 1 : 1;
    return construireSoapTelevision(
      'urn:schemas-upnp-org:service:ContentDirectory:1',
      'BrowseResponse',
      {
        'Result': didl,
        'NumberReturned': '$nombre',
        'TotalMatches': '$nombre',
        'UpdateID': '1',
      },
    );
  }

  Future<void> _repondreTexte(
    HttpRequest requete,
    String texte, {
    String type = 'text/xml; charset=utf-8',
    int statut = 200,
  }) async {
    final octets = utf8.encode(texte);
    requete.response.statusCode = statut;
    requete.response.headers.contentType = ContentType.parse(type);
    requete.response.headers.contentLength = octets.length;
    requete.response.headers.set('Cache-Control', 'no-store');
    if (requete.method != 'HEAD') requete.response.add(octets);
    await requete.response.close();
  }

  Future<void> _traiterRequeteLocale(HttpRequest requete) async {
    final adresseDistante = requete.connectionInfo?.remoteAddress.address ?? '';
    if (!estAdressePriveeTelevision(adresseDistante)) {
      requete.response.statusCode = HttpStatus.forbidden;
      await requete.response.close();
      return;
    }
    final chemin = requete.uri.path;
    try {
      if (chemin == '/description.xml') {
        await _repondreTexte(requete, _descriptionServeurDlna());
        return;
      }
      if (chemin == '/cds/description.xml') {
        await _repondreTexte(
          requete,
          _scpdVide(
            '<action><name>Browse</name></action>'
            '<action><name>Search</name></action>'
            '<action><name>GetSearchCapabilities</name></action>'
            '<action><name>GetSortCapabilities</name></action>'
            '<action><name>GetSystemUpdateID</name></action>',
          ),
        );
        return;
      }
      if (chemin == '/cm/description.xml') {
        await _repondreTexte(
          requete,
          _scpdVide(
            '<action><name>GetProtocolInfo</name></action>'
            '<action><name>GetCurrentConnectionIDs</name></action>'
            '<action><name>GetCurrentConnectionInfo</name></action>',
          ),
        );
        return;
      }
      if (chemin == '/cds/control' && requete.method == 'POST') {
        final corps = await utf8.decoder.bind(requete).join();
        if (corps.length > 128 * 1024) {
          await _repondreTexte(requete, 'Trop grand', statut: 413);
          return;
        }
        final action = requete.headers.value('soapaction') ?? corps;
        if (action.contains('GetSearchCapabilities')) {
          await _repondreTexte(
            requete,
            construireSoapTelevision(
              'urn:schemas-upnp-org:service:ContentDirectory:1',
              'GetSearchCapabilitiesResponse',
              {'SearchCaps': 'dc:title,upnp:class'},
            ),
          );
        } else if (action.contains('GetSortCapabilities')) {
          await _repondreTexte(
            requete,
            construireSoapTelevision(
              'urn:schemas-upnp-org:service:ContentDirectory:1',
              'GetSortCapabilitiesResponse',
              {'SortCaps': 'dc:title'},
            ),
          );
        } else if (action.contains('GetSystemUpdateID')) {
          await _repondreTexte(
            requete,
            construireSoapTelevision(
              'urn:schemas-upnp-org:service:ContentDirectory:1',
              'GetSystemUpdateIDResponse',
              {'Id': '1'},
            ),
          );
        } else {
          final objet = _baliseXml(corps, 'ObjectID');
          final autorisee =
              adresseDistante == _hoteTelevisionAutorisee &&
              _jetonContenuExpire != null &&
              _jetonContenuExpire!.isAfter(DateTime.now());
          await _repondreTexte(
            requete,
            _resultatBrowse(racine: objet == '0' || !autorisee),
          );
        }
        return;
      }
      if (chemin == '/cm/control' && requete.method == 'POST') {
        await requete.drain<void>();
        await _repondreTexte(
          requete,
          construireSoapTelevision(
            'urn:schemas-upnp-org:service:ConnectionManager:1',
            'GetProtocolInfoResponse',
            {
              'Source':
                  'http-get:*:image/png:*,http-get:*:image/jpeg:*,'
                  'http-get:*:video/mp4:*,http-get:*:audio/mpeg:*',
              'Sink': '',
            },
          ),
        );
        return;
      }
      if (chemin == '/contenu/$_jetonContenu' &&
          adresseDistante == _hoteTelevisionAutorisee &&
          _jetonContenuExpire != null &&
          _jetonContenuExpire!.isAfter(DateTime.now()) &&
          _contenuPublie != null &&
          (requete.method == 'GET' || requete.method == 'HEAD')) {
        final contenu = _contenuPublie!;
        final total = contenu.octets.length;
        var debut = 0;
        var fin = total - 1;
        final plage = requete.headers.value(HttpHeaders.rangeHeader);
        final trouve = plage == null
            ? null
            : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(plage);
        if (trouve != null) {
          final debutTexte = trouve.group(1) ?? '';
          final finTexte = trouve.group(2) ?? '';
          if (debutTexte.isEmpty && finTexte.isNotEmpty) {
            final suffixe = int.parse(finTexte);
            debut = max(0, total - suffixe);
            fin = total - 1;
          } else {
            if (debutTexte.isNotEmpty) debut = int.parse(debutTexte);
            if (finTexte.isNotEmpty) fin = int.parse(finTexte);
          }
          if (debut < 0 || debut >= total || fin < debut) {
            requete.response.statusCode =
                HttpStatus.requestedRangeNotSatisfiable;
            requete.response.headers.set(
              HttpHeaders.contentRangeHeader,
              'bytes */$total',
            );
            await requete.response.close();
            return;
          }
          fin = min(fin, total - 1);
          requete.response.statusCode = HttpStatus.partialContent;
          requete.response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $debut-$fin/$total',
          );
        }
        requete.response.headers.contentType = ContentType.parse(contenu.mime);
        requete.response.headers.contentLength = fin - debut + 1;
        requete.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        requete.response.headers.set('Cache-Control', 'no-store');
        requete.response.headers.set(
          'contentFeatures.dlna.org',
          'DLNA.ORG_OP=01;DLNA.ORG_CI=0;'
              'DLNA.ORG_FLAGS=01700000000000000000000000000000',
        );
        requete.response.headers.set('transferMode.dlna.org', 'Streaming');
        if (requete.method != 'HEAD') {
          requete.response.add(contenu.octets.sublist(debut, fin + 1));
        }
        await requete.response.close();
        return;
      }
      await _repondreTexte(requete, 'Introuvable', statut: 404);
    } catch (_) {
      try {
        requete.response.statusCode = HttpStatus.internalServerError;
        await requete.response.close();
      } catch (_) {}
    }
  }

  Future<void> _demarrerServeurLocal(String hoteTelevision) async {
    _hoteTelevisionAutorisee = hoteTelevision;
    _jetonContenuExpire = DateTime.now().add(const Duration(hours: 2));
    _hotePublie = await _adresseLocalePour(hoteTelevision);
    if (_serveur == null) {
      _serveur = await HttpServer.bind(InternetAddress(_hotePublie), 0);
      _serveur!.listen(_traiterRequeteLocale);
    }
    await _demarrerRepondeurSsdp();
  }

  Future<void> _demarrerRepondeurSsdp() async {
    if (_repondeurSsdp != null || _serveur == null) return;
    await _verrouMulticast(true);
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        1900,
        reuseAddress: true,
        reusePort: true,
      );
      _repondeurSsdp = socket;
      for (final interface in await _interfaces()) {
        try {
          socket.joinMulticast(InternetAddress('239.255.255.250'), interface);
        } catch (_) {}
      }
      socket.listen((evenement) {
        if (evenement != RawSocketEvent.read) return;
        final paquet = socket.receive();
        if (paquet == null ||
            !estAdressePriveeTelevision(paquet.address.address)) {
          return;
        }
        final texte = utf8.decode(paquet.data, allowMalformed: true);
        if (!texte.startsWith('M-SEARCH')) return;
        final cible =
            RegExp(
              r'^ST:\s*(.+)$',
              multiLine: true,
              caseSensitive: false,
            ).firstMatch(texte)?.group(1)?.trim() ??
            '';
        const cibles = {
          'ssdp:all',
          'upnp:rootdevice',
          'urn:schemas-upnp-org:device:MediaServer:1',
          'urn:schemas-upnp-org:service:ContentDirectory:1',
          'urn:schemas-upnp-org:service:ConnectionManager:1',
        };
        if (!cibles.contains(cible)) return;
        final reponse = utf8.encode(
          'HTTP/1.1 200 OK\r\n'
          'CACHE-CONTROL: max-age=1800\r\n'
          'DATE: ${HttpDate.format(DateTime.now().toUtc())}\r\n'
          'EXT:\r\n'
          'LOCATION: ${_basePubliee.resolve('/description.xml')}\r\n'
          'SERVER: e-System-Church/1 UPnP/1.0\r\n'
          'ST: $cible\r\n'
          'USN: uuid:$_uuidServeur::$cible\r\n\r\n',
        );
        try {
          socket.send(reponse, paquet.address, paquet.port);
        } catch (_) {}
      }, onError: (_) {});
      _annoncerServeurDlna();
    } catch (_) {
      // Roku peut encore découvrir par recherche active du téléphone.
      // Le contenu reste servi en HTTP local tokenisé.
    }
  }

  void _annoncerServeurDlna() {
    final socket = _repondeurSsdp;
    if (socket == null || _serveur == null) return;
    for (final cible in const [
      'upnp:rootdevice',
      'urn:schemas-upnp-org:device:MediaServer:1',
      'urn:schemas-upnp-org:service:ContentDirectory:1',
    ]) {
      final annonce = utf8.encode(
        'NOTIFY * HTTP/1.1\r\n'
        'HOST: 239.255.255.250:1900\r\n'
        'CACHE-CONTROL: max-age=1800\r\n'
        'LOCATION: ${_basePubliee.resolve('/description.xml')}\r\n'
        'NT: $cible\r\n'
        'NTS: ssdp:alive\r\n'
        'SERVER: e-System-Church/1 UPnP/1.0\r\n'
        'USN: uuid:$_uuidServeur::$cible\r\n\r\n',
      );
      try {
        socket.send(annonce, InternetAddress('239.255.255.250'), 1900);
      } catch (_) {}
    }
  }

  Future<Uri> _publierContenu(
    AppareilTelevisionLocal appareil,
    ContenuTelevision contenu,
  ) async {
    await _demarrerServeurLocal(appareil.hote);
    _contenuPublie = contenu;
    _jetonContenu = List.generate(
      32,
      (_) => _aleatoire.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _annoncerServeurDlna();
    return _urlContenuPublie;
  }

  Future<String> _soap(
    Uri controle,
    String service,
    String action,
    Map<String, String> arguments,
  ) async {
    final resultat = await _httpTexte(
      controle,
      methode: 'POST',
      corps: construireSoapTelevision(service, action, arguments),
      entetes: {
        HttpHeaders.contentTypeHeader: 'text/xml; charset="utf-8"',
        'SOAPACTION': '"$service#$action"',
      },
      delai: const Duration(seconds: 8),
    );
    if (resultat.statut < 200 ||
        resultat.statut >= 300 ||
        resultat.texte.contains(':Fault>') ||
        resultat.texte.contains('<Fault>')) {
      final detail = _baliseXml(resultat.texte, 'errorDescription');
      throw StateError(
        detail.isNotEmpty
            ? 'Télévision DLNA refuse. $detail'
            : 'Télévision DLNA refuse la commande. Repli HDMI disponible.',
      );
    }
    return resultat.texte;
  }

  Future<AppareilTelevisionLocal> _appareil(String televisionId) async {
    var appareil = _appareils[televisionId];
    if (appareil == null) {
      await rechercher();
      appareil = _appareils[televisionId];
    }
    if (appareil == null) {
      throw StateError(
        'Télévision introuvable. Relancez la recherche sur le même Wi-Fi.',
      );
    }
    return appareil;
  }

  Future<void> _fermerAppairageLg() async {
    await _abonnementAppairageLg?.cancel();
    _abonnementAppairageLg = null;
    await _socketAppairageLg?.close();
    _socketAppairageLg = null;
    _cleAppairageLg = null;
    _televisionAppairageLg = '';
  }

  Future<WebSocket> _ouvrirAppairageLg(String hote) async {
    if (!estAdressePriveeTelevision(hote)) {
      throw StateError('Adresse télévision locale invalide.');
    }
    Object? derniereErreur;
    for (final uri in [
      Uri(scheme: 'wss', host: hote, port: 3001),
      Uri(scheme: 'ws', host: hote, port: 3000),
    ]) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5)
        ..badCertificateCallback = (certificat, host, port) =>
            host == hote && port == 3001;
      try {
        return await WebSocket.connect(
          uri.toString(),
          customClient: client,
        ).timeout(const Duration(seconds: 6));
      } catch (e) {
        derniereErreur = e;
        client.close(force: true);
      }
    }
    throw StateError(
      'Demande LG refusée. Activez LG Connect Apps sur la télévision. '
              'Repli HDMI disponible. ${derniereErreur ?? ''}'
          .trim(),
    );
  }

  @override
  Future<DemandeAppairageTelevision> demanderAppairage(
    String televisionId,
  ) async {
    final appareil = await _appareil(televisionId);
    if (!estTelevisionLgTelevision(appareil.television)) {
      return DemandeAppairageTelevision(
        message: appareil.television.fabricant.toLowerCase().contains('samsung')
            ? 'Autorisez la demande sur la télévision si elle apparaît.'
            : 'Demande envoyée à la télévision.',
        etat: await connecter(televisionId),
      );
    }
    await _fermerAppairageLg();
    final socket = await _ouvrirAppairageLg(appareil.hote);
    final cle = Completer<String>();
    _socketAppairageLg = socket;
    _cleAppairageLg = cle;
    _televisionAppairageLg = televisionId;
    _abonnementAppairageLg = socket.listen(
      (message) {
        try {
          final json = jsonDecode('$message') as Map<String, dynamic>;
          final payload = json['payload'];
          if (json['type'] == 'registered' && payload is Map) {
            final valeur = '${payload['client-key'] ?? ''}';
            if (valeur.isNotEmpty && !cle.isCompleted) cle.complete(valeur);
          } else if (json['type'] == 'error' && !cle.isCompleted) {
            cle.completeError(
              StateError(
                'Code télévision refusé. Touchez la télévision, réessayez.',
              ),
            );
          }
        } catch (_) {}
      },
      onError: (Object e) {
        if (!cle.isCompleted) {
          cle.completeError(
            StateError('Connexion LG interrompue. Vérifiez le Wi-Fi.'),
          );
        }
      },
      onDone: () {
        if (!cle.isCompleted) {
          cle.completeError(
            StateError('Télévision LG a fermé la demande. Réessayez.'),
          );
        }
      },
    );
    socket.add(jsonEncode(demandeAppairageLgTelevision()));
    try {
      await cle.future.timeout(const Duration(milliseconds: 900));
      await _fermerAppairageLg();
      return DemandeAppairageTelevision(
        message: 'Télévision LG déjà autorisée.',
        etat: await connecter(televisionId),
      );
    } on TimeoutException {
      return const DemandeAppairageTelevision(
        codeRequis: true,
        longueurCode: 8,
        message: 'Entrez le code affiché sur la télévision.',
      );
    }
  }

  @override
  Future<EtatTelevisionIntelligente> confirmerCodeTelevision(
    String televisionId,
    String code,
  ) async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(code)) {
      throw StateError('Code télévision incomplet.');
    }
    final socket = _socketAppairageLg;
    final cle = _cleAppairageLg;
    if (socket == null ||
        cle == null ||
        _televisionAppairageLg != televisionId) {
      throw StateError(
        'Demande expirée. Touchez la télévision pour recevoir un code.',
      );
    }
    socket.add(jsonEncode(confirmationCodeLgTelevision(code)));
    try {
      await cle.future.timeout(const Duration(seconds: 35));
    } on TimeoutException {
      await _fermerAppairageLg();
      throw StateError('Code télévision sans réponse. Réessayez.');
    } catch (_) {
      await _fermerAppairageLg();
      rethrow;
    }
    await _fermerAppairageLg();
    return connecter(televisionId);
  }

  @override
  Future<EtatTelevisionIntelligente> connecter(String televisionId) async {
    var appareil = _appareils[televisionId];
    if (appareil == null) {
      await rechercher();
      appareil = _appareils[televisionId];
    }
    if (appareil == null) {
      throw StateError(
        'Télévision introuvable. Relancez la recherche sur le même Wi-Fi.',
      );
    }
    if (appareil.roku) {
      final base = Uri(scheme: 'http', host: appareil.hote, port: 8060);
      final resultat = await _httpTexte(base.resolve('/query/device-info'));
      if (resultat.statut < 200 || resultat.statut >= 300) {
        throw StateError('Roku refuse la connexion. Vérifiez le Wi-Fi.');
      }
    } else if (appareil.controleAvTransport != null) {
      await _soap(
        appareil.controleAvTransport!,
        'urn:schemas-upnp-org:service:AVTransport:1',
        'GetTransportInfo',
        {'InstanceID': '0'},
      );
      if (appareil.controleRendu != null) {
        try {
          final texte = await _soap(
            appareil.controleRendu!,
            'urn:schemas-upnp-org:service:RenderingControl:1',
            'GetVolume',
            {'InstanceID': '0', 'Channel': 'Master'},
          );
          _volume = int.tryParse(_baliseXml(texte, 'CurrentVolume'));
        } catch (_) {
          _volume = null;
        }
      }
    } else if (appareil.description != null) {
      final resultat = await _httpTexte(appareil.description!);
      if (resultat.statut < 200 || resultat.statut >= 300) {
        throw StateError('Télévision DIAL injoignable. Repli HDMI disponible.');
      }
    }
    _connecte = appareil;
    _lecture = false;
    await _demarrerServeurLocal(appareil.hote);
    return etat();
  }

  Future<void> _envoyerDlna(
    AppareilTelevisionLocal appareil,
    ContenuTelevision contenu,
    Uri url,
  ) async {
    final controle = appareil.controleAvTransport;
    if (controle == null) {
      throw StateError('DLNA direct absent sur cette télévision.');
    }
    const service = 'urn:schemas-upnp-org:service:AVTransport:1';
    final didl = construireDidlTelevision(
      titre: contenu.titre,
      mime: contenu.mime,
      url: url,
      taille: contenu.octets.length,
    );
    Future<void> poserEtLire() async {
      await _soap(controle, service, 'SetAVTransportURI', {
        'InstanceID': '0',
        'CurrentURI': url.toString(),
        'CurrentURIMetaData': didl,
      });
      await _soap(controle, service, 'Play', {'InstanceID': '0', 'Speed': '1'});
    }

    try {
      await poserEtLire();
    } catch (_) {
      await _soap(controle, service, 'Stop', {'InstanceID': '0'});
      await poserEtLire();
    }
  }

  Future<void> _envoyerRoku(
    AppareilTelevisionLocal appareil,
    ContenuTelevision contenu,
    Uri url,
  ) async {
    final image = contenu.mime.startsWith('image/');
    if (appareil.controleAvTransport != null) {
      await _envoyerDlna(appareil, contenu, url);
      return;
    }
    final base = Uri(scheme: 'http', host: appareil.hote, port: 8060);
    final parametres = parametresRokuTelevision(contenu: contenu, url: url);
    Uri? destination;
    if (appareil.mediaAssistant && !image) {
      destination = base
          .resolve('/launch/782875')
          .replace(queryParameters: parametres);
    } else if (appareil.playOnRokuAncien) {
      destination = base
          .resolve('/input/15985')
          .replace(queryParameters: parametres);
    }
    if (destination == null) {
      if (appareil.lecteurDlnaRoku) {
        throw StateError(
          'Contenu prêt. Ouvrez Roku Media Player, serveur e-System Church, '
          'puis touchez le contenu. AirPlay ou HDMI sinon.',
        );
      }
      throw StateError(
        image
            ? 'Image Roku directe indisponible. Installez Roku Media Player '
                  'ou Media Assistant, ou utilisez AirPlay ou HDMI.'
            : 'Envoi Roku direct indisponible. Installez Media Assistant '
                  'sur la télévision, ou utilisez AirPlay ou HDMI.',
      );
    }
    final resultat = await _httpTexte(
      destination,
      methode: 'POST',
      corps: '',
      entetes: {
        HttpHeaders.contentTypeHeader: 'application/x-www-form-urlencoded',
      },
      delai: const Duration(seconds: 8),
    );
    if (resultat.statut == 403) {
      throw StateError(
        'Roku refuse. Activez Control by mobile apps, Network access, '
        'puis réessayez.',
      );
    }
    if (resultat.statut < 200 || resultat.statut >= 300) {
      throw StateError(
        'Roku refuse l’envoi. Vérifiez Media Assistant et Control by mobile apps.',
      );
    }
  }

  @override
  Future<void> envoyer(ContenuTelevision contenu) async {
    final appareil = _connecte;
    if (appareil == null) {
      throw StateError('Télévision non connectée. Relancez la recherche.');
    }
    if (contenu.octets.isEmpty) {
      throw StateError('Contenu télévision vide.');
    }
    final url = await _publierContenu(appareil, contenu);
    if (appareil.roku) {
      await _envoyerRoku(appareil, contenu, url);
    } else if (appareil.controleAvTransport != null) {
      await _envoyerDlna(appareil, contenu, url);
    } else {
      throw StateError(
        'DIAL détecté, application compatible absente. '
        'Utilisez DLNA, AirPlay ou la régie HDMI.',
      );
    }
    _lecture =
        contenu.mime.startsWith('video/') || contenu.mime.startsWith('audio/');
  }

  @override
  Future<void> pauseLecture(bool pause) async {
    final appareil = _connecte;
    if (appareil == null) throw StateError('Télévision non connectée.');
    if (appareil.controleAvTransport != null && !appareil.roku) {
      await _soap(
        appareil.controleAvTransport!,
        'urn:schemas-upnp-org:service:AVTransport:1',
        pause ? 'Pause' : 'Play',
        {'InstanceID': '0', if (!pause) 'Speed': '1'},
      );
    } else if (appareil.roku &&
        (appareil.mediaAssistant || appareil.playOnRokuAncien)) {
      final base = Uri(scheme: 'http', host: appareil.hote, port: 8060);
      final resultat = await _httpTexte(
        base.resolve('/keypress/Play'),
        methode: 'POST',
        corps: '',
      );
      if (resultat.statut < 200 || resultat.statut >= 300) {
        throw StateError(
          'Roku refuse pause ou lecture. Vérifiez Control by mobile apps.',
        );
      }
    } else if (appareil.controleAvTransport != null) {
      await _soap(
        appareil.controleAvTransport!,
        'urn:schemas-upnp-org:service:AVTransport:1',
        pause ? 'Pause' : 'Play',
        {'InstanceID': '0', if (!pause) 'Speed': '1'},
      );
    } else {
      throw StateError(
        'Pause indisponible sur cette télévision. Télécommande ou HDMI.',
      );
    }
    _lecture = !pause;
  }

  @override
  Future<void> volume(int valeur) async {
    final appareil = _connecte;
    if (appareil == null) throw StateError('Télévision non connectée.');
    final cible = valeur.clamp(0, 100);
    if (appareil.controleRendu == null) {
      throw StateError(
        appareil.roku
            ? 'Volume Roku par télécommande. Contrôle absolu non annoncé.'
            : 'Volume non annoncé par cette télévision.',
      );
    }
    await _soap(
      appareil.controleRendu!,
      'urn:schemas-upnp-org:service:RenderingControl:1',
      'SetVolume',
      {'InstanceID': '0', 'Channel': 'Master', 'DesiredVolume': '$cible'},
    );
    _volume = cible;
  }

  Future<void> _fermerLocal() async {
    await _fermerAppairageLg();
    _connecte = null;
    _lecture = false;
    _contenuPublie = null;
    _jetonContenu = '';
    _jetonContenuExpire = null;
    _hoteTelevisionAutorisee = '';
    _repondeurSsdp?.close();
    _repondeurSsdp = null;
    await _verrouMulticast(false);
    await _serveur?.close(force: true);
    _serveur = null;
  }

  @override
  Future<void> deconnecter() => _fermerLocal();

  @override
  Future<void> revoquer() => _fermerLocal();

  @override
  Future<void> ouvrirAirPlay() async {
    throw StateError('AirPlay passe par le sélecteur système iPhone ou iPad.');
  }
}
