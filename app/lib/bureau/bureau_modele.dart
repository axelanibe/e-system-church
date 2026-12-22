import 'package:flutter/material.dart';

/// Modules du logiciel ordinateur, copie exacte de la maquette
/// validée maquette-logiciel-18-fonctionnalites.
/// Navigation cinq groupes, vingt et une entrées.
/// Mode Culte, bouton bas fixe unique, hors liste défilante.
/// `evenements` reste un identifiant interne historique, son
/// écran vit dans Événements et équipes, aucune porte doublée.
enum BureauModule {
  tableauBord('Tableau de bord', 'Pilotage', Icons.grid_view_rounded),
  inventaire('Inventaire', 'Pilotage', Icons.fact_check_rounded),
  modeCulte('Mode Culte', 'Pilotage', Icons.wb_sunny_rounded),
  membres('Membres', 'Pilotage', Icons.people_alt_rounded),
  visiteurs('Visiteurs', 'Pilotage', Icons.person_add_alt_1_rounded),
  pastoral('Suivi pastoral', 'Pilotage', Icons.favorite_rounded),
  cultes('Cultes et présences', 'Pilotage', Icons.how_to_reg_rounded),
  annexes('Annexes', 'Pilotage', Icons.account_tree_rounded),
  comptabilite(
    'Comptabilité',
    'Finances',
    Icons.account_balance_wallet_rounded,
  ),
  budgets('Budgets départements', 'Finances', Icons.pie_chart_rounded),
  patrimoine('Patrimoine', 'Gestion', Icons.inventory_2_rounded),
  documents('Documents et actes', 'Gestion', Icons.folder_rounded),
  communication('Communication', 'Gestion', Icons.campaign_rounded),
  departements('Événements et équipes', 'Gestion', Icons.groups_rounded),
  enfants('Enfants', 'Gestion', Icons.child_care_rounded),
  formation('Formation', 'Gestion', Icons.school_rounded),
  personnel('Personnel', 'Gestion', Icons.badge_rounded),
  projection('Projection culte', 'Régie', Icons.monitor_rounded),
  melangeurDirect('Mélangeur direct', 'Régie', Icons.live_tv_rounded),
  predication('Prédication', 'Régie', Icons.menu_book_rounded),
  louange('Louange', 'Régie', Icons.music_note_rounded),
  rapports('Rapports dirigeants', 'Système', Icons.assessment_rounded),
  parametres('Paramètres', 'Système', Icons.settings_rounded),
  evenements('Événements', 'Gestion', Icons.calendar_month_rounded),
  centreAccueil('Centre Accueil', 'Régie', Icons.volunteer_activism_rounded),
  projectionTablette('Projection tablette', 'Régie', Icons.tablet_rounded);

  const BureauModule(this.libelle, this.groupe, this.icone);
  final String libelle;
  final String groupe;
  final IconData icone;
}

/// Vingt et une entrées défilantes. Mode Culte bas unique.
/// Projection culte classique et Mélangeur direct séparés.
const navigationBureau = <BureauModule>[
  BureauModule.tableauBord,
  BureauModule.inventaire,
  BureauModule.membres,
  BureauModule.visiteurs,
  BureauModule.pastoral,
  BureauModule.cultes,
  BureauModule.annexes,
  BureauModule.comptabilite,
  BureauModule.budgets,
  BureauModule.patrimoine,
  BureauModule.documents,
  BureauModule.communication,
  BureauModule.departements,
  BureauModule.formation,
  BureauModule.personnel,
  BureauModule.projection,
  BureauModule.melangeurDirect,
  BureauModule.predication,
  BureauModule.louange,
  BureauModule.rapports,
  BureauModule.parametres,
];

const groupesNavigationBureau = <String>[
  'Pilotage',
  'Finances',
  'Gestion',
  'Régie',
  'Système',
];

bool _pasteur(String? role) => role == 'admin_eglise' || role == 'super_admin';

/// Verrous maquette. Pasteur vaut admin église et super admin.
/// Budgets Trésorier Pasteur, Personnel Pasteur,
/// Rapports Pasteur Trésorier, Paramètres Pasteur.
/// Comptabilité garde son accès existant selon droits serveur.
/// Le serveur reste juge, ce verrou ne fait que l'affichage.
bool accesModuleBureau(
  String? role,
  BureauModule module, {
  bool estTutelle = false,
}) {
  if (!roleBureauAutorise(role)) return false;
  if (estTutelle && module == BureauModule.annexes) return false;
  if (role == 'accueil_culte') {
    return module == BureauModule.centreAccueil ||
        module == BureauModule.projectionTablette;
  }
  if (role == 'regie_culte') {
    return module == BureauModule.centreAccueil ||
        module == BureauModule.projectionTablette ||
        module == BureauModule.projection ||
        module == BureauModule.melangeurDirect;
  }
  return switch (module) {
    BureauModule.budgets ||
    BureauModule.rapports => _pasteur(role) || role == 'tresorier',
    BureauModule.personnel || BureauModule.parametres => _pasteur(role),
    BureauModule.pastoral => _pasteur(role) || role == 'responsable_culte',
    _ => true,
  };
}

String verrouModule(BureauModule module) => switch (module) {
  BureauModule.budgets => 'Trésorier · Pasteur',
  BureauModule.personnel => 'Pasteur',
  BureauModule.rapports => 'Pasteur · Trésorier',
  BureauModule.parametres => 'Pasteur',
  BureauModule.pastoral => 'Pasteur · Responsable de culte',
  _ => '',
};

