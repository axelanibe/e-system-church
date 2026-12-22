import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Autosave brouillons formulaires, cache local chiffré.
/// Saisie gardée après pause de frappe, reprise à la réouverture,
/// effacée seulement après succès confirmé. Aucune perte plantage.
class BureauAutosave {
  BureauAutosave(this.id, this.champs);

  final String id;
  final Map<String, TextEditingController> champs;

  static const _coffre = FlutterSecureStorage();

  /// État visible, Sauvegardé heure, jamais écriture traînante.
  static final ValueNotifier<String> etat = ValueNotifier('');

  Timer? _delai;
  bool _restaure = false;
  bool _demarre = false;
  bool _sale = false;
  int _generation = 0;
  Future<void> _fileEcriture = Future<void>.value();

  String get _cle => 'bureau_brouillon_$id';

  /// Restaure le brouillon gardé, puis écoute chaque champ.
  Future<void> demarrer() async {
    if (_demarre) return;
    _demarre = true;
    // Écoute avant lecture, saisie pendant restauration jamais perdue.
    for (final champ in champs.values) {
      champ.addListener(_planifier);
    }
    try {
      final brut = await _coffre
          .read(key: _cle)
          .timeout(const Duration(milliseconds: 800));
      if (brut != null && brut.isNotEmpty) {
        final json = Map<String, dynamic>.from(jsonDecode(brut) as Map);
        final valeurs = Map<String, dynamic>.from(
          json['champs'] as Map? ?? const {},
        );
        valeurs.forEach((nom, valeur) {
          final champ = champs[nom];
          if (champ != null &&
              valeur is String &&
              valeur.isNotEmpty &&
              champ.text.isEmpty) {
            champ.text = valeur;
          }
        });
        _restaure = true;
        etat.value = 'Brouillon repris';
      }
    } catch (_) {
      // Cache illisible, formulaire de départ gardé.
    }
  }

  bool get restaure => _restaure;

  void _planifier() {
    _sale = true;
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 600), () {
      unawaited(_sauver());
    });
  }

  Future<void> _sauver() {
    final generation = _generation;
    final valeurs = {
      for (final entree in champs.entries) entree.key: entree.value.text,
    };
    _sale = false;
    _fileEcriture = _fileEcriture.then((_) async {
      if (generation != _generation) return;
      await _ecrire(valeurs, generation);
    });
    return _fileEcriture;
  }

  Future<void> _ecrire(Map<String, String> valeurs, int generation) async {
    try {
      await _coffre
          .write(
            key: _cle,
            value: jsonEncode({
              'modifieLe': DateTime.now().toIso8601String(),
              'champs': valeurs,
            }),
          )
          .timeout(const Duration(milliseconds: 800));
      if (generation != _generation) return;
      final heure = DateTime.now().toIso8601String().substring(11, 16);
      etat.value = 'Sauvegardé $heure';
    } catch (_) {
      etat.value = 'Sauvegarde locale indisponible';
    }
  }

  /// Succès confirmé seulement, brouillon effacé.
  Future<void> effacer() async {
    _generation++;
    _sale = false;
    _delai?.cancel();
    _fileEcriture = _fileEcriture.then((_) async {
      try {
        await _coffre.delete(key: _cle);
      } catch (_) {}
    });
    await _fileEcriture;
    etat.value = '';
  }

  void disposer() {
    _delai?.cancel();
    if (_sale) unawaited(_sauver());
    for (final champ in champs.values) {
      champ.removeListener(_planifier);
    }
  }
}
