import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'projection_locale_crypto.dart';

class DemandeProjectionEnAttente {
  const DemandeProjectionEnAttente({
    required this.id,
    required this.manifeste,
    required this.octets,
    required this.localLivre,
    required this.tentatives,
    required this.prochainEssai,
  });
  final String id;
  final Map<String, dynamic> manifeste;
  final Uint8List octets;
  final bool localLivre;
  final int tentatives;
  final DateTime prochainEssai;
}

/// File hors ligne durable, média chiffré au repos.
/// Clé appareil au coffre système, reprise après fermeture.
class FileAttenteProjection {
  FileAttenteProjection({this.dossierBase});
  final Directory? dossierBase;
  static const _stockage = FlutterSecureStorage();
  static const _cleNom = 'projection_file_attente_cle';

  Future<Directory> _dossier() async {
    final base = dossierBase ?? await getApplicationDocumentsDirectory();
    final dossier = Directory('${base.path}/projection-file-attente');
    await dossier.create(recursive: true);
    return dossier;
  }

  Future<List<int>> _cle() async {
    var brut = await _stockage.read(key: _cleNom);
    if (brut == null || brut.isEmpty) {
      brut = secretAleatoireLocal();
      await _stockage.write(key: _cleNom, value: brut);
    }
    var propre = brut.replaceAll('-', '+').replaceAll('_', '/');
    while (propre.length % 4 != 0) {
      propre += '=';
    }
    return base64Decode(propre);
  }

  String _nomSur(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<List<Map<String, dynamic>>> _index(Directory dossier) async {
    final fichier = File('${dossier.path}/index.json');
    if (!await fichier.exists()) return [];
    try {
      final liste = jsonDecode(await fichier.readAsString()) as List;
      return [for (final e in liste) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return [];
    }
  }

  Future<void> _ecrireIndex(
    Directory dossier,
    List<Map<String, dynamic>> index,
  ) async {
    final temporaire = File('${dossier.path}/index.tmp');
    await temporaire.writeAsString(jsonEncode(index), flush: true);
    await temporaire.rename('${dossier.path}/index.json');
  }

  Future<List<DemandeProjectionEnAttente>> lire() async {
    final dossier = await _dossier();
    final cle = await _cle();
    final resultat = <DemandeProjectionEnAttente>[];
    for (final entree in await _index(dossier)) {
      final id = '${entree['id'] ?? ''}';
      final fichier = File('${dossier.path}/${_nomSur(id)}.bin');
      if (id.isEmpty || !await fichier.exists()) continue;
      try {
        final decodeur = DecodeurCadresLocaux();
        final clair = BytesBuilder(copy: false);
        await for (final morceau in fichier.openRead()) {
          for (final cadre in decodeur.ajouter(morceau)) {
            clair.add(
              await dechiffrerCadreLocal(
                cle: cle,
                sessionId: 'file-attente',
                requeteId: id,
                cadre: cadre,
              ),
            );
          }
        }
        if (decodeur.incomplet) continue;
        resultat.add(
          DemandeProjectionEnAttente(
            id: id,
            manifeste: Map<String, dynamic>.from(
              entree['manifeste'] as Map? ?? const {},
            ),
            octets: clair.takeBytes(),
            localLivre: entree['local_livre'] == true,
            tentatives: (entree['tentatives'] as num?)?.toInt() ?? 0,
            prochainEssai:
                DateTime.tryParse('${entree['prochain_essai'] ?? ''}') ??
                DateTime.fromMillisecondsSinceEpoch(0),
          ),
        );
      } catch (_) {
        // Entrée illisible gardée index, jamais suppression silencieuse.
      }
    }
    return resultat;
  }

  Future<void> ajouter({
    required String id,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    required bool localLivre,
  }) async {
    final dossier = await _dossier();
    final cle = await _cle();
    final fichier = File('${dossier.path}/${_nomSur(id)}.bin');
    final sortie = fichier.openWrite();
    var indexCadre = 0;
    var debut = 0;
    const taille = 1024 * 1024;
    while (debut < octets.length || (octets.isEmpty && indexCadre == 0)) {
      final fin = min(debut + taille, octets.length);
      final cadre = await chiffrerCadreLocal(
        cle: cle,
        sessionId: 'file-attente',
        requeteId: id,
        type: 1,
        index: indexCadre++,
        clair: octets.sublist(debut, fin),
      );
      sortie.add(cadre.encoder());
      debut = fin;
      if (octets.isEmpty) break;
    }
    await sortie.close();
    final index = await _index(dossier);
    index.removeWhere((e) => e['id'] == id);
    index.add({
      'id': id,
      'manifeste': manifeste,
      'local_livre': localLivre,
      'tentatives': 0,
      'prochain_essai': DateTime.now().toUtc().toIso8601String(),
    });
    await _ecrireIndex(dossier, index);
  }

  Future<void> marquerEchec(String id) async {
    final dossier = await _dossier();
    final index = await _index(dossier);
    for (final entree in index.where((e) => e['id'] == id)) {
      final tentatives = ((entree['tentatives'] as num?)?.toInt() ?? 0) + 1;
      entree['tentatives'] = tentatives;
      final delai = Duration(seconds: min(300, 5 * (1 << min(tentatives, 6))));
      entree['prochain_essai'] =
          DateTime.now().add(delai).toUtc().toIso8601String();
    }
    await _ecrireIndex(dossier, index);
  }

  Future<void> retirer(String id) async {
    final dossier = await _dossier();
    final index = await _index(dossier);
    index.removeWhere((e) => e['id'] == id);
    await _ecrireIndex(dossier, index);
    final fichier = File('${dossier.path}/${_nomSur(id)}.bin');
    if (await fichier.exists()) await fichier.delete();
  }
}
