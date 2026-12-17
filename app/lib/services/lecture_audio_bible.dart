import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import 'verset_du_jour.dart';

/// Lecture audio de la Bible, lot 6 puis WordProject.
/// En ligne, le chapitre Louis Segond 1910 ou King James est lu
/// par la voix professionnelle WordProject, même source que
/// CONNEXION PROPHÉTIQUE, données e-System Church séparées.
/// Sans réseau ou source indisponible, la voix du téléphone lit
/// le texte réel verset par verset. Autorisation écrite
/// WordProject demandée, réponse encore pendante.
abstract class LecteurAudioBible {
  /// Lit un texte. [onFin] est appelé quand la voix a fini.
  Future<void> parler(
    String texte, {
    required String langue,
    required void Function() onFin,
    double vitesse = 1,
  });

  /// Arrête la voix tout de suite.
  Future<void> arreter();
}

/// Pause exacte au milieu du verset, reprise au même point.
/// Retourne faux si la plateforme ne sait pas pauser, l'écran
/// arrête alors la voix et reprendra au début du verset.
abstract class LecteurPauseAudioBible extends LecteurAudioBible {
  Future<bool> pauseVoix();
  Future<void> reprendreVoix();
}

/// Voix du téléphone, implémentation réelle.
class VoixTelephoneBible implements LecteurPauseAudioBible {
  final FlutterTts _tts = FlutterTts();
  bool _configure = false;
  bool _pauseDemandee = false;
  bool _pauseExacte = false;
  String? _texteCourant;
  String _langueCourante = 'fr-FR';
  double _vitesseCourante = 1;
  void Function()? _onFinCourant;

  Future<void> _configurer() async {
    if (_configure) return;
    _configure = true;
    await _tts.awaitSpeakCompletion(true);
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
  }

  @override
  Future<void> parler(
    String texte, {
    required String langue,
    required void Function() onFin,
    double vitesse = 1,
  }) async {
    _texteCourant = texte;
    _langueCourante = langue;
    _vitesseCourante = vitesse;
    _onFinCourant = onFin;
    if (_pauseDemandee) return;
    await _configurer();
    if (_pauseDemandee) return;
    await _tts.setSpeechRate(0.5 * vitesse);
    await _tts.setLanguage(langue);
    if (_pauseDemandee) return;
    _tts.setCompletionHandler(onFin);
    _tts.setCancelHandler(() {});
    _tts.setErrorHandler((_) => onFin());
    await _tts.speak(texte);
  }

  @override
  Future<bool> pauseVoix() async {
    _pauseDemandee = true;
    try {
      final resultat = await _tts.pause();
      _pauseExacte = resultat == 1 || resultat == true;
      if (!_pauseExacte) {
        // Plateforme sans pause, silence immédiat quand même.
        await _tts.stop();
      }
      return _pauseExacte;
    } on MissingPluginException {
      _pauseExacte = false;
      return false;
    }
  }

  @override
  Future<void> reprendreVoix() async {
    _pauseDemandee = false;
    final texte = _texteCourant;
    final onFin = _onFinCourant;
    if (texte == null || onFin == null) return;
    if (_pauseExacte) {
      _pauseExacte = false;
      // Web et iOS, speak reprend la phrase pausée au même point.
      await parler(
        texte,
        langue: _langueCourante,
        vitesse: _vitesseCourante,
        onFin: onFin,
      );
      return;
    }
    await parler(
      texte,
      langue: _langueCourante,
      vitesse: _vitesseCourante,
      onFin: onFin,
    );
  }

  @override
  Future<void> arreter() async {
    _pauseDemandee = false;
    _pauseExacte = false;
    _texteCourant = null;
    _onFinCourant = null;
    try {
      await _tts.stop();
    } on MissingPluginException {
      // Voix absente sur cette plateforme, rien à arrêter.
    }
  }
}

/// Lecteur chapitre entier, voix professionnelle.
abstract class LecteurChapitreAudioBible extends LecteurPauseAudioBible {
  /// Démarre le chapitre. Retourne faux si la source échoue,
  /// l'écran bascule alors sur la voix du téléphone.
  Future<bool> lireChapitre({
    required String codeLivre,
    required int chapitre,
    required String version,
    required int depuisVerset,
    required int totalVersets,
    required double vitesse,
    required void Function(int verset) onVerset,
    required void Function() onFin,
  });

  Future<void> pauseChapitre();
  Future<void> reprendreChapitre();
  Future<void> definirVitesseChapitre(double vitesse);
}

/// Adresse WordProject du chapitre, patron vérifié en direct.
/// Français code 7, anglais code 1, livre 1 à 66.
String? urlAudioWordProject({
  required String codeLivre,
  required int chapitre,
  required String version,
}) {
  final index = codesCanonBible.indexOf(codeLivre.toUpperCase());
  if (index < 0 || chapitre < 1) return null;
  final langue = version == 'kjv' ? 1 : 7;
  return 'https://www.wordproaudio.net/bibles/app/audio/'
      '$langue/${index + 1}/$chapitre.mp3';
}

