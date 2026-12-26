/// Mon abonnement (tranche P3, migration 021) : abonnement annuel de
/// l'église mère, prix selon grille ajustée, couvrant l'église mère et
/// toutes ses annexes. Une annexe n'a pas son propre abonnement :
/// elle est couverte par celui de son église mère.
class Abonnement {
  /// Vrai si mon église est une annexe (elle a une église mère).
  final bool estAnnexe;

  /// Nom de l'église mère (annexe seulement).
  final String? egliseMereNom;

  /// Statut : essai, actif, grace, expire.
  final String statut;

  /// Plan : annuel.
  final String plan;

  /// Montant annuel en FCFA (200 000 par défaut).
  final int montantFcfa;

  /// Date de début, null tant qu'elle n'est pas renseignée.
  /// Pour un essai, c'est le premier jour de l'essai : l'essai se
  /// termine dateDebut + essaiJours jours (colonnes DATE côté
  /// serveur, migration 021, donc sans heure).
  final DateTime? dateDebut;

  /// Date d'expiration, null tant qu'elle n'est pas renseignée
  /// (affichée « À compléter », jamais inventée).
  final DateTime? dateExpiration;

  /// Durée de l'essai gratuit, en jours (30).
  final int essaiJours;

  /// Vrai quand l'abonnement est expiré et la grâce de 5 jours
  /// passée : l'application passe en lecture seule.
  final bool lectureSeule;
  final String planCode;
  final int? membresMax;
  final int? annexesMax;
  final int? stockageOctets;
  final bool publicationEnseignements;
  final int graceJours;
  final List<PlanAbonnement> plans;
  final UsageAbonnement? usage;
  final String? planRecommande;

  /// Organisations chrétiennes. Mouvement, cellule et association, facturation
  /// désactivée, proposition serveur, confirmation requise.
  final String typeOrganisation;
  final String niveauOrganisation;
  final bool facturationActive;
  final String? messageOrganisation;
  final Map<String, dynamic> gardeFous;

  const Abonnement({
    required this.estAnnexe,
    this.egliseMereNom,
    required this.statut,
    required this.plan,
    required this.montantFcfa,
    this.dateDebut,
    this.dateExpiration,
    required this.essaiJours,
    required this.lectureSeule,
    this.planCode = 'base',
    this.membresMax,
    this.annexesMax,
    this.stockageOctets,
    this.publicationEnseignements = true,
    this.graceJours = 5,
    this.plans = const [],
    this.usage,
    this.planRecommande,
    this.typeOrganisation = 'eglise',
    this.niveauOrganisation = 'racine',
    this.facturationActive = true,
    this.messageOrganisation,
    this.gardeFous = const {},
  });

  bool get essaiProlonge =>
      statut == 'essai' &&
      dateDebut != null &&
      dateExpiration != null &&
      _dateSeule(
        dateExpiration!,
      ).isAfter(_dateSeule(dateDebut!).add(Duration(days: essaiJours)));
  String get statutAffiche => essaiProlonge ? 'actif' : statut;

  PlanAbonnement? get planActuel =>
      plans.where((p) => p.code == planCode).firstOrNull;
  PlanAbonnement? get recommande =>
      plans.where((p) => p.code == planRecommande).firstOrNull;

  /// Jours restants avant la fin de l'essai ou de l'abonnement, null
  /// quand aucune date ne permet le calcul. Comparaison en dates
  /// seules (sans heure), comme le serveur (colonnes DATE,
  /// CURRENT_DATE) : essai -> dateDebut + essaiJours, grâce ->
  /// dateExpiration + 5 jours, sinon dateExpiration. Borné à 0,
  /// jamais négatif.
  int? get joursRestants => joursRestantsLe(DateTime.now());

