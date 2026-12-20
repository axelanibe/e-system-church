import 'module_eglise.dart';

int _asInt(dynamic value, [int fallback = 0]) {
  if (value == null) return fallback;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

/// Une église sous tutelle, vue par sa mère (`GET /annexes`) : nom, code,
/// ville, statut, niveau dans le réseau, et agrégats seulement, jamais
/// de données nominatives.
class Annexe {
  final String egliseId;
  final String egliseNom;
  final String egliseCode;
  final String? egliseVille;
  final String egliseStatut;
  final int niveau; // 1 = annexe directe, 2 = annexe d'une annexe, …
  final int membresActifs;
  final int nombreContributions;
  final int totalFcfa;

  const Annexe({
    required this.egliseId,
    required this.egliseNom,
    required this.egliseCode,
    this.egliseVille,
    required this.egliseStatut,
    this.niveau = 1,
    required this.membresActifs,
    required this.nombreContributions,
    required this.totalFcfa,
  });

  factory Annexe.fromJson(Map<String, dynamic> json) => Annexe(
    egliseId: json['eglise_id'] as String,
    egliseNom: json['eglise_nom'] as String,
    egliseCode: json['eglise_code'] as String,
    egliseVille: json['eglise_ville'] as String?,
    egliseStatut: json['eglise_statut'] as String? ?? 'active',
    niveau: _asInt(json['niveau'], 1),
    membresActifs: _asInt(json['membres_actifs']),
    nombreContributions: _asInt(json['nombre_contributions']),
    totalFcfa: _asInt(json['total_fcfa']),
  );
}

/// Détail d'une annexe (`GET /annexes/:id`) : chiffres, compteurs et
/// état de ses modules, pour que la mère voie directement ce qui s'y passe.
class AnnexeDetail {
  final String id;
  final String code;
  final String name;
  final String? city;
  final String status;
  final int membresActifs;
  final int nombreContributions;
  final int totalFcfa;
  final int depensesFcfa;
  final int cultes;
  final int presences;
  final int annonces;
  final List<ModuleEglise> modules;
  final AnnexeProjectionActivite projection;

  const AnnexeDetail({
    required this.id,
    required this.code,
    required this.name,
    this.city,
    required this.status,
    required this.membresActifs,
    required this.nombreContributions,
    required this.totalFcfa,
    required this.depensesFcfa,
    required this.cultes,
    required this.presences,
    required this.annonces,
    required this.modules,
    this.projection = const AnnexeProjectionActivite(),
  });

  factory AnnexeDetail.fromJson(Map<String, dynamic> json) {
    final eglise = json['eglise'] as Map<String, dynamic>;
    return AnnexeDetail(
      id: eglise['id'] as String,
      code: eglise['code'] as String,
      name: eglise['name'] as String,
      city: eglise['city'] as String?,
      status: eglise['status'] as String? ?? 'active',
      membresActifs: _asInt(json['membres_actifs']),
      nombreContributions: _asInt(json['nombre_contributions']),
      totalFcfa: _asInt(json['total_fcfa']),
      depensesFcfa: _asInt(json['depenses_fcfa']),
      cultes: _asInt(json['cultes']),
      presences: _asInt(json['presences']),
      annonces: _asInt(json['annonces']),
      modules:
          (json['modules'] as List<dynamic>? ?? [])
              .map((e) => ModuleEglise.fromJson(e as Map<String, dynamic>))
              .toList(),
      projection: AnnexeProjectionActivite.fromJson(
        json['projection'] is Map
            ? Map<String, dynamic>.from(json['projection'] as Map)
            : const {},
      ),
    );
  }
}

/// Membre d'une annexe vu par sa mère (`GET /annexes/:id/membres`),
/// nom, matricule, fonction, département, contact, rôle accès.
class AnnexeMembre {
  final String id;
  final String fullName;
  final String matricule;
  final String? fonction;
  final String? department;
  final String? phone;
  final String? email;
  final String status;
  final String? roleAcces;

  const AnnexeMembre({
    required this.id,
    required this.fullName,
    required this.matricule,
    this.fonction,
    this.department,
    this.phone,
    this.email,
    this.status = 'actif',
    this.roleAcces,
  });

  factory AnnexeMembre.fromJson(Map<String, dynamic> json) => AnnexeMembre(
    id: json['id'] as String,
    fullName: json['full_name'] as String? ?? '',
    matricule: json['matricule'] as String? ?? '',
    fonction: json['fonction'] as String?,
    department: json['department'] as String?,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
    status: json['status'] as String? ?? 'actif',
    roleAcces: json['role_acces'] as String?,
  );

  /// Contact affiché : téléphone d'abord, sinon e-mail, sinon rien.
  String? get contact {
    if (phone != null && phone!.isNotEmpty) return phone;
    if (email != null && email!.isNotEmpty) return email;
    return null;
  }
}

/// Page de membres d'une annexe, avec le total et la suite éventuelle
/// (`next_offset` null quand tout est chargé).
class AnnexeMembresPage {
  final List<AnnexeMembre> membres;
  final int total;
  final int? nextOffset;

  const AnnexeMembresPage({
    required this.membres,
    required this.total,
    this.nextOffset,
  });

  factory AnnexeMembresPage.fromJson(Map<String, dynamic> json) =>
      AnnexeMembresPage(
        membres:
            (json['membres'] as List<dynamic>? ?? [])
                .map((e) => AnnexeMembre.fromJson(e as Map<String, dynamic>))
                .toList(),
        total: _asInt(json['total']),
        nextOffset:
            json['next_offset'] == null ? null : _asInt(json['next_offset']),
      );
}

/// Contribution récente d'une annexe, vue par sa mère.
class AnnexeContributionRecente {
  final String id;
  final String type;
  final int amountFcfa;
  final String paymentMethod;
  final String status;
  final String? note;
  final String? recuNumero;
  final DateTime? createdAt;
  final String? membreNom;
  final String? membreMatricule;

  const AnnexeContributionRecente({
    required this.id,
    required this.type,
    required this.amountFcfa,
    required this.paymentMethod,
    required this.status,
    this.note,
    this.recuNumero,
    this.createdAt,
    this.membreNom,
    this.membreMatricule,
  });

  factory AnnexeContributionRecente.fromJson(Map<String, dynamic> json) =>
      AnnexeContributionRecente(
        id: json['id'] as String,
        type: json['type'] as String? ?? '',
        amountFcfa: _asInt(json['amount_fcfa']),
        paymentMethod: json['payment_method'] as String? ?? '',
        status: json['status'] as String? ?? '',
        note: json['note'] as String?,
        recuNumero: json['recu_numero'] as String?,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        membreNom: json['membre_nom'] as String?,
        membreMatricule: json['membre_matricule'] as String?,
      );
}

/// Dépense récente d'une annexe, vue par sa mère. [source] vaut
/// « depense » (table des dépenses) ou « contribution » (contribution
/// de type dépense), les deux formes réelles de l'application.
class AnnexeDepenseRecente {
  final String id;
  final String source;
  final String libelle;
  final int montantFcfa;
  final String statut;
  final String? modePaiement;
  final String? reference;
  final DateTime? dateDepense;
  final DateTime? createdAt;

  const AnnexeDepenseRecente({
    required this.id,
    required this.source,
    required this.libelle,
    required this.montantFcfa,
    required this.statut,
    this.modePaiement,
    this.reference,
    this.dateDepense,
    this.createdAt,
  });

  factory AnnexeDepenseRecente.fromJson(Map<String, dynamic> json) =>
      AnnexeDepenseRecente(
        id: json['id'] as String,
        source: json['source'] as String? ?? 'depense',
        libelle: json['libelle'] as String? ?? 'Dépense',
        montantFcfa: _asInt(json['montant_fcfa']),
        statut: json['statut'] as String? ?? '',
        modePaiement: json['mode_paiement'] as String?,
        reference: json['reference'] as String?,
        dateDepense: DateTime.tryParse(json['date_depense'] as String? ?? ''),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}

/// Finances d'une annexe vues par sa mère (`GET /annexes/:id/finances`),
/// en lecture seule : soldes, contributions et dépenses récentes.
class AnnexeFinances {
  final int soldeCaisseFcfa;
  final int entreesCaisseFcfa;
  final int sortiesCaisseFcfa;
  final int nombreMouvementsCaisse;
  final int totalContributionsConfirmeesFcfa;
  final int nombreContributionsConfirmees;
  final int depensesPayeesFcfa;
  final int nombreDepensesPayees;
  final int depensesContributionsConfirmeesFcfa;
  final int totalDepensesFcfa;
  final int dimesFcfa;
  final int offrandesFcfa;
  final List<AnnexeContributionRecente> contributionsRecentes;
  final int contributionsTotal;
  final int? contributionsNextOffset;
  final List<AnnexeDepenseRecente> depensesRecentes;
  final int depensesTotal;
  final int? depensesNextOffset;

  const AnnexeFinances({
    required this.soldeCaisseFcfa,
    required this.entreesCaisseFcfa,
    required this.sortiesCaisseFcfa,
    required this.nombreMouvementsCaisse,
    required this.totalContributionsConfirmeesFcfa,
    required this.nombreContributionsConfirmees,
    required this.depensesPayeesFcfa,
    required this.nombreDepensesPayees,
    required this.depensesContributionsConfirmeesFcfa,
    required this.totalDepensesFcfa,
    this.dimesFcfa = 0,
    this.offrandesFcfa = 0,
    required this.contributionsRecentes,
    required this.contributionsTotal,
    this.contributionsNextOffset,
    required this.depensesRecentes,
    required this.depensesTotal,
    this.depensesNextOffset,
  });

  factory AnnexeFinances.fromJson(Map<String, dynamic> json) {
    final soldes = json['soldes'] as Map<String, dynamic>? ?? {};
    return AnnexeFinances(
      soldeCaisseFcfa: _asInt(soldes['solde_caisse_fcfa']),
      entreesCaisseFcfa: _asInt(soldes['entrees_caisse_fcfa']),
      sortiesCaisseFcfa: _asInt(soldes['sorties_caisse_fcfa']),
      nombreMouvementsCaisse: _asInt(soldes['nombre_mouvements_caisse']),
      totalContributionsConfirmeesFcfa: _asInt(
        soldes['total_contributions_confirmees_fcfa'],
      ),
      nombreContributionsConfirmees: _asInt(
        soldes['nombre_contributions_confirmees'],
      ),
      depensesPayeesFcfa: _asInt(soldes['depenses_payees_fcfa']),
      nombreDepensesPayees: _asInt(soldes['nombre_depenses_payees']),
      depensesContributionsConfirmeesFcfa: _asInt(
        soldes['depenses_contributions_confirmees_fcfa'],
      ),
      totalDepensesFcfa: _asInt(soldes['total_depenses_fcfa']),
      dimesFcfa: _asInt(
        ((json['totaux_par_type'] as Map?)?['dime'] as Map?)?['total_fcfa'],
      ),
      offrandesFcfa: _asInt(
        ((json['totaux_par_type'] as Map?)?['offrande'] as Map?)?['total_fcfa'],
      ),
      contributionsRecentes:
          (json['contributions_recentes'] as List<dynamic>? ?? [])
              .map(
                (e) => AnnexeContributionRecente.fromJson(
                  e as Map<String, dynamic>,
                ),
              )
              .toList(),
      contributionsTotal: _asInt(json['contributions_total']),
      contributionsNextOffset:
          json['contributions_next_offset'] == null
              ? null
              : _asInt(json['contributions_next_offset']),
      depensesRecentes:
          (json['depenses_recentes'] as List<dynamic>? ?? [])
              .map(
                (e) => AnnexeDepenseRecente.fromJson(e as Map<String, dynamic>),
              )
              .toList(),
      depensesTotal: _asInt(json['depenses_total']),
      depensesNextOffset:
          json['depenses_next_offset'] == null
              ? null
              : _asInt(json['depenses_next_offset']),
    );
  }
}

/// Activité Projection, Mélangeur et Direct d'une tutelle.
/// Lecture mère seulement, aucun contenu média, aucune écriture.
class AnnexeProjectionActivite {
  final int demandes;
  final int enAttente;
  final int projetees;
  final int directes;
  final int locales;
  final int sessionsActives;
  final List<AnnexeProjectionRecente> recentes;

  const AnnexeProjectionActivite({
    this.demandes = 0,
    this.enAttente = 0,
    this.projetees = 0,
    this.directes = 0,
    this.locales = 0,
    this.sessionsActives = 0,
    this.recentes = const [],
  });

  factory AnnexeProjectionActivite.fromJson(Map<String, dynamic> json) =>
      AnnexeProjectionActivite(
        demandes: _asInt(json['demandes']),
        enAttente: _asInt(json['en_attente']),
        projetees: _asInt(json['projetees']),
        directes: _asInt(json['directes']),
        locales: _asInt(json['locales']),
        sessionsActives: _asInt(json['sessions_actives']),
        recentes:
            (json['recentes'] as List<dynamic>? ?? [])
                .whereType<Map>()
                .map(
                  (e) => AnnexeProjectionRecente.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList(),
      );
}

class AnnexeProjectionRecente {
  final String titre;
  final String type;
  final String statut;
  final String transport;
  final bool direct;
  final String envoyeurNom;
  final String envoyeurRole;
  final DateTime? creeLe;

  const AnnexeProjectionRecente({
    required this.titre,
    required this.type,
    required this.statut,
    required this.transport,
    required this.direct,
    required this.envoyeurNom,
    required this.envoyeurRole,
    this.creeLe,
  });

  factory AnnexeProjectionRecente.fromJson(Map<String, dynamic> json) =>
      AnnexeProjectionRecente(
        titre: json['titre'] as String? ?? 'Média',
        type: json['type'] as String? ?? 'photo',
        statut: json['statut'] as String? ?? 'en_attente',
        transport: json['transport'] as String? ?? 'internet',
        direct: json['direct'] == true,
        envoyeurNom: json['envoyeur_nom'] as String? ?? '',
        envoyeurRole: json['envoyeur_role'] as String? ?? '',
        creeLe: DateTime.tryParse('${json['cree_le'] ?? ''}'),
      );
}