/// Navigation visible par rôle autorisé.
/// Accueil, Centre et tablette visibles. Régie, Centre,
/// Projection culte, Mélangeur direct et tablette visibles.
/// Garde racine, tutelle sans Annexes, aucune sous-tutelle.
/// Les écrans verrouillés restent visibles, accès refusé net.
List<BureauModule> modulesPourRole(String? role, {bool estTutelle = false}) {
  if (role == 'accueil_culte') {
    return const [BureauModule.centreAccueil, BureauModule.projectionTablette];
  }
  if (role == 'regie_culte') {
    return const [
      BureauModule.centreAccueil,
      BureauModule.projection,
      BureauModule.melangeurDirect,
      BureauModule.projectionTablette,
    ];
  }
  if (!roleBureauAutorise(role)) {
    return const [BureauModule.tableauBord];
  }
  return estTutelle
      ? navigationBureau
          .where((m) => m != BureauModule.annexes)
          .toList(growable: false)
      : navigationBureau;
}

bool roleBureauAutorise(String? role) =>
    role == 'admin_eglise' ||
    role == 'super_admin' ||
    role == 'tresorier' ||
    role == 'responsable_culte' ||
    role == 'accueil_culte' ||
    role == 'regie_culte';

/// Une des dix-huit fonctionnalités cibles de la maquette.
class Fonctionnalite18 {
  const Fonctionnalite18(this.titre, this.etat, this.module, this.detail);
  final String titre;

  /// Existant, Partiel ou Nouveau, audit avant construction.
  final String etat;
  final BureauModule module;
  final String detail;
}

/// Inventaire dix-huit, états audit, aucun nom fictif.
/// Existant bureau visiteurs personnel sauvegarde.
/// Absents bureau, serveur présent, pastoral budgets
/// formation enfants. Onze partiels complétés ici.
const inventaire18 = <Fonctionnalite18>[
  Fonctionnalite18(
    'Mode Culte',
    'Partiel',
    BureauModule.modeCulte,
    'Timeline dimanche, QR, offrandes, rapport',
  ),
  Fonctionnalite18(
    'Suivi pastoral',
    'Nouveau',
    BureauModule.pastoral,
    'Absents, malades, nouveaux, relances',
  ),
  Fonctionnalite18(
    'Événements et équipes',
    'Partiel',
    BureauModule.departements,
    'Rotations, remplacements, répétitions',
  ),
  Fonctionnalite18(
    'Prédication',
    'Partiel',
    BureauModule.predication,
    'Versets Bible, notes, projection',
  ),
  Fonctionnalite18(
    'Louange',
    'Partiel',
    BureauModule.louange,
    'Tonalités, programme, répétition, projection',
  ),
  Fonctionnalite18(
    'Comptabilité',
    'Partiel',
    BureauModule.comptabilite,
    'Journal, caisse, cotisations, rapports pays',
  ),
  Fonctionnalite18(
    'Budgets départements',
    'Nouveau',
    BureauModule.budgets,
    'Enveloppes, validations, écarts',
  ),
  Fonctionnalite18(
    'Personnel',
    'Existant',
    BureauModule.personnel,
    'Contrats, paie, congés, bulletins',
  ),
  Fonctionnalite18(
    'Patrimoine',
    'Partiel',
    BureauModule.patrimoine,
    'Inventaire QR, entretien, prêts',
  ),
  Fonctionnalite18(
    'Documents et actes',
    'Partiel',
    BureauModule.documents,
    'Signer, archive, références',
  ),
  Fonctionnalite18(
    'Communication',
    'Partiel',
    BureauModule.communication,
    'Cible, consentement, canal, statistiques',
  ),
  Fonctionnalite18(
    'Formation',
    'Nouveau',
    BureauModule.formation,
    'Parcours, présence, certificats',
  ),
  Fonctionnalite18(
    'Enfants',
    'Nouveau',
    BureauModule.enfants,
    'Enregistrement, remise parent, classes',
  ),
  Fonctionnalite18(
    'Visiteurs',
    'Existant',
    BureauModule.visiteurs,
    'Accueillir, relance, intégrer, consentement',
  ),
  Fonctionnalite18(
    'Annexes',
    'Partiel',
    BureauModule.annexes,
    'Consolider, alerter, comparer, code ministère',
  ),
  Fonctionnalite18(
    'Paramètres',
    'Existant',
    BureauModule.parametres,
    'Sauvegarde, audit, hors ligne, droits',
  ),
  Fonctionnalite18(
    'Rapports dirigeants',
    'Partiel',
    BureauModule.rapports,
    'Mensuel, comparer, exporter PDF, conseil',
  ),
  Fonctionnalite18(
    'Projection',
    'Partiel',
    BureauModule.projection,
    'Programme, aperçu direct, minuteur, sorties',
  ),
];

class BureauLigne {
  const BureauLigne(
    this.titre, [
    this.detail = '',
    this.valeur = '',
    this.id = '',
  ]);
  final String titre;
  final String detail;
  final String valeur;

  /// Identifiant API réel, actions du rail détail bureau 18.
  final String id;

  Map<String, dynamic> toJson() => {
    'titre': titre,
    'detail': detail,
    'valeur': valeur,
    'id': id,
  };

  factory BureauLigne.fromJson(Map<String, dynamic> json) => BureauLigne(
    json['titre']?.toString() ?? '',
    json['detail']?.toString() ?? '',
    json['valeur']?.toString() ?? '',
    json['id']?.toString() ?? '',
  );
}

/// Instantané de lecture du bureau. Sérialisable pour le cache
/// local chiffré. Aucun jeton, aucun mot de passe dedans.
class BureauDonnees {
  const BureauDonnees({
    this.membresActifs = 0,
    this.presencesMois = 0,
    this.cultesMois = 0,
    this.recettesMois = 0,
    this.depensesMois = 0,
    this.compteurs = const {},
    this.lignes = const {},
    this.notifications = const [],
    this.annexes = const [],
    this.fileEnAttente = 0,
    this.conflitsSynchro = 0,
    this.derniereSauvegarde,
    this.membresLot2 = const [],
    this.groupes = const [],
    this.affectations = const [],
    this.cultesLot2 = const [],
    this.visiteursLot2 = const [],
    this.finances = const BureauFinances(),
    this.horsLigne = false,
    this.depuisCache = false,
    this.synchroniseLe,
    this.dureeChargementMs = 0,
  });

