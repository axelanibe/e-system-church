/// Cadre de préparation financière par pays. Libellés et sources
/// officielles vérifiées le 13 décembre 2026 seulement, aucun
/// détail fiscal inventé. Export de préparation, dépôt sur le
/// portail officiel par l'église.
class ModeleFinancier {
  const ModeleFinancier(this.code, this.titre, this.preparation, this.source);
  final String code;
  final String titre;
  final String preparation;
  final String source;
}

const modelesFinanciers = <ModeleFinancier>[
  ModeleFinancier('sycebnl', 'SYCEBNL, Côte d’Ivoire et UEMOA',
      'Préparation SYCEBNL existante, bilan, recettes, dépenses et pièces.',
      'SYCEBNL en place dans e-System Church, vérifié le 13 décembre 2026.'),
  ModeleFinancier('canada_t3010', 'Canada, T3010',
      'Préparation des chiffres et des états financiers pour le T3010. Dépôt en ligne par l’église.',
      'Source officielle canada.ca, T3010, vérifiée le 13 décembre 2026.'),
  ModeleFinancier('france_comptes', 'France, comptes annuels',
      'Préparation des comptes annuels, inventaire et budget. Trois exercices gardés.',
      'Source officielle service-public.fr, association cultuelle, vérifiée le 13 décembre 2026.'),
  ModeleFinancier('royaume_uni_annual_return', 'Royaume-Uni, annual return',
      'Préparation de l’annual return, des comptes et du rapport. Échéance de dix mois, seuil de 25 000 livres nommé par la source.',
      'Source officielle gov.uk, annual return, vérifiée le 13 décembre 2026.'),
  ModeleFinancier('etats_unis_eglise', 'États-Unis, église dispensée du Form 990',
      'Rapport interne de préparation. Église dispensée du Form 990 selon la source.',
      'Source officielle vérifiée le 13 décembre 2026, église dispensée du Form 990.'),
  ModeleFinancier('generique', 'Modèle générique, autres pays',
      'Bilan, recettes, dépenses et pièces. Aucune règle fiscale du pays ajoutée sans source officielle vérifiée.',
      'Cadre générique e-System Church, aucune source fiscale du pays branchée.'),
];

const _uemoa = {'CI', 'SN', 'ML', 'BF', 'NE', 'TG', 'BJ', 'GW'};

/// Modèle proposé selon le pays stocké dans l'identité.
String modeleFinancierPropose(String? isoPays) {
  final iso = (isoPays ?? '').toUpperCase();
  if (_uemoa.contains(iso)) return 'sycebnl';
  switch (iso) {
    case 'CA':
      return 'canada_t3010';
    case 'FR':
      return 'france_comptes';
    case 'GB':
      return 'royaume_uni_annual_return';
    case 'US':
      return 'etats_unis_eglise';
    default:
      return 'generique';
  }
}

ModeleFinancier modeleFinancierParCode(String? code) =>
    modelesFinanciers.firstWhere((m) => m.code == code,
        orElse: () => modelesFinanciers.last);
