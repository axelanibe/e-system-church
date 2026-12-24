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
    required this.libellePossessif,
    required this.libelleOuverture,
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
  final String libellePossessif;
  final String libelleOuverture;
  final String nomComplet;
  final String nomLieu;
  final String dirigeant;
  final String gouvernance;
  final List<String> fonctionsRacine;
  final List<String> fonctionsSatellite;

  bool get estEglise => type == 'eglise';
  bool get estMouvement => type == 'mouvement';
  bool get estCellule => type == 'cellule_association';

  String get libelleCourt => switch (type) {
    'mouvement' => 'Mouvement',
    'cellule_association' => 'Cellule',
    _ => 'Église',
  };
  String get libellePluriel => switch (type) {
    'mouvement' => 'Mouvements',
    'cellule_association' => 'Cellules',
    _ => 'Églises',
  };
  String get libellePresDeMoi => '$libellePluriel près de moi';
  String get libelleVie => switch (type) {
    'mouvement' => 'Vie du mouvement',
    'cellule_association' => 'Vie de la cellule',
    _ => 'Vie de l’église',
  };
  String get libelleLieu => estEglise ? 'Temple' : 'Siège';
  String get libelleCode => estEglise ? 'Code église' : 'Code organisation';
  String get libelleMembre => estEglise ? 'Fidèle' : 'Membre';
  String get libelleCodeMembre => estEglise ? 'Code fidèle' : 'Code membre';
  String get libelleSatellite => estEglise ? 'Annexe' : 'Satellite';
  String get libelleSatellites => estEglise ? 'Mes annexes' : 'Mes satellites';
  String get libelleNouveauSatellite =>
      estEglise ? 'Nouvelle annexe' : 'Nouveau satellite';
  String get libelleAucunSatellite =>
      estEglise ? 'Aucune annexe.' : 'Aucun satellite.';
  String get libelleCreationSatellite =>
      estEglise ? 'Créer une annexe' : 'Créer un satellite';
  String get libelleCreerSatellite =>
      estEglise ? 'Créer l’annexe' : 'Créer le satellite';
  String get libelleSatelliteCree =>
      estEglise ? 'Annexe créée' : 'Satellite créé';
  String get libelleNomSatellite =>
      estEglise ? 'Nom de l’église *' : 'Nom du satellite *';
  String get libelleCodeSatellite =>
      estEglise ? 'Code de l’annexe' : 'Code du satellite';
  String get libelleAdmin => switch (type) {
    'mouvement' => 'Admin du mouvement',
    'cellule_association' => 'Admin de la cellule',
    _ => 'Admin d’église',
  };
  String get libelleParametres => switch (type) {
    'mouvement' => 'Paramètres du mouvement',
    'cellule_association' => 'Paramètres de la cellule',
    _ => 'Paramètres de l’église',
  };
  String get libelleEntiere => switch (type) {
    'mouvement' => 'Mouvement entier',
    'cellule_association' => 'Cellule entière',
    _ => 'Église entière',
  };
  String get libelleSuppression => switch (type) {
    'mouvement' => 'Désactiver ou supprimer le mouvement',
    'cellule_association' => 'Désactiver ou supprimer la cellule',
    _ => 'Désactiver ou supprimer l’église',
  };
  String get libelleAucuneVisible => switch (type) {
    'mouvement' => 'Aucun mouvement visible ici. Élargis la recherche.',
    'cellule_association' =>
      'Aucune cellule visible ici. Élargis la recherche.',
    _ => 'Aucune église visible ici. Élargis la recherche.',
  };
  String get libelleContactNonConsenti => switch (type) {
    'mouvement' => 'Contact public non consenti par ce mouvement.',
    'cellule_association' => 'Contact public non consenti par cette cellule.',
    _ => 'Contact public non consenti par cette église.',
  };
  String get libelleFinancesAcces => switch (type) {
    'mouvement' => 'Votre rôle ne donne pas accès aux finances du mouvement.',
    'cellule_association' =>
      'Votre rôle ne donne pas accès aux finances de la cellule.',
    _ => 'Votre rôle ne donne pas accès aux finances de l’église.',
  };
  String get libelleProgrammesPublies => switch (type) {
    'mouvement' => 'Programmes publiés par le mouvement',
    'cellule_association' => 'Programmes publiés par la cellule',
    _ => 'Programmes publiés par l’église',
  };
  String get libelleToute => switch (type) {
    'mouvement' => 'Tout le mouvement, grâce 30 jours',
    'cellule_association' => 'Toute la cellule, grâce 30 jours',
    _ => 'Toute l’église, grâce 30 jours',
  };
  String get libelleProfil => switch (type) {
    'mouvement' => 'Modifier le profil du mouvement',
    'cellule_association' => 'Modifier le profil de la cellule',
    _ => 'Modifier le profil de l’église',
  };
  String get libelleNom => switch (type) {
    'mouvement' => 'Nom du mouvement *',
    'cellule_association' => 'Nom de la cellule *',
    _ => 'Nom de l’église *',
  };
  String get libelleRoleDans => switch (type) {
    'mouvement' => 'Rôle dans le mouvement',
    'cellule_association' => 'Rôle dans la cellule',
    _ => 'Rôle dans l’église',
  };
  String get libelleSousTutellePluriel => switch (type) {
    'mouvement' => 'Satellites sous tutelle',
    'cellule_association' => 'Satellites sous tutelle',
    _ => 'Églises sous tutelle',
  };
  String get libelleAlertesSatellites =>
      estEglise ? 'Alertes des annexes' : 'Alertes des satellites';
  String get libelleOffrirRacine => switch (type) {
    'mouvement' => 'Offrir au mouvement racine',
    'cellule_association' => 'Offrir à la cellule racine',
    _ => 'Offrir à l’église mère racine',
  };
  String get libelleGroupe => switch (type) {
    'mouvement' => 'Groupe du mouvement',
    'cellule_association' => 'Groupe de la cellule',
    _ => 'Groupe d’église',
  };
  String get libelleTousMembres => switch (type) {
    'mouvement' => 'Tous les membres du mouvement',
    'cellule_association' => 'Tous les membres de la cellule',
    _ => 'Tous les membres de l’église',
  };
  String get libelleChoisissezMembre => switch (type) {
    'mouvement' => 'Choisissez un membre de votre mouvement.',
    'cellule_association' => 'Choisissez un membre de votre cellule.',
    _ => 'Choisissez un membre de votre église.',
  };
  String get libelleAucunMembre => switch (type) {
    'mouvement' => 'Aucun membre dans votre mouvement.',
    'cellule_association' => 'Aucun membre dans votre cellule.',
    _ => 'Aucun membre dans votre église.',
  };
  String get libelleConservee => switch (type) {
    'mouvement' => 'Votre compte seulement, mouvement conservé',
    'cellule_association' => 'Votre compte seulement, cellule conservée',
    _ => 'Votre compte seulement, église conservée',
  };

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
  libellePossessif: 'Mon église',
  libelleOuverture: 'Ouvrir mon église',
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
  libellePossessif: 'Mon mouvement',
  libelleOuverture: 'Ouvrir mon mouvement',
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
  libellePossessif: 'Ma cellule',
  libelleOuverture: 'Ouvrir ma cellule',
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
