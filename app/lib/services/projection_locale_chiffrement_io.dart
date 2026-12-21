import 'dart:isolate';
import 'dart:typed_data';

import 'projection_locale_crypto.dart';

/// Natif, chiffrement cadre isolat, interface et réseau libres.
Future<Uint8List> chiffrerCadreLocalRapide({
  required List<int> cle,
  required String sessionId,
  required String requeteId,
  required int type,
  required int index,
  required Uint8List clair,
}) {
  return Isolate.run(() async {
    final cadre = await chiffrerCadreLocal(
      cle: cle,
      sessionId: sessionId,
      requeteId: requeteId,
      type: type,
      index: index,
      clair: clair,
    );
    return cadre.encoder();
  });
}
