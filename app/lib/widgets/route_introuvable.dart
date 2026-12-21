import 'package:flutter/material.dart';

/// Retour visible quand un fragment web ne correspond à aucune
/// route autorisée pour le rôle courant. Aucun détail sensible.
void signalerRouteIntrouvable(BuildContext context) {
  final messager = ScaffoldMessenger.maybeOf(context);
  if (messager == null) return;
  messager.clearSnackBars();
  messager.showSnackBar(
    const SnackBar(
      content: Text('Lien introuvable'),
      duration: Duration(seconds: 3),
    ),
  );
}

bool fragmentRouteNonVide(String fragment) {
  final valeur = fragment.trim();
  return valeur.isNotEmpty && valeur != '#' && valeur != '#/';
}
