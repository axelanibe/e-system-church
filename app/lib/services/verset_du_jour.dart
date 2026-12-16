import '../models/bible.dart';
import 'api_service.dart';
import 'bible_hors_ligne_service.dart';

/// Les 66 codes du canon, dans l'ordre (Genèse à Apocalypse).
/// L'index d'un livre dans cette liste est celui de la liste CP
/// des versets du jour.
const codesCanonBible = <String>[
  'GEN',
  'EXO',
  'LEV',
  'NUM',
  'DEU',
  'JOS',
  'JDG',
  'RUT',
  '1SA',
  '2SA',
  '1KI',
  '2KI',
  '1CH',
  '2CH',
  'EZR',
  'NEH',
  'EST',
  'JOB',
  'PSA',
  'PRO',
  'ECC',
  'SNG',
  'ISA',
  'JER',
  'LAM',
  'EZK',
  'DAN',
  'HOS',
  'JOL',
  'AMO',
  'OBA',
  'JON',
  'MIC',
  'NAM',
  'HAB',
  'ZEP',
  'HAG',
  'ZEC',
  'MAL',
  'MAT',
  'MRK',
  'LUK',
  'JHN',
  'ACT',
  'ROM',
  '1CO',
  '2CO',
  'GAL',
  'EPH',
  'PHP',
  'COL',
  '1TH',
  '2TH',
  '1TI',
  '2TI',
  'TIT',
  'PHM',
  'HEB',
  'JAS',
  '1PE',
  '2PE',
  '1JN',
  '2JN',
  '3JN',
  'JUD',
  'REV',
];

/// Versets du jour (liste CP, 26 références, Proverbes 3:5 inclus) :
/// chaque entrée est (index du livre dans le canon, chapitre, verset).
/// Chaque verset a été vérifié présent dans les données LSG 1910 et
/// KJV embarquées. Le verset tourne dans cette liste selon le jour
/// de l'année, un seul verset par jour calendaire.
const versetsDuJour = <List<int>>[
  [0, 1, 1],
  [18, 23, 1],
  [42, 3, 16],
  [39, 6, 33],
  [49, 4, 13],
  [23, 29, 11],
  [22, 41, 10],
  [44, 8, 28],
  [18, 121, 1],
  [19, 3, 5],
  [39, 11, 28],
  [46, 13, 4],
  [0, 28, 15],
  [42, 1, 1],
  [18, 100, 1],
  [18, 1, 1],
  [44, 10, 9],
  [39, 5, 1],
  [22, 40, 31],
  [45, 5, 8],
  [18, 34, 8],
  [18, 37, 5],
  [39, 7, 7],
  [44, 6, 12],
  [18, 119, 105],
  [40, 4, 4],
];

/// Noms courts des 66 livres, référence du verset du jour.
const nomsCourtsLivresBible = <String, String>{
  'GEN': 'Genèse',
  'EXO': 'Exode',
  'LEV': 'Lévitique',
  'NUM': 'Nombres',
  'DEU': 'Deutéronome',
  'JOS': 'Josué',
  'JDG': 'Juges',
  'RUT': 'Ruth',
  '1SA': '1 Samuel',
  '2SA': '2 Samuel',
  '1KI': '1 Rois',
  '2KI': '2 Rois',
  '1CH': '1 Chroniques',
  '2CH': '2 Chroniques',
  'EZR': 'Esdras',
  'NEH': 'Néhémie',
  'EST': 'Esther',
  'JOB': 'Job',
  'PSA': 'Psaume',
  'PRO': 'Proverbes',
  'ECC': 'Ecclésiaste',
  'SNG': 'Cantique',
  'ISA': 'Ésaïe',
  'JER': 'Jérémie',
  'LAM': 'Lamentations',
  'EZK': 'Ézékiel',
  'DAN': 'Daniel',
  'HOS': 'Osée',
  'JOL': 'Joël',
  'AMO': 'Amos',
  'OBA': 'Abdias',
  'JON': 'Jonas',
  'MIC': 'Michée',
  'NAM': 'Nahum',
  'HAB': 'Habacuc',
  'ZEP': 'Sophonie',
  'HAG': 'Aggée',
  'ZEC': 'Zacharie',
  'MAL': 'Malachie',
  'MAT': 'Matthieu',
  'MRK': 'Marc',
  'LUK': 'Luc',
  'JHN': 'Jean',
  'ACT': 'Actes',
  'ROM': 'Romains',
  '1CO': '1 Corinthiens',
  '2CO': '2 Corinthiens',
  'GAL': 'Galates',
  'EPH': 'Éphésiens',
  'PHP': 'Philippiens',
  'COL': 'Colossiens',
  '1TH': '1 Thessaloniciens',
  '2TH': '2 Thessaloniciens',
  '1TI': '1 Timothée',
  '2TI': '2 Timothée',
  'TIT': 'Tite',
  'PHM': 'Philémon',
  'HEB': 'Hébreux',
  'JAS': 'Jacques',
  '1PE': '1 Pierre',
  '2PE': '2 Pierre',
  '1JN': '1 Jean',
  '2JN': '2 Jean',
  '3JN': '3 Jean',
  'JUD': 'Jude',
  'REV': 'Apocalypse',
};

