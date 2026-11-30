import '../utils/format.dart';

/// Chiffres d’un rapport de culte ou d’activité, calculés par le
/// serveur À LA LECTURE, jamais stockés (règle d’or read-heavy).
/// - `presences` : présences pointées d’un culte ; null pour une
///   activité (pas de pointage pour les activités).
/// - `confirmations` : confirmations « Je serai présent ».
/// - contributions : enregistrées le jour de l’événement ; la table
///   `contributions` n’a aucun lien avec un culte ou une activité,
///   `contributionsNote` l’indique clairement.
class ChiffresRapport {
  final int? presences;
  final int confirmations;
  final int contributionsNombre;
  final int contributionsTotalFcfa;
  final String? contributionsNote;

  const ChiffresRapport({
    this.presences,
    required this.confirmations,
    required this.contributionsNombre,
    required this.contributionsTotalFcfa,
    this.contributionsNote,
  });

  factory ChiffresRapport.fromJson(Map<String, dynamic> json) =>
      ChiffresRapport(
        presences: (json['presences'] as num?)?.toInt(),
        confirmations: (json['confirmations'] as num?)?.toInt() ?? 0,
        contributionsNombre:
            (json['contributions_nombre'] as num?)?.toInt() ?? 0,
        contributionsTotalFcfa:
            (json['contributions_total_fcfa'] as num?)?.toInt() ?? 0,
        contributionsNote: json['contributions_note'] as String?,
      );
}

/// Événement lié à un rapport (culte ou activité) : titre, date,
/// lieu. Renvoyé par le serveur avec chaque rapport.
class EvenementRapport {
  final String id;
  final String titre;
  final String dateHeure;
  final String? lieu;

  const EvenementRapport({
    required this.id,
    required this.titre,
    required this.dateHeure,
    this.lieu,
  });

  factory EvenementRapport.fromJson(Map<String, dynamic> json) =>
      EvenementRapport(
        id: json['id'] as String,
        titre: json['titre'] as String,
        dateHeure: json['date_heure'] as String,
        lieu: json['lieu'] as String?,
      );

  DateTime? get date => parseDate(dateHeure);
}

/// Rapport de culte ou d’activité (`rapports_culte_activite`,
/// migration 046) : compte rendu rédigé par l’administrateur, lié à
/// un culte passé ou à une activité passée. Section séparée de la
/// programmation.
class RapportCulteActivite {
  final String id;
  final String type; // culte | activite
  final String? culteId;
  final String? activiteId;
  final String compteRendu;
  final String? signataire;
  final EvenementRapport? evenement;
  final ChiffresRapport? chiffres;
  final DateTime? createdAt;

  const RapportCulteActivite({
    required this.id,
    required this.type,
    this.culteId,
    this.activiteId,
    required this.compteRendu,
    this.signataire,
    this.evenement,
    this.chiffres,
    this.createdAt,
  });

  factory RapportCulteActivite.fromJson(Map<String, dynamic> json) =>
      RapportCulteActivite(
        id: json['id'] as String,
        type: json['type'] as String,
        culteId: json['culte_id'] as String?,
        activiteId: json['activite_id'] as String?,
        compteRendu: json['compte_rendu'] as String,
        signataire: json['signataire'] as String?,
        evenement: json['evenement'] == null
            ? null
            : EvenementRapport.fromJson(
                json['evenement'] as Map<String, dynamic>,
              ),
        chiffres: json['chiffres'] == null
            ? null
            : ChiffresRapport.fromJson(
                json['chiffres'] as Map<String, dynamic>,
              ),
        createdAt: parseDate(json['created_at'] as String?),
      );

  bool get estCulte => type == 'culte';

  String get typeLabel => estCulte ? 'Culte' : 'Activité';
}
