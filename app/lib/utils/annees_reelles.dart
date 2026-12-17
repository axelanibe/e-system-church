import '../models/contribution.dart';
import '../services/api_service.dart';

/// Années réelles proposées dans les sélecteurs (dépôt SYCEBNL,
/// attestations, attestations annuelles).
///
/// Union de trois sources, aucune année retirée :
/// les années des contributions réelles de l'église, l'année
/// courante et l'année déjà sélectionnée. Les années connues des
/// chargements précédents ([anneesConnues]) restent dans l'union,
/// même si un chargement ultérieur renvoie moins de contributions
/// ou échoue. Résultat trié en ordre croissant, sans doublon.
List<int> anneesReelles({
  required Iterable<int> anneesContributions,
  required int anneeCourante,
  required int anneeSelectionnee,
  Iterable<int> anneesConnues = const [],
}) {
  final annees = <int>{
    ...anneesConnues,
    ...anneesContributions,
    anneeCourante,
    anneeSelectionnee,
  }.toList()
    ..sort();
  return annees;
}

/// Années présentes dans des contributions réelles, d'après la date
/// affichée de chacune (date de contribution, sinon création).
Set<int> anneesDesContributions(Iterable<Contribution> contributions) {
  return {
    for (final contribution in contributions)
      if (contribution.dateAffichee != null) contribution.dateAffichee!.year,
  };
}

/// Charge les années des contributions réelles de l'église active.
/// En cas d'échec, renvoie un ensemble vide : l'appelant garde ses
/// années connues, l'année courante et la sélection, sans retrait.
Future<Set<int>> chargerAnneesContributions(ApiService api) async {
  try {
    final page = await api.getContributions();
    return anneesDesContributions(page.contributions);
  } catch (_) {
    return const {};
  }
}
