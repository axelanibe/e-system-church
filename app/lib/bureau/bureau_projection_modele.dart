import 'dart:convert';

/// Modèle projection lot 4. Aucune donnée inventée.
/// Versets Louis Segond 1910 exacts depuis les assets Bible.
/// Paroles saisies par l'église, gardées en cache local chiffré.

enum BureauDiapoType {
  verset,
  chant,
  annonce,
  minuteur,
  logo,
  noir,
  photo,
  video,
}

class BureauDiapo {
  const BureauDiapo({
    required this.type,
    this.titre = '',
    this.texte = '',
    this.section = '',
    this.version = '',
    this.titreSecondaire = '',
    this.texteSecondaire = '',
    this.versionSecondaire = '',
    this.dureeSecondes = 0,
    this.debutEpochMs = 0,
    this.cheminMedia = '',
    this.mediaLecture = true,
    this.mediaVolume = 0.8,
    this.mediaBoucle = false,
    this.fond = '',
  });

  final BureauDiapoType type;

  /// Référence verset, titre chant ou annonce.
  final String titre;
  final String texte;

  /// Couplet, refrain, pont, pour les chants.
  final String section;

  /// Version Bible affichée avec la référence du verset.
  final String version;
  final String titreSecondaire;
  final String texteSecondaire;
  final String versionSecondaire;
  final int dureeSecondes;
  final int debutEpochMs;

  /// Média local église, chemin sur cet ordinateur seulement.
  /// Aucun envoi serveur. Photo, durée diaporama en secondes.
  /// Vidéo, lecture, volume 0 à 1, boucle.
  final String cheminMedia;
  final bool mediaLecture;
  final double mediaVolume;
  final bool mediaBoucle;

  /// Fond propre élément, nuit blanc bleu aube, vide réglage global.
  final String fond;

  bool get estMedia =>
      type == BureauDiapoType.photo || type == BureauDiapoType.video;

  BureauDiapo copieMedia({
    bool? mediaLecture,
    double? mediaVolume,
    bool? mediaBoucle,
    int? dureeSecondes,
  }) => BureauDiapo(
    type: type,
    titre: titre,
    texte: texte,
    section: section,
    version: version,
    titreSecondaire: titreSecondaire,
    texteSecondaire: texteSecondaire,
    versionSecondaire: versionSecondaire,
    dureeSecondes: dureeSecondes ?? this.dureeSecondes,
    debutEpochMs: debutEpochMs,
    cheminMedia: cheminMedia,
    mediaLecture: mediaLecture ?? this.mediaLecture,
    mediaVolume: mediaVolume ?? this.mediaVolume,
    mediaBoucle: mediaBoucle ?? this.mediaBoucle,
    fond: fond,
  );

  BureauDiapo copieFond(String nouveauFond) => BureauDiapo(
    type: type,
    titre: titre,
    texte: texte,
    section: section,
    version: version,
    titreSecondaire: titreSecondaire,
    texteSecondaire: texteSecondaire,
    versionSecondaire: versionSecondaire,
    dureeSecondes: dureeSecondes,
    debutEpochMs: debutEpochMs,
    cheminMedia: cheminMedia,
    mediaLecture: mediaLecture,
    mediaVolume: mediaVolume,
    mediaBoucle: mediaBoucle,
    fond: nouveauFond,
  );

  static const logo = BureauDiapo(type: BureauDiapoType.logo);
  static const noir = BureauDiapo(type: BureauDiapoType.noir);

  BureauDiapo avecTexte(
    String nouveauTitre,
    String nouveauTexte, {
    String? nouveauTitreSecondaire,
    String? nouveauTexteSecondaire,
  }) => BureauDiapo(
    type: type,
    titre: nouveauTitre,
    texte: nouveauTexte,
    section: section,
    version: version,
    titreSecondaire: nouveauTitreSecondaire ?? titreSecondaire,
    texteSecondaire: nouveauTexteSecondaire ?? texteSecondaire,
    versionSecondaire: versionSecondaire,
    dureeSecondes: dureeSecondes,
    debutEpochMs: debutEpochMs,
    cheminMedia: cheminMedia,
    mediaLecture: mediaLecture,
    mediaVolume: mediaVolume,
    mediaBoucle: mediaBoucle,
    fond: fond,
  );

  BureauDiapo demarrerMinuteur(DateTime maintenant) => BureauDiapo(
    type: type,
    titre: titre,
    texte: texte,
    section: section,
    version: version,
    titreSecondaire: titreSecondaire,
    texteSecondaire: texteSecondaire,
    versionSecondaire: versionSecondaire,
    dureeSecondes: dureeSecondes,
    debutEpochMs: maintenant.millisecondsSinceEpoch,
    cheminMedia: cheminMedia,
    mediaLecture: mediaLecture,
    mediaVolume: mediaVolume,
    mediaBoucle: mediaBoucle,
    fond: fond,
  );

  int resteSecondes(DateTime maintenant) {
    if (type != BureauDiapoType.minuteur || debutEpochMs == 0) {
      return dureeSecondes;
    }
    final ecoule = (maintenant.millisecondsSinceEpoch - debutEpochMs) ~/ 1000;
    final reste = dureeSecondes - ecoule;
    return reste < 0 ? 0 : reste;
  }

  String get libelle {
    // Nom technique UUID ou hash jamais montré à la régie.
    final technique = RegExp(
      r'^[0-9a-f]{4,}([_-][0-9a-f]{4,})+$',
      caseSensitive: false,
    ).hasMatch(titre.trim());
    if (technique) {
      return switch (type) {
        BureauDiapoType.video => 'Vidéo',
        BureauDiapoType.photo => 'Photo',
        _ => 'Média',
      };
    }
    return switch (type) {
      BureauDiapoType.logo => 'Logo église',
      BureauDiapoType.noir => 'Écran noir',
      BureauDiapoType.minuteur => titre.isEmpty ? 'Minuteur' : titre,
      _ => titre.isEmpty ? texte : titre,
    };
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'titre': titre,
    'texte': texte,
    'section': section,
    'version': version,
    'titre_secondaire': titreSecondaire,
    'texte_secondaire': texteSecondaire,
    'version_secondaire': versionSecondaire,
    'duree': dureeSecondes,
    'debut': debutEpochMs,
    'chemin_media': cheminMedia,
    'media_lecture': mediaLecture,
    'media_volume': mediaVolume,
    'media_boucle': mediaBoucle,
    'fond': fond,
  };

