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

  String get _cle => 'bureau_brouillon_$id';

  /// Restaure le brouillon gardé, puis écoute chaque champ.
  Future<void> demarrer() async {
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
          if (champ != null && valeur is String && valeur.isNotEmpty) {
            champ.text = valeur;
          }
        });
        _restaure = true;
        etat.value = 'Brouillon repris';
      }
    } catch (_) {
      // Cache illisible, formulaire de départ gardé.
    }
    for (final champ in champs.values) {
      champ.addListener(_planifier);
    }
  }

  bool get restaure => _restaure;

  void _planifier() {
    _delai?.cancel();
    _delai = Timer(const Duration(milliseconds: 600), () {
      unawaited(_sauver());
    });
  }

  Future<void> _sauver() async {
    try {
      await _coffre
          .write(
            key: _cle,
            value: jsonEncode({
              'modifieLe': DateTime.now().toIso8601String(),
              'champs': {
                for (final entree in champs.entries)
                  entree.key: entree.value.text,
              },
            }),
          )
          .timeout(const Duration(milliseconds: 800));
      final heure = DateTime.now().toIso8601String().substring(11, 16);
      etat.value = 'Sauvegardé $heure';
    } catch (_) {
      etat.value = 'Sauvegarde locale indisponible';
    }
  }

  /// Succès confirmé seulement, brouillon effacé.
  Future<void> effacer() async {
    _delai?.cancel();
    try {
      await _coffre.delete(key: _cle);
    } catch (_) {}
    etat.value = '';
  }

  void disposer() {
    _delai?.cancel();
    for (final champ in champs.values) {
      champ.removeListener(_planifier);
    }
  }
}
