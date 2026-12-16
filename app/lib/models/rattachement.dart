import '../utils/format.dart';

/// Demande de tutelle. Même compte église avant et après décision.
/// Avant acceptation, la mère ne voit que les comptes du transfert.
class Rattachement {
  final String id;
  final String status;
  final String egliseId;
  final String egliseCode;
  final String egliseNom;
  final String? egliseVille;
  final DateTime? createdAt;
  final String origine;
  final String? message;
  final String? decisionMotif;
  final int membres;
  final int contributions;
  final int depenses;
  final int mouvementsCaisse;
  final int historique;

  const Rattachement({
    required this.id,
    required this.status,
    required this.egliseId,
    required this.egliseCode,
    required this.egliseNom,
    this.egliseVille,
    this.createdAt,
    this.origine = 'code_eglise',
    this.message,
    this.decisionMotif,
    this.membres = 0,
    this.contributions = 0,
    this.depenses = 0,
    this.mouvementsCaisse = 0,
    this.historique = 0,
  });

  factory Rattachement.fromJson(Map<String, dynamic> json) {
    final snapshot = json['transfert_snapshot'];
    final comptes =
        snapshot is Map
            ? Map<String, dynamic>.from(snapshot)
            : const <String, dynamic>{};
    int nombre(String cle) => (comptes[cle] as num?)?.toInt() ?? 0;
    return Rattachement(
      id: json['id'] as String,
      status: json['status'] as String? ?? 'en_attente',
      egliseId:
          json['eglise_id'] as String? ?? json['church_id'] as String? ?? '',
      egliseCode: json['eglise_code'] as String? ?? '',
      egliseNom:
          json['eglise_nom'] as String? ??
          json['parent_nom'] as String? ??
          'Église mère',
      egliseVille: json['eglise_ville'] as String?,
      createdAt: parseDate(json['created_at'] as String?),
      origine: json['origine'] as String? ?? 'code_eglise',
      message: json['message'] as String?,
      decisionMotif: json['decision_motif'] as String?,
      membres: nombre('membres'),
      contributions: nombre('contributions'),
      depenses: nombre('depenses'),
      mouvementsCaisse: nombre('mouvements_caisse'),
      historique: nombre('historique'),
    );
  }

  Rattachement copyWith({String? status}) => Rattachement(
    id: id,
    status: status ?? this.status,
    egliseId: egliseId,
    egliseCode: egliseCode,
    egliseNom: egliseNom,
    egliseVille: egliseVille,
    createdAt: createdAt,
    origine: origine,
    message: message,
    decisionMotif: decisionMotif,
    membres: membres,
    contributions: contributions,
    depenses: depenses,
    mouvementsCaisse: mouvementsCaisse,
    historique: historique,
  );

  static String labelForStatus(String status) {
    switch (status) {
      case 'en_attente':
        return 'En attente';
      case 'acceptee':
        return 'Acceptée';
      case 'refusee':
        return 'Refusée';
      case 'annulee':
        return 'Annulée';
      default:
        return status;
    }
  }

  String get statusLabel => labelForStatus(status);

  String get origineLabel => switch (origine) {
    'inscription' => 'Depuis l’inscription',
    'code_tutelle' => 'Code de tutelle',
    _ => 'Code de l’église mère',
  };

  /// Résumé court, accord singulier et pluriel.
  /// Historique gardé, dit une seule fois.
  String get transfertResume {
    String nombre(int n, String singulier, String pluriel) =>
        '$n ${n <= 1 ? singulier : pluriel}';
    return '${nombre(membres, 'membre', 'membres')} · '
        '${nombre(contributions, 'contribution', 'contributions')} · '
        '${nombre(depenses, 'dépense', 'dépenses')} · '
        'historique gardé';
  }
}

/// Résultat de `GET /rattachements`, demandes reçues et émises.
class RattachementsResult {
  final List<Rattachement> recues;
  final List<Rattachement> emises;

  const RattachementsResult({required this.recues, required this.emises});
}