  factory BureauDiapo.fromJson(Map<String, dynamic> json) => BureauDiapo(
    type: BureauDiapoType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => BureauDiapoType.annonce,
    ),
    titre: json['titre']?.toString() ?? '',
    texte: json['texte']?.toString() ?? '',
    section: json['section']?.toString() ?? '',
    version: json['version']?.toString() ?? '',
    titreSecondaire: json['titre_secondaire']?.toString() ?? '',
    texteSecondaire: json['texte_secondaire']?.toString() ?? '',
    versionSecondaire: json['version_secondaire']?.toString() ?? '',
    dureeSecondes: (json['duree'] as num?)?.toInt() ?? 0,
    debutEpochMs: (json['debut'] as num?)?.toInt() ?? 0,
    cheminMedia: json['chemin_media']?.toString() ?? '',
    mediaLecture: json['media_lecture'] != false,
    mediaVolume: ((json['media_volume'] as num?)?.toDouble() ?? 0.8).clamp(
      0.0,
      1.0,
    ),
    mediaBoucle: json['media_boucle'] == true,
    fond: switch (json['fond']) {
      'nuit' || 'blanc' || 'bleu' || 'aube' => json['fond'].toString(),
      _ => '',
    },
  );
}

enum BureauFondProjection { nuit, blanc, bleu, aube }

enum BureauContrasteProjection { blancSurNuit, nuitSurBlanc, bleuSurNuit }

/// Palette église régie, scènes, animations.
/// Défaut e-System bleu blanc, logo jamais recoloré.
enum BureauPaletteEglise {
  eSystem('e-System'),
  emeraude('Émeraude'),
  rubis('Rubis'),
  violet('Violet'),
  ambre('Ambre'),
  turquoise('Turquoise'),
  personnalisee('Personnalisée');

  const BureauPaletteEglise(this.libelle);
  final String libelle;
}

/// Qualité sortie projection.
/// Auto, résolution physique réelle écran, 720p à 8K.
/// Maximale, source média gardée sans plafond décodage.
/// Plafonds 8K à 1080p seulement si choisis régie.
/// Aucun agrandissement présenté comme natif.
enum BureauQualiteProjection {
  auto('Auto', 0),
  maximale('Max', 0),
  uhd8k('8K', 7680),
  uhd4k('4K', 3840),
  qhd1440('1440p', 2560),
  hd1080('1080p', 1920);

  const BureauQualiteProjection(this.libelle, this.largeurMax);
  final String libelle;

  /// Largeur décodage maximale, zéro Auto ou Maximale.
  final int largeurMax;

  /// Largeur décodage photo, jamais au delà source connue.
  /// Auto suit écran physique, bas gamme comme 8K.
  /// Maximale garde source, écran borne affichage réel.
  int largeurDecodePhoto({
    required int largeurEcranPhysique,
    int? largeurSource,
  }) {
    final ecran = largeurEcranPhysique <= 0 ? 1920 : largeurEcranPhysique;
    final source = largeurSource != null && largeurSource > 0
        ? largeurSource
        : null;
    final cible = switch (this) {
      BureauQualiteProjection.auto => ecran,
      BureauQualiteProjection.maximale => source ?? ecran,
      _ => largeurMax < ecran ? largeurMax : ecran,
    };
    if (source != null && cible > source) return source;
    return cible;
  }
}

class BureauReglagesProjection {
  const BureauReglagesProjection({
    this.taille = 1.0,
    this.fond = BureauFondProjection.bleu,
    this.contraste = BureauContrasteProjection.blancSurNuit,
    this.centre = true,
    this.horloge = true,
    this.moment = '',
    this.animationLecture = true,
    this.animationDouce = false,
    this.fondAnime = true,
    this.animationRejouer = 0,
    this.qualite = BureauQualiteProjection.auto,
    this.palette = BureauPaletteEglise.eSystem,
    this.couleurPersonnalisee = 0xFF1463D8,
    this.nomTemoignage = '',
    this.afficherNomTemoignage = false,
    this.fondMediaChemin = '',
    this.bandeauVisible = false,
    this.versetBasVisible = false,
    this.filtreImage = 'aucun',
  });

  /// Facteur taille texte, 0,7 à 1,6.
  final double taille;
  final BureauFondProjection fond;
  final BureauContrasteProjection contraste;
  final bool centre;
  final bool horloge;
  final String moment;

  /// Animations temps du culte, régie Lecture Pause,
  /// vitesse Douce ou Normale, fond Animé ou Fixe.
  final bool animationLecture;
  final bool animationDouce;
  final bool fondAnime;
  final int animationRejouer;
  final BureauQualiteProjection qualite;
  final BureauPaletteEglise palette;

  /// Couleur libre ARGB, contraste corrigé à l'affichage.
  final int couleurPersonnalisee;

  /// Nom optionnel, consentement affichage séparé.
  final String nomTemoignage;
  final bool afficherNomTemoignage;

  /// Photo locale fond télévision, vide aucun fond média.
  final String fondMediaChemin;

  /// Bandeau bas église et moment, choix régie.
  final bool bandeauVisible;

  /// Référence verset en bandeau bas, choix régie.
  final bool versetBasVisible;

  /// Filtre image sortie, aucun, clair ou contraste.
  final String filtreImage;

  BureauReglagesProjection copie({
    double? taille,
    BureauFondProjection? fond,
    BureauContrasteProjection? contraste,
    bool? centre,
    bool? horloge,
    String? moment,
    bool? animationLecture,
    bool? animationDouce,
    bool? fondAnime,
    int? animationRejouer,
    BureauQualiteProjection? qualite,
    BureauPaletteEglise? palette,
    int? couleurPersonnalisee,
    String? nomTemoignage,
    bool? afficherNomTemoignage,
    String? fondMediaChemin,
    bool? bandeauVisible,
    bool? versetBasVisible,
    String? filtreImage,
  }) => BureauReglagesProjection(
    taille: taille ?? this.taille,
    fond: fond ?? this.fond,
    contraste: contraste ?? this.contraste,
    centre: centre ?? this.centre,
    horloge: horloge ?? this.horloge,
    moment: moment ?? this.moment,
    animationLecture: animationLecture ?? this.animationLecture,
    animationDouce: animationDouce ?? this.animationDouce,
    fondAnime: fondAnime ?? this.fondAnime,
    animationRejouer: animationRejouer ?? this.animationRejouer,
    qualite: qualite ?? this.qualite,
    palette: palette ?? this.palette,
    couleurPersonnalisee: couleurPersonnalisee ?? this.couleurPersonnalisee,
    nomTemoignage: nomTemoignage ?? this.nomTemoignage,
    afficherNomTemoignage: afficherNomTemoignage ?? this.afficherNomTemoignage,
    fondMediaChemin: fondMediaChemin ?? this.fondMediaChemin,
    bandeauVisible: bandeauVisible ?? this.bandeauVisible,
    versetBasVisible: versetBasVisible ?? this.versetBasVisible,
    filtreImage: filtreImage ?? this.filtreImage,
  );

