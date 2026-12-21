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

class ServeurProjectionLocale {
  String get endpoint => '';
  String get jeton => '';
  Future<bool> demarrer(
    void Function(DemandeLocaleRecue demande) surDemande,
  ) async => false;
  Future<void> arreter() async {}
}

Future<String?> ecrireFichierTemporaire(
  String nomFichier,
  Uint8List octets,
) async => null;

Future<Uint8List?> lireFichierLocal(String? chemin) async => null;
