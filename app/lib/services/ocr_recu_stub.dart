import 'dart:typed_data';

import 'ocr_recu_modele.dart';

export 'ocr_recu_modele.dart';

/// Web, aucun moteur local sûr embarqué. Saisie manuelle,
/// image jamais envoyée au serveur.
Future<ResultatOcrRecu> lireTexteImageLocale(
  Uint8List octets, {
  required String nomFichier,
}) async {
  return const ResultatOcrRecu(
    disponible: false,
    message:
        'Lecture automatique non disponible sur le web. '
        'Saisie manuelle des champs.',
  );
}
