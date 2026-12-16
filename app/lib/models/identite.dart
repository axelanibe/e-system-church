/// Identité institutionnelle d'une église (`GET /identite`,
/// `PATCH /identite`, phase 2). Une église mère définit son identité,
/// ses branches en héritent obligatoirement : quand l'église est une
/// annexe et que l'identité de la mère est publiée, les champs
/// institutionnels renvoyés sont ceux de la mère ([heritee] vrai).
/// Les champs JSONB ([infosLegales], [couleurs] au-delà de la couleur
/// principale, [parametresDocuments]) ne sont pas éditables dans
/// l'écran de cette phase : ils sont lus, jamais écrits.
class IdentiteInstitutionnelle {
  final String egliseId;
  final String egliseCode;
  final String? egliseCodeFidele;
  final String egliseNom;
  final bool estAnnexe;
  final EgliseMereIdentite? mere;
  final bool heritee;
  final String? statut; // brouillon | publié
  final String? statutMere; // null | brouillon | publié
  final String? nomOfficiel;
  final String? sigle;
  final String? slogan;
  final String? logoUrl;
  final String? couleurPrincipale;
  final Map<String, dynamic>? couleurs;
  final String? adresse;
  final String? ville;
  final String? pays;
  final String? telephone;
  final String? email;
  final String? siteWeb;
  final String? devise;
  final String? fuseauHoraire;
  final String? numeroEnregistrement;
  final String? ncc;
  final Map<String, dynamic>? infosLegales;
  final Map<String, dynamic>? parametresDocuments;
  final String? description;
  final List<dynamic>? horairesCultes;
  final String? adresseLocale;
  final String? villeLocale;
  final String? telephoneLocal;
  final String? emailLocal;

  const IdentiteInstitutionnelle({
    required this.egliseId,
    required this.egliseCode,
    this.egliseCodeFidele,
    required this.egliseNom,
    this.estAnnexe = false,
    this.mere,
    this.heritee = false,
    this.statut,
    this.statutMere,
    this.nomOfficiel,
    this.sigle,
    this.slogan,
    this.logoUrl,
    this.couleurPrincipale,
    this.couleurs,
    this.adresse,
    this.ville,
    this.pays,
    this.telephone,
    this.email,
    this.siteWeb,
    this.devise,
    this.fuseauHoraire,
    this.numeroEnregistrement,
    this.ncc,
    this.infosLegales,
    this.parametresDocuments,
    this.description,
    this.horairesCultes,
    this.adresseLocale,
    this.villeLocale,
    this.telephoneLocal,
    this.emailLocal,
  });

  factory IdentiteInstitutionnelle.fromJson(Map<String, dynamic> json) {
    String texte(Object? valeur) => valeur?.toString() ?? '';
    String? texteOuNull(Object? valeur) {
      final propre = valeur?.toString().trim() ?? '';
      return propre.isEmpty ? null : propre;
    }

    Map<String, dynamic>? objet(Object? valeur) {
      if (valeur is Map) {
        return valeur.map((cle, item) => MapEntry(cle.toString(), item));
      }
      return null;
    }

    final mereJson = objet(json['mere']);
    return IdentiteInstitutionnelle(
      egliseId: texte(json['eglise_id']),
      egliseCode: texte(json['eglise_code']),
      egliseCodeFidele: texteOuNull(json['eglise_code_fidele']),
      egliseNom: texte(json['eglise_nom']),
      estAnnexe: json['est_annexe'] == true,
      mere: mereJson == null ? null : EgliseMereIdentite.fromJson(mereJson),
      heritee: json['heritee'] == true,
      statut: texteOuNull(json['statut']),
      statutMere: texteOuNull(json['statut_mere']),
      nomOfficiel: texteOuNull(json['nom_officiel']),
      sigle: texteOuNull(json['sigle']),
      slogan: texteOuNull(json['slogan']),
      logoUrl: texteOuNull(json['logo_url']),
      couleurPrincipale: texteOuNull(json['couleur_principale']),
      couleurs: objet(json['couleurs']),
      adresse: texteOuNull(json['adresse']),
      ville: texteOuNull(json['ville']),
      pays: texteOuNull(json['pays']),
      telephone: texteOuNull(json['telephone']),
      email: texteOuNull(json['email']),
      siteWeb: texteOuNull(json['site_web']),
      devise: texteOuNull(json['devise']),
      fuseauHoraire: texteOuNull(json['fuseau_horaire']),
      numeroEnregistrement: texteOuNull(json['numero_enregistrement']),
      ncc: texteOuNull(json['ncc']),
      infosLegales: objet(json['infos_legales']),
      parametresDocuments: objet(json['parametres_documents']),
      description: texteOuNull(json['description']),
      horairesCultes: json['horaires_cultes'] is List
          ? List<dynamic>.from(json['horaires_cultes'] as List)
          : null,
      adresseLocale: texteOuNull(json['adresse_locale']),
      villeLocale: texteOuNull(json['ville_locale']),
      telephoneLocal: texteOuNull(json['telephone_local']),
      emailLocal: texteOuNull(json['email_local']),
    );
  }

  /// Sérialisation (clés du contrat) : sert au faux service des tests,
  /// qui applique un PATCH en fusionnant les champs modifiés.
  Map<String, dynamic> toJson() => {
    'eglise_id': egliseId,
    'eglise_code': egliseCode,
    'eglise_code_fidele': egliseCodeFidele,
    'eglise_nom': egliseNom,
    'est_annexe': estAnnexe,
    'mere': mere?.toJson(),
    'heritee': heritee,
    'statut': statut,
    'statut_mere': statutMere,
    'nom_officiel': nomOfficiel,
    'sigle': sigle,
    'slogan': slogan,
    'logo_url': logoUrl,
    'couleur_principale': couleurPrincipale,
    'couleurs': couleurs,
    'adresse': adresse,
    'ville': ville,
    'pays': pays,
    'telephone': telephone,
    'email': email,
    'site_web': siteWeb,
    'devise': devise,
    'fuseau_horaire': fuseauHoraire,
    'numero_enregistrement': numeroEnregistrement,
    'ncc': ncc,
    'infos_legales': infosLegales,
    'parametres_documents': parametresDocuments,
    'description': description,
    'horaires_cultes': horairesCultes,
    'adresse_locale': adresseLocale,
    'ville_locale': villeLocale,
    'telephone_local': telephoneLocal,
    'email_local': emailLocal,
  };
}

/// Église mère d'une annexe (`mere` dans `GET /identite`) : identifiants
/// et nom seulement, jamais les champs institutionnels complets.
class EgliseMereIdentite {
  final String id;
  final String code;
  final String nom;

  const EgliseMereIdentite({
    required this.id,
    required this.code,
    required this.nom,
  });

  factory EgliseMereIdentite.fromJson(Map<String, dynamic> json) =>
      EgliseMereIdentite(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        nom: json['nom']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'code': code, 'nom': nom};
}
