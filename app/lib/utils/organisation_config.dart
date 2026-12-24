/// Organisations chrétiennes, configurations séparées côté client.
/// Le serveur reste source de vérité, prix et isolation compris.
/// Église inchangée. Mouvement, Leader seul, bureau, secrétariat,
/// responsables. Cellule simple locale, Président, responsables, réunions.
/// Association, Bureau national, Président, Vice-président,
/// secrétariat, responsables. Cellule simple locale, Président,
/// responsables, réunions. Association, Bureau national, satellites
/// à président simple.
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
    required this.peutAvoirSatellites,
    required this.prefixeCodeMembre,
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
  final bool peutAvoirSatellites;
  final String prefixeCodeMembre;

  bool get estEglise => type == 'eglise';
  bool get estMouvement => type == 'mouvement';
  bool get estCellule => type == 'cellule';
  bool get estAssociation => type == 'association';

  String get libelleCourt => switch (type) {
    'mouvement' => 'Mouvement',
    'cellule' => 'Cellule',
    'association' => 'Association',
    _ => 'Église',
  };
  String get libellePluriel => switch (type) {
    'mouvement' => 'Mouvements',
    'cellule' => 'Cellules',
    'association' => 'Associations',
    _ => 'Églises',
  };
  String get libellePresDeMoi => '$libellePluriel près de moi';
  String get libelleVie => switch (type) {
    'mouvement' => 'Vie du mouvement',
    'cellule' => 'Vie de la cellule',
    'association' => 'Vie de l’association',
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
    'cellule' => 'Admin de la cellule',
    'association' => 'Admin de l’association',
    _ => 'Admin d’église',
  };
  String get libelleParametres => switch (type) {
    'mouvement' => 'Paramètres du mouvement',
    'cellule' => 'Paramètres de la cellule',
    'association' => 'Paramètres de l’association',
    _ => 'Paramètres de l’église',
  };
  String get libelleEntiere => switch (type) {
    'mouvement' => 'Mouvement entier',
    'cellule' => 'Cellule entière',
    'association' => 'Association entière',
    _ => 'Église entière',
  };
  String get libelleSuppression => switch (type) {
    'mouvement' => 'Désactiver ou supprimer le mouvement',
    'cellule' => 'Désactiver ou supprimer la cellule',
    'association' => 'Désactiver ou supprimer l’association',
    _ => 'Désactiver ou supprimer l’église',
  };
  String get libelleAucuneVisible => switch (type) {
    'mouvement' => 'Aucun mouvement visible ici. Élargis la recherche.',
    'cellule' => 'Aucune cellule visible ici. Élargis la recherche.',
    'association' => 'Aucune association visible ici. Élargis la recherche.',
    _ => 'Aucune église visible ici. Élargis la recherche.',
  };
  String get libelleContactNonConsenti => switch (type) {
    'mouvement' => 'Contact public non consenti par ce mouvement.',
    'cellule' => 'Contact public non consenti par cette cellule.',
    'association' => 'Contact public non consenti par cette association.',
    _ => 'Contact public non consenti par cette église.',
  };
  String get libelleFinancesAcces => switch (type) {
    'mouvement' => 'Votre rôle ne donne pas accès aux finances du mouvement.',
    'cellule' => 'Votre rôle ne donne pas accès aux finances de la cellule.',
    'association' =>
      'Votre rôle ne donne pas accès aux finances de l’association.',
    _ => 'Votre rôle ne donne pas accès aux finances de l’église.',
  };
  String get libelleProgrammesPublies => switch (type) {
    'mouvement' => 'Programmes publiés par le mouvement',
    'cellule' => 'Programmes publiés par la cellule',
    'association' => 'Programmes publiés par l’association',
    _ => 'Programmes publiés par l’église',
  };
  String get libelleToute => switch (type) {
    'mouvement' => 'Tout le mouvement, grâce 30 jours',
    'cellule' => 'Toute la cellule, grâce 30 jours',
    'association' => 'Toute l’association, grâce 30 jours',
    _ => 'Toute l’église, grâce 30 jours',
  };
  String get libelleProfil => switch (type) {
    'mouvement' => 'Modifier le profil du mouvement',
    'cellule' => 'Modifier le profil de la cellule',
    'association' => 'Modifier le profil de l’association',
    _ => 'Modifier le profil de l’église',
  };
  String get libelleNom => switch (type) {
    'mouvement' => 'Nom du mouvement *',
    'cellule' => 'Nom de la cellule *',
    'association' => 'Nom de l’association *',
    _ => 'Nom de l’église *',
  };
  String get libelleRoleDans => switch (type) {
    'mouvement' => 'Rôle dans le mouvement',
    'cellule' => 'Rôle dans la cellule',
    'association' => 'Rôle dans l’association',
    _ => 'Rôle dans l’église',
  };
  String get libelleSousTutellePluriel => switch (type) {
    'mouvement' => 'Satellites sous tutelle',
    'association' => 'Satellites sous tutelle',
    _ => 'Églises sous tutelle',
  };
  String get libelleAlertesSatellites =>
      estEglise ? 'Alertes des annexes' : 'Alertes des satellites';
  String get libelleOffrirRacine => switch (type) {
    'mouvement' => 'Offrir au mouvement racine',
    'cellule' => 'Offrir à la cellule',
    'association' => 'Offrir à l’association racine',
    _ => 'Offrir à l’église mère racine',
  };
  String get libelleGroupe => switch (type) {
    'mouvement' => 'Groupe du mouvement',
    'cellule' => 'Groupe de la cellule',
    'association' => 'Groupe de l’association',
    _ => 'Groupe d’église',
  };
  String get libelleTousMembres => switch (type) {
    'mouvement' => 'Tous les membres du mouvement',
    'cellule' => 'Tous les membres de la cellule',
    'association' => 'Tous les membres de l’association',
    _ => 'Tous les membres de l’église',
  };
  String get libelleChoisissezMembre => switch (type) {
    'mouvement' => 'Choisissez un membre de votre mouvement.',
    'cellule' => 'Choisissez un membre de votre cellule.',
    'association' => 'Choisissez un membre de votre association.',
    _ => 'Choisissez un membre de votre église.',
  };
  String get libelleAucunMembre => switch (type) {
    'mouvement' => 'Aucun membre dans votre mouvement.',
    'cellule' => 'Aucun membre dans votre cellule.',
    'association' => 'Aucun membre dans votre association.',
    _ => 'Aucun membre dans votre église.',
  };
  String get libelleConservee => switch (type) {
    'mouvement' => 'Votre compte seulement, mouvement conservé',
    'cellule' => 'Votre compte seulement, cellule conservée',
    'association' => 'Votre compte seulement, association conservée',
    _ => 'Votre compte seulement, église conservée',
  };

  String libelleNiveau(String niveau) {
    if (niveau == 'satellite') {
      return estEglise ? 'Annexe' : 'Satellite';
    }
    return switch (type) {
      'mouvement' => 'Mouvement',
      'cellule' => 'Cellule',
      'association' => 'Bureau national',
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
  peutAvoirSatellites: true,
  prefixeCodeMembre: 'ESC-F',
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
  peutAvoirSatellites: true,
  prefixeCodeMembre: 'MOV',
);

const organisationCellule = OrganisationConfig(
  type: 'cellule',
  libelle: 'Cellule',
  libelleCreation: 'Créer une cellule',
  libelleBoutonCreation: 'Créer ma cellule',
  libellePossessif: 'Ma cellule',
  libelleOuverture: 'Ouvrir ma cellule',
  nomComplet: 'Nom complet de la cellule',
  nomLieu: 'Nom du lieu de réunion',
  dirigeant: 'Président',
  gouvernance: 'Président, responsables, réunions',
  fonctionsRacine: [
    'Président',
    'Secrétaire',
    'Responsable',
    'Membre',
    'Aucun',
  ],
  fonctionsSatellite: [],
  peutAvoirSatellites: false,
  prefixeCodeMembre: 'CEL',
);

const organisationAssociation = OrganisationConfig(
  type: 'association',
  libelle: 'Association',
  libelleCreation: 'Créer une association',
  libelleBoutonCreation: 'Créer mon association',
  libellePossessif: 'Mon association',
  libelleOuverture: 'Ouvrir mon association',
  nomComplet: 'Nom complet de l’association',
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
  peutAvoirSatellites: true,
  prefixeCodeMembre: 'ASS',
);

const organisationsChretiennes = [
  organisationEglise,
  organisationMouvement,
  organisationCellule,
  organisationAssociation,
];

OrganisationConfig organisationConfig(String? type) {
  return switch (type) {
    'mouvement' => organisationMouvement,
    'cellule' => organisationCellule,
    'association' => organisationAssociation,
    _ => organisationEglise,
  };
}

String libelleTypeOrganisation(String? type) =>
    organisationConfig(type).libelle;

String libelleNiveauOrganisation(String? type, String? niveau) =>
    organisationConfig(type).libelleNiveau(niveau ?? 'racine');
