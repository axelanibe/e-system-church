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