  Map<String, dynamic> toJson() => {
    'taille': taille,
    'fond': fond.name,
    'contraste': contraste.name,
    'centre': centre,
    'horloge': horloge,
    'moment': moment,
    'animation_lecture': animationLecture,
    'animation_douce': animationDouce,
    'fond_anime': fondAnime,
    'animation_rejouer': animationRejouer,
    'qualite': qualite.name,
    'palette': palette.name,
    'couleur_personnalisee': couleurPersonnalisee,
    'nom_temoignage': nomTemoignage,
    'afficher_nom_temoignage': afficherNomTemoignage,
    'fond_media_chemin': fondMediaChemin,
    'bandeau_visible': bandeauVisible,
    'verset_bas_visible': versetBasVisible,
    'filtre_image': filtreImage,
  };

  factory BureauReglagesProjection.fromJson(Map<String, dynamic> json) =>
      BureauReglagesProjection(
        taille: (json['taille'] as num?)?.toDouble() ?? 1.0,
        fond: switch (json['fond']) {
          'nuit' => BureauFondProjection.nuit,
          'blanc' => BureauFondProjection.blanc,
          'aube' => BureauFondProjection.aube,
          _ => BureauFondProjection.bleu,
        },
        // Ancien contraste or lu comme bleu clair, or retiré.
        contraste: switch (json['contraste']) {
          'nuitSurBlanc' => BureauContrasteProjection.nuitSurBlanc,
          'bleuSurNuit' || 'orSurNuit' => BureauContrasteProjection.bleuSurNuit,
          _ => BureauContrasteProjection.blancSurNuit,
        },
        centre: json['centre'] != false,
        horloge: json['horloge'] != false,
        moment: json['moment']?.toString() ?? '',
        animationLecture: json['animation_lecture'] != false,
        animationDouce: json['animation_douce'] == true,
        fondAnime: json['fond_anime'] != false,
        animationRejouer: (json['animation_rejouer'] as num?)?.toInt() ?? 0,
        palette: BureauPaletteEglise.values.firstWhere(
          (p) => p.name == json['palette'],
          orElse: () => BureauPaletteEglise.eSystem,
        ),
        couleurPersonnalisee:
            (json['couleur_personnalisee'] as num?)?.toInt() ?? 0xFF1463D8,
        nomTemoignage: json['nom_temoignage']?.toString() ?? '',
        afficherNomTemoignage: json['afficher_nom_temoignage'] == true,
        fondMediaChemin: json['fond_media_chemin']?.toString() ?? '',
        bandeauVisible: json['bandeau_visible'] == true,
        versetBasVisible: json['verset_bas_visible'] == true,
        filtreImage: switch (json['filtre_image']) {
          'clair' => 'clair',
          'contraste' => 'contraste',
          _ => 'aucun',
        },
        qualite: switch (json['qualite']) {
          // Ancien réglage Native, devenu Auto écran réel.
          'native' => BureauQualiteProjection.auto,
          _ => BureauQualiteProjection.values.firstWhere(
            (q) => q.name == json['qualite'],
            orElse: () => BureauQualiteProjection.auto,
          ),
        },
      );
}

class BureauChant {
  const BureauChant({
    required this.titre,
    required this.paroles,
    this.auteur = '',
    this.copyright = '',
    this.ccli = '',
    this.recueil = '',
    this.langue = '',
    this.tonalite = '',
    this.source = '',
    this.partageAnnexes = false,
    this.lotId = '',
  });

  final String titre;
  final String paroles;
  final String auteur;
  final String copyright;
  final String ccli;
  final String recueil;
  final String langue;
  final String tonalite;
  final String source;
  final bool partageAnnexes;
  final String lotId;

  List<BureauDiapo> get diapos => sectionsChant(titre, paroles);

  Map<String, dynamic> toJson() => {
    'titre': titre,
    'paroles': paroles,
    'auteur': auteur,
    'copyright': copyright,
    'ccli': ccli,
    'recueil': recueil,
    'langue': langue,
    'tonalite': tonalite,
    'source': source,
    'partage_annexes': partageAnnexes,
    'lot_id': lotId,
  };

  factory BureauChant.fromJson(Map<String, dynamic> json) => BureauChant(
    titre: json['titre']?.toString() ?? '',
    paroles: json['paroles']?.toString() ?? '',
    auteur: json['auteur']?.toString() ?? '',
    copyright: json['copyright']?.toString() ?? '',
    ccli: json['ccli']?.toString() ?? '',
    recueil: json['recueil']?.toString() ?? '',
    langue: json['langue']?.toString() ?? '',
    tonalite: json['tonalite']?.toString() ?? '',
    source: json['source']?.toString() ?? '',
    partageAnnexes: json['partage_annexes'] == true,
    lotId: json['lot_id']?.toString() ?? '',
  );
}

/// Découpe les paroles en sections par ligne vide.
/// Ligne commençant par Refrain, Couplet, Pont, Intro, Outro
/// nomme la section. Aucun texte ajouté ni retiré hors le nom.
List<BureauDiapo> sectionsChant(String titre, String paroles) {
  final blocs = paroles
      .split(RegExp(r'\n\s*\n'))
      .map((b) => b.trim())
      .where((b) => b.isNotEmpty)
      .toList();
  final diapos = <BureauDiapo>[];
  var couplets = 0;
  for (final bloc in blocs) {
    final lignes = bloc.split('\n');
    var section = '';
    var texte = bloc;
    final premiere = normaliserProjection(lignes.first.trim());
    for (final nom in ['refrain', 'couplet', 'pont', 'intro', 'outro']) {
      if (premiere == nom ||
          premiere.startsWith('$nom ') ||
          premiere.startsWith('$nom:') ||
          premiere.startsWith('$nom :')) {
        section = lignes.first.trim();
        texte = lignes.skip(1).join('\n').trim();
        break;
      }
    }
    if (section.isEmpty) {
      couplets++;
      section = 'Couplet $couplets';
    }
    if (texte.isEmpty) continue;
    diapos.add(
      BureauDiapo(
        type: BureauDiapoType.chant,
        titre: titre,
        texte: texte,
        section: section,
      ),
    );
  }
  return diapos;
}

