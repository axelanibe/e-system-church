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
    raisons: (json?['raisons'] as List<dynamic>? ?? const [])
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
    this.adressePlaceId,
    this.adresseFournisseur,
    this.adresseConfiance,
    this.adressePrecisionGpsMetres,
    this.adressePrecisionFournisseurMetres,
    this.adresseConfirmeeAt,
    this.geocodageConfigure = false,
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
  final String? adressePlaceId;
  final String? adresseFournisseur;
  final String? adresseConfiance;
  final int? adressePrecisionGpsMetres;
  final int? adressePrecisionFournisseurMetres;
  final DateTime? adresseConfirmeeAt;
  final bool geocodageConfigure;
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
        adressePrecisionMetres: (json['adresse_precision_metres'] as num?)
            ?.toInt(),
        adressePlaceId: json['adresse_place_id'] as String?,
        adresseFournisseur: json['adresse_fournisseur'] as String?,
        adresseConfiance: json['adresse_confiance'] as String?,
        adressePrecisionGpsMetres:
            (json['adresse_precision_gps_metres'] as num?)?.toInt(),
        adressePrecisionFournisseurMetres:
            (json['adresse_precision_fournisseur_metres'] as num?)?.toInt(),
        adresseConfirmeeAt: DateTime.tryParse(
          json['adresse_confirmee_at'] as String? ?? '',
        ),
        geocodageConfigure: json['geocodage_configure'] as bool? ?? false,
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
        signaux: (json['signaux'] as List<dynamic>? ?? const [])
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
        signaux: (json['signaux'] as List<dynamic>? ?? const [])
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

class EgliseCarte {
  const EgliseCarte({
    required this.id,
    required this.code,
    required this.nom,
    required this.latitude,
    required this.longitude,
    this.ministereNom,
    this.ville,
    this.pays,
    this.adresse,
    this.logoUrl,
    this.visibilite = 'approximatif',
    this.distanceMetres,
    this.propreEglise = false,
    this.memeMinistere = false,
    this.visitePrevue = false,
    this.bienvenueActive = false,
    this.bienvenueRayonMetres = 150,
    this.telephone,
    this.whatsappLien,
    this.prochainCulteTitre,
    this.prochainCulteAt,
  });

  final String id;
  final String code;
  final String nom;
  final String? ministereNom;
  final String? ville;
  final String? pays;
  final String? adresse;
  final String? logoUrl;
  final double latitude;
  final double longitude;
  final String visibilite;
  final int? distanceMetres;
  final bool propreEglise;
  final bool memeMinistere;
  final bool visitePrevue;
  final bool bienvenueActive;
  final int bienvenueRayonMetres;
  final String? telephone;
  final String? whatsappLien;
  final String? prochainCulteTitre;
  final DateTime? prochainCulteAt;

  String get distanceLibelle {
    final metres = distanceMetres;
    if (metres == null) return '';
    if (metres < 1000) return '$metres m';
    final km = metres / 1000;
    return '${km.toStringAsFixed(km < 10 ? 1 : 0).replaceAll('.', ',')} km';
  }

  EgliseCarte copieVisitePrevue() => EgliseCarte(
    id: id,
    code: code,
    nom: nom,
    latitude: latitude,
    longitude: longitude,
    ministereNom: ministereNom,
    ville: ville,
    pays: pays,
    adresse: adresse,
    logoUrl: logoUrl,
    visibilite: visibilite,
    distanceMetres: distanceMetres,
    propreEglise: propreEglise,
    memeMinistere: memeMinistere,
    visitePrevue: true,
    bienvenueActive: bienvenueActive,
    bienvenueRayonMetres: bienvenueRayonMetres,
    telephone: telephone,
    whatsappLien: whatsappLien,
    prochainCulteTitre: prochainCulteTitre,
    prochainCulteAt: prochainCulteAt,
  );

