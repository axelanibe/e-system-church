import 'dart:convert';
import 'dart:io';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'bureau_projection_modele.dart';
import 'bureau_sortie_stub.dart' show BureauFenetreSortie;

export 'bureau_sortie_stub.dart' show BureauFenetreSortie;

bool get _bureau => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Vrai seulement sur le logiciel natif bureau.
bool get sortieDoubleEcranPossible => _bureau;

/// Écrans réels de l'ordinateur, principal marqué.
Future<List<BureauEcranSortie>> ecransSortie() async {
  if (!_bureau) return const [];
  final tous = await screenRetriever.getAllDisplays();
  String? principalId;
  try {
    principalId = (await screenRetriever.getPrimaryDisplay()).id;
  } catch (_) {
    principalId = tous.isEmpty ? null : tous.first.id;
  }
  return [
    for (var i = 0; i < tous.length; i++)
      BureauEcranSortie(
        id: tous[i].id,
        nom: _nomEcran(tous[i].name, i, tous[i].id == principalId),
        x: tous[i].visiblePosition?.dx ?? 0,
        y: tous[i].visiblePosition?.dy ?? 0,
        largeur: tous[i].size.width,
        hauteur: tous[i].size.height,
        principal: tous[i].id == principalId,
      ),
  ];
}

/// Nom lisible. Windows donne \\.\\DISPLAY1, jamais affiché tel quel.
String _nomEcran(String? brut, int index, bool principal) {
  final nom = brut?.trim() ?? '';
  if (nom.isEmpty || nom.contains('DISPLAY') || nom.startsWith(r'\\')) {
    return principal ? 'Écran principal' : 'Écran ${index + 1} · télévision';
  }
  return nom;
}

class _FenetreSortie implements BureauFenetreSortie {
  _FenetreSortie(this._controleur);
  final WindowController _controleur;

  @override
  Future<void> envoyer(BureauEtatSortie etat) async {
    // La fenêtre fille enregistre son écoute au démarrage.
    // Quelques essais courts couvrent ce délai, sans bloquer.
    for (var essai = 0; essai < 40; essai++) {
      try {
        await DesktopMultiWindow.invokeMethod(
          _controleur.windowId,
          'diapo',
          etat.versJson(),
        );
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }

  @override
  Future<void> fermer() async {
    try {
      await DesktopMultiWindow.invokeMethod(_controleur.windowId, 'fermer');
    } catch (_) {
      await _controleur.close();
    }
  }
}

/// Ouvre la sortie télévision plein écran sur l'écran choisi.
Future<BureauFenetreSortie> ouvrirFenetreSortie(
  BureauEcranSortie ecran,
  BureauEtatSortie etat,
) async {
  if (!_bureau) {
    throw UnsupportedError('Double écran, logiciel natif seulement.');
  }
  final controleur = await DesktopMultiWindow.createWindow(
    jsonEncode({
      'type': 'sortie-television',
      'ecran': ecran.toJson(),
      'etat': etat.versJson(),
    }),
  );
  await controleur.setFrame(
    Rect.fromLTWH(ecran.x, ecran.y, ecran.largeur, ecran.hauteur),
  );
  await controleur.setTitle('e-System Church · Sortie télévision');
  // Pas de show ici. La fenêtre fille s'affiche elle-même en
  // plein écran après son premier rendu, jamais fenêtre blanche
  // cadrée sur l'écran principal.
  final fenetre = _FenetreSortie(controleur);
  await fenetre.envoyer(etat);
  return fenetre;
}

/// Démarre la fenêtre télévision si ce processus est la sortie.
/// Arguments fille, multi_window, identifiant, contenu JSON.
/// Retourne vrai quand la sortie a pris la main.
Future<bool> demarrerFenetreSortie(
  List<String> args,
  Widget Function(ValueListenable<BureauEtatSortie> etat) construire,
) async {
  if (!_bureau || args.length < 3 || args.first != 'multi_window') {
    return false;
  }
  Map<String, dynamic> arguments;
  try {
    arguments = jsonDecode(args[2]) as Map<String, dynamic>;
  } catch (_) {
    return false;
  }
  if (arguments['type'] != 'sortie-television') return false;
  final ecran = BureauEcranSortie.fromJson(
    Map<String, dynamic>.from(arguments['ecran'] as Map),
  );
  final etat = ValueNotifier<BureauEtatSortie>(
    BureauEtatSortie.depuisJson(arguments['etat'] as String),
  );
  DesktopMultiWindow.setMethodHandler((MethodCall appel, int depuis) async {
    switch (appel.method) {
      case 'diapo':
        etat.value = BureauEtatSortie.depuisJson(appel.arguments as String);
        return true;
      case 'fermer':
        await windowManager.setFullScreen(false);
        await windowManager.close();
        return true;
      default:
        throw MissingPluginException('Méthode inconnue ${appel.method}');
    }
  });
  await windowManager.ensureInitialized();
  // Rendu d'abord. Attendre la fenêtre avant runApp laissait
  // une fenêtre blanche cadrée, jamais plein écran, sur Windows.
  runApp(construire(etat));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );
      await windowManager.setPosition(Offset(ecran.x, ecran.y));
      await windowManager.setSize(Size(ecran.largeur, ecran.hauteur));
      await windowManager.setFullScreen(true);
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {
      // Repli, fenêtre visible à la taille de l'écran choisi.
      await windowManager.show();
    }
  });
  return true;
}
