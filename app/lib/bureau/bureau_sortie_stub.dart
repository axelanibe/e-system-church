import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'bureau_projection_modele.dart';

/// Journal diagnostic projection, visible régie, exportable.
/// Aucune donnée membre, écrans et étapes seulement.
class BureauJournalSortie {
  BureauJournalSortie._();

  static final BureauJournalSortie instance = BureauJournalSortie._();

  final ValueNotifier<List<String>> entrees = ValueNotifier(const []);

  void ajouter(String message) {
    final heure = DateTime.now().toIso8601String().substring(11, 19);
    final liste = [...entrees.value, '$heure $message'];
    entrees.value =
        liste.length > 80 ? liste.sublist(liste.length - 80) : liste;
  }

  String get texte => entrees.value.join('\n');
}

/// Fenêtre télévision ouverte, poignée d'envoi.
abstract class BureauFenetreSortie {
  Future<void> envoyer(BureauEtatSortie etat);
  Future<void> fermer();

  /// Résultat ouverture, plein écran confirmé ou repli visible.
  String get diagnostic;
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

Future<BureauFenetreSortie> ouvrirFenetreProgrammeDirect(
  BureauEtatSortie etat,
) async {
  throw UnsupportedError('Programme direct, logiciel natif seulement.');
}

/// Démarre la fenêtre télévision si ce processus est la sortie.
/// Retourne vrai quand la sortie a pris la main.
Future<bool> demarrerFenetreSortie(
  List<String> args,
  Widget Function(ValueListenable<BureauEtatSortie> etat) construire,
) async => false;
