import 'package:flutter/material.dart';

/// Modules du logiciel ordinateur, copie de la maquette validée.
/// Lot 1 : navigation, lecture réelle, recherche, hors ligne.
/// Gestion complète dans les lots suivants, jamais simulée ici.
enum BureauModule {
  tableauBord('Tableau de bord', 'Pilotage', Icons.grid_view_rounded),
  membres('Membres', "Vie de l'église", Icons.people_alt_rounded),
  cultes('Cultes et présences', "Vie de l'église", Icons.event_rounded),
  visiteurs('Visiteurs', "Vie de l'église", Icons.person_add_alt_1_rounded),
  departements(
    'Départements et cellules',
    "Vie de l'église",
    Icons.groups_rounded,
  ),
  evenements('Événements', "Vie de l'église", Icons.calendar_month_rounded),
  comptabilite(
    'Comptabilité',
    'Administration',
    Icons.account_balance_wallet_rounded,
  ),
  communication('Communication', 'Administration', Icons.campaign_rounded),
  documents('Documents et actes', 'Administration', Icons.folder_rounded),
  patrimoine('Patrimoine', 'Administration', Icons.inventory_2_rounded),
  rapports('Rapports', 'Administration', Icons.assessment_rounded),
  annexes('Annexes', 'Administration', Icons.account_tree_rounded);

  const BureauModule(this.libelle, this.groupe, this.icone);
  final String libelle;
  final String groupe;
  final IconData icone;
}

/// Périmètre bureau selon le rôle serveur. Le serveur reste juge.
/// Un rôle inconnu ne voit que le tableau de bord.
List<BureauModule> modulesPourRole(String? role) => switch (role) {
  'admin_eglise' => BureauModule.values,
  'tresorier' => const [
    BureauModule.tableauBord,
    BureauModule.comptabilite,
    BureauModule.communication,
    BureauModule.rapports,
    BureauModule.annexes,
  ],
  'responsable_culte' => const [
    BureauModule.tableauBord,
    BureauModule.membres,
    BureauModule.cultes,
    BureauModule.visiteurs,
    BureauModule.departements,
    BureauModule.evenements,
    BureauModule.communication,
    BureauModule.documents,
  ],
  _ => const [BureauModule.tableauBord],
};

bool roleBureauAutorise(String? role) =>
    role == 'admin_eglise' ||
    role == 'tresorier' ||
    role == 'responsable_culte';

class BureauLigne {
  const BureauLigne(this.titre, [this.detail = '', this.valeur = '']);
  final String titre;
  final String detail;
  final String valeur;

  Map<String, dynamic> toJson() => {
    'titre': titre,
    'detail': detail,
    'valeur': valeur,
  };

  factory BureauLigne.fromJson(Map<String, dynamic> json) => BureauLigne(
    json['titre']?.toString() ?? '',
    json['detail']?.toString() ?? '',
    json['valeur']?.toString() ?? '',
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
    this.membresLot2 = const [],
    this.groupes = const [],
    this.affectations = const [],
    this.cultesLot2 = const [],
    this.visiteursLot2 = const [],
    this.horsLigne = false,
    this.depuisCache = false,
    this.synchroniseLe,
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
  final List<BureauMembre> membresLot2;
  final List<BureauGroupe> groupes;
  final List<BureauAffectation> affectations;
  final List<BureauCulte> cultesLot2;
  final List<BureauVisiteur> visiteursLot2;
  final bool horsLigne;
  final bool depuisCache;
  final DateTime? synchroniseLe;

  int get soldeMois => recettesMois - depensesMois;
  int get alertes => notifications.length;

  BureauDonnees copie({
    bool? horsLigne,
    bool? depuisCache,
    int? fileEnAttente,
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
    fileEnAttente: fileEnAttente ?? this.fileEnAttente,
    horsLigne: horsLigne ?? this.horsLigne,
    depuisCache: depuisCache ?? this.depuisCache,
    synchroniseLe: synchroniseLe,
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
  });
  final String id, nom, detail, responsableId;
  final BureauGroupeType type;
  final int membres;
  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'nom': nom,
    'detail': detail,
    'responsableId': responsableId,
    'membres': membres,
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
