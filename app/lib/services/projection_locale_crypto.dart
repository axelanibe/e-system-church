import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Protocole local projection, QR éphémère puis session chiffrée.
/// HTTP transporte seulement des cadres ChaCha20-Poly1305.
/// Métadonnées, nom, rôle et média restent dans le chiffrement.
class AppairageLocalQr {
  const AppairageLocalQr({
    required this.endpoint,
    required this.sessionId,
    required this.secret,
    required this.expireLe,
  });

  final String endpoint;
  final String sessionId;

  /// Secret QR, cinq minutes, un seul appairage accepté.
  final String secret;
  final DateTime expireLe;

  bool get expire => !DateTime.now().isBefore(expireLe);

  Map<String, dynamic> toJson() => {
    'v': 2,
    'local': endpoint,
    'session_locale': sessionId,
    'secret_local': secret,
    'expire_local': expireLe.toUtc().toIso8601String(),
  };

  factory AppairageLocalQr.fromJson(Map<String, dynamic> json) =>
      AppairageLocalQr(
        endpoint: '${json['local'] ?? ''}',
        sessionId: '${json['session_locale'] ?? ''}',
        secret: '${json['secret_local'] ?? ''}',
        expireLe:
            DateTime.tryParse('${json['expire_local'] ?? ''}') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class SessionLocaleChiffree {
  const SessionLocaleChiffree({
    required this.endpoint,
    required this.sessionId,
    required this.cle,
    required this.expireLe,
  });

  final String endpoint;
  final String sessionId;
  final List<int> cle;
  final DateTime expireLe;

  bool get expire => !DateTime.now().isBefore(expireLe);
}

class CadreLocalChiffre {
  const CadreLocalChiffre({
    required this.type,
    required this.index,
    required this.nonce,
    required this.chiffre,
    required this.mac,
  });

  /// 0 manifeste, 1 morceau média, 2 fin avec empreinte.
  final int type;
  final int index;
  final List<int> nonce;
  final List<int> chiffre;
  final List<int> mac;

  Uint8List encoder() {
    final sortie = BytesBuilder(copy: false);
    sortie.add([0x45, 0x53, 0x50, 0x32, type]);
    sortie.add(_uint32(index));
    sortie.addByte(nonce.length);
    sortie.add(nonce);
    sortie.addByte(mac.length);
    sortie.add(mac);
    sortie.add(_uint32(chiffre.length));
    sortie.add(chiffre);
    return sortie.takeBytes();
  }
}

List<int> _uint32(int valeur) => [
  (valeur >> 24) & 0xff,
  (valeur >> 16) & 0xff,
  (valeur >> 8) & 0xff,
  valeur & 0xff,
];

int _lireUint32(List<int> octets, int debut) =>
    (octets[debut] << 24) |
    (octets[debut + 1] << 16) |
    (octets[debut + 2] << 8) |
    octets[debut + 3];

String secretAleatoireLocal([int octets = 32]) {
  final hasard = Random.secure();
  return base64UrlEncode(
    List<int>.generate(octets, (_) => hasard.nextInt(256)),
  ).replaceAll('=', '');
}

String identifiantAleatoireLocal() {
  final hasard = Random.secure();
  final octets = List<int>.generate(16, (_) => hasard.nextInt(256));
  octets[6] = (octets[6] & 0x0f) | 0x40;
  octets[8] = (octets[8] & 0x3f) | 0x80;
  String hex(int debut, int fin) =>
      octets
          .sublist(debut, fin)
          .map((o) => o.toRadixString(16).padLeft(2, '0'))
          .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

List<int> _decoderBase64Url(String valeur) {
  var propre = valeur.trim().replaceAll('-', '+').replaceAll('_', '/');
  while (propre.length % 4 != 0) {
    propre += '=';
  }
  return base64Decode(propre);
}

bool egaliteConstante(List<int> a, List<int> b) {
  var ecart = a.length ^ b.length;
  final longueur = max(a.length, b.length);
  for (var i = 0; i < longueur; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    ecart |= x ^ y;
  }
  return ecart == 0;
}

Future<String> preuveAppairageLocal({
  required String secret,
  required String sessionId,
  required String clePubliqueClient,
  required String clePubliqueServeur,
  required String role,
}) async {
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode(
      'esystem-projection-v2|$role|$sessionId|'
      '$clePubliqueClient|$clePubliqueServeur',
    ),
    secretKey: SecretKey(_decoderBase64Url(secret)),
  );
  return base64UrlEncode(mac.bytes).replaceAll('=', '');
}

Future<bool> verifierPreuveAppairageLocal({
  required String preuve,
  required String secret,
  required String sessionId,
  required String clePubliqueClient,
  required String clePubliqueServeur,
  required String role,
}) async {
  try {
    final attendue = await preuveAppairageLocal(
      secret: secret,
      sessionId: sessionId,
      clePubliqueClient: clePubliqueClient,
      clePubliqueServeur: clePubliqueServeur,
      role: role,
    );
    return egaliteConstante(
      _decoderBase64Url(preuve),
      _decoderBase64Url(attendue),
    );
  } catch (_) {
    return false;
  }
}

class PaireLocaleEphemere {
  PaireLocaleEphemere._(this._paire, this.clePublique);

  final SimpleKeyPair _paire;
  final String clePublique;

  static Future<PaireLocaleEphemere> creer() async {
    final paire = await X25519().newKeyPair();
    final publique = await paire.extractPublicKey();
    return PaireLocaleEphemere._(
      paire,
      base64UrlEncode(publique.bytes).replaceAll('=', ''),
    );
  }

  Future<List<int>> deriverCleSession({
    required String clePubliqueDistante,
    required String sessionId,
    required String secretQr,
  }) async {
    final partage = await X25519().sharedSecretKey(
      keyPair: _paire,
      remotePublicKey: SimplePublicKey(
        _decoderBase64Url(clePubliqueDistante),
        type: KeyPairType.x25519,
      ),
    );
    final derivee = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: partage,
      nonce: _decoderBase64Url(secretQr),
      info: utf8.encode('esystem-projection-session-v2|$sessionId'),
    );
    return derivee.extractBytes();
  }
}

List<int> _aadCadre({
  required String sessionId,
  required String requeteId,
  required int type,
  required int index,
}) => utf8.encode('esystem-projection-v2|$sessionId|$requeteId|$type|$index');

Future<CadreLocalChiffre> chiffrerCadreLocal({
  required List<int> cle,
  required String sessionId,
  required String requeteId,
  required int type,
  required int index,
  required List<int> clair,
}) async {
  final hasard = Random.secure();
  final nonce = List<int>.generate(12, (_) => hasard.nextInt(256));
  final boite = await Chacha20.poly1305Aead().encrypt(
    clair,
    secretKey: SecretKey(cle),
    nonce: nonce,
    aad: _aadCadre(
      sessionId: sessionId,
      requeteId: requeteId,
      type: type,
      index: index,
    ),
  );
  return CadreLocalChiffre(
    type: type,
    index: index,
    nonce: boite.nonce,
    chiffre: boite.cipherText,
    mac: boite.mac.bytes,
  );
}

Future<List<int>> dechiffrerCadreLocal({
  required List<int> cle,
  required String sessionId,
  required String requeteId,
  required CadreLocalChiffre cadre,
}) {
  return Chacha20.poly1305Aead().decrypt(
    SecretBox(cadre.chiffre, nonce: cadre.nonce, mac: Mac(cadre.mac)),
    secretKey: SecretKey(cle),
    aad: _aadCadre(
      sessionId: sessionId,
      requeteId: requeteId,
      type: cadre.type,
      index: cadre.index,
    ),
  );
}

/// Décodeur flux, borné, aucun cadre géant accepté.
/// Tampon par morceaux, concaténation seulement cadre complet.
/// Évite copies quadratiques sur gros média.
class DecodeurCadresLocaux {
  DecodeurCadresLocaux({this.tailleMaxCadre = 2 * 1024 * 1024});

