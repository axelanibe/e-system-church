import 'dart:typed_data';

import 'projection_locale_crypto.dart';

/// Web, chiffrement cadre direct, aucun isolat disponible.
Future<Uint8List> chiffrerCadreLocalRapide({
  required List<int> cle,
  required String sessionId,
  required String requeteId,
  required int type,
  required int index,
  required Uint8List clair,
}) async {
  final cadre = await chiffrerCadreLocal(
    cle: cle,
    sessionId: sessionId,
    requeteId: requeteId,
    type: type,
    index: index,
    clair: clair,
  );
  return cadre.encoder();
}
