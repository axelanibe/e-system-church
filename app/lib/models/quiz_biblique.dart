// Quiz biblique, lot 7 maquette exacte.
//
// Aucune question inventée. Chaque question montre le texte exact
// d'un verset Louis Segond 1910 lu dans les assets Bible du dépôt.
// La réponse est le livre qui contient ce verset. Les autres choix
// sont des noms de livres du canon lu dans livres.json.
// Source du texte, assets/bible/SOURCES.md, eBible.org fraLSG,
// domaine public.

/// Référence d'un verset de la banque. Code du livre, chapitre,
/// verset. Le texte n'est jamais écrit ici, il est lu dans l'asset
/// du livre au chargement, pour rester exact.
class ReferenceQuiz {
  final String code;
  final int chapitre;
  final int verset;

  const ReferenceQuiz(this.code, this.chapitre, this.verset);
}

/// Banque minimale sourcée. Dix références, dix livres distincts.
/// Toutes viennent de la liste des versets du jour déjà vérifiée
/// présente dans les données LSG 1910 embarquées, voir
/// services/verset_du_jour.dart. Aucune référence ajoutée hors de
/// cette liste vérifiée.
const banqueQuizBiblique = <ReferenceQuiz>[
  ReferenceQuiz('GEN', 1, 1),
  ReferenceQuiz('PSA', 23, 1),
  ReferenceQuiz('JHN', 3, 16),
  ReferenceQuiz('MAT', 6, 33),
  ReferenceQuiz('PHP', 4, 13),
  ReferenceQuiz('JER', 29, 11),
  ReferenceQuiz('ISA', 41, 10),
  ReferenceQuiz('ROM', 8, 28),
  ReferenceQuiz('PRO', 3, 5),
  ReferenceQuiz('MRK', 4, 4),
];

/// Une question prête à afficher. Texte exact du verset, nom exact
/// du livre, quatre choix distincts, position de la bonne réponse.
class QuestionQuiz {
  final ReferenceQuiz reference;
  final String livre;
  final String texteVerset;
  final String personnage;
  final String question;
  final String referenceAffichee;

  /// Explication affichée après la réponse verrouillée, sous la
  /// référence, texte de la banque maquette.
  final String explication;
  final List<String> choix;
  final int indexBonneReponse;

  QuestionQuiz({
    required this.reference,
    required this.livre,
    required this.texteVerset,
    this.personnage = '',
    this.question = 'Dans quel livre se trouve ce verset ?',
    this.referenceAffichee = '',
    this.explication = '',
    required List<String> choix,
    required this.indexBonneReponse,
  }) : choix = List.unmodifiable(choix) {
    if (texteVerset.trim().isEmpty) {
      throw ArgumentError('Texte du verset vide.');
    }
    if (this.choix.length != 4) {
      throw ArgumentError('Quatre choix attendus.');
    }
    if (this.choix.toSet().length != this.choix.length) {
      throw ArgumentError('Choix en double.');
    }
    if (indexBonneReponse < 0 || indexBonneReponse >= this.choix.length) {
      throw ArgumentError('Bonne réponse hors des choix.');
    }
    if (personnage.isEmpty && this.choix[indexBonneReponse] != livre) {
      throw ArgumentError('La bonne réponse doit être le livre du verset.');
    }
  }

  /// Référence courte affichée après la réponse, par exemple
  /// Genèse 1:1. Le nom vient de livres.json.
  String get referenceTexte =>
      referenceAffichee.isNotEmpty
          ? referenceAffichee
          : '$livre ${reference.chapitre}:${reference.verset}';
}

/// Questions par palier. Solo seulement, aucun duel, aucun
/// classement.
const questionsParPalier = 2;

/// Paliers du score final, partie de cinq questions, maquette.
/// Bornes incluses, libellé atteint.
const paliersQuiz = <(int, int, String)>[
  (0, 1, 'Débutant'),
  (2, 3, 'En chemin'),
  (4, 4, 'Confirmé'),
  (5, 5, 'Excellent'),
];

String palierQuizPourScore(int score) {
  for (final (min, max, libelle) in paliersQuiz) {
    if (score >= min && score <= max) return libelle;
  }
  return score > 5 ? 'Excellent' : 'Débutant';
}

/// Session de quiz solo en paliers, logique pure sans interface.
///
/// Une réponse donnée est verrouillée. Un second appel à repondre
/// sur la même question ne change ni le choix ni le score. Il n'y
/// a aucune marche arrière vers une question précédente, seule la
/// suite existe, question suivante, palier suivant, puis score
/// final. Un palier est réussi quand toutes ses questions sont
/// justes. La progression avance palier par palier, sans blocage,
/// un palier non réussi reste marqué comme terminé.
class SessionQuiz {
  final List<QuestionQuiz> questions;