  final int tailleMaxCadre;
  final List<Uint8List> _morceaux = [];
  int _debutPremier = 0;
  int _longueur = 0;
  int? _longueurCadre;

  int _octet(int index) {
    var reste = index;
    for (var i = 0; i < _morceaux.length; i++) {
      final debut = i == 0 ? _debutPremier : 0;
      final taille = _morceaux[i].length - debut;
      if (reste < taille) return _morceaux[i][debut + reste];
      reste -= taille;
    }
    throw RangeError.index(index, this, 'index');
  }

  int _uint32(int debut) =>
      (_octet(debut) << 24) |
      (_octet(debut + 1) << 16) |
      (_octet(debut + 2) << 8) |
      _octet(debut + 3);

  int? _mesurerCadre() {
    if (_longueur < 11) return null;
    if (_octet(0) != 0x45 ||
        _octet(1) != 0x53 ||
        _octet(2) != 0x50 ||
        _octet(3) != 0x32) {
      throw const FormatException('Cadre local illisible.');
    }
    final tailleNonce = _octet(9);
    if (tailleNonce < 8 || tailleNonce > 32) {
      throw const FormatException('Nonce local invalide.');
    }
    final debutMacTaille = 10 + tailleNonce;
    if (_longueur <= debutMacTaille) return null;
    final tailleMac = _octet(debutMacTaille);
    if (tailleMac < 8 || tailleMac > 32) {
      throw const FormatException('Mac local invalide.');
    }
    final debutLongueur = debutMacTaille + 1 + tailleMac;
    if (_longueur < debutLongueur + 4) return null;
    final tailleChiffre = _uint32(debutLongueur);
    if (tailleChiffre > tailleMaxCadre) {
      throw const FormatException('Cadre local trop grand.');
    }
    return debutLongueur + 4 + tailleChiffre;
  }

