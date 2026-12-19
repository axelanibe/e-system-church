import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_recu_modele.dart';

export 'ocr_recu_modele.dart';

/// Exécuteur de commande remplaçable en test seulement.
typedef ExecuteurCommandeOcr =
    Future<ProcessResult> Function(String executable, List<String> arguments);

ExecuteurCommandeOcr? executeurCommandeOcrPourTest;

/// Force la branche mobile en test seulement, canal simulé.
bool? ocrMobileForcePourTest;

const _messageIndisponible =
    'Lecture automatique indisponible sur cet appareil. '
    'Saisie manuelle des champs.';

/// Lit le texte d'une image sur l'appareil seulement.
/// Mobile Android et iOS, ML Kit latin hors ligne.
/// Bureau Windows, macOS et Linux, Tesseract français du
/// système quand il est installé, sinon message clair.
/// Le fichier temporaire local est supprimé après lecture.
Future<ResultatOcrRecu> lireTexteImageLocale(
  Uint8List octets, {
  required String nomFichier,
}) async {
  if (octets.isEmpty) {
    return const ResultatOcrRecu(
      disponible: false,
      message: 'Image illisible. Saisie manuelle des champs.',
    );
  }
  final mobile =
      ocrMobileForcePourTest ?? (Platform.isAndroid || Platform.isIOS);
  final bureau = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  if (!mobile && !bureau) {
    return const ResultatOcrRecu(
      disponible: false,
      message: _messageIndisponible,
    );
  }
  final fichier = await _fichierTemporaire(octets, nomFichier);
  try {
    return mobile
        ? await _lireMlKit(fichier.path)
        : await _lireTesseract(fichier.path);
  } finally {
    try {
      await fichier.delete();
    } catch (_) {
      // Fichier temporaire déjà parti, rien à faire.
    }
  }
}

Future<File> _fichierTemporaire(Uint8List octets, String nomFichier) async {
  final point = nomFichier.lastIndexOf('.');
  var extension =
      point < 0 ? 'jpg' : nomFichier.substring(point + 1).toLowerCase();
  if (!const {'jpg', 'jpeg', 'png'}.contains(extension)) extension = 'jpg';
  final nom = 'esc-ocr-${DateTime.now().microsecondsSinceEpoch}.$extension';
  final fichier = File('${Directory.systemTemp.path}/$nom');
  await fichier.writeAsBytes(octets, flush: true);
  return fichier;
}

/// ML Kit latin, modèle embarqué dans l'application mobile.
/// Aucun réseau, le texte reste sur le téléphone.
Future<ResultatOcrRecu> _lireMlKit(String chemin) async {
  final reconnaisseur = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final lu = await reconnaisseur.processImage(
      InputImage.fromFilePath(chemin),
    );
    return ResultatOcrRecu(disponible: true, texte: lu.text);
  } catch (_) {
    return const ResultatOcrRecu(
      disponible: false,
      message: _messageIndisponible,
    );
  } finally {
    try {
      await reconnaisseur.close();
    } catch (_) {
      // Fermeture best effort, lecture déjà terminée.
    }
  }
}

Future<ProcessResult> _executer(String executable, List<String> arguments) {
  final executeur = executeurCommandeOcrPourTest;
  if (executeur != null) return executeur(executable, arguments);
  return Process.run(executable, arguments);
}

/// Candidats Tesseract, chemin système puis installations connues.
List<String> _candidatsTesseract() {
  final candidats = <String>['tesseract'];
  if (Platform.isWindows) {
    candidats.add(r'C:\Program Files\Tesseract-OCR\tesseract.exe');
    candidats.add(r'C:\Program Files (x86)\Tesseract-OCR\tesseract.exe');
  } else if (Platform.isMacOS) {
    candidats.add('/opt/homebrew/bin/tesseract');
    candidats.add('/usr/local/bin/tesseract');
  } else {
    candidats.add('/usr/bin/tesseract');
    candidats.add('/usr/local/bin/tesseract');
  }
  return candidats;
}

/// Tesseract français du système. Jamais embarqué ici, le
/// packaging bureau ne transporte aucun binaire tiers.
/// Absent ou sans langue française, repli saisie manuelle.
Future<ResultatOcrRecu> _lireTesseract(String chemin) async {
  String? executable;
  var langueFrancaise = false;
  for (final candidat in _candidatsTesseract()) {
    try {
      final langues = await _executer(candidat, const [
        '--list-langs',
      ]).timeout(const Duration(seconds: 15));
      if (langues.exitCode != 0) continue;
      executable = candidat;
      final liste = '${langues.stdout}\n${langues.stderr}';
      langueFrancaise = RegExp(
        r'(^|\s)fra(\s|$)',
        multiLine: true,
      ).hasMatch(liste);
      break;
    } catch (_) {
      continue;
    }
  }
  if (executable == null) {
    return const ResultatOcrRecu(
      disponible: false,
      message:
          'Tesseract absent sur cet ordinateur. '
          'Saisie manuelle des champs.',
    );
  }
  if (!langueFrancaise) {
    return const ResultatOcrRecu(
      disponible: false,
      message:
          'Langue française Tesseract absente. '
          'Saisie manuelle des champs.',
    );
  }
  try {
    final lu = await _executer(executable, [
      chemin,
      'stdout',
      '-l',
      'fra',
      '--psm',
      '6',
    ]).timeout(const Duration(seconds: 45));
    if (lu.exitCode != 0) {
      return const ResultatOcrRecu(
        disponible: false,
        message: 'Lecture image impossible. Saisie manuelle des champs.',
      );
    }
    return ResultatOcrRecu(disponible: true, texte: '${lu.stdout}');
  } catch (_) {
    return const ResultatOcrRecu(
      disponible: false,
      message: 'Lecture image impossible. Saisie manuelle des champs.',
    );
  }
}
