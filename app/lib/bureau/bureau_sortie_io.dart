import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'bureau_projection_modele.dart';
import 'bureau_sortie_stub.dart' show BureauFenetreSortie, BureauJournalSortie;

export 'bureau_sortie_stub.dart' show BureauFenetreSortie, BureauJournalSortie;

bool get _bureau => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// Vrai seulement sur le logiciel natif bureau.
bool get sortieDoubleEcranPossible => _bureau;

void _journal(String message) => BureauJournalSortie.instance.ajouter(message);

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
  final ecrans = [
    for (var i = 0; i < tous.length; i++)
      BureauEcranSortie(
        id: tous[i].id,
        nom: _nomEcran(tous[i].name, i, tous[i].id == principalId),
        x: tous[i].visiblePosition?.dx ?? 0,
        y: tous[i].visiblePosition?.dy ?? 0,
        largeur: tous[i].size.width,
        hauteur: tous[i].size.height,
        principal: tous[i].id == principalId,
        echelle: (tous[i].scaleFactor ?? 1).toDouble(),
      ),
  ];
  _journal(
    'Écrans détectés ${ecrans.length} · '
    '${ecrans.map((e) => '${e.libelle} à ${e.x.round()},${e.y.round()}').join(' · ')}',
  );
  return ecrans;
}

/// Nom lisible. Windows donne \\.\\DISPLAY1, jamais affiché tel quel.
String _nomEcran(String? brut, int index, bool principal) {
  final nom = brut?.trim() ?? '';
  if (nom.isEmpty || nom.contains('DISPLAY') || nom.startsWith(r'\\')) {
    return principal ? 'Écran principal' : 'Écran ${index + 1} · télévision';
  }
  return nom;
}

/// Signaux fille vers régie, fenêtre prête ou erreur précise.
final Map<int, Completer<Map<String, dynamic>>> _pretes = {};
bool _ecouteRegie = false;

void _installerEcouteRegie() {
  if (_ecouteRegie) return;
  _ecouteRegie = true;
  DesktopMultiWindow.setMethodHandler((MethodCall appel, int depuis) async {
    if (appel.method == 'prete') {
      Map<String, dynamic> charge = {};
      try {
        charge = Map<String, dynamic>.from(
          jsonDecode(appel.arguments as String) as Map,
        );
      } catch (_) {
        charge = {'erreur': 'Signal fille illisible.'};
      }
      _journal(
        'Fille prête, plein écran ${charge['pleinEcran'] == true ? 'oui' : 'non'}'
        '${charge['erreur'] != null ? ' · ${charge['erreur']}' : ''}',
      );
      final completer = _pretes.remove(depuis);
      if (completer != null && !completer.isCompleted) {
        completer.complete(charge);
      }
      return true;
    }
    throw MissingPluginException('Méthode inconnue ${appel.method}');
  });
}

class _FenetreSortie implements BureauFenetreSortie {
  _FenetreSortie(this._controleur, this.diagnostic);
  final WindowController _controleur;

  @override
  final String diagnostic;