  Uint8List _extraire(int longueur) {
    final sortie = Uint8List(longueur);
    var ecrit = 0;
    while (ecrit < longueur) {
      final premier = _morceaux.first;
      final disponible = premier.length - _debutPremier;
      final prendre = min(disponible, longueur - ecrit);
      sortie.setRange(ecrit, ecrit + prendre, premier, _debutPremier);
      ecrit += prendre;
      _debutPremier += prendre;
      _longueur -= prendre;
      if (_debutPremier == premier.length) {
        _morceaux.removeAt(0);
        _debutPremier = 0;
      }
    }
    return sortie;
  }

  List<CadreLocalChiffre> ajouter(List<int> morceau) {
    if (morceau.isNotEmpty) {
      _morceaux.add(
        morceau is Uint8List ? morceau : Uint8List.fromList(morceau),
      );
      _longueur += morceau.length;
    }
    if (_longueur > tailleMaxCadre + 64) {
      throw const FormatException('Cadre local trop grand.');
    }
    final cadres = <CadreLocalChiffre>[];
    while (true) {
      _longueurCadre ??= _mesurerCadre();
      final longueur = _longueurCadre;
      if (longueur == null || _longueur < longueur) break;
      final octets = _extraire(longueur);
      _longueurCadre = null;
      final tailleNonce = octets[9];
      final debutMacTaille = 10 + tailleNonce;
      final tailleMac = octets[debutMacTaille];
      final debutLongueur = debutMacTaille + 1 + tailleMac;
      final debutChiffre = debutLongueur + 4;
      cadres.add(
        CadreLocalChiffre(
          type: octets[4],
          index: _lireUint32(octets, 5),
          nonce: octets.sublist(10, 10 + tailleNonce),
          mac: octets.sublist(debutMacTaille + 1, debutLongueur),
          chiffre: octets.sublist(debutChiffre),
        ),
      );
    }
    return cadres;
  }

  bool get incomplet => _longueur > 0;
}

Future<String> empreinteSha256(List<int> octets) async {
  final hash = await Sha256().hash(octets);
  return hash.bytes.map((o) => o.toRadixString(16).padLeft(2, '0')).join();
}

Future<String> preuveRepriseLocale({
  required List<int> cle,
  required String sessionId,
  required String requeteId,
}) async {
  final mac = await Hmac.sha256().calculateMac(
    utf8.encode('esystem-projection-reprise-v2|$sessionId|$requeteId'),
    secretKey: SecretKey(cle),
  );
  return base64UrlEncode(mac.bytes).replaceAll('=', '');
}

Future<bool> verifierPreuveRepriseLocale({
  required String preuve,
  required List<int> cle,
  required String sessionId,
  required String requeteId,
}) async {
  try {
    final attendue = await preuveRepriseLocale(
      cle: cle,
      sessionId: sessionId,
      requeteId: requeteId,
    );
    return egaliteConstante(
      _decoderBase64Url(preuve),
      _decoderBase64Url(attendue),
    );
  } catch (_) {
    return false;
  }
}
