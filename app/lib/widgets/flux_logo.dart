import 'dart:convert';
import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../services/api_service.dart';
import 'common_widgets.dart';

/// Flux du logo d'église (corrections web27, points J et K).
///
/// Limite 25 Mo, rognage carré proposé comme la photo de profil
/// Facebook, compression avant envoi : le logo stocké reste léger,
/// le serveur ne rejette plus les photos de téléphone. Le rejet ne
/// survient que si le fichier est vraiment inutilisable (format non
/// accepté, fichier corrompu).
const int tailleMaxLogo = 25 * 1024 * 1024; // 25 Mo

/// Largeur maximale du logo stocké, en pixels.
const int largeurMaxLogo = 512;

/// Décode, redimensionne (512 px maximum) et encode : JPEG qualité
/// 85, PNG si l'image a de la transparence (un logo garde son fond
/// transparent). Renvoie null si le fichier n'est pas une image
/// lisible.
Uint8List? compresserLogo(Uint8List octets) {
  // Un fichier corrompu ne doit pas planter le décodage : il est
  // rejeté proprement (null), comme un format non accepté.
  img.Image? image;
  try {
    image = img.decodeImage(octets);
  } catch (_) {
    return null;
  }
  if (image == null) return null;
  final redimensionnee =
      image.width > largeurMaxLogo || image.height > largeurMaxLogo
          ? img.copyResize(
              image,
              width: image.width >= image.height ? largeurMaxLogo : null,
              height: image.height > image.width ? largeurMaxLogo : null,
            )
          : image;
  if (redimensionnee.hasAlpha) {
    return Uint8List.fromList(img.encodePng(redimensionnee));
  }
  return Uint8List.fromList(img.encodeJpg(redimensionnee, quality: 85));
}

/// Cadre de rognage carré, comme la photo de profil Facebook :
/// l'utilisateur ajuste le cadre, puis valide. Renvoie les octets
/// rognés, null si l'utilisateur annule ou si le rognage échoue.
Future<Uint8List?> rognerLogo(BuildContext context, Uint8List octets) {
  final controleur = CropController();
  late BuildContext contexteDialogue;
  return showDialog<Uint8List?>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      contexteDialogue = context;
      return AlertDialog(
        title: const Text('Rogner le logo'),
        content: SizedBox(
          height: 300,
          child: Crop(
            image: octets,
            aspectRatio: 1,
            controller: controleur,
            onCropped: (resultat) {
              Navigator.of(contexteDialogue).pop(
                resultat is CropSuccess ? resultat.croppedImage : null,
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: controleur.crop,
            child: const Text('Valider'),
          ),
        ],
      );
    },
  );
}

/// Choix du logo, de bout en bout : sélecteur, limite 25 Mo,
/// rognage, compression, envoi base64. Renvoie l'URL du logo
/// téléversé, null si l'utilisateur annule ou si le fichier est
/// inutilisable.
Future<String?> choisirEtTeleverserLogo(
  BuildContext context, {
  required ApiService api,
  required String churchId,
  Future<String> Function(String base64)? envoyer,
  ValueChanged<bool>? onEnvoi,
}) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    withData: true,
  );
  final file = result?.files.single;
  if (file == null) return null;
  if (!context.mounted) return null;
  if (file.size > tailleMaxLogo) {
    if (context.mounted) {
      showApiError(context, 'Le logo doit peser 25 Mo au maximum.');
    }
    return null;
  }
  final bytes = file.bytes;
  if (bytes == null) {
    if (context.mounted) {
      showApiError(context, 'Impossible de lire ce fichier.');
    }
    return null;
  }
  // Rejet seulement si le fichier est vraiment inutilisable : le
  // rognage ne reçoit jamais une image illisible.
  bool lisible = true;
  try {
    lisible = img.decodeImage(bytes) != null;
  } catch (_) {
    lisible = false;
  }
  if (!lisible) {
    if (context.mounted) {
      showApiError(
        context,
        'Format non accepté, HEIC inclus. Choisissez JPG ou PNG.',
      );
    }
    return null;
  }
  final rognes = await rognerLogo(context, bytes);
  if (rognes == null) return null;
  if (!context.mounted) return null;
  onEnvoi?.call(true);
  try {
    return await _compresserEtEnvoyer(
      context,
      api: api,
      churchId: churchId,
      envoyer: envoyer,
      rognes: rognes,
      nomFichier: file.name,
    );
  } finally {
    onEnvoi?.call(false);
  }
}

Future<String?> _compresserEtEnvoyer(
  BuildContext context, {
  required ApiService api,
  required String churchId,
  required Future<String> Function(String base64)? envoyer,
  required Uint8List rognes,
  required String nomFichier,
}) async {
  final compresses = compresserLogo(rognes);
  if (compresses == null) {
    if (context.mounted) {
      showApiError(
        context,
        'Format non accepté, HEIC inclus. Choisissez JPG ou PNG.',
      );
    }
    return null;
  }
  final base64 = base64Encode(compresses);
  if (envoyer != null) return envoyer(base64);
  return api.uploadLogo(
    churchId: churchId,
    base64: base64,
    filename: nomFichier,
  );
}
