import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'bureau_projection_modele.dart';

/// Fenêtre télévision ouverte, poignée d'envoi.
abstract class BureauFenetreSortie {
  Future<void> envoyer(BureauEtatSortie etat);
  Future<void> fermer();
}

/// Vrai seulement sur le logiciel natif bureau.
bool get sortieDoubleEcranPossible => false;

Future<List<BureauEcranSortie>> ecransSortie() async => const [];

Future<BureauFenetreSortie> ouvrirFenetreSortie(
  BureauEcranSortie ecran,
  BureauEtatSortie etat,
) async {
  throw UnsupportedError('Double écran, logiciel natif seulement.');
}

/// Démarre la fenêtre télévision si ce processus est la sortie.
/// Retourne vrai quand la sortie a pris la main.
Future<bool> demarrerFenetreSortie(
  List<String> args,
  Widget Function(ValueListenable<BureauEtatSortie> etat) construire,
) async => false;
