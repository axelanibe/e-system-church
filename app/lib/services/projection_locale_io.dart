import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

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
    this.clientUuid = '',
  });
}

/// Serveur local bureau, même Wi-Fi, qualité originale.
/// Jeton de session dans le QR régie, limites par type,
/// extensions fermées, fichier gardé en temporaire du culte.
class ServeurProjectionLocale {
  HttpServer? _serveur;
  String _endpoint = '';
  String _jeton = '';
  final Set<String> _clientUuidsRecus = {};

  String get endpoint => _endpoint;
  String get jeton => _jeton;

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

  Future<bool> demarrer(
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async {
    if (_serveur != null) return true;
    try {
      final hasard = Random.secure();
      _jeton = base64UrlEncode(
        List<int>.generate(24, (_) => hasard.nextInt(256)),
      );
      _serveur = await HttpServer.bind(InternetAddress.anyIPv4, 47821);
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      String? ip;
      for (final interface in interfaces) {
        for (final adresse in interface.addresses) {
          if (!adresse.isLoopback) {
            ip = adresse.address;
            break;
          }
        }
        if (ip != null) break;
      }
      if (ip == null) {
        await arreter();
        return false;
      }
      _endpoint = 'http://$ip:47821';
      _serveur!.listen((requete) async {
        try {
          if (requete.method == 'GET' && requete.uri.path == '/sante') {
            if (requete.headers.value('x-projection-jeton') != _jeton) {
              requete.response.statusCode = 403;
              await requete.response.close();
              return;
            }
            requete.response.headers.contentType = ContentType.json;
            requete.response.write('{"ok":true,"service":"projection-regie"}');
            await requete.response.close();
            return;
          }
          if (requete.method != 'POST' || requete.uri.path != '/demande') {
            requete.response.statusCode = 404;
            await requete.response.close();
            return;
          }
          if (requete.headers.value('x-projection-jeton') != _jeton) {
            requete.response.statusCode = 403;
            await requete.response.close();
            return;
          }
          String entete(String nom) =>
              Uri.decodeComponent(requete.headers.value(nom) ?? '');
          final clientUuid = entete('x-projection-client-uuid');
          if (clientUuid.isNotEmpty && _clientUuidsRecus.contains(clientUuid)) {
            await requete.drain<void>();
            requete.response.headers.contentType = ContentType.json;
            requete.response.write('{"ok":true,"doublon":true}');
            await requete.response.close();
            return;
          }
          final type = entete('x-projection-type');
          final nomFichier = entete('x-projection-fichier');
          final point = nomFichier.lastIndexOf('.');
          final ext =
              point < 0 ? '' : nomFichier.substring(point).toLowerCase();
          if (!_limites.containsKey(type) ||
              !_extensions[type]!.contains(ext)) {
            requete.response.statusCode = 400;
            await requete.response.close();
            return;
          }
          final dossier = Directory(
            '${Directory.systemTemp.path}/esystem-projection-tablette',
          );
          await dossier.create(recursive: true);
          final chemin =
              '${dossier.path}/${DateTime.now().microsecondsSinceEpoch}$ext';
          final fichier = File(chemin);
          var taille = 0;
          final sortie = fichier.openWrite();
          await for (final morceau in requete) {
            taille += morceau.length;
            if (taille > _limites[type]!) {
              await sortie.close();
              await fichier.delete().catchError((_) => fichier);
              requete.response.statusCode = 413;
              await requete.response.close();
              return;
            }
            sortie.add(morceau);
          }
          await sortie.close();
          if (clientUuid.isNotEmpty) _clientUuidsRecus.add(clientUuid);
          surDemande(
            DemandeLocaleRecue(
              titre: entete('x-projection-titre'),
              type: type,
              nomFichier: nomFichier,
              place: entete('x-projection-place'),
              direct: entete('x-projection-direct') == '1',
              envoyeurNom: entete('x-projection-nom'),
              envoyeurRole: entete('x-projection-role'),
              chemin: chemin,
              taille: taille,
              clientUuid: clientUuid,
            ),
          );
          requete.response.headers.contentType = ContentType.json;
          requete.response.write('{"ok":true,"doublon":false}');
          await requete.response.close();
        } catch (_) {
          try {
            requete.response.statusCode = 500;
            await requete.response.close();
          } catch (_) {}
        }
      });
      return true;
    } catch (_) {
      _endpoint = '';
      return false;
    }
  }

  Future<void> arreter() async {
    await _serveur?.close(force: true);
    _serveur = null;
    _endpoint = '';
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