class BureauReferenceBible {
  const BureauReferenceBible(
    this.livre,
    this.chapitre,
    this.verset, [
    this.versetFin,
  ]);
  final String livre;
  final int chapitre;
  final int? verset;

  /// Fin de plage, « Matthieu 1:1-3 » donne verset 1, fin 3.
  final int? versetFin;
}

/// Analyse une référence Bible, peu importe le format.
/// « Jean 3:16 », « Jn3.16 », « Jean 3,16 »,
/// « 1J3:1-5 », « 1 J 3 1-5 », « 1Jn3v1-5 »,
/// « 1 Jean 3 V1-5 », « 1 Jean chapitre 3 versets 1 à 5 »,
/// « Psaume 23.1 », accents, espaces et ponctuation tolérés.
/// Null si recherche par mot ou référence incomplète.
BureauReferenceBible? analyserReference(String saisie) {
  var texte = saisie
      .trim()
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll(RegExp(r'\s+'), ' ');
  texte = texte.replaceAll(RegExp(r'[.;]+$'), '');
  if (texte.isEmpty) return null;
  const plage = r'(?:\s*(?:-|à|a|to)\s*(\d{1,3}))?';
  final motifs =
      <String>[
        // Forme longue, chapitre et versets nommés.
        r'^(.+?)\s+(?:chapitre|chapter|chap\.?|ch\.?)\s*(\d{1,3})'
            r'(?:\s*(?:versets?|verses?|v\.?)\s*(\d{1,3})@PLAGE@)?$',
        // Marqueur V, collé ou espacé, « 3v1-5 », « 3 V 1-5 ».
        r'^(.+?)\s*(\d{1,3})\s*(?:versets?|verses?|v\.?)\s*(\d{1,3})@PLAGE@$',
        // Séparateur deux points, point ou virgule.
        r'^(.+?)\s*(\d{1,3})\s*[:.,]\s*(\d{1,3})@PLAGE@$',
        // Chapitre et verset séparés par espaces seulement.
        r'^(.+?)\s+(\d{1,3})\s+(\d{1,3})@PLAGE@$',
        // Chapitre seul, espacé ou collé à une abréviation.
        r'^(.+?)\s+(\d{1,3})$',
        r'^(.+?[A-Za-zÀ-ÿ])(\d{1,3})$',
      ].map(
        (motif) =>
            RegExp(motif.replaceAll('@PLAGE@', plage), caseSensitive: false),
      );
  for (final motif in motifs) {
    final trouve = motif.firstMatch(texte);
    if (trouve == null) continue;
    final livre = trouve.group(1)!.trim().replaceAll(RegExp(r'[.,;]+$'), '');
    if (livre.isEmpty || RegExp(r'^\d+$').hasMatch(livre)) continue;
    final chapitre = int.parse(trouve.group(2)!);
    final verset = trouve.groupCount < 3 || trouve.group(3) == null
        ? null
        : int.parse(trouve.group(3)!);
    var fin = trouve.groupCount < 4 || trouve.group(4) == null
        ? null
        : int.parse(trouve.group(4)!);
    if (chapitre < 1 || (verset != null && verset < 1)) continue;
    if (verset != null && fin != null && fin < verset) fin = verset;
    return BureauReferenceBible(livre, chapitre, verset, fin);
  }
  return null;
}

/// Plage seule « 3:1-5 », « 3 V1-5 », « 3,16 »,
/// appliquée au livre en aperçu régie.
BureauReferenceBible? analyserPlageSeule(String saisie, String livreActuel) {
  if (livreActuel.isEmpty) return null;
  final texte = saisie.trim().replaceAll('–', '-').replaceAll('—', '-');
  final trouve = RegExp(
    r'^(\d{1,3})(?:\s*(?:[:.,]|versets?|verses?|v\.?)\s*|\s+)(\d{1,3})'
    r'(?:\s*(?:-|à|a|to)\s*(\d{1,3}))?$',
    caseSensitive: false,
  ).firstMatch(texte);
  if (trouve == null) return null;
  final chapitre = int.parse(trouve.group(1)!);
  final verset = int.parse(trouve.group(2)!);
  var fin = trouve.group(3) == null ? null : int.parse(trouve.group(3)!);
  if (chapitre < 1 || verset < 1) return null;
  if (fin != null && fin < verset) fin = verset;
  return BureauReferenceBible(livreActuel, chapitre, verset, fin);
}

/// Livre candidat pour les suggestions de référence.
class BureauLivreReference {
  const BureauLivreReference(this.code, this.nomCourt, this.nom);
  final String code;
  final String nomCourt;
  final String nom;
}

class BureauSuggestionReference {
  const BureauSuggestionReference(this.libelle, this.saisie);
  final String libelle;

  /// Saisie complète à mettre dans le champ, livre corrigé.
  final String saisie;
}