  factory EgliseCarte.fromJson(Map<String, dynamic> json) {
    final culte = json['prochain_culte'] is Map
        ? Map<String, dynamic>.from(json['prochain_culte'] as Map)
        : null;
    return EgliseCarte(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      nom: json['nom'] as String? ?? '',
      ministereNom: json['ministere_nom'] as String?,
      ville: json['ville'] as String?,
      pays: json['pays'] as String?,
      adresse: json['adresse'] as String?,
      logoUrl: json['logo_url'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      visibilite: json['visibilite'] as String? ?? 'approximatif',
      distanceMetres: (json['distance_metres'] as num?)?.toInt(),
      propreEglise: json['propre_eglise'] as bool? ?? false,
      memeMinistere: json['meme_ministere'] as bool? ?? false,
      visitePrevue: json['visite_prevue'] as bool? ?? false,
      bienvenueActive: json['bienvenue_active'] as bool? ?? false,
      bienvenueRayonMetres:
          (json['bienvenue_rayon_metres'] as num?)?.toInt() ?? 150,
      telephone: json['telephone'] as String?,
      whatsappLien: json['whatsapp_lien'] as String?,
      prochainCulteTitre: culte?['titre'] as String?,
      prochainCulteAt: DateTime.tryParse(culte?['date_heure'] as String? ?? ''),
    );
  }
}

class FournisseurCarte {
  const FournisseurCarte({
    this.nom = 'OpenStreetMap',
    this.urlTuiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    this.attribution = '© OpenStreetMap contributors',
    this.attributionUrl = 'https://www.openstreetmap.org/copyright',
  });

  final String nom;
  final String urlTuiles;
  final String attribution;
  final String attributionUrl;

  bool get urlTuilesValide {
    final uri = Uri.tryParse(urlTuiles);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        urlTuiles.contains('{z}') &&
        urlTuiles.contains('{x}') &&
        urlTuiles.contains('{y}');
  }

  factory FournisseurCarte.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FournisseurCarte();
    final candidat = FournisseurCarte(
      nom: json['nom'] as String? ?? 'OpenStreetMap',
      urlTuiles:
          json['url_tuiles'] as String? ??
          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      attribution:
          json['attribution'] as String? ?? '© OpenStreetMap contributors',
      attributionUrl:
          json['attribution_url'] as String? ??
          'https://www.openstreetmap.org/copyright',
    );
    return candidat.urlTuilesValide &&
            candidat.attribution.trim().isNotEmpty &&
            Uri.tryParse(candidat.attributionUrl)?.scheme == 'https'
        ? candidat
        : const FournisseurCarte();
  }
}

class AnnuaireEglisesCarte {
  const AnnuaireEglisesCarte({
    this.eglises = const [],
    this.rayonUtiliseKm,
    this.rayonElargi = false,
    this.fournisseurCarte = const FournisseurCarte(),
  });

  final List<EgliseCarte> eglises;
  final int? rayonUtiliseKm;
  final bool rayonElargi;
  final FournisseurCarte fournisseurCarte;