  final int membresActifs;
  final int presencesMois;
  final int cultesMois;
  final int recettesMois;
  final int depensesMois;
  final Map<BureauModule, int> compteurs;
  final Map<BureauModule, List<BureauLigne>> lignes;
  final List<BureauLigne> notifications;
  final List<BureauLigne> annexes;
  final int fileEnAttente;
  final int conflitsSynchro;
  final DateTime? derniereSauvegarde;
  final List<BureauMembre> membresLot2;
  final List<BureauGroupe> groupes;
  final List<BureauAffectation> affectations;
  final List<BureauCulte> cultesLot2;
  final List<BureauVisiteur> visiteursLot2;
  final BureauFinances finances;
  final bool horsLigne;
  final bool depuisCache;
  final DateTime? synchroniseLe;
  final int dureeChargementMs;

  int get soldeMois => recettesMois - depensesMois;
  int get alertes => notifications.length;

  BureauDonnees copie({
    bool? horsLigne,
    bool? depuisCache,
    int? fileEnAttente,
    int? conflitsSynchro,
    DateTime? derniereSauvegarde,
    BureauFinances? finances,
  }) => BureauDonnees(
    membresActifs: membresActifs,
    presencesMois: presencesMois,
    cultesMois: cultesMois,
    recettesMois: recettesMois,
    depensesMois: depensesMois,
    compteurs: compteurs,
    lignes: lignes,
    notifications: notifications,
    annexes: annexes,
    membresLot2: membresLot2,
    groupes: groupes,
    affectations: affectations,
    cultesLot2: cultesLot2,
    visiteursLot2: visiteursLot2,
    finances: finances ?? this.finances,
    fileEnAttente: fileEnAttente ?? this.fileEnAttente,
    conflitsSynchro: conflitsSynchro ?? this.conflitsSynchro,
    derniereSauvegarde: derniereSauvegarde ?? this.derniereSauvegarde,
    horsLigne: horsLigne ?? this.horsLigne,
    depuisCache: depuisCache ?? this.depuisCache,
    synchroniseLe: synchroniseLe,
    dureeChargementMs: dureeChargementMs,
  );

  Map<String, dynamic> toJson() => {
    'membresActifs': membresActifs,
    'presencesMois': presencesMois,
    'cultesMois': cultesMois,
    'recettesMois': recettesMois,
    'depensesMois': depensesMois,
    'compteurs': {for (final e in compteurs.entries) e.key.name: e.value},
    'lignes': {
      for (final e in lignes.entries)
        e.key.name: e.value.map((l) => l.toJson()).toList(),
    },
    'notifications': notifications.map((l) => l.toJson()).toList(),
    'annexes': annexes.map((l) => l.toJson()).toList(),
    'membresLot2': membresLot2.map((e) => e.toJson()).toList(),
    'groupes': groupes.map((e) => e.toJson()).toList(),
    'affectations': affectations.map((e) => e.toJson()).toList(),
    'cultesLot2': cultesLot2.map((e) => e.toJson()).toList(),
    'visiteursLot2': visiteursLot2.map((e) => e.toJson()).toList(),
    'finances': finances.toJson(),
    'synchroniseLe': synchroniseLe?.toIso8601String(),
  };

  factory BureauDonnees.fromJson(Map<String, dynamic> json) {
    BureauModule? module(String nom) {
      for (final m in BureauModule.values) {
        if (m.name == nom) return m;
      }
      return null;
    }

    List<BureauLigne> lignesDe(Object? brut) =>
        brut is List
            ? brut
                .whereType<Map>()
                .map((e) => BureauLigne.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : const [];

    final compteurs = <BureauModule, int>{};
    final compteursBruts = json['compteurs'];
    if (compteursBruts is Map) {
      for (final e in compteursBruts.entries) {
        final m = module(e.key.toString());
        if (m != null && e.value is num) {
          compteurs[m] = (e.value as num).toInt();
        }
      }
    }
    final lignes = <BureauModule, List<BureauLigne>>{};
    final lignesBrutes = json['lignes'];
    if (lignesBrutes is Map) {
      for (final e in lignesBrutes.entries) {
        final m = module(e.key.toString());
        if (m != null) lignes[m] = lignesDe(e.value);
      }
    }
    List<T> listeDe<T>(Object? brut, T Function(Map<String, dynamic>) f) =>
        brut is List
            ? brut
                .whereType<Map>()
                .map((e) => f(Map<String, dynamic>.from(e)))
                .toList()
            : <T>[];
    int entier(String cle) => (json[cle] as num?)?.toInt() ?? 0;
    return BureauDonnees(
      membresActifs: entier('membresActifs'),
      presencesMois: entier('presencesMois'),
      cultesMois: entier('cultesMois'),
      recettesMois: entier('recettesMois'),
      depensesMois: entier('depensesMois'),
      compteurs: compteurs,
      lignes: lignes,
      notifications: lignesDe(json['notifications']),
      annexes: lignesDe(json['annexes']),
      membresLot2: listeDe(json['membresLot2'], BureauMembre.fromJson),
      groupes: listeDe(json['groupes'], BureauGroupe.fromJson),
      affectations: listeDe(json['affectations'], BureauAffectation.fromJson),
      cultesLot2: listeDe(json['cultesLot2'], BureauCulte.fromJson),
      visiteursLot2: listeDe(json['visiteursLot2'], BureauVisiteur.fromJson),
      finances:
          json['finances'] is Map
              ? BureauFinances.fromJson(
                Map<String, dynamic>.from(json['finances'] as Map),
              )
              : const BureauFinances(),
      synchroniseLe: DateTime.tryParse(json['synchroniseLe']?.toString() ?? ''),
    );
  }
}

class BureauResultat {
  const BureauResultat(this.titre, this.detail, this.module);
  final String titre;
  final String detail;
  final BureauModule module;
}

/// Décision de synchronisation hors ligne.
/// Conflit jamais écrasé en silence : si la version serveur a
/// bougé depuis la saisie locale, l'action reste en file et le
/// bureau demande un choix humain. Aucune fusion automatique.
enum DecisionSynchro { envoyer, conflit, dejaEnvoyee }

DecisionSynchro deciderSynchro({
  required int versionBaseLocale,
  required int versionServeur,
  required bool dejaRecueParServeur,
}) {
  if (dejaRecueParServeur) return DecisionSynchro.dejaEnvoyee;
  if (versionServeur != versionBaseLocale) return DecisionSynchro.conflit;
  return DecisionSynchro.envoyer;
}

/// Lot 2, entités bureau sérialisables pour le cache hors ligne.
/// Mêmes données API que le mobile, aucune double saisie.
class BureauMembre {
  const BureauMembre({
    required this.id,
    required this.nom,
    required this.matricule,
    this.telephone = '',
    this.email = '',
    this.departement = '',
    this.fonction = '',
    this.cellule = '',
    this.statut = 'actif',
  });
  final String id, nom, matricule, telephone, email;
  final String departement, fonction, cellule, statut;
  String get statutLabel => switch (statut) {
    'actif' => 'Actif',
    'nouveau_converti' => 'Nouveau converti',
    'inactif' => 'Inactif',
    'ancien' => 'Ancien',
    _ => statut,
  };
  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'matricule': matricule,
    'telephone': telephone,
    'email': email,
    'departement': departement,
    'fonction': fonction,
    'cellule': cellule,
    'statut': statut,
  };
  factory BureauMembre.fromJson(Map<String, dynamic> j) => BureauMembre(
    id: '${j['id'] ?? ''}',
    nom: '${j['nom'] ?? ''}',
    matricule: '${j['matricule'] ?? ''}',
    telephone: '${j['telephone'] ?? ''}',
    email: '${j['email'] ?? ''}',
    departement: '${j['departement'] ?? ''}',
    fonction: '${j['fonction'] ?? ''}',
    cellule: '${j['cellule'] ?? ''}',
    statut: '${j['statut'] ?? 'actif'}',
  );
}