/// Un verset du jour, avec son texte et sa référence.
class VersetDuJour {
  final String code;
  final int chapitre;
  final int verset;
  final String livre;
  final String texte;

  const VersetDuJour({
    required this.code,
    required this.chapitre,
    required this.verset,
    required this.livre,
    required this.texte,
  });

  /// Nom court du livre, jamais le titre long des données.
  String get livreCourt => nomsCourtsLivresBible[code] ?? livre;

  /// Référence courte (« Jean 3:16 », « Psaume 23:1 »).
  String get reference => '$livreCourt $chapitre:$verset';
}

/// Référence du verset du jour pour une date donnée (aujourd'hui
/// par défaut) : jour de l'année modulo 26.
({String code, int chapitre, int verset}) referenceVersetDuJour({
  DateTime? date,
}) {
  final maintenant = date ?? DateTime.now();
  final jourAnnee = maintenant
      .difference(DateTime(maintenant.year, 1, 1))
      .inDays;
  final ref = versetsDuJour[jourAnnee % versetsDuJour.length];
  return (code: codesCanonBible[ref[0]], chapitre: ref[1], verset: ref[2]);
}

/// Charge le verset du jour dans la version demandée (LSG 1910 par
/// défaut) : nom du livre depuis le canon, texte depuis le chapitre.
///
/// Source : la Bible embarquée ([bibleEmbarquee], assets LSG 1910 /
/// KJV) quand elle est fournie — c'est le cas en production, à
/// l'accueil et dans l'onglet Bible : aucun appel serveur, aucun
/// verset inventé. L'API ne sert que de repli si l'embarqué échoue
/// ou dépasse 800 ms (appareil lent, asset illisible),
/// ou de source directe quand aucun embarqué n'est fourni (tests).
/// Si le verset est absent des données, secours Psaume 23:1,
/// toujours présent dans les deux versions. Si même le secours est
/// absent, une erreur est levée et l'appelant affiche un message
/// simple au lieu d'un texte fabriqué.
Future<VersetDuJour> chargerVersetDuJour(
  ApiService api, {
  String version = 'lsg1910',
  DateTime? date,
  BibleHorsLigneService? bibleEmbarquee,
}) async {
  final ref = referenceVersetDuJour(date: date);
  Future<List<LivreBible>> livresDepuis() async {
    if (bibleEmbarquee != null) {
      try {
        return await bibleEmbarquee
            .getLivresBible(version: version)
            .timeout(const Duration(milliseconds: 800));
      } catch (_) {
        // Repli API ci-dessous.
      }
    }
    return api.getLivresBible(version: version);
  }

  Future<ChapitreBible> chapitreDepuis(String code, int chapitre) async {
    if (bibleEmbarquee != null) {
      try {
        return await bibleEmbarquee
            .getChapitreBible(code: code, chapitre: chapitre, version: version)
            .timeout(const Duration(milliseconds: 800));
      } catch (_) {
        // Repli API ci-dessous.
      }
    }
    return api.getChapitreBible(
      code: code,
      chapitre: chapitre,
      version: version,
    );
  }

  final livres = await livresDepuis();
  String nomLivre(String code) {
    for (final livre in livres) {
      if (livre.code == code) return livre.nom;
    }
    return code;
  }

  Future<VersetDuJour?> charger(String code, int chapitre, int verset) async {
    final chapitreCharge = await chapitreDepuis(code, chapitre);
    for (final v in chapitreCharge.versets) {
      if (v.numero == verset && v.texte.trim().isNotEmpty) {
        return VersetDuJour(
          code: code,
          chapitre: chapitre,
          verset: verset,
          livre: nomLivre(code),
          texte: v.texte.trim(),
        );
      }
    }
    return null;
  }

  final verse = await charger(ref.code, ref.chapitre, ref.verset);
  if (verse != null) return verse;
  final secours = await charger('PSA', 23, 1);
  if (secours != null) return secours;
  throw StateError('Verset du jour introuvable.');
}
