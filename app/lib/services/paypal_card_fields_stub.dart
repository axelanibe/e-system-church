import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Repli hors web, Android compris. Cadres visuels désactivés
/// seulement, aucune saisie carte dans Flutter. La carte
/// enregistrée reste payable par le serveur.
class PaypalCardFieldsController {
  bool get disponible => false;
  bool get pret => false;

  Future<void> preparer({
    required String clientId,
    String? environnement,
    String? userIdToken,
    required bool vaultSeulement,
    required Future<String> Function() creer,
    required Future<void> Function(String id, bool vault) approuve,
    required void Function(Object erreur) erreur,
  }) async {
    throw StateError('Nouvelle carte indisponible pour le moment.');
  }

  Future<void> soumettre() async {
    throw StateError('Nouvelle carte indisponible pour le moment.');
  }

  void dispose() {}

  /// Cadre désactivé, même forme que le champ hébergé web.
  Widget champ(String type) {
    final texte = switch (type) {
      'name' => 'Nom sur la carte',
      'number' => '1234 1234 1234 1234',
      'expiry' => 'MM/AA',
      _ => 'CVC',
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          texte,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ),
    );
  }
}
