import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

/// Version du logiciel ordinateur, installateur final unique.
const versionBureau = '0.8.0';

/// Manifeste public de mise à jour. La signature couvre [chargeUtile].
class ManifesteMiseAJour {
  const ManifesteMiseAJour({
    required this.version,
    required this.url,
    required this.sha256,
    required this.signature,
    required this.notes,
    this.chargeCanonique,
  });

  factory ManifesteMiseAJour.depuisJson(Map<String, dynamic> j) {
    final artefacts = j['artefacts'];
    if (artefacts is! Map) throw const FormatException('Artefacts absents.');
    final cle =
        Platform.isWindows
            ? 'windows'
            : Platform.isMacOS
            ? 'macos'
            : 'linux';
    final artefact = artefacts[cle];
    if (artefact is! Map) throw const FormatException('Artefact absent.');
    return ManifesteMiseAJour(
      version: '${j['version'] ?? ''}',
      url: '${artefact['url'] ?? ''}',
      sha256: '${artefact['sha256'] ?? ''}'.toLowerCase(),
      signature: '${j['signature'] ?? ''}',
      notes: '${j['notes'] ?? ''}',
      chargeCanonique: _chargeCanonique(j, artefacts),
    );
  }

  final String version;
  final String url;
  final String sha256;
  final String signature;
  final String notes;
  final String? chargeCanonique;

  static String _chargeCanonique(
    Map<String, dynamic> j,
    Map<dynamic, dynamic> artefacts,
  ) {
    final lignes = <String>['${j['version'] ?? ''}'];
    for (final cle in ['windows', 'macos', 'linux']) {
      final a = artefacts[cle];
      if (a is Map) lignes.add('$cle\n${a['url']}\n${a['sha256']}');
    }
    lignes.add('${j['notes'] ?? ''}');
    return lignes.join('\n');
  }

  String get chargeUtile =>
      chargeCanonique ?? '$version\n$url\n$sha256\n$notes';
  bool get plusRecente => comparerVersions(version, versionBureau) > 0;
}

int comparerVersions(String a, String b) {
  List<int> parties(String v) =>
      v
          .split('+')
          .first
          .split('-')
          .first
          .split('.')
          .map((e) => int.tryParse(e) ?? 0)
          .toList();
  final x = parties(a);
  final y = parties(b);
  for (var i = 0; i < 3; i++) {
    final xv = i < x.length ? x[i] : 0;
    final yv = i < y.length ? y[i] : 0;
    if (xv != yv) return xv.compareTo(yv);
  }
  return 0;
}

/// Vérification stricte avant tout téléchargement ou lancement.
class VerificateurMiseAJour {
  VerificateurMiseAJour({required this.clePubliqueBase64});

  final String clePubliqueBase64;

  Future<bool> signatureValide(ManifesteMiseAJour manifeste) async {
    if (clePubliqueBase64.isEmpty || manifeste.signature.isEmpty) return false;
    try {
      final cle = SimplePublicKey(
        base64Decode(clePubliqueBase64),
        type: KeyPairType.ed25519,
      );
      return await Ed25519().verify(
        utf8.encode(manifeste.chargeUtile),
        signature: Signature(base64Decode(manifeste.signature), publicKey: cle),
      );
    } catch (_) {
      return false;
    }
  }

  bool empreinteValide(List<int> octets, String attendue) =>
      sha256.convert(octets).toString() == attendue.toLowerCase();
}

/// État de retour arrière. Les données utilisateur restent hors du paquet.
class EtatMiseAJour {
  const EtatMiseAJour({
    required this.versionPrecedente,
    required this.installee,
  });
  final String versionPrecedente;
  final bool installee;
  bool get retourPossible =>
      installee && comparerVersions(versionPrecedente, versionBureau) < 0;
}

class ServiceMiseAJour {
  ServiceMiseAJour({http.Client? client, VerificateurMiseAJour? verificateur})
    : _client = client ?? http.Client(),
      _verificateur =
          verificateur ??
          VerificateurMiseAJour(
            clePubliqueBase64: const String.fromEnvironment(
              'ESC_UPDATE_PUBLIC_KEY',
            ),
          );

  final http.Client _client;
  final VerificateurMiseAJour _verificateur;

  static const urlManifeste = String.fromEnvironment(
    'ESC_UPDATE_MANIFEST_URL',
    defaultValue:
        'https://github.com/axelanibe/e-system-church/releases/latest/download/update-manifest.json',
  );

  Future<ManifesteMiseAJour?> verifier() async {
    final reponse = await _client.get(Uri.parse(urlManifeste));
    if (reponse.statusCode != 200) {
      throw const HttpException('Manifeste de mise à jour indisponible.');
    }
    final manifeste = ManifesteMiseAJour.depuisJson(
      jsonDecode(reponse.body) as Map<String, dynamic>,
    );
    if (!await _verificateur.signatureValide(manifeste)) {
      throw const FormatException('Signature de mise à jour refusée.');
    }
    return manifeste.plusRecente ? manifeste : null;
  }

  /// Télécharge seulement après signature du manifeste.
  /// L'installation reste un geste visible de l'utilisateur.
  Future<File> telecharger(ManifesteMiseAJour manifeste) async {
    if (!await _verificateur.signatureValide(manifeste)) {
      throw const FormatException('Signature de mise à jour refusée.');
    }
    final reponse = await _client.get(Uri.parse(manifeste.url));
    if (reponse.statusCode != 200) {
      throw const HttpException('Installateur indisponible.');
    }
    if (!_verificateur.empreinteValide(reponse.bodyBytes, manifeste.sha256)) {
      throw const FormatException('Empreinte installateur refusée.');
    }
    final nom = Uri.parse(manifeste.url).pathSegments.last;
    final fichier = File('${Directory.systemTemp.path}/$nom');
    await fichier.writeAsBytes(reponse.bodyBytes, flush: true);
    return fichier;
  }
}