/// Abréviations françaises courantes, par code canon.
const abreviationsLivresBible = <String, List<String>>{
  'GEN': ['gn', 'gen', 'genesis'],
  'EXO': ['ex', 'exodus'],
  'LEV': ['lv', 'lev', 'leviticus'],
  'NUM': ['nb', 'nom', 'numbers'],
  'DEU': ['dt', 'deut', 'deuteronomy'],
  'JOS': ['jos', 'joshua'],
  'JDG': ['jg', 'jug', 'judges'],
  'RUT': ['rt', 'rut', 'ruth'],
  '1SA': ['1s', '1sam', '1samuel'],
  '2SA': ['2s', '2sam', '2samuel'],
  '1KI': ['1r', '1rois', '1kings'],
  '2KI': ['2r', '2rois', '2kings'],
  '1CH': ['1ch', '1chr', '1chronicles'],
  '2CH': ['2ch', '2chr', '2chronicles'],
  'EZR': ['esd', 'ezra'],
  'NEH': ['ne', 'neh', 'nehemiah'],
  'EST': ['est', 'esther'],
  'JOB': ['job', 'jb'],
  'PSA': ['ps', 'psa', 'psaume', 'psalm', 'psalms'],
  'PRO': ['pr', 'prov', 'proverbs'],
  'ECC': ['ec', 'ecc', 'ecclesiastes'],
  'SNG': ['ct', 'cant', 'song', 'songofsolomon'],
  'ISA': ['es', 'isa', 'esaie', 'isaiah'],
  'JER': ['jr', 'jer', 'jeremiah'],
  'LAM': ['lm', 'lam', 'lamentations'],
  'EZK': ['ez', 'eze', 'ezekiel'],
  'DAN': ['dn', 'dan', 'daniel'],
  'HOS': ['os', 'osee', 'hosea'],
  'JOL': ['jl', 'joel'],
  'AMO': ['am', 'amos'],
  'OBA': ['ab', 'abd', 'obadiah'],
  'JON': ['jon', 'jonas', 'jonah'],
  'MIC': ['mi', 'michee', 'micah'],
  'NAM': ['na', 'nah', 'nahum'],
  'HAB': ['ha', 'hab', 'habakkuk'],
  'ZEP': ['so', 'soph', 'zephaniah'],
  'HAG': ['ag', 'aggee', 'haggai'],
  'ZEC': ['za', 'zach', 'zechariah'],
  'MAL': ['ml', 'mal', 'malachi'],
  'MAT': ['mt', 'mat', 'mathieu', 'matt', 'matthew'],
  'MRK': ['mc', 'marc', 'mark'],
  'LUK': ['lc', 'luc', 'luke'],
  'JHN': ['jn', 'jean', 'john'],
  'ACT': ['ac', 'actes', 'acts'],
  'ROM': ['rm', 'rom', 'romans'],
  '1CO': ['1co', '1cor', '1corinthians'],
  '2CO': ['2co', '2cor', '2corinthians'],
  'GAL': ['ga', 'gal', 'galatians'],
  'EPH': ['ep', 'eph', 'ephesians'],
  'PHP': ['ph', 'php', 'phil', 'philippians'],
  'COL': ['col', 'colossians'],
  '1TH': ['1th', '1thes', '1thessalonians'],
  '2TH': ['2th', '2thes', '2thessalonians'],
  '1TI': ['1ti', '1tim', '1timothy'],
  '2TI': ['2ti', '2tim', '2timothy'],
  'TIT': ['tt', 'tite', 'titus'],
  'PHM': ['phm', 'philem', 'philemon'],
  'HEB': ['he', 'heb', 'hebreux', 'hebrews'],
  'JAS': ['jc', 'jac', 'jacques', 'james'],
  '1PE': ['1p', '1pi', '1pierre', '1peter'],
  '2PE': ['2p', '2pi', '2pierre', '2peter'],
  '1JN': ['1jn', '1jean', '1j', '1john'],
  '2JN': ['2jn', '2jean', '2j', '2john'],
  '3JN': ['3jn', '3jean', '3j', '3john'],
  'JUD': ['jude', 'jud'],
  'REV': ['ap', 'apo', 'apocalypse', 'revelation'],
};

String _compactReference(String texte) =>
    normaliserProjection(texte).replaceAll(RegExp(r"[\s\-'.]"), '');

int _distanceReference(String a, String b) {
  var precedente = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final courante = <int>[i];
    for (var j = 1; j <= b.length; j++) {
      final cout = a[i - 1] == b[j - 1] ? 0 : 1;
      var valeur = precedente[j] + 1;
      if (courante[j - 1] + 1 < valeur) valeur = courante[j - 1] + 1;
      if (precedente[j - 1] + cout < valeur) {
        valeur = precedente[j - 1] + cout;
      }
      courante.add(valeur);
    }
    precedente = courante;
  }
  return precedente[b.length];
}

int _scoreLivre(String saisie, BureauLivreReference livre) {
  final cherche = _compactReference(saisie);
  if (cherche.isEmpty) return 0;
  final noms = [
    _compactReference(livre.nomCourt),
    _compactReference(livre.nom),
    _compactReference(livre.code),
    ...(abreviationsLivresBible[livre.code] ?? const <String>[]),
  ];
  var meilleur = 0;
  for (final nom in noms) {
    if (nom == cherche) {
      meilleur = meilleur < 100 ? 100 : meilleur;
    } else if (nom.startsWith(cherche)) {
      final score = 80 - (nom.length - cherche.length).clamp(0, 20);
      if (score > meilleur) meilleur = score;
    } else if (cherche.length >= 3) {
      final distance = _distanceReference(cherche, nom);
      if (distance <= 2) {
        final score = 62 - distance * 8;
        if (score > meilleur) meilleur = score;
      }
    }
  }
  // Début de chaque mot, « 1 j » vise « 1 Jean », « mat » Matthieu.
  final motsCherches = normaliserProjection(saisie)
      .split(RegExp(r'\s+'))
      .where((m) => m.isNotEmpty)
      .toList();
  final motsLivre = normaliserProjection(livre.nomCourt)
      .split(RegExp(r'\s+'))
      .where((m) => m.isNotEmpty)
      .toList();
  if (motsCherches.isNotEmpty && motsCherches.length <= motsLivre.length) {
    var tous = true;
    for (var i = 0; i < motsCherches.length; i++) {
      if (!motsLivre[i].startsWith(motsCherches[i])) tous = false;
    }
    if (tous && meilleur < 88) meilleur = 88;
  }
  return meilleur;
}

/// Décomposition saisie, livre cherché et suffixe canonique.
/// Référence complète, marqueur verset en attente ou livre seul.
({String livre, String suffixe, bool complete}) _decomposerSaisieReference(
  String saisie,
) {
  final texte = saisie.trim().replaceAll(RegExp(r'\s+'), ' ');
  final reference = analyserReference(texte);
  if (reference != null) {
    var suffixe = ' ${reference.chapitre}';
    if (reference.verset != null) {
      suffixe += ':${reference.verset}';
      if (reference.versetFin != null &&
          reference.versetFin != reference.verset) {
        suffixe += '-${reference.versetFin}';
      }
    }
    return (livre: reference.livre, suffixe: suffixe, complete: true);
  }
  final marqueur = RegExp(
    r'^(.+?)(?:\s+(?:chapitre|chapter|chap\.?|ch\.?))?\s+(\d{1,3})'
    r'\s*(?:versets?|verses?|v\.?)\s*$',
    caseSensitive: false,
  ).firstMatch(texte);
  if (marqueur != null) {
    return (
      livre: marqueur.group(1)!.trim(),
      suffixe: ' ${marqueur.group(2)}:',
      complete: false,
    );
  }
  final motChapitre = RegExp(
    r'^(.+?)\s+(?:chapitre|chapter|chap\.?|ch\.?)\s*$',
    caseSensitive: false,
  ).firstMatch(texte);
  if (motChapitre != null) {
    return (livre: motChapitre.group(1)!.trim(), suffixe: ' ', complete: false);
  }
  return (livre: texte, suffixe: ' ', complete: false);
}