  factory AnnuaireEglisesCarte.fromJson(Map<String, dynamic> json) =>
      AnnuaireEglisesCarte(
        eglises: (json['eglises'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((e) => EgliseCarte.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.id.isNotEmpty)
            .toList(),
        rayonUtiliseKm: (json['rayon_utilise_km'] as num?)?.toInt(),
        rayonElargi: json['rayon_elargi'] as bool? ?? false,
        fournisseurCarte: FournisseurCarte.fromJson(
          json['fournisseur_carte'] is Map
              ? Map<String, dynamic>.from(json['fournisseur_carte'] as Map)
              : null,
        ),
      );
}

class CarteQrBienvenue {
  const CarteQrBienvenue({
    required this.eglise,
    required this.jeton,
    this.expireAt,
    this.message,
  });

  final EgliseCarte eglise;
  final String jeton;
  final DateTime? expireAt;
  final String? message;

  factory CarteQrBienvenue.fromJson(Map<String, dynamic> json) {
    final qr = json['carte_qr'] is Map
        ? Map<String, dynamic>.from(json['carte_qr'] as Map)
        : const <String, dynamic>{};
    return CarteQrBienvenue(
      eglise: EgliseCarte.fromJson(
        Map<String, dynamic>.from(json['eglise'] as Map? ?? const {}),
      ),
      jeton: qr['jeton'] as String? ?? '',
      expireAt: DateTime.tryParse(qr['expire_at'] as String? ?? ''),
      message: json['message'] as String?,
    );
  }
}

class SuggestionAdresse {
  const SuggestionAdresse({
    required this.placeId,
    required this.titre,
    this.detail = '',
    this.types = const [],
    this.confiance = 'probable',
    this.distanceMetres,
  });
  final String placeId;
  final String titre;
  final String detail;
  final List<String> types;
  final String confiance;
  final int? distanceMetres;
  String get confianceLibelle => switch (confiance) {
    'exact' => 'Exact',
    'secteur' => 'Secteur',
    _ => 'Probable',
  };
  factory SuggestionAdresse.fromJson(Map<String, dynamic> json) =>
      SuggestionAdresse(
        placeId: json['place_id'] as String? ?? '',
        titre: json['titre'] as String? ?? 'Lieu',
        detail: json['detail'] as String? ?? '',
        types: (json['types'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(),
        confiance: json['confiance'] as String? ?? 'probable',
        distanceMetres: (json['distance_metres'] as num?)?.toInt(),
      );
}

class DetailAdresse {
  const DetailAdresse({
    required this.placeId,
    required this.nom,
    required this.adresse,
    required this.latitude,
    required this.longitude,
    this.ville,
    this.paysIso,
    this.types = const [],
    this.confiance = 'probable',
    this.precisionFournisseurMetres,
    this.fournisseur = 'google_places',
  });
  final String placeId;
  final String nom;
  final String adresse;
  final String? ville;
  final String? paysIso;
  final double latitude;
  final double longitude;
  final List<String> types;
  final String confiance;
  final int? precisionFournisseurMetres;
  final String fournisseur;
  factory DetailAdresse.fromJson(Map<String, dynamic> json) => DetailAdresse(
    placeId: json['place_id'] as String? ?? '',
    nom: json['nom'] as String? ?? 'Lieu',
    adresse: json['adresse'] as String? ?? '',
    ville: json['ville'] as String?,
    paysIso: json['pays_iso'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
    types: (json['types'] as List<dynamic>? ?? const [])
        .map((e) => '$e')
        .toList(),
    confiance: json['confiance'] as String? ?? 'probable',
    precisionFournisseurMetres: (json['precision_fournisseur_metres'] as num?)
        ?.toInt(),
    fournisseur: json['fournisseur'] as String? ?? 'google_places',
  );
}

class AdresseInverse {
  const AdresseInverse({
    required this.adresse,
    this.ville,
    this.paysIso,
    this.placeId,
    this.confiance = 'probable',
    this.precisionFournisseurMetres,
  });
  final String adresse;
  final String? ville;
  final String? paysIso;
  final String? placeId;
  final String confiance;
  final int? precisionFournisseurMetres;
  factory AdresseInverse.fromJson(Map<String, dynamic> json) => AdresseInverse(
    adresse: json['adresse'] as String? ?? '',
    ville: json['ville'] as String?,
    paysIso: json['pays_iso'] as String?,
    placeId: json['place_id'] as String?,
    confiance: json['confiance'] as String? ?? 'probable',
    precisionFournisseurMetres: (json['precision_fournisseur_metres'] as num?)
        ?.toInt(),
  );
}

class ZoneBienvenue {
  const ZoneBienvenue({
    required this.egliseId,
    required this.nom,
    required this.latitude,
    required this.longitude,
    required this.rayonMetres,
    this.propreEglise = false,
    this.distanceMetres,
  });
  final String egliseId;
  final String nom;
  final double latitude;
  final double longitude;
  final int rayonMetres;
  final bool propreEglise;
  final int? distanceMetres;
  Map<String, dynamic> versNatif() => {
    'eglise_id': egliseId,
    'nom': nom,
    'latitude': latitude,
    'longitude': longitude,
    'rayon_metres': rayonMetres,
  };
  factory ZoneBienvenue.fromJson(Map<String, dynamic> json) => ZoneBienvenue(
    egliseId: json['eglise_id'] as String? ?? '',
    nom: json['nom'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
    rayonMetres: (json['rayon_metres'] as num?)?.toInt() ?? 150,
    propreEglise: json['propre_eglise'] as bool? ?? false,
    distanceMetres: (json['distance_metres'] as num?)?.toInt(),
  );
}
