import '../models/contribution.dart';
import '../utils/periodes.dart';
import 'filtre_deroulant_maquette.dart';

/// Période finances de la maquette exacte.
///
/// Toutes les périodes, ou une année, ou un mois. La valeur
/// tous garde tout, yAAAA garde l'année, mAAAA-MM garde le mois.
/// Combinable avec le filtre Type, total de la période affichée.
const String periodeToutesMaquette = 'tous';

/// Options Mois / Année depuis les dates réelles des écritures.
/// Années décroissantes, mois décroissants dans chaque année.
List<OptionFiltreMaquette<String>> optionsPeriodeFinancesMaquette(
  Iterable<Contribution> contributions,
) {
  final annees = <String>{};
  final moisParAnnee = <String, Set<String>>{};
  // Mois et années toujours proposés, même sans écriture.
  final maintenant = DateTime.now();
  for (var decalage = 0; decalage < 3; decalage++) {
    final annee = '${maintenant.year - decalage}';
    annees.add(annee);
    moisParAnnee[annee] = {
      for (var mois = 1; mois <= 12; mois++)
        '$annee-${mois.toString().padLeft(2, '0')}',
    };
  }
  for (final contribution in contributions) {
    final date = contribution.dateAffichee?.toLocal();
    if (date == null) continue;
    final annee = '${date.year}';
    final mois = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    annees.add(annee);
    moisParAnnee.putIfAbsent(annee, () => <String>{}).add(mois);
  }
  final anneesTriees = annees.toList()..sort((a, b) => b.compareTo(a));
  final options = <OptionFiltreMaquette<String>>[
    const OptionFiltreMaquette(
      valeur: periodeToutesMaquette,
      libelle: 'Toutes les périodes',
    ),
  ];
  for (final annee in anneesTriees) {
    options.add(
      OptionFiltreMaquette(valeur: 'y$annee', libelle: 'Année $annee'),
    );
    final mois =
        (moisParAnnee[annee] ?? const <String>{}).toList()
          ..sort((a, b) => b.compareTo(a));
    for (final ym in mois) {
      final numeroMois = int.tryParse(ym.substring(5, 7)) ?? 1;
      options.add(
        OptionFiltreMaquette(
          valeur: 'm$ym',
          libelle: '${nomsMoisFr[numeroMois - 1]} $annee',
        ),
      );
    }
  }
  return options;
}

/// Vrai quand l'écriture tombe dans la période choisie.
bool contributionDansPeriodeMaquette(
  Contribution contribution,
  String periode,
) {
  if (periode == periodeToutesMaquette) return true;
  final date = contribution.dateAffichee?.toLocal();
  if (date == null) return false;
  if (periode.startsWith('y')) {
    return '${date.year}' == periode.substring(1);
  }
  if (periode.startsWith('m')) {
    final mois = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    return mois == periode.substring(1);
  }
  return true;
}

/// Libellé court de la période, Toutes pour toutes les périodes.
String libellePeriodeFinancesMaquette(
  String periode,
  List<OptionFiltreMaquette<String>> options,
) {
  for (final option in options) {
    if (option.valeur == periode) {
      return option.libelle == 'Toutes les périodes'
          ? 'Toutes'
          : option.libelle;
    }
  }
  return '';
}

/// Total des écritures affichées, période et type déjà filtrés.
int totalContributionsMaquette(Iterable<Contribution> contributions) {
  var total = 0;
  for (final contribution in contributions) {
    total += contribution.amountFcfa;
  }
  return total;
}