  int _index = 0;
  int _score = 0;
  int? _choixVerrouille;
  bool _terminee = false;

  /// Résultat de chaque question répondue, dans l'ordre, vrai si
  /// juste. Sert au score par palier, jamais à un classement.
  final List<bool> _resultats = [];

  SessionQuiz(List<QuestionQuiz> questions)
    : questions = List.unmodifiable(questions) {
    if (this.questions.isEmpty) {
      throw ArgumentError('Session sans question.');
    }
  }

  int get index => _index;
  int get total => questions.length;
  int get score => _score;

  /// Palier atteint au score actuel, Débutant à Excellent.
  String get palierAtteint => palierQuizPourScore(_score);
  bool get terminee => _terminee;
  int? get choixVerrouille => _choixVerrouille;
  bool get repondue => _choixVerrouille != null;
  bool get derniereQuestion => _index == total - 1;

  QuestionQuiz get questionActuelle => questions[_index];

  /// Nombre de paliers de la session, dernier palier plus court
  /// si le total ne tombe pas juste.
  int get nombrePaliers =>
      (total + questionsParPalier - 1) ~/ questionsParPalier;

  /// Palier actuel, à partir de 1.
  int get palierActuel => _index ~/ questionsParPalier + 1;

  /// Rang de la question dans son palier, à partir de 1.
  int get questionDansPalier => _index % questionsParPalier + 1;

  /// Nombre de questions du palier demandé, à partir de 1.
  int taillePalier(int palier) {
    final debut = (palier - 1) * questionsParPalier;
    if (debut < 0 || debut >= total) return 0;
    final reste = total - debut;
    return reste < questionsParPalier ? reste : questionsParPalier;
  }

  /// Vrai si la question actuelle ferme son palier.
  bool get finDePalier => questionDansPalier == taillePalier(palierActuel);

  /// Score du palier demandé, questions déjà répondues seulement.
  int scorePalier(int palier) {
    final debut = (palier - 1) * questionsParPalier;
    var score = 0;
    for (var i = debut; i < debut + taillePalier(palier); i++) {
      if (i < _resultats.length && _resultats[i]) score++;
    }
    return score;
  }

  /// Vrai si le palier demandé est entièrement répondu.
  bool palierTermine(int palier) {
    final debut = (palier - 1) * questionsParPalier;
    return _resultats.length >= debut + taillePalier(palier) &&
        taillePalier(palier) > 0;
  }

  /// Palier réussi, toutes ses questions justes.
  bool palierReussi(int palier) =>
      palierTermine(palier) && scorePalier(palier) == taillePalier(palier);

  /// Nombre de paliers réussis dans la session.
  int get paliersReussis {
    var nombre = 0;
    for (var palier = 1; palier <= nombrePaliers; palier++) {
      if (palierReussi(palier)) nombre++;
    }
    return nombre;
  }

  /// Progression du palier actuel, entre 0 et 1.
  double get progressionPalier {
    final taille = taillePalier(palierActuel);
    if (taille == 0) return 1;
    final faites = questionDansPalier - 1 + (repondue ? 1 : 0);
    return faites / taille;
  }

  /// Progression entre 0 et 1. La question répondue compte comme
  /// faite, la session terminée vaut 1.
  double get progression {
    if (_terminee) return 1;
    return (_index + (repondue ? 1 : 0)) / total;
  }

  bool get bonneReponseDonnee =>
      repondue && _choixVerrouille == questionActuelle.indexBonneReponse;

  /// Verrouille la réponse à la question actuelle. Retourne vrai
  /// si la réponse est acceptée, faux si la question était déjà
  /// répondue ou si la session est terminée.
  bool repondre(int indexChoix) {
    if (_terminee || repondue) return false;
    if (indexChoix < 0 || indexChoix >= questionActuelle.choix.length) {
      return false;
    }
    _choixVerrouille = indexChoix;
    final juste = indexChoix == questionActuelle.indexBonneReponse;
    _resultats.add(juste);
    if (juste) {
      _score++;
    }
    return true;
  }

  /// Passe à la question suivante, ou termine la session après la
  /// dernière question répondue. Sans réponse, rien ne bouge.
  bool suivante() {
    if (_terminee || !repondue) return false;
    if (derniereQuestion) {
      _terminee = true;
      return true;
    }
    _index++;
    _choixVerrouille = null;
    return true;
  }

  /// Recommence la même session depuis la première question.
  void recommencer() {
    _index = 0;
    _score = 0;
    _choixVerrouille = null;
    _terminee = false;
    _resultats.clear();
  }
}
