import 'dart:io';

import 'langues_logiciel.dart';

/// Choix langue installateur Windows, fichier AppData déposé
/// par l'installateur. Absent ou inconnu, aucun choix inventé.
Future<String?> langueChoisieInstallation() async {
  try {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) return null;
    final fichier = File(
      '$appData${Platform.pathSeparator}e-System Church'
      '${Platform.pathSeparator}langue_installation.txt',
    );
    if (!await fichier.exists()) return null;
    final code = (await fichier.readAsString()).trim().toLowerCase();
    return langueLogicielConnue(code) ? code : null;
  } catch (_) {
    return null;
  }
}
