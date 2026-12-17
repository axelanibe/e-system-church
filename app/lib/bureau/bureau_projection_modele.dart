import 'dart:convert';

/// Modèle projection lot 4. Aucune donnée inventée.
/// Versets Louis Segond 1910 exacts depuis les assets Bible.
/// Paroles saisies par l'église, gardées en cache local chiffré.

enum BureauDiapoType { verset, chant, annonce, minuteur, logo, noir }

class BureauDiapo {
  const BureauDiapo({
    required this.type,
    this.titre = '',
    this.texte = '',
    this.section = '',
    this.dureeSecondes = 0,
    this.debutEpochMs = 0,
  });

  final BureauDiapoType type;

  /// Référence verset, titre chant ou annonce.
  final String titre;
  final String texte;

  /// Couplet, refrain, pont, pour les chants.
  final String section;
  final int dureeSecondes;
  final int debutEpochMs;

  static const logo = BureauDiapo(type: BureauDiapoType.logo);
  static const noir = BureauDiapo(type: BureauDiapoType.noir);

  BureauDiapo demarrerMinuteur(DateTime maintenant) => BureauDiapo(
    type: type,
    titre: titre,
    texte: texte,
    section: section,
    dureeSecondes: dureeSecondes,
    debutEpochMs: maintenant.millisecondsSinceEpoch,
  );

  int resteSecondes(DateTime maintenant) {
    if (type != BureauDiapoType.minuteur || debutEpochMs == 0) {
      return dureeSecondes;
    }
    final ecoule = (maintenant.millisecondsSinceEpoch - debutEpochMs) ~/ 1000;
    final reste = dureeSecondes - ecoule;
    return reste < 0 ? 0 : reste;
  }

  String get libelle => switch (type) {
    BureauDiapoType.logo => 'Logo église',
    BureauDiapoType.noir => 'Écran noir',
    BureauDiapoType.minuteur => titre.isEmpty ? 'Minuteur' : titre,
    _ => titre.isEmpty ? texte : titre,
  };

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'titre': titre,
    'texte': texte,
    'section': section,
    'duree': dureeSecondes,
    'debut': debutEpochMs,
  };

  factory BureauDiapo.fromJson(Map<String, dynamic> json) => BureauDiapo(
    type: BureauDiapoType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => BureauDiapoType.annonce,
    ),
    titre: json['titre']?.toString() ?? '',
    texte: json['texte']?.toString() ?? '',
    section: json['section']?.toString() ?? '',
    dureeSecondes: (json['duree'] as num?)?.toInt() ?? 0,
    debutEpochMs: (json['debut'] as num?)?.toInt() ?? 0,
  );
}

enum BureauFondProjection { nuit, blanc, bleu }

enum BureauContrasteProjection { blancSurNuit, nuitSurBlanc, orSurNuit }

class BureauReglagesProjection {
  const BureauReglagesProjection({
    this.taille = 1.0,
    this.fond = BureauFondProjection.nuit,
    this.contraste = BureauContrasteProjection.blancSurNuit,
    this.centre = true,
  });

  /// Facteur taille texte, 0,7 à 1,6.
  final double taille;
  final BureauFondProjection fond;
  final BureauContrasteProjection contraste;
  final bool centre;

  BureauReglagesProjection copie({
    double? taille,
    BureauFondProjection? fond,
    BureauContrasteProjection? contraste,
    bool? centre,
  }) => BureauReglagesProjection(
    taille: taille ?? this.taille,
    fond: fond ?? this.fond,
    contraste: contraste ?? this.contraste,
    centre: centre ?? this.centre,
  );

  Map<String, dynamic> toJson() => {
    'taille': taille,
    'fond': fond.name,
    'contraste': contraste.name,
    'centre': centre,
  };

  factory BureauReglagesProjection.fromJson(Map<String, dynamic> json) =>
      BureauReglagesProjection(
        taille: (json['taille'] as num?)?.toDouble() ?? 1.0,
        fond: BureauFondProjection.values.firstWhere(
          (f) => f.name == json['fond'],
          orElse: () => BureauFondProjection.nuit,
        ),
        contraste: BureauContrasteProjection.values.firstWhere(
          (c) => c.name == json['contraste'],
          orElse: () => BureauContrasteProjection.blancSurNuit,
        ),
        centre: json['centre'] != false,
      );
}

class BureauChant {
  const BureauChant({required this.titre, required this.paroles});

  final String titre;
  final String paroles;

  List<BureauDiapo> get diapos => sectionsChant(titre, paroles);

  Map<String, dynamic> toJson() => {'titre': titre, 'paroles': paroles};

  factory BureauChant.fromJson(Map<String, dynamic> json) => BureauChant(
    titre: json['titre']?.toString() ?? '',
    paroles: json['paroles']?.toString() ?? '',
  );
}

/// Découpe les paroles en sections par ligne vide.
/// Ligne commençant par Refrain, Couplet, Pont, Intro, Outro
/// nomme la section. Aucun texte ajouté ni retiré hors le nom.
List<BureauDiapo> sectionsChant(String titre, String paroles) {
  final blocs =
      paroles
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
  const BureauReferenceBible(this.livre, this.chapitre, this.verset);
  final String livre;
  final int chapitre;
  final int? verset;
}

/// Analyse « Jean 3:16 », « Genèse 1 1 », « 1 Corinthiens 13:4-7 ».
/// Retourne null si la saisie est une recherche par mot.
BureauReferenceBible? analyserReference(String saisie) {
  final texte = saisie.trim().replaceAll(RegExp(r'\s+'), ' ');
  final motif = RegExp(
    r'^(.+?)\s+(\d{1,3})(?:\s*[:. ]\s*(\d{1,3}))?(?:\s*-\s*\d{1,3})?$',
  );
  final trouve = motif.firstMatch(texte);
  if (trouve == null) return null;
  final livre = trouve.group(1)!.trim();
  if (livre.isEmpty || RegExp(r'^\d+$').hasMatch(livre)) return null;
  return BureauReferenceBible(
    livre,
    int.parse(trouve.group(2)!),
    trouve.group(3) == null ? null : int.parse(trouve.group(3)!),
  );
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
  });

  final String id;
  final String nom;
  final double x;
  final double y;
  final double largeur;
  final double hauteur;
  final bool principal;

  String get libelle =>
      '$nom · ${largeur.round()} × ${hauteur.round()}'
      '${principal ? ' · principal' : ''}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'x': x,
    'y': y,
    'largeur': largeur,
    'hauteur': hauteur,
    'principal': principal,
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
      );
}

/// État envoyé à la fenêtre télévision.
class BureauEtatSortie {
  const BureauEtatSortie({
    required this.diapo,
    required this.reglages,
    required this.eglise,
  });

  final BureauDiapo diapo;
  final BureauReglagesProjection reglages;
  final String eglise;

  String versJson() => jsonEncode({
    'diapo': diapo.toJson(),
    'reglages': reglages.toJson(),
    'eglise': eglise,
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
    );
  }
}
