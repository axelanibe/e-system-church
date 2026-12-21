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

const _canalSortieWindows = MethodChannel('ci.esystemchurch/sortie_curseur');

/// Réaffirme la sortie non activable sur Windows.
/// WS_EX_NOACTIVATE empêche clic et affichage de prendre le focus.
/// Le curseur reste masqué par MouseRegion dans la fille.
/// Aucun confinement global, régie inchangée.
Future<void> _reaffirmerSortie({bool afficher = false}) async {
  if (!Platform.isWindows) return;
  try {
    await _canalSortieWindows
        .invokeMethod<bool>(afficher ? 'afficher' : 'reaffirmer')
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    // Ancien binaire sans canal, MouseRegion et blur restent actifs.
  }
}

Future<void> _rendreFocusRegie() async {
  try {
    await windowManager.focus().timeout(const Duration(seconds: 2));
    _journal('Focus rendu à la régie, sortie non activable.');
  } catch (_) {
    _journal('Focus régie non confirmé.');
  }
}

class _GardienFocusSortie with WindowListener {
  @override
  void onWindowFocus() {
    unawaited(() async {
      await _reaffirmerSortie();
      try {
        if (await windowManager.isFocused()) await windowManager.blur();
      } catch (_) {}
    }());
  }
}

final _gardienFocusSortie = _GardienFocusSortie();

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
    '${ecrans.map((e) => '${e.libelle} échelle ${e.echelleSure} '
    'physique ${e.cadrePhysique.x.round()},${e.cadrePhysique.y.round()} '
    '${e.cadrePhysique.largeur.round()}x${e.cadrePhysique.hauteur.round()}').join(' · ')}',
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