  @override
  Future<void> envoyer(BureauEtatSortie etat) async {
    for (var essai = 0; essai < 12; essai++) {
      try {
        await DesktopMultiWindow.invokeMethod(
          _controleur.windowId,
          'diapo',
          etat.versJson(),
        ).timeout(const Duration(seconds: 2));
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    _journal('Envoi diapo sans réponse fille.');
  }

  @override
  Future<void> fermer() async {
    try {
      await DesktopMultiWindow.invokeMethod(
        _controleur.windowId,
        'fermer',
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      try {
        await _controleur.close();
      } catch (_) {
        _journal('Fermeture sortie sans réponse.');
      }
    }
  }
}

/// Ouvre la sortie télévision plein écran sur l'écran choisi.
/// Attend le signal fille. Sans plein écran confirmé, repli
/// visible forcé sur l'écran choisi, jamais fenêtre cachée.
Future<BureauFenetreSortie> ouvrirFenetreSortie(
  BureauEcranSortie ecran,
  BureauEtatSortie etat,
) async {
  if (!_bureau) {
    throw UnsupportedError('Double écran, logiciel natif seulement.');
  }
  _installerEcouteRegie();
  _journal('Ouverture sortie sur ${ecran.libelle}.');
  final controleur = await DesktopMultiWindow.createWindow(
    jsonEncode({
      'type': 'sortie-television',
      'ecran': ecran.toJson(),
      'etat': etat.versJson(),
    }),
  );
  await controleur.setTitle('e-System Church · Sortie télévision');
  final completer = Completer<Map<String, dynamic>>();
  _pretes[controleur.windowId] = completer;
  Map<String, dynamic>? signal;
  try {
    signal = await completer.future.timeout(const Duration(seconds: 6));
  } on TimeoutException {
    _pretes.remove(controleur.windowId);
    _journal('Aucun signal fille après 6 secondes, repli visible.');
  }
  String diagnostic;
  if (signal != null && signal['pleinEcran'] == true) {
    diagnostic = 'Plein écran confirmé sur ${ecran.nom}.';
  } else {
    // Repli visible, cadre physique, échelle DPI appliquée.
    final e = ecran.echelle <= 0 ? 1.0 : ecran.echelle;
    try {
      await controleur.setFrame(
        Rect.fromLTWH(
          ecran.x * e,
          ecran.y * e,
          ecran.largeur * e,
          ecran.hauteur * e,
        ),
      );
      await controleur.show();
      diagnostic =
          'Sortie visible sur ${ecran.nom}, plein écran non confirmé. '
          '${signal?['erreur'] ?? 'Diagnostic exportable en régie.'}';
    } catch (erreur) {
      diagnostic = 'Sortie non affichée, $erreur';
      _journal(diagnostic);
    }
  }
  _journal(diagnostic);
  final fenetre = _FenetreSortie(controleur, diagnostic);
  await fenetre.envoyer(etat);
  return fenetre;
}

/// Démarre la fenêtre télévision si ce processus est la sortie.
/// Rendu d'abord, fenêtre ensuite, chaque étape protégée.
/// Un plugin absent ne doit jamais tuer l'image.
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
        try {
          await windowManager.setFullScreen(false);
        } catch (_) {}
        try {
          await windowManager.close();
        } catch (_) {}
        return true;
      default:
        throw MissingPluginException('Méthode inconnue ${appel.method}');
    }
  });
  // Image d'abord. Avant, ensureInitialized attendu avant runApp
  // tuait la fille quand window_manager manquait au moteur fille.
  runApp(construire(etat));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    final erreurs = <String>[];
    Future<void> etape(String nom, Future<void> Function() action) async {
      try {
        await action().timeout(const Duration(seconds: 2));
      } catch (erreur) {
        erreurs.add('$nom, $erreur');
      }
    }

    await etape('initialisation', windowManager.ensureInitialized);
    await etape(
      'barre titre',
      () => windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      ),
    );
    await etape(
      'position',
      () => windowManager.setPosition(Offset(ecran.x, ecran.y)),
    );
    await etape(
      'taille',
      () => windowManager.setSize(Size(ecran.largeur, ecran.hauteur)),
    );
    var pleinEcran = false;
    await etape('plein écran', () async {
      await windowManager.setFullScreen(true);
      pleinEcran = await windowManager.isFullScreen();
    });
    await etape('affichage', windowManager.show);
    await etape('focus', windowManager.focus);
    try {
      await DesktopMultiWindow.invokeMethod(
        0,
        'prete',
        jsonEncode({
          'pleinEcran': pleinEcran && erreurs.isEmpty,
          if (erreurs.isNotEmpty) 'erreur': erreurs.join(' · '),
        }),
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      // Régie, repli visible après délai.
    }
  });
  return true;
}