/// Verset estimé depuis la position du chapitre entier.
/// WordProject ne fournit aucun repère par verset, le suivi
/// reste proportionnel et ne prétend pas une synchronisation.
int versetEstimeAudio(Duration position, Duration? duree, int total) {
  if (total <= 1 || duree == null || duree.inMilliseconds <= 0) return 1;
  final fraction = (position.inMilliseconds / duree.inMilliseconds).clamp(
    0.0,
    1.0,
  );
  return (fraction * total).floor().clamp(0, total - 1) + 1;
}

/// WordProject en ligne, voix du téléphone en repli.
class LecteurAudioBibleWordProject extends VoixTelephoneBible
    implements LecteurChapitreAudioBible {
  LecteurAudioBibleWordProject({AudioPlayer? lecteur})
    : _lecteur = lecteur ?? AudioPlayer();

  final AudioPlayer _lecteur;
  StreamSubscription<Duration>? _abonnementPosition;
  StreamSubscription<PlayerState>? _abonnementEtat;
  bool _finSignalee = false;
  bool _pauseChapitreDemandee = false;

  @override
  Future<bool> lireChapitre({
    required String codeLivre,
    required int chapitre,
    required String version,
    required int depuisVerset,
    required int totalVersets,
    required double vitesse,
    required void Function(int verset) onVerset,
    required void Function() onFin,
  }) async {
    final url = urlAudioWordProject(
      codeLivre: codeLivre,
      chapitre: chapitre,
      version: version,
    );
    if (url == null || totalVersets < 1) return false;
    _finSignalee = false;
    _pauseChapitreDemandee = false;
    await _annulerAbonnements();
    try {
      // Aucun mode CORS anonyme, WordProject ne renvoie aucun
      // en-tête CORS et le navigateur bloque alors le MP3.
      final duree = await _lecteur
          .setUrl(url)
          .timeout(const Duration(seconds: 20));
      await _lecteur.setSpeed(vitesse);
      if (depuisVerset > 1 && duree != null && duree.inMilliseconds > 0) {
        final fraction = (depuisVerset - 1) / totalVersets;
        await _lecteur.seek(
          Duration(milliseconds: (duree.inMilliseconds * fraction).round()),
        );
      }
      var dernierVerset = depuisVerset.clamp(1, totalVersets);
      onVerset(dernierVerset);
      _abonnementPosition = _lecteur.positionStream.listen((position) {
        final verset = versetEstimeAudio(
          position,
          _lecteur.duration ?? duree,
          totalVersets,
        );
        if (verset != dernierVerset) {
          dernierVerset = verset;
          onVerset(verset);
        }
      });
      _abonnementEtat = _lecteur.playerStateStream.listen((etat) {
        if (etat.processingState == ProcessingState.completed &&
            !_finSignalee) {
          _finSignalee = true;
          onFin();
        }
      });
      // play() ne se termine qu'à la pause ou à la fin sur
      // plusieurs plateformes. Ne jamais l'attendre, sinon
      // l'écran croit encore au repli voix et la pause touche
      // la mauvaise source, le son continue jusqu'au bout.
      unawaited(
        _lecteur.play().catchError((Object _) {
          if (!_finSignalee) {
            _finSignalee = true;
            onFin();
          }
        }),
      );
      if (_pauseChapitreDemandee) await _lecteur.pause();
      return true;
    } catch (_) {
      await _annulerAbonnements();
      try {
        await _lecteur.stop();
      } catch (_) {
        // Repli voix du téléphone, rien à signaler au fidèle.
      }
      return false;
    }
  }

  @override
  Future<void> pauseChapitre() async {
    _pauseChapitreDemandee = true;
    await _lecteur.pause();
  }

  @override
  Future<void> reprendreChapitre() async {
    _pauseChapitreDemandee = false;
    unawaited(_lecteur.play().catchError((Object _) {}));
  }

  @override
  Future<void> definirVitesseChapitre(double vitesse) =>
      _lecteur.setSpeed(vitesse);

  Future<void> _annulerAbonnements() async {
    await _abonnementPosition?.cancel();
    await _abonnementEtat?.cancel();
    _abonnementPosition = null;
    _abonnementEtat = null;
  }

  @override
  Future<void> arreter() async {
    _finSignalee = true;
    _pauseChapitreDemandee = false;
    await _annulerAbonnements();
    try {
      await _lecteur.stop();
    } catch (_) {
      // Source déjà arrêtée, voix du téléphone arrêtée ensuite.
    }
    await super.arreter();
  }
}
