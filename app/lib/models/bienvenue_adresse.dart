/// Bienvenue église lot 1, adresse consentement qualité WhatsApp.
class QualiteAdresse {
  const QualiteAdresse({
    this.score = 0,
    this.niveau = 'a_confirmer',
    this.raisons = const [],
  });

  final int score;
  final String niveau;
  final List<String> raisons;

  String get libelle => switch (niveau) {
    'bonne' => 'bonne',
    'moyenne' => 'moyenne',
    'faible' => 'faible',
    _ => 'à confirmer',
  };

  factory QualiteAdresse.fromJson(Map<String, dynamic>? json) => QualiteAdresse(
    score: (json?['score'] as num?)?.toInt() ?? 0,
    niveau: json?['niveau'] as String? ?? 'a_confirmer',
    raisons:
        (json?['raisons'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
  );
}

class ReglageBienvenueAdresse {
  const ReglageBienvenueAdresse({
    this.egliseNom = '',
    this.estTutelle = false,
    this.bienvenueActive = false,
    this.rayonMetres = 150,
    this.adresse,
    this.ville,
    this.paysIso,
    this.latitude,
    this.longitude,
    this.adresseSource,
    this.adressePrecisionMetres,
    this.visibilite = 'masque',
    this.visibiliteDemandee,
    this.lienMap,
    this.revendicationStatut = 'non_demandee',
    this.whatsappNumero,
    this.whatsappConsentement = false,
    this.whatsappLien,
    this.qualite = const QualiteAdresse(),
    this.message,
    this.doublonPossible = false,
    this.signaux = const [],
  });

  final String egliseNom;
  final bool estTutelle;
  final bool bienvenueActive;
  final int rayonMetres;
  final String? adresse;
  final String? ville;
  final String? paysIso;
  final double? latitude;
  final double? longitude;
  final String? adresseSource;
  final int? adressePrecisionMetres;
  final String visibilite;
  final String? visibiliteDemandee;
  final String? lienMap;
  final String revendicationStatut;
  final String? whatsappNumero;
  final bool whatsappConsentement;
  final String? whatsappLien;
  final QualiteAdresse qualite;
  final String? message;
  final bool doublonPossible;
  final List<String> signaux;

  factory ReglageBienvenueAdresse.fromJson(Map<String, dynamic> json) =>
      ReglageBienvenueAdresse(
        egliseNom: json['eglise_nom'] as String? ?? '',
        estTutelle: json['est_tutelle'] as bool? ?? false,
        bienvenueActive: json['bienvenue_active'] as bool? ?? false,
        rayonMetres: (json['rayon_metres'] as num?)?.toInt() ?? 150,
        adresse: json['adresse'] as String?,
        ville: json['ville'] as String?,
        paysIso: json['pays_iso'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        adresseSource: json['adresse_source'] as String?,
        adressePrecisionMetres:
            (json['adresse_precision_metres'] as num?)?.toInt(),
        visibilite: json['visibilite'] as String? ?? 'masque',
        visibiliteDemandee: json['visibilite_demandee'] as String?,
        lienMap: json['lien_map'] as String?,
        revendicationStatut:
            json['revendication_statut'] as String? ?? 'non_demandee',
        whatsappNumero: json['whatsapp_numero'] as String?,
        whatsappConsentement: json['whatsapp_consentement'] as bool? ?? false,
        whatsappLien: json['whatsapp_lien'] as String?,
        qualite: QualiteAdresse.fromJson(
          json['qualite'] is Map
              ? Map<String, dynamic>.from(json['qualite'] as Map)
              : null,
        ),
        message: json['message'] as String?,
        doublonPossible: json['doublon_possible'] as bool? ?? false,
        signaux:
            (json['signaux'] as List<dynamic>? ?? const [])
                .map((e) => '$e')
                .toList(),
      );
}

class ApercuImportAdresse {
  const ApercuImportAdresse({
    this.latitude,
    this.longitude,
    this.placeId,
    this.coordonneesLisibles = false,
    this.lienCourt = false,
    this.doublonPossible = false,
    this.signaux = const [],
    this.message = '',
    this.qualite = const QualiteAdresse(),
  });

  final double? latitude;
  final double? longitude;
  final String? placeId;
  final bool coordonneesLisibles;
  final bool lienCourt;
  final bool doublonPossible;
  final List<String> signaux;
  final String message;
  final QualiteAdresse qualite;

  factory ApercuImportAdresse.fromJson(Map<String, dynamic> json) =>
      ApercuImportAdresse(
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        placeId: json['place_id'] as String?,
        coordonneesLisibles: json['coordonnees_lisibles'] as bool? ?? false,
        lienCourt: json['lien_court'] as bool? ?? false,
        doublonPossible: json['doublon_possible'] as bool? ?? false,
        signaux:
            (json['signaux'] as List<dynamic>? ?? const [])
                .map((e) => '$e')
                .toList(),
        message: json['message'] as String? ?? '',
        qualite: QualiteAdresse.fromJson(
          json['qualite'] is Map
              ? Map<String, dynamic>.from(json['qualite'] as Map)
              : null,
        ),
      );
}