  /// Même calcul, à une date de référence donnée (tests).
  int? joursRestantsLe(DateTime reference) {
    final aujourdHui = DateTime(reference.year, reference.month, reference.day);
    final DateTime fin;
    if (statutAffiche == 'essai' && dateDebut != null) {
      fin = _dateSeule(dateDebut!).add(Duration(days: essaiJours));
    } else if (statut == 'grace' && dateExpiration != null) {
      fin = _dateSeule(
        dateExpiration!,
      ).add(const Duration(days: dureeGraceJours));
    } else if (dateExpiration != null) {
      fin = _dateSeule(dateExpiration!);
    } else {
      return null;
    }
    final restants = fin.difference(aujourdHui).inDays;
    return restants < 0 ? 0 : restants;
  }

  static DateTime _dateSeule(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Libellé du statut, tel qu'affiché dans la projection.
  String get statutLibelle {
    switch (statutAffiche) {
      case 'gratuit':
        return 'Gratuit';
      case 'essai':
        return 'Essai gratuit';
      case 'grace':
        return 'Période de grâce';
      case 'expire':
        return 'Expiré';
      case 'annule':
        return 'Annulé, accès jusqu’à la fin de période';
      case 'actif':
      default:
        return 'Actif';
    }
  }

  factory Abonnement.fromJson(Map<String, dynamic> json) {
    final abo = json['abonnement'] as Map<String, dynamic>?;
    return Abonnement(
      estAnnexe: json['est_annexe'] as bool? ?? false,
      egliseMereNom: json['eglise_mere_nom'] as String?,
      statut: abo?['statut'] as String? ?? 'actif',
      plan: abo?['plan'] as String? ?? 'annuel',
      montantFcfa: (abo?['montant_fcfa'] as num?)?.toInt() ?? 150000,
      dateDebut:
          abo?['date_debut'] == null
              ? null
              : DateTime.tryParse(abo!['date_debut'] as String),
      dateExpiration:
          abo?['date_expiration'] == null
              ? null
              : DateTime.tryParse(abo!['date_expiration'] as String),
      essaiJours: (abo?['essai_jours'] as num?)?.toInt() ?? 30,
      lectureSeule: abo?['lecture_seule'] as bool? ?? false,
      planCode: abo?['plan_code'] as String? ?? 'base',
      membresMax: (abo?['membres_max'] as num?)?.toInt(),
      annexesMax: (abo?['annexes_max'] as num?)?.toInt(),
      stockageOctets: (abo?['stockage_octets'] as num?)?.toInt(),
      publicationEnseignements:
          abo?['publication_enseignements'] as bool? ?? true,
      graceJours: (abo?['grace_jours'] as num?)?.toInt() ?? 5,
      plans:
          (json['plans'] as List<dynamic>? ?? const [])
              .whereType<Map>()
              .map((e) => PlanAbonnement.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
      usage:
          json['usage'] is Map
              ? UsageAbonnement.fromJson(
                Map<String, dynamic>.from(json['usage'] as Map),
              )
              : null,
      planRecommande: json['plan_recommande'] as String?,
      typeOrganisation: json['type_organisation'] as String? ?? 'eglise',
      niveauOrganisation: json['niveau_organisation'] as String? ?? 'racine',
      facturationActive: json['facturation_active'] as bool? ?? true,
      messageOrganisation:
          (json['organisation'] as Map?)?['message'] as String?,
      gardeFous:
          json['garde_fous'] is Map
              ? Map<String, dynamic>.from(json['garde_fous'] as Map)
              : const {},
    );
  }
}

/// Résultat de la validation d'un code promo (tranche P3).
/// La réduction dépend du code ; aucun taux n'est inventé côté client.
class ValidationCodePromo {
  final bool valide;
  final String code;
  final String typeReduction; // pourcentage ou montant
  final int valeur;
  final int totalAvant;
  final int totalApres;

  const ValidationCodePromo({
    required this.valide,
    required this.code,
    required this.typeReduction,
    required this.valeur,
    required this.totalAvant,
    required this.totalApres,
  });

  factory ValidationCodePromo.fromJson(Map<String, dynamic> json) =>
      ValidationCodePromo(
        valide: json['valide'] as bool? ?? false,
        code: json['code'] as String? ?? '',
        typeReduction: json['type_reduction'] as String? ?? '',
        valeur: (json['valeur'] as num?)?.toInt() ?? 0,
        totalAvant: (json['total_avant'] as num?)?.toInt() ?? 0,
        totalApres: (json['total_apres'] as num?)?.toInt() ?? 0,
      );
}

/// Durée de la grâce après expiration, en jours (30, comme le
/// serveur : GRACE_JOURS dans routes/abonnements.ts).
const int dureeGraceJours = 5;

/// Tarifs Base validés par Axel le 26 décembre 2026, remises incluses.
/// 1 an 150 000 FCFA, 3 ans 405 000, 10 ans 1 200 000.
/// Mensuel sans surcharge, engagement annuel.
const Map<int, int> tarifsAbonnement = {1: 150000, 3: 405000, 10: 1200000};

/// Ancien prix barré, avant remise de durée (null pour 1 an).
int? ancienTarifAbonnement(int dureeAnnees) {
  switch (dureeAnnees) {
    case 3:
      return 450000;
    case 10:
      return 1500000;
    default:
      return null;
  }
}

class PlanAbonnement {
  final String code;
  final String nom;
  final int? membresMax;
  final int? annexesMax;
  final int? stockageOctets;
  final int prixAnnuelFcfa;
  final int prixAnnuelCad;
  final int? prixMillionFcfa;
  final int? prixMillionCad;
  final bool taxesEnSusCad;
  final bool publicationEnseignements;
  final Map<int, int> prixDurees;
  final Map<int, int> prixDureesCad;
  const PlanAbonnement({
    required this.code,
    required this.nom,
    this.membresMax,
    this.annexesMax,
    this.stockageOctets,
    required this.prixAnnuelFcfa,
    this.prixAnnuelCad = 0,
    this.prixMillionFcfa,
    this.prixMillionCad,
    this.taxesEnSusCad = true,
    required this.publicationEnseignements,
    this.prixDurees = const {},
    this.prixDureesCad = const {},
  });
  factory PlanAbonnement.fromJson(Map<String, dynamic> j) => PlanAbonnement(
    code: j['code'] as String? ?? 'base',
    nom: j['nom'] as String? ?? 'Base',
    membresMax: (j['membres_max'] as num?)?.toInt(),
    annexesMax: (j['annexes_max'] as num?)?.toInt(),
    stockageOctets:
        ((j['stockage_octets'] ?? j['stockage_inclus_octets']) as num?)
            ?.toInt(),
    prixAnnuelFcfa: (j['prix_annuel_fcfa'] as num?)?.toInt() ?? 0,
    prixAnnuelCad: (j['prix_annuel_cad'] as num?)?.toInt() ?? 0,
    prixMillionFcfa: (j['prix_million_fcfa'] as num?)?.toInt(),
    prixMillionCad: (j['prix_million_cad'] as num?)?.toInt(),
    taxesEnSusCad: j['taxes_en_sus_cad'] as bool? ?? true,
    publicationEnseignements: j['publication_enseignements'] as bool? ?? true,
    prixDurees: (j['prix_durees_fcfa'] as Map? ?? const {}).map(
      (k, v) => MapEntry(int.tryParse('$k') ?? 1, (v as num).toInt()),
    ),
    prixDureesCad: (j['prix_durees_cad'] as Map? ?? const {}).map(
      (k, v) => MapEntry(int.tryParse('$k') ?? 1, (v as num).toInt()),
    ),
  );
  int prixDuree(int duree) => prixDurees[duree] ?? prixAnnuelFcfa * duree;
  int prixDureeCad(int duree) => prixDureesCad[duree] ?? prixAnnuelCad * duree;
}

class UsageAbonnement {
  final int membres;
  final int annexes;
  final int stockageOctets;
  const UsageAbonnement({
    required this.membres,
    required this.annexes,
    required this.stockageOctets,
  });
  factory UsageAbonnement.fromJson(Map<String, dynamic> j) => UsageAbonnement(
    membres: (j['membres'] as num?)?.toInt() ?? 0,
    annexes: (j['annexes'] as num?)?.toInt() ?? 0,
    stockageOctets: (j['stockage_octets'] as num?)?.toInt() ?? 0,
  );
}