/// Listes préétablies, modifiables par ajout dans les modules.
const bureauDepartementsPreetablis = <String>[
  'Conseil de l’église',
  'Collège pastoral',
  'Secrétariat',
  'Écodim',
  'Jeunesse',
  'Musical et choral',
  'Accueil',
  'Prière et intercession',
  'Évangélisation et missions',
  'Département social',
  'Département financier',
  'Formation biblique',
  'Femmes, hommes et familles',
  'Logistique et patrimoine',
  'Communication et médias',
];
const bureauFonctionsPreetablies = <String>[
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
];
const bureauCategoriesDocument = <String, String>{
  'statuts': 'Statuts',
  'reglement': 'Règlement',
  'decision': 'Décision',
  'courrier': 'Courrier',
  'modele': 'Modèle',
  'autre': 'Autre',
};
const bureauCategoriesPatrimoine = <String, String>{
  'batiment': 'Bâtiment',
  'terrain': 'Terrain',
  'vehicule': 'Véhicule',
  'equipement': 'Équipement',
  'autre': 'Autre',
};
const bureauTypesPaiement = <String, String>{
  'especes': 'Espèces',
  'wave': 'Wave',
  'orange_money': 'Orange Money',
  'mtn_momo': 'MTN MoMo',
  'virement': 'Virement',
  'cheque': 'Chèque',
  'en_nature': 'En nature',
  'mobile_money': 'Mobile money',
};

enum BureauGroupeType { departement, famille, cellule }

extension BureauGroupeTypeLibelle on BureauGroupeType {
  String get libelle => switch (this) {
    BureauGroupeType.departement => 'Département',
    BureauGroupeType.famille => 'Famille',
    BureauGroupeType.cellule => 'Cellule',
  };
  String get responsableTitre => switch (this) {
    BureauGroupeType.famille => 'Chef de famille',
    _ => 'Responsable',
  };
}

class BureauGroupe {
  const BureauGroupe({
    required this.id,
    required this.type,
    required this.nom,
    this.detail = '',
    this.responsableId = '',
    this.membres = 0,
    this.archive = false,
  });
  final String id, nom, detail, responsableId;
  final BureauGroupeType type;
  final int membres;
  final bool archive;
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'nom': nom,
    'detail': detail,
    'responsableId': responsableId,
    'membres': membres,
    'archive': archive,
  };
  factory BureauGroupe.fromJson(Map<String, dynamic> j) => BureauGroupe(
    id: '${j['id'] ?? ''}',
    type: BureauGroupeType.values.firstWhere(
      (t) => t.name == j['type'],
      orElse: () => BureauGroupeType.departement,
    ),
    nom: '${j['nom'] ?? ''}',
    detail: '${j['detail'] ?? ''}',
    responsableId: '${j['responsableId'] ?? ''}',
    membres: (j['membres'] as num?)?.toInt() ?? 0,
    archive: j['archive'] == true,
  );
}

class BureauAffectation {
  const BureauAffectation({
    required this.id,
    required this.type,
    required this.membreId,
    required this.groupeId,
  });
  final String id, membreId, groupeId;
  final BureauGroupeType type;
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'membreId': membreId,
    'groupeId': groupeId,
  };
  factory BureauAffectation.fromJson(Map<String, dynamic> j) =>
      BureauAffectation(
        id: '${j['id'] ?? ''}',
        type: BureauGroupeType.values.firstWhere(
          (t) => t.name == j['type'],
          orElse: () => BureauGroupeType.departement,
        ),
        membreId: '${j['membreId'] ?? ''}',
        groupeId: '${j['groupeId'] ?? ''}',
      );
}

