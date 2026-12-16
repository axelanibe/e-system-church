import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Lecture audio de la Bible par la voix du téléphone, lot 6.
/// Aucun audio pro, aucun fichier inventé : le texte réel du
/// chapitre est lu verset par verset par la synthèse vocale de
/// l'appareil, en français pour la Louis Segond 1910 et en
/// anglais pour la King James. Compatible web, Android et
/// iOS 15.5 par flutter_tts.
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

/// Voix du téléphone, implémentation réelle.
class VoixTelephoneBible implements LecteurAudioBible {
  final FlutterTts _tts = FlutterTts();
  bool _configure = false;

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
    await _configurer();
    await _tts.setSpeechRate(0.5 * vitesse);
    await _tts.setLanguage(langue);
    _tts.setCompletionHandler(onFin);
    _tts.setCancelHandler(() {});
    _tts.setErrorHandler((_) => onFin());
    await _tts.speak(texte);
  }

  @override
  Future<void> arreter() async {
    try {
      await _tts.stop();
    } on MissingPluginException {
      // Voix absente sur cette plateforme, rien à arrêter.
    }
  }
}