List<(int, int, BureauLivreReference)> _notesLivresReference(
  String livreSaisi,
  List<BureauLivreReference> livres,
) {
  final notes = <(int, int, BureauLivreReference)>[];
  for (var i = 0; i < livres.length; i++) {
    final score = _scoreLivre(livreSaisi, livres[i]);
    if (score >= 45) notes.add((score, i, livres[i]));
  }
  notes.sort((a, b) {
    final parScore = b.$1.compareTo(a.$1);
    return parScore != 0 ? parScore : a.$2.compareTo(b.$2);
  });
  return notes;
}

/// Suggestions pendant la frappe. « 1 J » propose 1 Jean,
/// « Mathieu » propose Matthieu, suffixe « 1:1-3 » gardé.
List<BureauSuggestionReference> suggestionsReferences(
  String saisie,
  List<BureauLivreReference> livres, {
  int maximum = 6,
}) {
  final texte = saisie.trim();
  if (texte.isEmpty || livres.isEmpty) return const [];
  final decomposition = _decomposerSaisieReference(texte);
  final notes = _notesLivresReference(decomposition.livre, livres);
  return [
    for (final note in notes.take(maximum))
      BureauSuggestionReference(
        '${note.$3.nomCourt}${decomposition.suffixe.trim().isEmpty ? '' : decomposition.suffixe}',
        '${note.$3.nomCourt}${decomposition.suffixe}',
      ),
  ];
}

/// Complétion automatique sans clic. Espace ou Entrée valide
/// le livre quand le candidat est net. Référence complète
/// canonisée dès la frappe. Ambiguïté signalée, jamais bloquante.
class BureauCompletionReference {
  const BureauCompletionReference({
    required this.suggestion,
    required this.livre,
    required this.score,
    required this.ambigu,
    required this.complete,
  });

  final BureauSuggestionReference suggestion;
  final BureauLivreReference livre;
  final int score;
  final bool ambigu;
  final bool complete;
}

BureauCompletionReference? completionReference(
  String saisie,
  List<BureauLivreReference> livres,
) {
  final texte = saisie.trim();
  if (texte.isEmpty || livres.isEmpty) return null;
  final decomposition = _decomposerSaisieReference(texte);
  final notes = _notesLivresReference(decomposition.livre, livres);
  if (notes.isEmpty) return null;
  final premier = notes.first;
  final second = notes.length > 1 ? notes[1] : null;
  final ambigu =
      second != null &&
      (second.$1 == premier.$1 ||
          (premier.$1 < 100 && premier.$1 - second.$1 < 5));
  return BureauCompletionReference(
    suggestion: BureauSuggestionReference(
      '${premier.$3.nomCourt}${decomposition.suffixe.trim().isEmpty ? '' : decomposition.suffixe}',
      '${premier.$3.nomCourt}${decomposition.suffixe}',
    ),
    livre: premier.$3,
    score: premier.$1,
    ambigu: ambigu,
    complete: decomposition.complete,
  );
}

/// Livre exact ou meilleur candidat pour une saisie de référence.
/// « Mathieu » résout Matthieu, « 1 J » résout 1 Jean.
BureauLivreReference? resoudreLivreReference(
  String saisie,
  List<BureauLivreReference> livres,
) {
  final notes = _notesLivresReference(saisie, livres);
  return notes.isEmpty ? null : notes.first.$3;
}

/// Pagination texte long. Aucun texte coupé à l'écran sortie.
/// Pages par mots entiers, référence gardée, page numérotée.
List<BureauDiapo> paginerDiapo(BureauDiapo diapo, {int caracteresMax = 260}) {
  if (diapo.type == BureauDiapoType.logo ||
      diapo.type == BureauDiapoType.noir ||
      diapo.type == BureauDiapoType.minuteur ||
      diapo.estMedia) {
    return [diapo];
  }
  List<String> decouper(String texte, int pagesCible) {
    final mots = texte
        .trim()
        .split(RegExp(r'\s+'))
        .where((m) => m.isNotEmpty)
        .toList();
    if (mots.isEmpty) return List.filled(pagesCible, '');
    final pages = <String>[];
    var debut = 0;
    for (var page = 0; page < pagesCible; page++) {
      final restePages = pagesCible - page;
      final resteMots = mots.length - debut;
      if (restePages == 1) {
        pages.add(mots.skip(debut).join(' '));
        break;
      }
      // Équilibre par longueur réelle, pas seulement mots.
      // Pages synchronisées gardent taille proche, lisible.
      final longueurRestante = mots.skip(debut).join(' ').length;
      final cible = longueurRestante / restePages;
      var prendre = 1;
      var longueur = mots[debut].length;
      while (prendre < resteMots - (restePages - 1) && longueur < cible) {
        longueur += 1 + mots[debut + prendre].length;
        prendre++;
      }
      pages.add(mots.skip(debut).take(prendre).join(' '));
      debut += prendre;
    }
    return pages;
  }

  final longueur = diapo.texteSecondaire.trim().isEmpty
      ? diapo.texte.trim().length
      : (diapo.texte.trim().length > diapo.texteSecondaire.trim().length
            ? diapo.texte.trim().length
            : diapo.texteSecondaire.trim().length);
  // Deux colonnes, pages plus courtes, texte plus grand lisible.
  final limite = diapo.texteSecondaire.trim().isEmpty
      ? caracteresMax
      : (caracteresMax < 150 ? caracteresMax : 150);
  if (longueur <= limite) return [diapo];
  final nombrePages = (longueur / limite).ceil();
  final principales = decouper(diapo.texte, nombrePages);
  final secondaires = diapo.texteSecondaire.trim().isEmpty
      ? List.filled(nombrePages, '')
      : decouper(diapo.texteSecondaire, nombrePages);
  return [
    for (var i = 0; i < nombrePages; i++)
      diapo.avecTexte(
        '${diapo.titre} · ${i + 1}/$nombrePages',
        principales[i],
        nouveauTitreSecondaire: diapo.titreSecondaire.isEmpty
            ? ''
            : '${diapo.titreSecondaire} · ${i + 1}/$nombrePages',
        nouveauTexteSecondaire: secondaires[i],
      ),
  ];
}