class BureauCulte {
  const BureauCulte({
    required this.id,
    required this.titre,
    required this.debut,
    this.fin = '',
    this.lieu = '',
    this.dirigeant = '',
    this.orateur = '',
    this.theme = '',
    this.presents = -1,
  });
  final String id, titre, debut, fin, lieu, dirigeant, orateur, theme;
  final int presents;
  DateTime? get dateDebut => DateTime.tryParse(debut);
  DateTime? get dateFin => DateTime.tryParse(fin);
  Map<String, dynamic> toJson() => {
    'id': id,
    'titre': titre,
    'debut': debut,
    'fin': fin,
    'lieu': lieu,
    'dirigeant': dirigeant,
    'orateur': orateur,
    'theme': theme,
    'presents': presents,
  };
  factory BureauCulte.fromJson(Map<String, dynamic> j) => BureauCulte(
    id: '${j['id'] ?? ''}',
    titre: '${j['titre'] ?? ''}',
    debut: '${j['debut'] ?? ''}',
    fin: '${j['fin'] ?? ''}',
    lieu: '${j['lieu'] ?? ''}',
    dirigeant: '${j['dirigeant'] ?? ''}',
    orateur: '${j['orateur'] ?? ''}',
    theme: '${j['theme'] ?? ''}',
    presents: (j['presents'] as num?)?.toInt() ?? -1,
  );
}

class BureauVisiteur {
  const BureauVisiteur({
    required this.id,
    required this.nom,
    this.venue = '',
    this.telephone = '',
    this.habitation = '',
    this.salue = false,
    this.suivi = 'aucun',
    this.responsableId = '',
    this.culteId = '',
    this.statut = 'nouveau',
  });
  final String id, nom, venue, telephone, habitation, suivi;
  final String responsableId, culteId, statut;
  final bool salue;
  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'venue': venue,
    'telephone': telephone,
    'habitation': habitation,
    'salue': salue,
    'suivi': suivi,
    'responsableId': responsableId,
    'culteId': culteId,
    'statut': statut,
  };
  factory BureauVisiteur.fromJson(Map<String, dynamic> j) => BureauVisiteur(
    id: '${j['id'] ?? ''}',
    nom: '${j['nom'] ?? ''}',
    venue: '${j['venue'] ?? ''}',
    telephone: '${j['telephone'] ?? ''}',
    habitation: '${j['habitation'] ?? ''}',
    salue: j['salue'] == true,
    suivi: '${j['suivi'] ?? 'aucun'}',
    responsableId: '${j['responsableId'] ?? ''}',
    culteId: '${j['culteId'] ?? ''}',
    statut: '${j['statut'] ?? 'nouveau'}',
  );
}

class BureauPresence {
  const BureauPresence({
    required this.id,
    required this.membreId,
    this.nom = '',
    this.statut = 'present',
    this.mode = 'manuel',
  });
  final String id, membreId, nom, statut, mode;
}

/// Historique bureau, avant après auteur date motif.
/// Journal local chiffré, jamais écrasé, lot 5 le synchronise.
class BureauHistorique {
  const BureauHistorique({
    required this.date,
    required this.auteur,
    required this.action,
    required this.cible,
    this.avant = '',
    this.apres = '',
    this.motif = '',
  });
  final String date, auteur, action, cible, avant, apres, motif;
  Map<String, dynamic> toJson() => {
    'date': date,
    'auteur': auteur,
    'action': action,
    'cible': cible,
    'avant': avant,
    'apres': apres,
    'motif': motif,
  };
  factory BureauHistorique.fromJson(Map<String, dynamic> j) => BureauHistorique(
    date: '${j['date'] ?? ''}',
    auteur: '${j['auteur'] ?? ''}',
    action: '${j['action'] ?? ''}',
    cible: '${j['cible'] ?? ''}',
    avant: '${j['avant'] ?? ''}',
    apres: '${j['apres'] ?? ''}',
    motif: '${j['motif'] ?? ''}',
  );
}

/// Conflit culte local, même règle serveur, chevauchement
/// début fin, lieu ou dirigeant commun signalé.
List<String> raisonsConflitCulte({
  required DateTime debut,
  required DateTime fin,
  required BureauCulte autre,
  String lieu = '',
  String dirigeant = '',
}) {
  final d2 = autre.dateDebut;
  final f2 = autre.dateFin ?? d2?.add(const Duration(hours: 2));
  if (d2 == null || f2 == null) return const [];
  if (!debut.isBefore(f2) || !d2.isBefore(fin)) return const [];
  return [
    'chevauchement',
    if (lieu.isNotEmpty && lieu == autre.lieu) 'même lieu',
    if (dirigeant.isNotEmpty && dirigeant == autre.dirigeant) 'même dirigeant',
  ];
}

/// Lot 3, comptabilité bureau. Entités sérialisables pour le
/// cache hors ligne. Montant signé, recette positive, dépense
/// négative. Aucun montant inventé, source API seulement.
class BureauEcritureComptable {
  const BureauEcritureComptable({
    required this.id,
    required this.date,
    required this.libelle,
    this.detail = '',
    required this.type,
    required this.statut,
    required this.montantSigne,
    this.canal = '',
    this.membre = '',
    this.matricule = '',
    this.membreId = '',
    this.recu = '',
    this.reference = '',
    this.origine = 'contribution',
  });
  final String id, date, libelle, detail, type, statut;
  final int montantSigne;
  final String canal, membre, matricule, membreId, recu, reference, origine;

  DateTime? get dateParsed => DateTime.tryParse(date);
  bool get estRecette => montantSigne > 0;
  bool get exclueTotaux =>
      const {'refusee', 'refuse', 'annule', 'annulee'}.contains(statut);
  bool get aValider => const {
    'en_attente',
    'soumise',
    'validee_tresorier',
    'validee_pasteur',
  }.contains(statut);

