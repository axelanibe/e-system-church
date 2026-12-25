/// Centre Accueil culte, maquette validée par Axel.
class DemandeCentreAccueil {
  final String id;
  final String type;
  final String nom;
  final String source;
  final String? motif;
  final String? texteTv;
  final String? assigneA;
  final String? assigneNom;
  final String? valideParNom;
  final bool afficherNomTv;
  final bool partagerContact;
  final String? telephone;
  final String statut;
  final int ordre;
  final String? visiteurId;
  final bool saluee;
  final bool messageEnvoye;
  final bool appelFait;
  final DateTime? creeLe;

  const DemandeCentreAccueil({
    required this.id,
    required this.type,
    required this.nom,
    required this.source,
    this.motif,
    this.texteTv,
    this.assigneA,
    this.assigneNom,
    this.valideParNom,
    this.afficherNomTv = false,
    this.partagerContact = false,
    this.telephone,
    required this.statut,
    this.ordre = 0,
    this.visiteurId,
    this.saluee = false,
    this.messageEnvoye = false,
    this.appelFait = false,
    this.creeLe,
  });

  String get libelleType => switch (type) {
    'temoignage' => 'Témoignage',
    'nouvelle_personne' => 'Nouvelle personne',
    'priere' => 'Prière',
    'assistance' => 'Assistance',
    'urgence_discrete' => 'Urgence discrète',
    _ => type,
  };

  String get libelleSource => switch (source) {
    'main_levee' => 'Main levée',
    'qr_television' => 'QR télévision',
    _ => 'Accueil',
  };

  String get heure {
    final d = creeLe?.toLocal();
    if (d == null) return '';
    return '${d.hour.toString().padLeft(2, '0')} h '
        '${d.minute.toString().padLeft(2, '0')}';
  }

  factory DemandeCentreAccueil.fromJson(Map<String, dynamic> json) =>
      DemandeCentreAccueil(
        id: '${json['id']}',
        type: '${json['type']}',
        nom: '${json['nom']}',
        source: '${json['source'] ?? 'accueil'}',
        motif: json['motif']?.toString(),
        texteTv: json['texte_tv']?.toString(),
        assigneA: json['assigne_a']?.toString(),
        assigneNom: json['assigne_nom']?.toString(),
        valideParNom: json['valide_par_nom']?.toString(),
        afficherNomTv: json['afficher_nom_tv'] == true,
        partagerContact: json['partager_contact'] == true,
        telephone: json['telephone']?.toString(),
        statut: '${json['statut']}',
        ordre: (json['ordre'] as num?)?.toInt() ?? 0,
        visiteurId: json['visiteur_id']?.toString(),
        saluee: json['saluee'] == true,
        messageEnvoye: json['message_envoye'] == true,
        appelFait: json['appel_fait'] == true,
        creeLe: DateTime.tryParse('${json['created_at'] ?? ''}'),
      );
}

class CentreAccueilData {
  final List<DemandeCentreAccueil> demandes;
  final Map<String, int> resume;
  final String role;

  const CentreAccueilData({
    required this.demandes,
    required this.resume,
    required this.role,
  });

  int chiffre(String cle) => resume[cle] ?? 0;

  factory CentreAccueilData.fromJson(Map<String, dynamic> json) =>
      CentreAccueilData(
        demandes:
            ((json['demandes'] as List?) ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(DemandeCentreAccueil.fromJson)
                .toList(),
        resume: ((json['resume'] as Map?) ?? const {}).map(
          (k, v) => MapEntry('$k', (v as num?)?.toInt() ?? 0),
        ),
        role: '${json['role'] ?? ''}',
      );
}

class SessionQrCentreAccueil {
  final String jeton;
  final String chemin;
  final DateTime? expireLe;

  const SessionQrCentreAccueil({
    required this.jeton,
    required this.chemin,
    this.expireLe,
  });

  factory SessionQrCentreAccueil.fromJson(Map<String, dynamic> json) =>
      SessionQrCentreAccueil(
        jeton: '${json['jeton']}',
        chemin: '${json['chemin']}',
        expireLe: DateTime.tryParse('${json['expire_le'] ?? ''}'),
      );
}
