import '../utils/format.dart';

/// Contribution financière (`contributions`) : dîme, offrande, don,
/// dépense ou cotisation.
class Contribution {
  final String id;
  final String type; // dime | offrande | don | depense | cotisation
  final int amountFcfa;
  final String
  paymentMethod; // wave | orange_money | mtn_momo | especes | virement
  final String? paymentRef;
  final String status; // en_attente | confirme | annule
  final String? note;
  final String? memberId;
  final String? membreNom;
  final String? membreMatricule;
  final String? campagneId;
  final DateTime? createdAt;
  final String? dateContribution;
  final String? lieuCollecte;
  final String? lieuCollecteId;
  final String? promesseId;

  /// Numéro de reçu (T7) : REC-AAAA-NNNN, émis à la confirmation.
  final String? recuNumero;

  /// Champs du reçu (`GET /contributions/:id` → `{ recu }`).
  final String? egliseNom;
  final String? egliseCode;

  const Contribution({
    required this.id,
    required this.type,
    required this.amountFcfa,
    required this.paymentMethod,
    this.paymentRef,
    required this.status,
    this.note,
    this.memberId,
    this.membreNom,
    this.membreMatricule,
    this.campagneId,
    this.createdAt,
    this.dateContribution,
    this.lieuCollecte,
    this.lieuCollecteId,
    this.promesseId,
    this.recuNumero,
    this.egliseNom,
    this.egliseCode,
  });

  factory Contribution.fromJson(Map<String, dynamic> json) => Contribution(
    id: json['id'] as String,
    type: json['type'] as String,
    amountFcfa: (json['amount_fcfa'] as num).toInt(),
    paymentMethod: json['payment_method'] as String,
    paymentRef: json['payment_ref'] as String?,
    status: json['status'] as String? ?? 'en_attente',
    note: json['note'] as String?,
    memberId: json['member_id'] as String?,
    membreNom: json['membre_nom'] as String?,
    membreMatricule: json['membre_matricule'] as String?,
    campagneId: json['campagne_id'] as String?,
    createdAt: parseDate(json['created_at'] as String?),
    dateContribution: json['date_contribution'] as String?,
    lieuCollecte: json['lieu_collecte'] as String?,
    lieuCollecteId: json['lieu_collecte_id'] as String?,
    promesseId: json['promesse_id'] as String?,
    recuNumero: json['recu_numero'] as String?,
    egliseNom: json['eglise_nom'] as String?,
    egliseCode: json['eglise_code'] as String?,
  );

  static String labelForTypePluriel(String type) {
    switch (type) {
      case 'dime':
        return 'Dîmes confirmées';
      case 'offrande':
        return 'Offrandes confirmées';
      case 'don':
        return 'Dons confirmés';
      case 'depense':
        return 'Dépenses confirmées';
      case 'cotisation':
        return 'Cotisations confirmées';
      case 'engagement':
        return 'Engagements';
      case 'appel_fonds':
        return 'Appels de fonds';
      case 'don_nature':
        return 'Dons en nature';
      default:
        return type;
    }
  }

  static String labelForType(String type) {
    switch (type) {
      case 'dime':
        return 'Dîme';
      case 'offrande':
        return 'Offrande';
      case 'don':
        return 'Don';
      case 'depense':
        return 'Dépense';
      case 'cotisation':
        return 'Cotisation';
      case 'engagement':
        return 'Engagement';
      case 'appel_fonds':
        return 'Appel de fonds';
      case 'don_nature':
        return 'Don en nature';
      default:
        return type;
    }
  }

  static String labelForPayment(String method) {
    switch (method) {
      case 'wave':
        return 'Wave';
      case 'orange_money':
        return 'Orange Money';
      case 'mtn_momo':
        return 'MTN MoMo';
      case 'especes':
        return 'Espèces';
      case 'virement':
        return 'Virement';
      case 'cheque':
        return 'Chèque';
      case 'en_nature':
        return 'En nature';
      case 'mobile_money':
        return 'Mobile money';
      default:
        return method;
    }
  }

  static String labelForStatus(String status) {
    switch (status) {
      case 'en_attente':
        return 'En attente';
      case 'confirme':
        return 'Confirmée';
      case 'annule':
        return 'Annulée';
      default:
        return status;
    }
  }

  String get lieuLabel => switch (lieuCollecte) {
    'culte' => 'Culte',
    'cellule' => 'Cellule',
    'campagne' => 'Campagne d’évangélisation',
    'bureau' => 'Bureau',
    'autre' => 'Autre',
    _ => '',
  };

  DateTime? get dateAffichee => parseDate(dateContribution) ?? createdAt;

  String get typeLabel => labelForType(type);
  String get paymentLabel => labelForPayment(paymentMethod);
  String get statusLabel => labelForStatus(status);
}

/// Totaux par type (`GET /contributions` : `{ contributions, totaux }`).
class ContributionTotals {
  final int totalFcfa;
  final int nombre;

  const ContributionTotals({required this.totalFcfa, required this.nombre});

  factory ContributionTotals.fromJson(Map<String, dynamic> json) =>
      ContributionTotals(
        totalFcfa: (json['total_fcfa'] as num?)?.toInt() ?? 0,
        nombre: (json['nombre'] as num?)?.toInt() ?? 0,
      );
}

/// Page de contributions avec totaux par type.
class ContributionPage {
  final List<Contribution> contributions;
  final Map<String, ContributionTotals> totaux;

  /// Mois réels présents en base, format AAAA-MM, décroissants.
  final List<String> periodes;

  const ContributionPage({
    required this.contributions,
    required this.totaux,
    this.periodes = const [],
  });
}