String normaliserProjection(String texte) {
  const accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ÿ': 'y',
  };
  final bas = texte.toLowerCase();
  final tampon = StringBuffer();
  for (var i = 0; i < bas.length; i++) {
    tampon.write(accents[bas[i]] ?? bas[i]);
  }
  return tampon.toString();
}

/// Écran de sortie détecté sur l'ordinateur.
class BureauEcranSortie {
  const BureauEcranSortie({
    required this.id,
    required this.nom,
    required this.x,
    required this.y,
    required this.largeur,
    required this.hauteur,
    this.principal = false,
    this.echelle = 1,
  });

  final String id;
  final String nom;
  final double x;
  final double y;
  final double largeur;
  final double hauteur;
  final bool principal;
  final double echelle;

  ({int largeur, int hauteur}) get resolutionPhysique => (
    largeur: (largeur * echelleSure).round(),
    hauteur: (hauteur * echelleSure).round(),
  );

  String get classeResolution {
    final r = resolutionPhysique;
    if (r.largeur >= 7680 || r.hauteur >= 4320) return '8K';
    if (r.largeur >= 3840 || r.hauteur >= 2160) return '4K';
    if (r.largeur >= 2560 || r.hauteur >= 1440) return '1440p';
    if (r.largeur >= 1920 || r.hauteur >= 1080) return '1080p';
    if (r.largeur >= 1280 || r.hauteur >= 720) return '720p';
    return '${r.largeur} × ${r.hauteur}';
  }

  String get libelle {
    final r = resolutionPhysique;
    return '$nom · ${r.largeur} × ${r.hauteur} · $classeResolution'
        '${principal ? ' · principal' : ''}';
  }

  /// Échelle DPI sûre, jamais zéro ni négative.
  double get echelleSure => echelle <= 0 ? 1 : echelle;

  /// Cadre physique Windows, pixels réels du bureau virtuel.
  /// screen_retriever divise position et taille par l'échelle
  /// de cet écran. Multiplier par la même échelle redonne le
  /// cadre physique exact, quelle que soit l'échelle des
  /// autres écrans. MoveWindow et SetWindowPos attendent ce
  /// cadre physique, jamais les valeurs logiques mélangées.
  ({double x, double y, double largeur, double hauteur}) get cadrePhysique => (
    x: x * echelleSure,
    y: y * echelleSure,
    largeur: largeur * echelleSure,
    hauteur: hauteur * echelleSure,
  );

  /// Valeurs à passer à window_manager setBounds sur Windows.
  /// Le natif multiplie par le devicePixelRatio de l'écran où
  /// la fenêtre se trouve au moment de l'appel, souvent
  /// l'écran principal au démarrage de la fille. Diviser le
  /// cadre physique par ce ratio actuel donne donc le cadre
  /// physique exact après multiplication native. Passer x et
  /// largeur tels quels décalait la fenêtre vers la droite
  /// dès que les échelles des deux écrans différaient.
  ({double x, double y, double largeur, double hauteur}) cadreWindowManager(
    double dprActuel,
  ) {
    final dpr = dprActuel <= 0 ? echelleSure : dprActuel;
    final cadre = cadrePhysique;
    return (
      x: cadre.x / dpr,
      y: cadre.y / dpr,
      largeur: cadre.largeur / dpr,
      hauteur: cadre.hauteur / dpr,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'x': x,
    'y': y,
    'largeur': largeur,
    'hauteur': hauteur,
    'principal': principal,
    'echelle': echelle,
  };

  factory BureauEcranSortie.fromJson(Map<String, dynamic> json) =>
      BureauEcranSortie(
        id: json['id']?.toString() ?? '',
        nom: json['nom']?.toString() ?? 'Écran',
        x: (json['x'] as num?)?.toDouble() ?? 0,
        y: (json['y'] as num?)?.toDouble() ?? 0,
        largeur: (json['largeur'] as num?)?.toDouble() ?? 1920,
        hauteur: (json['hauteur'] as num?)?.toDouble() ?? 1080,
        principal: json['principal'] == true,
        echelle: (json['echelle'] as num?)?.toDouble() ?? 1,
      );
}

/// Transition mélangeur vidéo, coupe nette ou fondu.
enum BureauTransitionMelangeur { couper, fondu }

/// Calque mélangeur, géométrie normalisée 0 à 1.
/// Position, taille, recadrage par côté, opacité.
/// Même rendu aperçu, programme et télévision.
class BureauCalqueMelangeur {
  const BureauCalqueMelangeur({
    required this.id,
    required this.diapo,
    this.nom = '',
    this.x = 0.08,
    this.y = 0.08,
    this.largeur = 0.84,
    this.hauteur = 0.84,
    this.opacite = 1,
    this.recadrageGauche = 0,
    this.recadrageDroite = 0,
    this.recadrageHaut = 0,
    this.recadrageBas = 0,
    this.visible = true,
    this.verrouille = false,
  });

  final String id;
  final BureauDiapo diapo;
  final String nom;
  final double x;
  final double y;
  final double largeur;
  final double hauteur;
  final double opacite;
  final double recadrageGauche;
  final double recadrageDroite;
  final double recadrageHaut;
  final double recadrageBas;
  final bool visible;
  final bool verrouille;

  String get libelle => nom.isEmpty ? diapo.libelle : nom;