  String get typeLabel => switch (type) {
    'dime' => 'Dîme',
    'offrande' => 'Offrande',
    'don' => 'Don',
    'depense' => 'Dépense',
    'cotisation' => 'Cotisation',
    'engagement' => 'Engagement',
    'appel_fonds' => 'Appel de fonds',
    'don_nature' => 'Don en nature',
    'entree' => 'Entrée caisse',
    'sortie' => 'Sortie caisse',
    _ => type,
  };
  String get statutLabel => switch (statut) {
    'en_attente' => 'En attente',
    'confirme' => 'Confirmée',
    'annule' => 'Annulée',
    'soumise' => 'Soumise',
    'validee_tresorier' => 'Validée trésorier',
    'validee_pasteur' => 'Validée pasteur',
    'payee' => 'Payée',
    'refusee' => 'Refusée',
    'enregistree' => 'Enregistrée',
    _ => statut,
  };
  String get canalLabel => switch (canal) {
    'wave' => 'Wave',
    'orange_money' => 'Orange Money',
    'mtn_momo' || 'mtn_money' => 'MTN MoMo',
    'especes' => 'Espèces',
    'virement' => 'Virement',
    'cheque' => 'Chèque',
    'en_nature' => 'En nature',
    'mobile_money' => 'Mobile money',
    '' => 'Non précisé',
    _ => canal,
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'libelle': libelle,
    'detail': detail,
    'type': type,
    'statut': statut,
    'montantSigne': montantSigne,
    'canal': canal,
    'membre': membre,
    'matricule': matricule,
    'membreId': membreId,
    'recu': recu,
    'reference': reference,
    'origine': origine,
  };
  factory BureauEcritureComptable.fromJson(Map<String, dynamic> j) =>
      BureauEcritureComptable(
        id: '${j['id'] ?? ''}',
        date: '${j['date'] ?? ''}',
        libelle: '${j['libelle'] ?? ''}',
        detail: '${j['detail'] ?? ''}',
        type: '${j['type'] ?? ''}',
        statut: '${j['statut'] ?? ''}',
        montantSigne: (j['montantSigne'] as num?)?.toInt() ?? 0,
        canal: '${j['canal'] ?? ''}',
        membre: '${j['membre'] ?? ''}',
        matricule: '${j['matricule'] ?? ''}',
        membreId: '${j['membreId'] ?? ''}',
        recu: '${j['recu'] ?? ''}',
        reference: '${j['reference'] ?? ''}',
        origine: '${j['origine'] ?? 'contribution'}',
      );
}

class BureauCaisse {
  const BureauCaisse({
    this.entrees = 0,
    this.sorties = 0,
    this.solde = 0,
    this.mouvements = 0,
  });
  final int entrees, sorties, solde, mouvements;
  Map<String, dynamic> toJson() => {
    'entrees': entrees,
    'sorties': sorties,
    'solde': solde,
    'mouvements': mouvements,
  };
  factory BureauCaisse.fromJson(Map<String, dynamic> j) => BureauCaisse(
    entrees: (j['entrees'] as num?)?.toInt() ?? 0,
    sorties: (j['sorties'] as num?)?.toInt() ?? 0,
    solde: (j['solde'] as num?)?.toInt() ?? 0,
    mouvements: (j['mouvements'] as num?)?.toInt() ?? 0,
  );
}

class BureauCotisationLigne {
  const BureauCotisationLigne({
    required this.membreId,
    required this.membre,
    this.matricule = '',
    this.du = 0,
    this.paye = 0,
    this.reste = 0,
    this.surplus = 0,
    this.statut = 'impayee',
  });
  final String membreId, membre, matricule, statut;
  final int du, paye, reste, surplus;
  String get statutLabel => switch (statut) {
    'payee' => 'Payée',
    'partielle' => 'Partielle',
    _ => 'Impayée',
  };
  Map<String, dynamic> toJson() => {
    'membreId': membreId,
    'membre': membre,
    'matricule': matricule,
    'du': du,
    'paye': paye,
    'reste': reste,
    'surplus': surplus,
    'statut': statut,
  };
  factory BureauCotisationLigne.fromJson(Map<String, dynamic> j) =>
      BureauCotisationLigne(
        membreId: '${j['membreId'] ?? ''}',
        membre: '${j['membre'] ?? ''}',
        matricule: '${j['matricule'] ?? ''}',
        du: (j['du'] as num?)?.toInt() ?? 0,
        paye: (j['paye'] as num?)?.toInt() ?? 0,
        reste: (j['reste'] as num?)?.toInt() ?? 0,
        surplus: (j['surplus'] as num?)?.toInt() ?? 0,
        statut: '${j['statut'] ?? 'impayee'}',
      );
}

class BureauObjectif {
  const BureauObjectif({
    required this.id,
    required this.nom,
    this.objectif = 0,
    this.collecte = 0,
    this.pourcentage = 0,
    this.statut = 'brouillon',
    this.debut = '',
    this.fin = '',
    this.nombre = 0,
  });
  final String id, nom, statut, debut, fin;
  final int objectif, collecte, pourcentage, nombre;
  int get reste => objectif - collecte;
  String get statutLabel => switch (statut) {
    'active' => 'Active',
    'cloturee' => 'Clôturée',
    _ => 'Brouillon',
  };
  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'objectif': objectif,
    'collecte': collecte,
    'pourcentage': pourcentage,
    'statut': statut,
    'debut': debut,
    'fin': fin,
    'nombre': nombre,
  };
  factory BureauObjectif.fromJson(Map<String, dynamic> j) => BureauObjectif(
    id: '${j['id'] ?? ''}',
    nom: '${j['nom'] ?? ''}',
    objectif: (j['objectif'] as num?)?.toInt() ?? 0,
    collecte: (j['collecte'] as num?)?.toInt() ?? 0,
    pourcentage: (j['pourcentage'] as num?)?.toInt() ?? 0,
    statut: '${j['statut'] ?? 'brouillon'}',
    debut: '${j['debut'] ?? ''}',
    fin: '${j['fin'] ?? ''}',
    nombre: (j['nombre'] as num?)?.toInt() ?? 0,
  );
}