/// Cadre à passer à desktop_multi_window setFrame.
/// Windows, MoveWindow attend des pixels physiques.
/// macOS et Linux, coordonnées logiques de l'écran.
/// Mélanger les deux décalait la sortie vers la droite.
Rect _cadreSetFrame(BureauEcranSortie ecran) {
  if (Platform.isWindows) {
    final cadre = ecran.cadrePhysique;
    return Rect.fromLTWH(cadre.x, cadre.y, cadre.largeur, cadre.hauteur);
  }
  return Rect.fromLTWH(ecran.x, ecran.y, ecran.largeur, ecran.hauteur);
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
  // Cadre exact dès la création, avant tout rendu fille.
  // La fille naît ainsi sur le bon écran, avec son échelle
  // DPI, au lieu de naître sur l'écran principal puis de
  // traverser avec le mauvais ratio.
  try {
    await controleur.setFrame(_cadreSetFrame(ecran));
    _journal('Cadre initial posé sur ${ecran.nom}, bornes exactes.');
  } catch (erreur) {
    _journal('Cadre initial refusé, $erreur');
  }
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
    diagnostic =
        'Plein écran confirmé sur ${ecran.nom}'
        '${signal['bornes'] != null ? ', bornes ${signal['bornes']}' : ''}.';
  } else {
    // Repli visible, cadre exact de l'écran choisi.
    try {
      await controleur.setFrame(_cadreSetFrame(ecran));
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
  await _rendreFocusRegie();
  return fenetre;
}

/// Fenêtre programme direct 720p, capturée par FFmpeg.
/// Visible mais inactive, peut rester derrière la régie.
/// Aucun curseur télévision, aucune prise de focus.
Future<BureauFenetreSortie> ouvrirFenetreProgrammeDirect(
  BureauEtatSortie etat,
) async {
  if (!_bureau) {
    throw UnsupportedError('Programme direct, logiciel natif seulement.');
  }
  _installerEcouteRegie();
  final ecrans = await ecransSortie();
  final principal =
      ecrans.where((e) => e.principal).firstOrNull ??
      (ecrans.isEmpty
          ? const BureauEcranSortie(
            id: 'principal',
            nom: 'Écran principal',
            x: 0,
            y: 0,
            largeur: 1280,
            hauteur: 720,
            principal: true,
          )
          : ecrans.first);
  final cadre = BureauEcranSortie(
    id: principal.id,
    nom: 'Programme direct',
    x: principal.x + 40,
    y: principal.y + 40,
    largeur: 1280,
    hauteur: 720,
    principal: principal.principal,
    echelle: principal.echelle,
  );
  final controleur = await DesktopMultiWindow.createWindow(
    jsonEncode({
      'type': 'programme-direct',
      'ecran': cadre.toJson(),
      'etat': etat.versJson(),
    }),
  );
  await controleur.setTitle('e-System Church · Programme direct');
  try {
    await controleur.setFrame(_cadreSetFrame(cadre));
  } catch (_) {}
  final completer = Completer<Map<String, dynamic>>();
  _pretes[controleur.windowId] = completer;
  try {
    await completer.future.timeout(const Duration(seconds: 6));
  } on TimeoutException {
    _pretes.remove(controleur.windowId);
  }
  try {
    await controleur.show();
  } catch (_) {}
  final fenetre = _FenetreSortie(
    controleur,
    'Programme direct 720p prêt, fenêtre inactive.',
  );
  await fenetre.envoyer(etat);
  await _rendreFocusRegie();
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
  final programmeDirect = arguments['type'] == 'programme-direct';
  if (!programmeDirect && arguments['type'] != 'sortie-television') {
    return false;
  }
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
        // Transition, contenu et renvoi périodique réaffirment
        // le masquage et la non activation, sans toucher la régie.
        unawaited(_reaffirmerSortie());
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
    windowManager.addListener(_gardienFocusSortie);
    await etape('sortie non activable', _reaffirmerSortie);
    await etape(
      'barre titre',
      () => windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      ),
    );
    if (programmeDirect) {
      await etape(
        'titre programme direct',
        () => windowManager.setTitle('e-System Church · Programme direct'),
      );
    }
    // Position et taille en un seul setBounds, bornes exactes
    // de l'écran choisi. Sur Windows, window_manager multiplie
    // par le devicePixelRatio de l'écran actuel de la fenêtre.
    // Le cadre est donc divisé par ce ratio actuel, jamais par
    // l'échelle de la télévision seule. Deux appels séparés
    // position puis taille laissaient aussi la fenêtre
    // traverser les écrans avec une taille intermédiaire.
    double dprActuel() {
      final vues = WidgetsBinding.instance.platformDispatcher.views;
      final dpr = vues.isEmpty ? 0.0 : vues.first.devicePixelRatio;
      return dpr <= 0 ? ecran.echelleSure : dpr;
    }

    Future<void> poserCadreExact() async {
      if (Platform.isWindows) {
        final cadre = ecran.cadreWindowManager(dprActuel());
        await windowManager.setBounds(
          Rect.fromLTWH(cadre.x, cadre.y, cadre.largeur, cadre.hauteur),
        );
      } else {
        await windowManager.setBounds(
          Rect.fromLTWH(ecran.x, ecran.y, ecran.largeur, ecran.hauteur),
        );
      }
    }

    await etape('cadre exact', poserCadreExact);
    // Laisser Windows signaler le changement DPI du nouvel
    // écran, puis reposer le même cadre physique avec le
    // nouveau ratio. Idempotent, corrige tout arrondi.
    await Future<void>.delayed(const Duration(milliseconds: 180));
    await etape('cadre exact après DPI', poserCadreExact);
    var pleinEcran = false;
    if (!programmeDirect) {
      await etape('plein écran', () async {
        await windowManager.setFullScreen(true);
        pleinEcran = await windowManager.isFullScreen();
      });
    }
    await etape('sortie non activable plein écran', _reaffirmerSortie);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    // Vérification bornes réelles. Taille logique attendue,
    // celle de l'écran choisi. Écart, cadre exact reposé.
    String? bornes;
    await etape('vérification bornes', () async {
      var rect = await windowManager.getBounds();
      bool tailleJuste(Rect r) =>
          (r.width - ecran.largeur).abs() <= 2 &&
          (r.height - ecran.hauteur).abs() <= 2;
      if (!tailleJuste(rect)) {
        await poserCadreExact();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        rect = await windowManager.getBounds();
      }
      bornes =
          '${rect.left.round()},${rect.top.round()} '
          '${rect.width.round()}x${rect.height.round()} '
          'dpr ${dprActuel()}';
      if (!tailleJuste(rect)) {
        erreurs.add(
          'bornes $bornes, attendu '
          '${ecran.largeur.round()}x${ecran.hauteur.round()}',
        );
        pleinEcran = false;
      }
    });
    // Jamais show puis focus. Sur Windows, show du plugin appelle
    // SetForegroundWindow même avec inactive. Affichage natif
    // SW_SHOWNOACTIVATE, puis blur seulement si déjà focalisée.
    await etape('affichage sans activation', () async {
      if (Platform.isWindows) {
        await _reaffirmerSortie(afficher: true);
      } else {
        await windowManager.show(inactive: true);
      }
      if (await windowManager.isFocused()) await windowManager.blur();
    });
    try {
      await DesktopMultiWindow.invokeMethod(
        0,
        'prete',
        jsonEncode({
          'pleinEcran': pleinEcran && erreurs.isEmpty,
          if (bornes != null) 'bornes': bornes,
          if (erreurs.isNotEmpty) 'erreur': erreurs.join(' · '),
        }),
      ).timeout(const Duration(seconds: 2));
    } catch (_) {
      // Régie, repli visible après délai.
    }
  });
  return true;
}
