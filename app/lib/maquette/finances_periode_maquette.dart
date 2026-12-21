import '../models/contribution.dart';
import '../utils/periodes.dart';
import 'filtre_deroulant_maquette.dart';

/// Période finances de la maquette exacte.
///
/// Toutes les périodes, ou une année, ou un mois. La valeur
/// tous garde tout, yAAAA garde l'année, mAAAA-MM garde le mois.
/// Combinable avec le filtre Type, total de la période affichée.
const String periodeToutesMaquette = 'tous';

/// Bornes serveur de la période, premier et dernier jour.
/// Toutes les périodes donne des bornes nulles.
({String? from, String? to}) bornesPeriodeFinancesMaquette(String periode) {
  String jour(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  if (periode.startsWith('y')) {
    final annee = int.tryParse(periode.substring(1));
    if (annee == null) return (from: null, to: null);
    return (from: jour(DateTime(annee)), to: jour(DateTime(annee, 12, 31)));
  }
  if (periode.startsWith('m')) {
    final parties = periode.substring(1).split('-');
    final annee = int.tryParse(parties.first);
    final mois = parties.length > 1 ? int.tryParse(parties[1]) : null;
    if (annee == null || mois == null) return (from: null, to: null);
    return (
      from: jour(DateTime(annee, mois)),
      to: jour(DateTime(annee, mois + 1, 0)),
    );
  }
  return (from: null, to: null);
}

/// Options Mois / Année depuis les dates réelles des écritures.
/// Années décroissantes, mois décroissants dans chaque année.
/// Mois courant toujours proposé, aucun mois inventé.
List<OptionFiltreMaquette<String>> optionsPeriodeFinancesMaquette(
  Iterable<Contribution> contributions, {
  Iterable<String> periodesReelles = const [],
}) {
  final annees = <String>{};
  final moisParAnnee = <String, Set<String>>{};
  final maintenant = DateTime.now();
  final moisCourant =
      '${maintenant.year}-${maintenant.month.toString().padLeft(2, '0')}';
  annees.add('${maintenant.year}');
  moisParAnnee['${maintenant.year}'] = {moisCourant};
  for (final periode in periodesReelles) {
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(periode)) continue;
    final annee = periode.substring(0, 4);
    annees.add(annee);
    moisParAnnee.putIfAbsent(annee, () => <String>{}).add(periode);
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