/// Résumé SYCEBNL sérialisable, mêmes champs que les états serveur.
class BureauResumeSycebnl {
  const BureauResumeSycebnl({
    required this.annee,
    this.produitsExploitation = 0,
    this.chargesExploitation = 0,
    this.produitsFinanciers = 0,
    this.chargesFinancieres = 0,
    this.actifImmobilise = 0,
    this.actifCirculant = 0,
    this.tresorerieActif = 0,
    this.fondsPropres = 0,
    this.dettes = 0,
    this.tresoreriePassif = 0,
    this.notesRedigees = 0,
    this.montantsRattaches = 0,
    this.fluxInvestissement = 0,
    this.fluxFinancement = 0,
  });
  final int annee;
  final int produitsExploitation, chargesExploitation;
  final int produitsFinanciers, chargesFinancieres;
  final int actifImmobilise, actifCirculant, tresorerieActif;
  final int fondsPropres, dettes, tresoreriePassif;
  final int notesRedigees, montantsRattaches;
  final int fluxInvestissement, fluxFinancement;
  int get totalProduits => produitsExploitation + produitsFinanciers;
  int get totalCharges => chargesExploitation + chargesFinancieres;
  int get resultat => totalProduits - totalCharges;
  int get totalActif => actifImmobilise + actifCirculant + tresorerieActif;
  int get totalPassif => fondsPropres + dettes + tresoreriePassif;
  int get fluxOperationnelles =>
      resultat - fluxInvestissement - fluxFinancement;
  int get variationTresorerie =>
      fluxOperationnelles + fluxInvestissement + fluxFinancement;
  int get tresorerieOuverture => tresorerieActif - variationTresorerie;

  Map<String, dynamic> toJson() => {
    'annee': annee,
    'produitsExploitation': produitsExploitation,
    'chargesExploitation': chargesExploitation,
    'produitsFinanciers': produitsFinanciers,
    'chargesFinancieres': chargesFinancieres,
    'actifImmobilise': actifImmobilise,
    'actifCirculant': actifCirculant,
    'tresorerieActif': tresorerieActif,
    'fondsPropres': fondsPropres,
    'dettes': dettes,
    'tresoreriePassif': tresoreriePassif,
    'notesRedigees': notesRedigees,
    'montantsRattaches': montantsRattaches,
    'fluxInvestissement': fluxInvestissement,
    'fluxFinancement': fluxFinancement,
  };
  factory BureauResumeSycebnl.fromJson(Map<String, dynamic> j) {
    int n(String c) => (j[c] as num?)?.toInt() ?? 0;
    return BureauResumeSycebnl(
      annee: n('annee'),
      produitsExploitation: n('produitsExploitation'),
      chargesExploitation: n('chargesExploitation'),
      produitsFinanciers: n('produitsFinanciers'),
      chargesFinancieres: n('chargesFinancieres'),
      actifImmobilise: n('actifImmobilise'),
      actifCirculant: n('actifCirculant'),
      tresorerieActif: n('tresorerieActif'),
      fondsPropres: n('fondsPropres'),
      dettes: n('dettes'),
      tresoreriePassif: n('tresoreriePassif'),
      notesRedigees: n('notesRedigees'),
      montantsRattaches: n('montantsRattaches'),
      fluxInvestissement: n('fluxInvestissement'),
      fluxFinancement: n('fluxFinancement'),
    );
  }
}

class BureauRapportMois {
  const BureauRapportMois({this.mois = '', this.type = '', this.total = 0});
  final String mois, type;
  final int total;
  Map<String, dynamic> toJson() => {'mois': mois, 'type': type, 'total': total};
  factory BureauRapportMois.fromJson(Map<String, dynamic> j) =>
      BureauRapportMois(
        mois: '${j['mois'] ?? ''}',
        type: '${j['type'] ?? ''}',
        total: (j['total'] as num?)?.toInt() ?? 0,
      );
}

/// Agrégat finances du bureau, lecture API et cache.
class BureauFinances {
  const BureauFinances({
    this.ecritures = const [],
    this.caisse,
    this.cotisations = const [],
    this.cotisationPeriode = '',
    this.cotisationMontant,
    this.cotisationPeriodicite = '',
    this.objectifs = const [],
    this.sycebnl,
    this.rapportMois = const [],
  });
  final List<BureauEcritureComptable> ecritures;
  final BureauCaisse? caisse;
  final List<BureauCotisationLigne> cotisations;
  final String cotisationPeriode;
  final int? cotisationMontant;
  final String cotisationPeriodicite;
  final List<BureauObjectif> objectifs;
  final BureauResumeSycebnl? sycebnl;
  final List<BureauRapportMois> rapportMois;

  int get aValider => ecritures.where((e) => e.aValider).length;

  BureauFinances copie({BureauResumeSycebnl? sycebnl}) => BureauFinances(
    ecritures: ecritures,
    caisse: caisse,
    cotisations: cotisations,
    cotisationPeriode: cotisationPeriode,
    cotisationMontant: cotisationMontant,
    cotisationPeriodicite: cotisationPeriodicite,
    objectifs: objectifs,
    sycebnl: sycebnl ?? this.sycebnl,
    rapportMois: rapportMois,
  );

