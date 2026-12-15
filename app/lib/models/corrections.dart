import '../utils/format.dart';

/// Lot 8, correction des erreurs par l'église.
/// Entités corrigeables par les trois points, motif obligatoire.
abstract final class EntiteCorrection {
  static const String membre = 'membre';
  static const String contribution = 'contribution';
  static const String depense = 'depense';
  static const String presence = 'presence';
  static const String acte = 'acte';
  static const String activite = 'activite';
  static const String departement = 'departement';
  static const String famille = 'famille';
  static const String cellule = 'cellule';
}

/// Une ligne d'historique de correction, visible par l'admin seul.
/// Avant, après, motif, auteur et date viennent du journal d'audit
/// de l'église de la session, jamais d'une autre église.
class HistoriqueCorrection {
  final String id;
  final String action;
  final String? motif;
  final Map<String, dynamic>? avant;
  final Map<String, dynamic>? apres;
  final String? auteur;
  final DateTime? date;

  const HistoriqueCorrection({
    required this.id,
    required this.action,
    this.motif,
    this.avant,
    this.apres,
    this.auteur,
    this.date,
  });

  factory HistoriqueCorrection.fromJson(Map<String, dynamic> json) =>
      HistoriqueCorrection(
        id: json['id'] as String,
        action: json['action'] as String? ?? '',
        motif: json['motif'] as String?,
        avant: (json['avant'] as Map?)?.cast<String, dynamic>(),
        apres: (json['apres'] as Map?)?.cast<String, dynamic>(),
        auteur: json['auteur'] as String?,
        date: parseDate(json['date'] as String?),
      );

  /// Libellé court de l'action, jamais le code brut du serveur.
  String get libelle {
    if (action.endsWith('.corrige')) return 'Correction';
    if (action.endsWith('.supprime_correction')) return 'Suppression';
    if (action.endsWith('.supprime')) return 'Suppression';
    if (action.endsWith('.modifie')) return 'Modification';
    if (action.endsWith('.cree') || action.endsWith('.generee')) {
      return 'Création';
    }
    if (action.endsWith('.annulee')) return 'Annulation';
    if (action.endsWith('.pointee')) return 'Pointage';
    return 'Action';
  }
}

/// Libellés français des champs montrés dans l'avant après.
const Map<String, String> libellesChampsCorrection = {
  'full_name': 'Nom',
  'phone': 'Téléphone',
  'email': 'Courriel',
  'birth_date': 'Date de naissance',
  'sexe': 'Sexe',
  'department': 'Département',
  'fonction': 'Fonction',
  'poste': 'Poste',
  'cell_group': 'Cellule',
  'status': 'Statut',
  'statut': 'Statut',
  'date_mariage': 'Date de mariage',
  'date_conversion': 'Date de conversion',
  'matricule': 'Matricule',
  'member_id': 'Membre',
  'type': 'Type',
  'amount_fcfa': 'Montant',
  'montant_fcfa': 'Montant',
  'payment_method': 'Moyen de paiement',
  'payment_ref': 'Référence',
  'note': 'Note',
  'recu_numero': 'Reçu',
  'campagne_id': 'Campagne',
  'poste_id': 'Poste budgétaire',
  'motif': 'Motif de la dépense',
  'justificatif_ref': 'Justificatif',
  'date_depense': 'Date de la dépense',
  'reference': 'Référence',
  'mode_paiement': 'Mode de paiement',
  'fournisseur_beneficiaire': 'Fournisseur',
  'mode': 'Mode de pointage',
  'pointe_at': 'Pointé le',
  'culte_id': 'Culte',
  'event_id': 'Événement',
  'titre': 'Titre',
  'description': 'Description',
  'date_heure': 'Date et heure',
  'lieu': 'Lieu',
  'responsable': 'Responsable',
  'numero': 'Numéro',
  'annee': 'Année',
  'total_fcfa': 'Total',
  'nb_dons': 'Nombre de dons',
  'date_emission': 'Date d’émission',
  'remplace_id': 'Remplace',
  'created_at': 'Créé le',
  'nom': 'Nom',
  'responsable_member_id': 'Responsable',
  'chef_famille_id': 'Chef',
  'adresse': 'Adresse',
  'telephone': 'Téléphone',
  'quartier': 'Quartier',
  'jour_reunion': 'Jour de réunion',
  'heure_reunion': 'Heure de réunion',
};

String libelleChampCorrection(String cle) =>
    libellesChampsCorrection[cle] ?? cle.replaceAll('_', ' ');
