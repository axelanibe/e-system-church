/// Organisations chrétiennes, configurations séparées côté client.
/// Le serveur reste source de vérité, prix et isolation compris.
/// Église inchangée. Mouvement, Leader seul, bureau, secrétariat,
/// responsables. Cellule, Bureau national, Président, Vice-président,
/// secrétariat, responsables. Satellite cellule, président simple.
class OrganisationConfig {
  const OrganisationConfig({
    required this.type,
    required this.libelle,
    required this.libelleCreation,
    required this.libelleBoutonCreation,
    required this.nomComplet,
    required this.nomLieu,
    required this.dirigeant,
    required this.gouvernance,
    required this.fonctionsRacine,
    required this.fonctionsSatellite,
  });

  final String type;
  final String libelle;
  final String libelleCreation;
  final String libelleBoutonCreation;
  final String nomComplet;
  final String nomLieu;
  final String dirigeant;
  final String gouvernance;
  final List<String> fonctionsRacine;
  final List<String> fonctionsSatellite;

  bool get estEglise => type == 'eglise';

  String libelleNiveau(String niveau) {
    if (niveau == 'satellite') {
      return estEglise ? 'Annexe' : 'Satellite';
    }
    return switch (type) {
      'mouvement' => 'Mouvement',
      'cellule_association' => 'Bureau national',
      _ => 'Église mère',
    };
  }

  String dirigeantPourNiveau(String niveau) {
    if (type == 'mouvement' && niveau == 'satellite') {
      return 'Responsable du satellite';
    }
    return dirigeant;
  }
}

const organisationEglise = OrganisationConfig(
  type: 'eglise',
  libelle: 'Église',
  libelleCreation: 'Créer une église',
  libelleBoutonCreation: 'Créer mon église',
  nomComplet: 'Nom complet du ministère',
  nomLieu: 'Nom du temple',
  dirigeant: 'Pasteur Principal',
  gouvernance: 'Conseil de l’église, collège pastoral, secrétariat',
  fonctionsRacine: [
    'Pasteur Principal',
    'Pasteur',
    'Ancien',
    'Diacre',
    'Diaconesse',
    'Intercesseur',
    'Chantre',
    'Responsable',
    'Secrétaire',
    'Trésorier',
    'Leader',
    'Membre',
    'Aucun',
  ],
  fonctionsSatellite: [
    'Pasteur Principal',
    'Pasteur',
    'Ancien',
    'Diacre',
    'Diaconesse',
    'Intercesseur',
    'Chantre',
    'Responsable',
    'Secrétaire',
    'Trésorier',
    'Leader',
    'Membre',
    'Aucun',
  ],
);

const organisationMouvement = OrganisationConfig(
  type: 'mouvement',
  libelle: 'Mouvement',
  libelleCreation: 'Créer un mouvement',
  libelleBoutonCreation: 'Créer mon mouvement',
  nomComplet: 'Nom complet du mouvement',
  nomLieu: 'Nom du siège',
  dirigeant: 'Leader',
  gouvernance: 'Leader seul, bureau, secrétariat, responsables',
  fonctionsRacine: ['Leader', 'Secrétaire', 'Responsable', 'Membre', 'Aucun'],
  fonctionsSatellite: ['Responsable', 'Secrétaire', 'Membre', 'Aucun'],
);

const organisationCellule = OrganisationConfig(
  type: 'cellule_association',
  libelle: 'Cellule ou association',
  libelleCreation: 'Créer une cellule',
  libelleBoutonCreation: 'Créer ma cellule',
  nomComplet: 'Nom complet de la cellule',
  nomLieu: 'Nom du siège',
  dirigeant: 'Président',
  gouvernance:
      'Bureau national, Président, Vice-président, secrétariat, responsables',
  fonctionsRacine: [
    'Président',
    'Vice-président',
    'Secrétaire',
    'Responsable',
    'Membre',
    'Aucun',
  ],
  fonctionsSatellite: [
    'Président',
    'Secrétaire',
    'Responsable',
    'Membre',
    'Aucun',
  ],
);

const organisationsChretiennes = [
  organisationEglise,
  organisationMouvement,
  organisationCellule,
];

OrganisationConfig organisationConfig(String? type) {
  return switch (type) {
    'mouvement' => organisationMouvement,
    'cellule_association' => organisationCellule,
    _ => organisationEglise,
  };
}

String libelleTypeOrganisation(String? type) =>
    organisationConfig(type).libelle;

String libelleNiveauOrganisation(String? type, String? niveau) =>
    organisationConfig(type).libelleNiveau(niveau ?? 'racine');