  BureauCalqueMelangeur copie({
    String? id,
    BureauDiapo? diapo,
    String? nom,
    double? x,
    double? y,
    double? largeur,
    double? hauteur,
    double? opacite,
    double? recadrageGauche,
    double? recadrageDroite,
    double? recadrageHaut,
    double? recadrageBas,
    bool? visible,
    bool? verrouille,
  }) {
    double borne(double v, double min, double max) => v.clamp(min, max);
    final l = borne(largeur ?? this.largeur, 0.08, 1);
    final h = borne(hauteur ?? this.hauteur, 0.08, 1);
    return BureauCalqueMelangeur(
      id: id ?? this.id,
      diapo: diapo ?? this.diapo,
      nom: nom ?? this.nom,
      x: borne(x ?? this.x, -0.5, 1 - 0.04),
      y: borne(y ?? this.y, -0.5, 1 - 0.04),
      largeur: l,
      hauteur: h,
      opacite: borne(opacite ?? this.opacite, 0.05, 1),
      recadrageGauche: borne(recadrageGauche ?? this.recadrageGauche, 0, 0.45),
      recadrageDroite: borne(recadrageDroite ?? this.recadrageDroite, 0, 0.45),
      recadrageHaut: borne(recadrageHaut ?? this.recadrageHaut, 0, 0.45),
      recadrageBas: borne(recadrageBas ?? this.recadrageBas, 0, 0.45),
      visible: visible ?? this.visible,
      verrouille: verrouille ?? this.verrouille,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'diapo': diapo.toJson(),
    'nom': nom,
    'x': x,
    'y': y,
    'largeur': largeur,
    'hauteur': hauteur,
    'opacite': opacite,
    'recadrage_gauche': recadrageGauche,
    'recadrage_droite': recadrageDroite,
    'recadrage_haut': recadrageHaut,
    'recadrage_bas': recadrageBas,
    'visible': visible,
    'verrouille': verrouille,
  };

  factory BureauCalqueMelangeur.fromJson(Map<String, dynamic> json) =>
      BureauCalqueMelangeur(
        id: json['id']?.toString() ?? '',
        diapo: BureauDiapo.fromJson(
          Map<String, dynamic>.from(json['diapo'] as Map? ?? const {}),
        ),
        nom: json['nom']?.toString() ?? '',
        x: (json['x'] as num?)?.toDouble() ?? 0.08,
        y: (json['y'] as num?)?.toDouble() ?? 0.08,
        largeur: (json['largeur'] as num?)?.toDouble() ?? 0.84,
        hauteur: (json['hauteur'] as num?)?.toDouble() ?? 0.84,
        opacite: (json['opacite'] as num?)?.toDouble() ?? 1,
        recadrageGauche: (json['recadrage_gauche'] as num?)?.toDouble() ?? 0,
        recadrageDroite: (json['recadrage_droite'] as num?)?.toDouble() ?? 0,
        recadrageHaut: (json['recadrage_haut'] as num?)?.toDouble() ?? 0,
        recadrageBas: (json['recadrage_bas'] as num?)?.toDouble() ?? 0,
        visible: json['visible'] != false,
        verrouille: json['verrouille'] == true,
      ).copie();
}

/// Scène enregistrée par temps du culte.
class BureauSceneMelangeur {
  const BureauSceneMelangeur({
    required this.moment,
    required this.diapo,
    required this.reglages,
    this.calques = const [],
  });

  final String moment;
  final BureauDiapo diapo;
  final BureauReglagesProjection reglages;
  final List<BureauCalqueMelangeur> calques;

  Map<String, dynamic> toJson() => {
    'moment': moment,
    'diapo': diapo.toJson(),
    'reglages': reglages.toJson(),
    'calques': [for (final c in calques) c.toJson()],
  };

  factory BureauSceneMelangeur.fromJson(Map<String, dynamic> json) =>
      BureauSceneMelangeur(
        moment: json['moment']?.toString() ?? '',
        diapo: BureauDiapo.fromJson(
          Map<String, dynamic>.from(json['diapo'] as Map? ?? const {}),
        ),
        reglages: BureauReglagesProjection.fromJson(
          Map<String, dynamic>.from(json['reglages'] as Map? ?? const {}),
        ),
        calques: [
          for (final e in (json['calques'] as List? ?? const []))
            BureauCalqueMelangeur.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
      );
}

/// État envoyé à la fenêtre télévision.
class BureauEtatSortie {
  const BureauEtatSortie({
    required this.diapo,
    required this.reglages,
    required this.eglise,
    this.finMinuteurEpochMs = 0,
    this.calques = const [],
    this.transition = BureauTransitionMelangeur.couper,
    this.dureeFonduMs = 800,
    this.sequence = 0,
  });

  final BureauDiapo diapo;
  final BureauReglagesProjection reglages;
  final String eglise;
  final int finMinuteurEpochMs;
  final List<BureauCalqueMelangeur> calques;
  final BureauTransitionMelangeur transition;
  final int dureeFonduMs;

  /// Change seulement à l'envoi, fondu jamais rejoué au renvoi.
  final int sequence;

  String versJson() => jsonEncode({
    'diapo': diapo.toJson(),
    'reglages': reglages.toJson(),
    'eglise': eglise,
    'fin_minuteur': finMinuteurEpochMs,
    'calques': [for (final c in calques) c.toJson()],
    'transition': transition.name,
    'duree_fondu_ms': dureeFonduMs,
    'sequence': sequence,
  });

  factory BureauEtatSortie.depuisJson(String brut) {
    final json = jsonDecode(brut) as Map<String, dynamic>;
    return BureauEtatSortie(
      diapo: BureauDiapo.fromJson(
        Map<String, dynamic>.from(json['diapo'] as Map),
      ),
      reglages: BureauReglagesProjection.fromJson(
        Map<String, dynamic>.from(json['reglages'] as Map),
      ),
      eglise: json['eglise']?.toString() ?? '',
      finMinuteurEpochMs: (json['fin_minuteur'] as num?)?.toInt() ?? 0,
      calques: [
        for (final e in (json['calques'] as List? ?? const []))
          BureauCalqueMelangeur.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      transition: json['transition'] == 'fondu'
          ? BureauTransitionMelangeur.fondu
          : BureauTransitionMelangeur.couper,
      dureeFonduMs: (json['duree_fondu_ms'] as num?)?.toInt() ?? 800,
      sequence: (json['sequence'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Moments du culte, fonds projection bibliothèque.
const momentsCulte = <String>[
  'Bienvenue',
  'Louange',
  'Adoration',
  'Prière',
  'Lecture',
  'Prédication',
  'Témoignage',
  'Annonces',
  'Offrande',
  'Sainte Cène',
  'Baptême',
  'Bénédiction',
  'Au revoir',
];

/// Accords studio, format [G] [Am] [D7] dans paroles chant.
/// Salle sans accords, musiciens avec accords transposés.
const notesAccords = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

String transposerAccords(String paroles, int demiTons) {
  if (demiTons == 0) return paroles;
  return paroles.replaceAllMapped(RegExp(r'\[([A-G]#?)([^\]]*)\]'), (m) {
    final i = notesAccords.indexOf(m.group(1)!);
    if (i < 0) return m.group(0)!;
    final j = (i + demiTons) % 12;
    return '[${notesAccords[j < 0 ? j + 12 : j]}${m.group(2)}]';
  });
}

String parolesSansAccords(String paroles) =>
    paroles.replaceAll(RegExp(r'\[[^\]]+\]\s?'), '');
