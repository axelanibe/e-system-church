import 'dart:typed_data';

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

class FileAttenteProjection {
  Future<List<DemandeProjectionEnAttente>> lire() async => const [];
  Future<void> ajouter({
    required String id,
    required Map<String, dynamic> manifeste,
    required Uint8List octets,
    required bool localLivre,
  }) async {}
  Future<void> marquerEchec(String id) async {}
  Future<void> retirer(String id) async {}
}