  Map<String, dynamic> toJson() => {
    'ecritures': ecritures.map((e) => e.toJson()).toList(),
    'caisse': caisse?.toJson(),
    'cotisations': cotisations.map((e) => e.toJson()).toList(),
    'cotisationPeriode': cotisationPeriode,
    'cotisationMontant': cotisationMontant,
    'cotisationPeriodicite': cotisationPeriodicite,
    'objectifs': objectifs.map((e) => e.toJson()).toList(),
    'sycebnl': sycebnl?.toJson(),
    'rapportMois': rapportMois.map((e) => e.toJson()).toList(),
  };
  factory BureauFinances.fromJson(Map<String, dynamic> j) {
    List<T> liste<T>(Object? brut, T Function(Map<String, dynamic>) f) =>
        brut is List
            ? brut
                .whereType<Map>()
                .map((e) => f(Map<String, dynamic>.from(e)))
                .toList()
            : <T>[];
    return BureauFinances(
      ecritures: liste(j['ecritures'], BureauEcritureComptable.fromJson),
      caisse:
          j['caisse'] is Map
              ? BureauCaisse.fromJson(
                Map<String, dynamic>.from(j['caisse'] as Map),
              )
              : null,
      cotisations: liste(j['cotisations'], BureauCotisationLigne.fromJson),
      cotisationPeriode: '${j['cotisationPeriode'] ?? ''}',
      cotisationMontant: (j['cotisationMontant'] as num?)?.toInt(),
      cotisationPeriodicite: '${j['cotisationPeriodicite'] ?? ''}',
      objectifs: liste(j['objectifs'], BureauObjectif.fromJson),
      sycebnl:
          j['sycebnl'] is Map
              ? BureauResumeSycebnl.fromJson(
                Map<String, dynamic>.from(j['sycebnl'] as Map),
              )
              : null,
      rapportMois: liste(j['rapportMois'], BureauRapportMois.fromJson),
    );
  }
}

/// Années présentes dans les écritures, récente d’abord.
/// Année courante toujours proposée pour saisie et rapports.
List<int> anneesDisponibles(
  List<BureauEcritureComptable> ecritures, {
  int? anneeCourante,
}) {
  final annees =
      <int>{
          anneeCourante ?? DateTime.now().year,
          for (final e in ecritures)
            if (e.dateParsed != null) e.dateParsed!.year,
        }.toList()
        ..sort((a, b) => b.compareTo(a));
  return annees;
}

/// Filtre période, mois nul ou zéro pour toute l’année.
List<BureauEcritureComptable> filtrerEcritures(
  List<BureauEcritureComptable> ecritures, {
  required int annee,
  int? mois,
}) =>
    ecritures.where((e) {
      final d = e.dateParsed;
      if (d == null || d.year != annee) return false;
      return mois == null || mois == 0 || d.month == mois;
    }).toList();

typedef BureauTotaux =
    ({int recettes, int depenses, int solde, int nombre, int enAttente});

/// Totaux période hors refusées et annulées.
/// Caisse exclue, tenue à part, aucun double compte.
/// Dépenses rendues positives, solde signé.
BureauTotaux totauxPeriode(List<BureauEcritureComptable> ecritures) {
  var recettes = 0;
  var depenses = 0;
  var nombre = 0;
  var enAttente = 0;
  for (final e in ecritures) {
    if (e.aValider) enAttente++;
    if (e.exclueTotaux || e.origine == 'caisse') continue;
    nombre++;
    if (e.montantSigne >= 0) {
      recettes += e.montantSigne;
    } else {
      depenses += -e.montantSigne;
    }
  }
  return (
    recettes: recettes,
    depenses: depenses,
    solde: recettes - depenses,
    nombre: nombre,
    enAttente: enAttente,
  );
}

/// Variation en pour cent, nulle sans base précédente.
double? pourcentageVariation(int actuel, int precedent) =>
    precedent == 0 ? null : (actuel - precedent) * 100 / precedent.abs();

typedef BureauComparaison =
    ({
      BureauTotaux actuel,
      BureauTotaux precedent,
      int anneePrecedente,
      int moisPrecedent,
    });

/// Comparaison période précédente, mois avant ou année avant.
BureauComparaison comparaisonPeriode(
  List<BureauEcritureComptable> ecritures, {
  required int annee,
  int? mois,
}) {
  final m = mois ?? 0;
  final (anneePrec, moisPrec) =
      m == 0 ? (annee - 1, 0) : (m == 1 ? (annee - 1, 12) : (annee, m - 1));
  return (
    actuel: totauxPeriode(filtrerEcritures(ecritures, annee: annee, mois: m)),
    precedent: totauxPeriode(
      filtrerEcritures(ecritures, annee: anneePrec, mois: moisPrec),
    ),
    anneePrecedente: anneePrec,
    moisPrecedent: moisPrec,
  );
}

/// Douze mois réels d’une année, recettes et dépenses.
List<BureauTotaux> totauxParMois(
  List<BureauEcritureComptable> ecritures,
  int annee,
) => [
  for (var m = 1; m <= 12; m++)
    totauxPeriode(filtrerEcritures(ecritures, annee: annee, mois: m)),
];

/// CSV écritures, champs échappés, guillemets doublés.
String csvEcritures(List<BureauEcritureComptable> ecritures) {
  String champ(String v) =>
      '"${v.replaceAll('"', '""').replaceAll('\r', ' ').replaceAll('\n', ' ')}"';
  final lignes = <String>[
    [
      'Date',
      'Libellé',
      'Type',
      'Statut',
      'Montant signé',
      'Canal',
      'Membre',
      'Matricule',
      'Reçu',
      'Référence',
    ].map(champ).join(','),
    for (final e in ecritures)
      [
        e.date,
        e.libelle,
        e.typeLabel,
        e.statutLabel,
        '${e.montantSigne}',
        e.canalLabel,
        e.membre,
        e.matricule,
        e.recu,
        e.reference,
      ].map(champ).join(','),
  ];
  return lignes.join('\n');
}
