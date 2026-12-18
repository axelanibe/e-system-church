/// Parseurs d'import purs Dart, compatibles web.
///
/// Paroles : texte, VideoPsalm, ChordPro, OpenLyrics, OpenSong,
/// SongSelect, ABC (Open Hymnal), zip récursif.
/// Bible : USFM, OSIS, Zefania, texte VPL, CSV, JSON, zip récursif.
///
/// Aucune écriture, aucun réseau, aucune donnée inventée : un champ
/// absent du fichier reste vide, une licence absente reste vide.
/// Les erreurs sont précises (source, ligne quand elle est connue).
/// Un verset en double est signalé et la première occurrence est gardée.
library;

import 'dart:convert';

import 'package:archive/archive.dart';

// ---------------------------------------------------------------------------
// Modèles
// ---------------------------------------------------------------------------

enum BureauFormatParoles {
  texte,
  videoPsalm,
  chordPro,
  openLyrics,
  openSong,
  songSelect,
  abc,
  zip,
  inconnu,
}

enum BureauFormatBible { usfm, osis, zefania, vpl, csv, json, zip, inconnu }

class BureauChantImporte {
  BureauChantImporte({
    this.titre = '',
    this.paroles = '',
    this.auteur = '',
    this.copyright = '',
    this.ccli = '',
    this.recueil = '',
    this.langue = '',
    this.tonalite = '',
    this.source = '',
    List<String> erreurs = const [],
  }) : erreurs = List.unmodifiable(erreurs);

  final String titre;

  /// Paroles prêtes à projeter : accords retirés, strophes séparées par
  /// une ligne vide, sections étiquetées (Couplet 1, Refrain, Pont...).
  final String paroles;
  final String auteur;
  final String copyright;

  /// Numéro CCLI seul, sans le préfixe « CCLI Song # ».
  final String ccli;
  final String recueil;
  final String langue;
  final String tonalite;

  /// Nom du fichier, ou chemin dans le zip.
  final String source;
  final List<String> erreurs;
}

class BureauVersionBibleImportee {
  BureauVersionBibleImportee({
    this.code = '',
    this.nom = '',
    this.langue = '',
    this.licence = '',
    Map<String, String> versets = const {},
    List<String> erreurs = const [],
    List<String> livres = const [],
  }) : versets = Map.unmodifiable(versets),
       erreurs = List.unmodifiable(erreurs),
       livres = List.unmodifiable(
         livres.isNotEmpty
             ? livres
             : versets.keys.map((cle) => cle.split('.').first).toSet(),
       );

  final String code;
  final String nom;
  final String langue;

  /// Vide si le fichier ne déclare aucune licence. Jamais inventée.
  final String licence;

  /// Clé « CODE.chapitre.verset », par exemple « GEN.1.1 ».
  final Map<String, String> versets;
  final List<String> erreurs;

  /// Codes livres présents, dans l'ordre d'apparition.
  final List<String> livres;

  int get totalVersets => versets.length;
}

class BureauResultatImportParoles {
  BureauResultatImportParoles({
    required this.format,
    List<BureauChantImporte> chants = const [],
    List<String> erreurs = const [],
    this.source = '',
  }) : chants = List.unmodifiable(chants),
       erreurs = List.unmodifiable(erreurs);

  final BureauFormatParoles format;
  final List<BureauChantImporte> chants;
  final List<String> erreurs;
  final String source;

  /// Alias de contenu.
  List<BureauChantImporte> get contenu => chants;
  bool get estVide => chants.isEmpty;
}

class BureauResultatImportBible {
  BureauResultatImportBible({
    required this.format,
    List<BureauVersionBibleImportee> versions = const [],
    List<String> erreurs = const [],
    this.source = '',
  }) : versions = List.unmodifiable(versions),
       erreurs = List.unmodifiable(erreurs);

  final BureauFormatBible format;
  final List<BureauVersionBibleImportee> versions;
  final List<String> erreurs;
  final String source;

  /// Alias de contenu.
  List<BureauVersionBibleImportee> get contenu => versions;

  /// Première version, ou null si rien n'a été lu.
  BureauVersionBibleImportee? get version =>
      versions.isEmpty ? null : versions.first;
  bool get estVide => versions.isEmpty;
}

// ---------------------------------------------------------------------------
// Helpers généraux
// ---------------------------------------------------------------------------

String _normaliserTexte(String contenu) => contenu
    .replaceFirst('\uFEFF', '')
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n');

/// UTF-8 strict, repli latin1. BOM UTF-16 LE/BE acceptés.
String _decoderOctets(List<int> octets) {
  if (octets.length >= 2 && octets[0] == 0xFF && octets[1] == 0xFE) {
    return _decoderUtf16(octets, littleEndian: true);
  }
  if (octets.length >= 2 && octets[0] == 0xFE && octets[1] == 0xFF) {
    return _decoderUtf16(octets, littleEndian: false);
  }
  try {
    return utf8.decode(octets);
  } on FormatException {
    return latin1.decode(octets);
  }
}

String _decoderUtf16(List<int> octets, {required bool littleEndian}) {
  final unites = <int>[];
  for (var i = 2; i + 1 < octets.length; i += 2) {
    unites.add(
      littleEndian
          ? octets[i] | (octets[i + 1] << 8)
          : (octets[i] << 8) | octets[i + 1],
    );
  }
  return String.fromCharCodes(unites);
}

bool _estZip(List<int> octets) =>
    octets.length >= 4 &&
    octets[0] == 0x50 && // P
    octets[1] == 0x4B && // K
    (octets[2] == 0x03 || octets[2] == 0x05 || octets[2] == 0x07);

String _nomBase(String chemin) => chemin.replaceAll('\\', '/').split('/').last;

String _extension(String chemin) {
  final base = _nomBase(chemin).toLowerCase();
  final point = base.lastIndexOf('.');
  return point < 0 ? '' : base.substring(point + 1);
}

String _tige(String chemin) {
  final base = _nomBase(chemin);
  final point = base.lastIndexOf('.');
  return (point <= 0 ? base : base.substring(0, point)).trim();
}

const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
  'ÿ': 'y',
  'æ': 'ae',
  'œ': 'oe',
};

/// Minuscules sans accents, lettres et chiffres seulement.
String _cleSimple(String valeur) {
  final tampon = StringBuffer();
  for (final caractere in valeur.toLowerCase().split('')) {
    final remplace = _accents[caractere] ?? caractere;
    for (final c in remplace.split('')) {
      final code = c.codeUnitAt(0);
      if ((code >= 0x61 && code <= 0x7A) || (code >= 0x30 && code <= 0x39)) {
        tampon.write(c);
      }
    }
  }
  return tampon.toString();
}

String _nettoyerEspaces(String valeur) =>
    valeur.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();

/// Nettoie des paroles assemblées : lignes vides multiples réduites,
/// espaces de fin retirés, bords vides retirés.
String _nettoyerParoles(Iterable<String> lignes) {
  final sortie = <String>[];
  var videPrecedent = true;
  for (final brute in lignes) {
    final ligne = brute.replaceAll(RegExp(r'[ \t]+$'), '');
    if (ligne.trim().isEmpty) {
      if (!videPrecedent) sortie.add('');
      videPrecedent = true;
    } else {
      sortie.add(ligne);
      videPrecedent = false;
    }
  }
  while (sortie.isNotEmpty && sortie.last.isEmpty) {
    sortie.removeLast();
  }
  return sortie.join('\n');
}

// --- XML tolérant, sans package -------------------------------------------

String _decoderEntites(String valeur) {
  var resultat = valeur.replaceAllMapped(
    RegExp(r'<!\[CDATA\[(.*?)\]\]>', dotAll: true),
    (m) => m.group(1) ?? '',
  );
  resultat = resultat.replaceAllMapped(
    RegExp(r'&#x([0-9A-Fa-f]+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  resultat = resultat.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!)),
  );
  return resultat
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// Texte d'un fragment XML : <br/> devient saut de ligne, balises retirées.
String _texteXml(String fragment) {
  var texte = fragment.replaceAll(
    RegExp(r'<br\s*/?>', caseSensitive: false),
    '\n',
  );
  texte = texte.replaceAll(RegExp(r'<[^>]+>'), '');
  return _decoderEntites(texte);
}

/// Contenu du premier élément [nom] (sans préfixe d'espace de noms).
String _elementXml(String xml, String nom) {
  final motif = RegExp(
    '<(?:[A-Za-z0-9_-]+:)?$nom(?:\\s[^>]*)?>(.*?)</(?:[A-Za-z0-9_-]+:)?$nom\\s*>',
    caseSensitive: false,
    dotAll: true,
  );
  final correspondance = motif.firstMatch(xml);
  return correspondance == null ? '' : (correspondance.group(1) ?? '');
}

String _attributXml(String balise, String nom) {
  final motif = RegExp(
    '(?:^|\\s)(?:[A-Za-z0-9_-]+:)?$nom\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')',
    caseSensitive: false,
  );
  final correspondance = motif.firstMatch(balise);
  if (correspondance == null) return '';
  return _decoderEntites(
    correspondance.group(1) ?? correspondance.group(2) ?? '',
  );
}

// --- Zip récursif ----------------------------------------------------------

const _profondeurZipMax = 5;
const _entreesZipMax = 10000;
const _tailleFichierMax = 50 * 1024 * 1024;
const _tailleTotaleMax = 100 * 1024 * 1024;

/// Parcourt un zip, zip imbriqués compris. [traiter] reçoit le chemin
/// complet et les octets de chaque fichier retenu par [extensions]
/// (ensemble vide : tout fichier). Les refus sont consignés dans [erreurs].
void _parcourirZip(
  List<int> octets,
  String source,
  int profondeur,
  Set<String> extensions,
  List<String> erreurs,
  void Function(String chemin, List<int> octets) traiter, {
  required _CompteurZip compteur,
}) {
  if (profondeur > _profondeurZipMax) {
    erreurs.add('$source : zip imbriqué trop profond, ignoré.');
    return;
  }
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(octets);
  } catch (e) {
    erreurs.add('$source : zip illisible ($e).');
    return;
  }
  for (final fichier in archive.files) {
    if (!fichier.isFile) continue;
    final chemin = '$source/${fichier.name}';
    final base = _nomBase(fichier.name);
    if (base.startsWith('.') || fichier.name.contains('__MACOSX/')) continue;
    compteur.entrees++;
    if (compteur.entrees > _entreesZipMax) {
      erreurs.add('$source : plus de $_entreesZipMax fichiers, arrêt.');
      return;
    }
    if (fichier.size > _tailleFichierMax) {
      erreurs.add(
        '$chemin : fichier trop grand (${fichier.size} octets), ignoré.',
      );
      continue;
    }
    compteur.total += fichier.size;
    if (compteur.total > _tailleTotaleMax) {
      erreurs.add('$source : contenu décompressé trop grand, arrêt.');
      return;
    }
    List<int> contenu;
    try {
      final brut = fichier.content;
      if (brut is! List<int>) {
        erreurs.add('$chemin : contenu illisible, ignoré.');
        continue;
      }
      contenu = brut;
    } catch (e) {
      erreurs.add('$chemin : décompression impossible ($e).');
      continue;
    }
    if (_estZip(contenu)) {
      _parcourirZip(
        contenu,
        chemin,
        profondeur + 1,
        extensions,
        erreurs,
        traiter,
        compteur: compteur,
      );
      continue;
    }
    if (extensions.isNotEmpty &&
        !extensions.contains(_extension(fichier.name))) {
      continue;
    }
    traiter(chemin, contenu);
  }
}

class _CompteurZip {
  int entrees = 0;
  int total = 0;
}

// ---------------------------------------------------------------------------
// Paroles
// ---------------------------------------------------------------------------

class _ChantEnCours {
  String titre = '';
  String auteur = '';
  String copyright = '';
  String ccli = '';
  String recueil = '';
  String langue = '';
  String tonalite = '';
  final List<String> lignes = [];
  final List<String> erreurs = [];

  bool get aDesParoles => lignes.any((l) => l.trim().isNotEmpty);

  BureauChantImporte terminer(String source, String titreSecours) {
    final paroles = _nettoyerParoles(lignes);
    final erreursFinales = [...erreurs];
    if (paroles.isEmpty) {
      erreursFinales.add('$source : aucune parole trouvée.');
    }
    return BureauChantImporte(
      titre: titre.trim().isEmpty ? titreSecours : titre.trim(),
      paroles: paroles,
      auteur: auteur.trim(),
      copyright: copyright.trim(),
      ccli: ccli.trim(),
      recueil: recueil.trim(),
      langue: langue.trim(),
      tonalite: tonalite.trim(),
      source: source,
      erreurs: erreursFinales,
    );
  }
}

/// Étiquette française d'une section, ou null si [ligne] n'en est pas une.
/// Reconnaît V1, C., R., B, P, [Verse 1], [Chorus], Couplet 1, Refrain...
String? _etiquetteSection(String ligne) {
  var texte = ligne.trim();
  if (texte.startsWith('[') && texte.endsWith(']')) {
    texte = texte.substring(1, texte.length - 1).trim();
  }
  texte = texte.replaceAll(RegExp(r'[:.]$'), '').trim();
  final cle = _cleSimple(texte);
  final numero = RegExp(r'(\d+)$').firstMatch(cle)?.group(1) ?? '';
  final base =
      numero.isEmpty ? cle : cle.substring(0, cle.length - numero.length);
  String avecNumero(String nom) => numero.isEmpty ? nom : '$nom $numero';
  switch (base) {
    case 'v':
    case 'verse':
    case 'couplet':
    case 'strophe':
      return avecNumero('Couplet');
    case 'c':
    case 'r':
    case 'chorus':
    case 'refrain':
      return avecNumero('Refrain');
    case 'b':
    case 'bridge':
    case 'pont':
      return avecNumero('Pont');
    case 'p':
    case 'pc':
    case 'prechorus':
    case 'prerefrain':
      return avecNumero('Pré-refrain');
    case 'i':
    case 'intro':
    case 'introduction':
      return 'Intro';
    case 'o':
    case 'outro':
    case 'e':
    case 'ending':
    case 'fin':
    case 'coda':
      return 'Fin';
    case 't':
    case 'tag':
      return 'Tag';
    case 'interlude':
      return 'Interlude';
    default:
      return null;
  }
}

bool _estLigneCopyright(String ligne) {
  final texte = ligne.trim();
  return texte.startsWith('©') ||
      RegExp(r'^copyright\b', caseSensitive: false).hasMatch(texte) ||
      RegExp(r'^\(c\)\s*\d{4}', caseSensitive: false).hasMatch(texte);
}

/// Lignes de métadonnées « Clé : valeur » reconnues dans les textes.
/// Retourne true si la ligne a été consommée.
bool _lireMetadonneeTexte(_ChantEnCours chant, String ligne) {
  final correspondance = RegExp(
    r'^(titre|title|auteur|author|paroles de|compositeur|composer|copyright|ccli|recueil|songbook|album|langue|language|tonalité|tonalite|key)\s*[:#]\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(ligne.trim());
  if (correspondance == null) return false;
  final cle = _cleSimple(correspondance.group(1)!);
  final valeur = correspondance.group(2)!.trim();
  switch (cle) {
    case 'titre':
    case 'title':
      chant.titre = valeur;
    case 'auteur':
    case 'author':
    case 'parolesde':
    case 'compositeur':
    case 'composer':
      chant.auteur = chant.auteur.isEmpty ? valeur : '${chant.auteur}, $valeur';
    case 'copyright':
      chant.copyright = valeur;
    case 'ccli':
      chant.ccli = RegExp(r'\d+').firstMatch(valeur)?.group(0) ?? valeur;
    case 'recueil':
    case 'songbook':
    case 'album':
      chant.recueil = valeur;
    case 'langue':
    case 'language':
      chant.langue = valeur;
    case 'tonalite':
    case 'key':
      chant.tonalite = valeur;
  }
  return true;
}

/// Texte libre et VideoPsalm.
///
/// Une ligne vide sépare les strophes, deux lignes vides ou plus séparent
/// les chants. Marqueurs V1, C., R., B, P... seuls sur leur ligne ou en
/// préfixe « V1 : texte ». Première ligne isolée ou suivie d'un marqueur :
/// titre. Ligne © ou Copyright : copyright, hors paroles.
List<BureauChantImporte> _analyserTexteParoles(
  String contenu,
  String source, {
  required bool videoPsalm,
}) {
  final blocs = contenu.split(RegExp(r'\n[ \t]*\n[ \t]*\n+'));
  final chants = <BureauChantImporte>[];
  for (final bloc in blocs) {
    if (bloc.trim().isEmpty) continue;
    final chant = _ChantEnCours();
    final lignes = bloc.split('\n');
    var index = 0;
    // Titre : première ligne seule dans son paragraphe, ou suivie d'un
    // marqueur de section, ou fichier VideoPsalm à un seul chant.
    while (index < lignes.length && lignes[index].trim().isEmpty) {
      index++;
    }
    if (index < lignes.length) {
      final premiere = lignes[index].trim();
      final suivante =
          index + 1 < lignes.length ? lignes[index + 1].trim() : '';
      final estTitre =
          !_estLigneCopyright(premiere) &&
          _etiquetteSection(premiere) == null &&
          premiere.length <= 160 &&
          (suivante.isEmpty ||
              _etiquetteSection(suivante) != null ||
              (videoPsalm && blocs.length == 1 && index == 0));
      if (estTitre && !_lireMetadonneeTexte(chant, premiere)) {
        chant.titre = premiere;
        index++;
      } else if (estTitre) {
        index++;
      }
    }
    for (; index < lignes.length; index++) {
      final ligne = lignes[index];
      final texte = ligne.trim();
      if (texte.isEmpty) {
        chant.lignes.add('');
        continue;
      }
      if (_estLigneCopyright(texte)) {
        chant.copyright =
            chant.copyright.isEmpty ? texte : '${chant.copyright} $texte';
        continue;
      }
      final ccli = RegExp(
        r'CCLI(?:\s+Song)?\s*#\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(texte);
      if (ccli != null && texte.length <= 60) {
        chant.ccli = ccli.group(1)!;
        continue;
      }
      if (!chant.aDesParoles && _lireMetadonneeTexte(chant, texte)) continue;
      final etiquette = _etiquetteSection(texte);
      if (etiquette != null) {
        chant.lignes.add('');
        chant.lignes.add(etiquette);
        continue;
      }
      final prefixe = RegExp(
        r'^([A-Za-z]\d*|[A-Za-z]\.)\s*[:\-]\s+(.+)$',
      ).firstMatch(texte);
      if (prefixe != null) {
        final etiquettePrefixe = _etiquetteSection(prefixe.group(1)!);
        if (etiquettePrefixe != null) {
          chant.lignes.add('');
          chant.lignes.add(etiquettePrefixe);
          chant.lignes.add(prefixe.group(2)!.trim());
          continue;
        }
      }
      chant.lignes.add(ligne.trimRight());
    }
    chants.add(chant.terminer(source, _tige(source)));
  }
  return chants;
}

bool _ressembleVideoPsalm(String contenu) {
  var marqueurs = 0;
  for (final ligne in contenu.split('\n')) {
    final texte = ligne.trim();
    if (RegExp(r'^[VCRBPIOE]\d*\.?$').hasMatch(texte)) marqueurs++;
  }
  return marqueurs >= 1;
}

/// SongSelect : titre, auteur, sections [Verse 1] [Chorus], pied
/// © / CCLI Song # / mentions d'usage retirées des paroles.
List<BureauChantImporte> _analyserSongSelect(String contenu, String source) {
  final chant = _ChantEnCours();
  final lignes = contenu.split('\n');
  var index = 0;
  while (index < lignes.length && lignes[index].trim().isEmpty) {
    index++;
  }
  if (index < lignes.length) {
    chant.titre = lignes[index].trim();
    index++;
    // Auteur sur la ligne suivante si elle précède un blanc ou une section.
    if (index < lignes.length) {
      final candidate = lignes[index].trim();
      final apres = index + 1 < lignes.length ? lignes[index + 1].trim() : '';
      if (candidate.isNotEmpty &&
          _etiquetteSection(candidate) == null &&
          !_estLigneCopyright(candidate) &&
          (apres.isEmpty || _etiquetteSection(apres) != null)) {
        chant.auteur = candidate;
        index++;
      }
    }
  }
  for (; index < lignes.length; index++) {
    final texte = lignes[index].trim();
    if (texte.isEmpty) {
      chant.lignes.add('');
      continue;
    }
    final ccli = RegExp(
      r'CCLI\s+Song\s*#\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(texte);
    if (ccli != null) {
      chant.ccli = ccli.group(1)!;
      continue;
    }
    if (RegExp(r'CCLI\s+License\s*#', caseSensitive: false).hasMatch(texte)) {
      continue;
    }
    if (_estLigneCopyright(texte)) {
      chant.copyright =
          chant.copyright.isEmpty ? texte : '${chant.copyright} $texte';
      continue;
    }
    final cle = _cleSimple(texte);
    if (cle.startsWith('forusesolely') ||
        cle.startsWith('pourusagespecifique') ||
        texte.toLowerCase().contains('songselect') ||
        texte.toLowerCase().contains('ccli.com')) {
      continue;
    }
    final etiquette = _etiquetteSection(texte);
    if (etiquette != null) {
      chant.lignes.add('');
      chant.lignes.add(etiquette);
      continue;
    }
    chant.lignes.add(_retirerAccords(lignes[index]).trimRight());
  }
  return [chant.terminer(source, _tige(source))];
}

/// Retire les accords ChordPro [G] [Am7] [C/E] et annotations [*...].
String _retirerAccords(String ligne) {
  return ligne
      .replaceAll(RegExp(r'\[\*[^\]]*\]'), '')
      .replaceAll(
        RegExp(
          r'\[[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus|add)?\d*(?:[#b]\d+)?(?:/[A-G](?:#|b)?)?\]',
        ),
        '',
      )
      .replaceAll(RegExp(r' {2,}'), ' ');
}

/// ChordPro : directives {title:} {artist:} {copyright:} {ccli:} {key:}
/// {start_of_chorus}... Accords retirés des paroles projetées.
/// {new_song} sépare plusieurs chants dans un même fichier.
List<BureauChantImporte> _analyserChordPro(String contenu, String source) {
  final chants = <BureauChantImporte>[];
  var chant = _ChantEnCours();
  var compteurCouplet = 0;
  var compteurRefrain = 0;
  void clore() {
    if (chant.aDesParoles || chant.titre.isNotEmpty) {
      chants.add(chant.terminer(source, _tige(source)));
    }
    chant = _ChantEnCours();
    compteurCouplet = 0;
    compteurRefrain = 0;
  }

  for (final ligneBrute in contenu.split('\n')) {
    final ligne = ligneBrute.trim();
    final directive = RegExp(
      r'^\{\s*([A-Za-z_]+)\s*(?::\s*(.*?))?\s*\}$',
    ).firstMatch(ligne);
    if (directive != null) {
      final nom = directive.group(1)!.toLowerCase();
      final valeur = (directive.group(2) ?? '').trim();
      switch (nom) {
        case 'title':
        case 't':
          chant.titre = valeur;
        case 'subtitle':
        case 'st':
          if (chant.auteur.isEmpty) chant.auteur = valeur;
        case 'artist':
        case 'a':
        case 'composer':
        case 'lyricist':
        case 'author':
          chant.auteur =
              chant.auteur.isEmpty ? valeur : '${chant.auteur}, $valeur';
        case 'copyright':
          chant.copyright = valeur;
        case 'ccli':
          chant.ccli = RegExp(r'\d+').firstMatch(valeur)?.group(0) ?? valeur;
        case 'key':
        case 'k':
          chant.tonalite = valeur;
        case 'album':
        case 'songbook':
          chant.recueil = valeur;
        case 'language':
        case 'lang':
          chant.langue = valeur;
        case 'start_of_chorus':
        case 'soc':
          compteurRefrain++;
          chant.lignes.add('');
          chant.lignes.add(
            valeur.isNotEmpty
                ? valeur
                : (compteurRefrain > 1
                    ? 'Refrain $compteurRefrain'
                    : 'Refrain'),
          );
        case 'start_of_verse':
        case 'sov':
          compteurCouplet++;
          chant.lignes.add('');
          chant.lignes.add(
            valeur.isNotEmpty ? valeur : 'Couplet $compteurCouplet',
          );
        case 'start_of_bridge':
        case 'sob':
          chant.lignes.add('');
          chant.lignes.add(valeur.isNotEmpty ? valeur : 'Pont');
        case 'start_of_part':
        case 'sop':
          chant.lignes.add('');
          chant.lignes.add(valeur.isNotEmpty ? valeur : 'Partie');
        case 'end_of_chorus':
        case 'eoc':
        case 'end_of_verse':
        case 'eov':
        case 'end_of_bridge':
        case 'eob':
        case 'end_of_part':
        case 'eop':
          chant.lignes.add('');
        case 'comment':
        case 'c':
        case 'comment_italic':
        case 'ci':
        case 'comment_box':
        case 'cb':
          final etiquette = _etiquetteSection(valeur);
          if (etiquette != null) {
            chant.lignes.add('');
            chant.lignes.add(etiquette);
          }
        case 'new_song':
        case 'ns':
          clore();
        case 'meta':
          final meta = RegExp(r'^([A-Za-z_]+)\s+(.+)$').firstMatch(valeur);
          if (meta != null) {
            _lireMetadonneeTexte(chant, '${meta.group(1)}: ${meta.group(2)}');
          }
        default:
          // Directive inconnue : ignorée, jamais projetée.
          break;
      }
      continue;
    }
    if (ligne.startsWith('#')) continue; // commentaire ChordPro
    if (ligne.isEmpty) {
      chant.lignes.add('');
      continue;
    }
    if (_estLigneCopyright(ligne)) {
      chant.copyright =
          chant.copyright.isEmpty ? ligne : '${chant.copyright} $ligne';
      continue;
    }
    chant.lignes.add(_retirerAccords(ligneBrute).trimRight());
  }
  clore();
  if (chants.isEmpty) {
    chants.add(_ChantEnCours().terminer(source, _tige(source)));
  }
  return chants;
}

bool _ressembleChordPro(String contenu, String nomFichier) {
  if (RegExp(
    r'\{\s*(title|t|artist|start_of_chorus|soc|start_of_verse|sov|ccli|key)\s*[:}]',
    caseSensitive: false,
  ).hasMatch(contenu)) {
    return true;
  }
  final ext = _extension(nomFichier);
  if ((ext == 'cho' || ext == 'chopro' || ext == 'chordpro') &&
      contenu.contains('[')) {
    return true;
  }
  final accords =
      RegExp(
        r'\[[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus|add)?\d*(?:/[A-G](?:#|b)?)?\]',
      ).allMatches(contenu).length;
  return accords >= 3;
}

/// ABC, dont Open Hymnal : X: sépare les chants, T: titre,
/// C: auteur ou copyright, K: tonalité, B:/S: recueil,
/// W: paroles par couplets (ligne W: vide = strophe suivante,
/// « W:1. » = Couplet 1). w: alignement syllabique ignoré si W:
/// existe, secours reconstruit sinon. La musique est ignorée.
List<BureauChantImporte> _analyserAbc(String contenu, String source) {
  final chants = <BureauChantImporte>[];
  var chant = _ChantEnCours();
  var lignesSecours = <String>[];
  var commence = false;

  void clore() {
    if (!commence) return;
    if (!chant.aDesParoles && lignesSecours.isNotEmpty) {
      chant.lignes.addAll(lignesSecours);
    }
    chants.add(chant.terminer(source, _tige(source)));
    chant = _ChantEnCours();
    lignesSecours = <String>[];
    commence = false;
  }

  for (final ligneBrute in contenu.split('\n')) {
    final ligne = ligneBrute.trimRight();
    final champ = RegExp(r'^([A-Za-z]):[ \t]?(.*)$').firstMatch(ligne);
    if (champ == null) continue; // ligne de musique ou vide
    final lettre = champ.group(1)!;
    final valeur = champ.group(2)!.trim();
    if (lettre == 'X') {
      clore();
      commence = true;
      continue;
    }
    commence = true;
    switch (lettre) {
      case 'T':
        if (chant.titre.isEmpty) {
          chant.titre = valeur;
        } else if (valeur.isNotEmpty && !chant.titre.contains(valeur)) {
          chant.titre = '${chant.titre} ($valeur)';
        }
      case 'C':
        if (valeur.isEmpty) break;
        if (_estLigneCopyright(valeur) ||
            valeur.contains('©') ||
            RegExp(r'\bcopyright\b', caseSensitive: false).hasMatch(valeur)) {
          chant.copyright =
              chant.copyright.isEmpty ? valeur : '${chant.copyright} $valeur';
        } else {
          chant.auteur =
              chant.auteur.isEmpty ? valeur : '${chant.auteur}, $valeur';
        }
      case 'K':
        chant.tonalite = valeur.split(RegExp(r'\s+')).first;
      case 'B':
        chant.recueil = valeur;
      case 'S':
        if (chant.recueil.isEmpty) chant.recueil = valeur;
      case 'N':
      case 'Z':
        if (valeur.contains('©') ||
            RegExp(r'\bcopyright\b', caseSensitive: false).hasMatch(valeur)) {
          chant.copyright =
              chant.copyright.isEmpty ? valeur : '${chant.copyright} $valeur';
        }
      case 'W':
        if (valeur.isEmpty) {
          chant.lignes.add('');
          break;
        }
        final numero = RegExp(r'^(\d+)[.)]\s*(.*)$').firstMatch(valeur);
        if (numero != null) {
          chant.lignes.add('');
          chant.lignes.add('Couplet ${numero.group(1)}');
          if (numero.group(2)!.isNotEmpty) chant.lignes.add(numero.group(2)!);
          break;
        }
        final etiquette = _etiquetteSection(valeur);
        if (etiquette != null) {
          chant.lignes.add('');
          chant.lignes.add(etiquette);
          break;
        }
        chant.lignes.add(valeur);
      case 'w':
        // Alignement syllabique : secours seulement, reconstruit.
        final reconstruite =
            valeur
                .replaceAll(RegExp(r'-\s*'), '')
                .replaceAll('_', '')
                .replaceAll('*', '')
                .replaceAll('~', ' ')
                .trim();
        if (reconstruite.isNotEmpty) lignesSecours.add(reconstruite);
      default:
        break; // M:, L:, Q:, R:, V:, P:... métadonnées musicales
    }
  }
  clore();
  if (chants.isEmpty) {
    chants.add(_ChantEnCours().terminer(source, _tige(source)));
  }
  return chants;
}

bool _ressembleAbc(String contenu, String nomFichier) {
  final aTitre = RegExp(r'^T:', multiLine: true).hasMatch(contenu);
  final aParoles = RegExp(r'^[Ww]:', multiLine: true).hasMatch(contenu);
  final aCle = RegExp(r'^K:', multiLine: true).hasMatch(contenu);
  final aReference = RegExp(r'^X:', multiLine: true).hasMatch(contenu);
  if (aTitre && aParoles && (aCle || aReference)) return true;
  return _extension(nomFichier) == 'abc' && aTitre;
}

/// OpenLyrics XML : properties (titles, authors, copyright, ccliNo,
/// songbooks, key), lyrics/verse/lines. Ordre du document gardé.
List<BureauChantImporte> _analyserOpenLyrics(String contenu, String source) {
  final morceaux =
      RegExp(
        r'<song\b.*?</song\s*>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(contenu).map((m) => m.group(0)!).toList();
  final documents = morceaux.isEmpty ? [contenu] : morceaux;
  final chants = <BureauChantImporte>[];
  for (final document in documents) {
    final chant = _ChantEnCours();
    final baliseSong = RegExp(
      r'<song\b([^>]*)>',
      caseSensitive: false,
    ).firstMatch(document);
    if (baliseSong != null) {
      chant.langue = _attributXml(baliseSong.group(1)!, 'lang');
    }
    final proprietes = _elementXml(document, 'properties');
    final zone = proprietes.isEmpty ? document : proprietes;
    chant.titre = _nettoyerEspaces(_texteXml(_elementXml(zone, 'title')));
    final auteurs =
        RegExp(
              r'<author\b[^>]*>(.*?)</author\s*>',
              caseSensitive: false,
              dotAll: true,
            )
            .allMatches(zone)
            .map((m) => _nettoyerEspaces(_texteXml(m.group(1)!)))
            .where((a) => a.isNotEmpty)
            .toList();
    chant.auteur = auteurs.join(', ');
    chant.copyright = _nettoyerEspaces(
      _texteXml(_elementXml(zone, 'copyright')),
    );
    chant.ccli = _nettoyerEspaces(_texteXml(_elementXml(zone, 'ccliNo')));
    chant.tonalite = _nettoyerEspaces(_texteXml(_elementXml(zone, 'key')));
    final recueil = RegExp(
      r'<songbook\b([^>]*)>',
      caseSensitive: false,
    ).firstMatch(zone);
    if (recueil != null) {
      chant.recueil = _attributXml(recueil.group(1)!, 'name');
    }
    final parolesXml = _elementXml(document, 'lyrics');
    final zoneParoles = parolesXml.isEmpty ? document : parolesXml;
    for (final verset in RegExp(
      r'<verse\b([^>]*)>(.*?)</verse\s*>',
      caseSensitive: false,
      dotAll: true,
    ).allMatches(zoneParoles)) {
      final nom = _attributXml(verset.group(1)!, 'name');
      final etiquette = _etiquetteSection(nom);
      chant.lignes.add('');
      if (etiquette != null) chant.lignes.add(etiquette);
      final lignesXml = RegExp(
        r'<lines\b[^>]*>(.*?)</lines\s*>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(verset.group(2)!);
      if (lignesXml.isEmpty) {
        chant.lignes.addAll(_texteXml(verset.group(2)!).trim().split('\n'));
      } else {
        for (final lignes in lignesXml) {
          chant.lignes.addAll(
            _texteXml(lignes.group(1)!).trim().split('\n').map((l) => l.trim()),
          );
        }
      }
    }
    chants.add(chant.terminer(source, _tige(source)));
  }
  return chants;
}

/// OpenSong XML : title, author, copyright, ccli, key, lyrics.
/// Dans lyrics : [V1] [C] sections, lignes « . » accords retirées,
/// lignes « ; » commentaires retirées.
List<BureauChantImporte> _analyserOpenSong(String contenu, String source) {
  final morceaux =
      RegExp(
        r'<song\b.*?</song\s*>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(contenu).map((m) => m.group(0)!).toList();
  final documents = morceaux.isEmpty ? [contenu] : morceaux;
  final chants = <BureauChantImporte>[];
  for (final document in documents) {
    final chant = _ChantEnCours();
    chant.titre = _nettoyerEspaces(_texteXml(_elementXml(document, 'title')));
    chant.auteur = _nettoyerEspaces(_texteXml(_elementXml(document, 'author')));
    chant.copyright = _nettoyerEspaces(
      _texteXml(_elementXml(document, 'copyright')),
    );
    chant.ccli = _nettoyerEspaces(_texteXml(_elementXml(document, 'ccli')));
    chant.tonalite = _nettoyerEspaces(_texteXml(_elementXml(document, 'key')));
    chant.recueil = _nettoyerEspaces(
      _texteXml(_elementXml(document, 'hymn_number')),
    );
    final parolesBrutes = _texteXml(_elementXml(document, 'lyrics'));
    for (final ligneBrute in parolesBrutes.split('\n')) {
      final ligne = ligneBrute.trimRight();
      final texte = ligne.trim();
      if (texte.isEmpty) {
        chant.lignes.add('');
        continue;
      }
      if (texte.startsWith('.') || texte.startsWith(';')) continue;
      final section = RegExp(r'^\[([^\]]+)\]\s*(.*)$').firstMatch(texte);
      if (section != null) {
        final etiquette = _etiquetteSection(section.group(1)!);
        if (etiquette != null) {
          chant.lignes.add('');
          chant.lignes.add(etiquette);
          if (section.group(2)!.isNotEmpty) {
            chant.lignes.add(section.group(2)!.trim());
          }
          continue;
        }
      }
      chant.lignes.add(_retirerAccords(texte));
    }
    chants.add(chant.terminer(source, _tige(source)));
  }
  return chants;
}

/// Analyse des paroles depuis un texte. Format détecté sur le contenu,
/// l'extension ne sert que d'indice secondaire.
BureauResultatImportParoles analyserParoles(String contenu, String nomFichier) {
  final texte = _normaliserTexte(contenu);
  if (texte.trim().isEmpty) {
    return BureauResultatImportParoles(
      format: BureauFormatParoles.inconnu,
      source: nomFichier,
      erreurs: ['$nomFichier : fichier vide.'],
    );
  }
  final minuscules = texte.toLowerCase();
  BureauFormatParoles format;
  List<BureauChantImporte> chants;
  if (minuscules.contains('<song') &&
      (minuscules.contains('openlyrics') ||
          minuscules.contains('<properties') ||
          minuscules.contains('<verse'))) {
    format = BureauFormatParoles.openLyrics;
    chants = _analyserOpenLyrics(texte, nomFichier);
  } else if (minuscules.contains('<song') &&
      (minuscules.contains('<lyrics') || minuscules.contains('<title'))) {
    format = BureauFormatParoles.openSong;
    chants = _analyserOpenSong(texte, nomFichier);
  } else if (_ressembleAbc(texte, nomFichier)) {
    format = BureauFormatParoles.abc;
    chants = _analyserAbc(texte, nomFichier);
  } else if (RegExp(
        r'CCLI\s+(Song|License)\s*#',
        caseSensitive: false,
      ).hasMatch(texte) ||
      minuscules.contains('songselect')) {
    format = BureauFormatParoles.songSelect;
    chants = _analyserSongSelect(texte, nomFichier);
  } else if (_ressembleChordPro(texte, nomFichier)) {
    format = BureauFormatParoles.chordPro;
    chants = _analyserChordPro(texte, nomFichier);
  } else if (_ressembleVideoPsalm(texte)) {
    format = BureauFormatParoles.videoPsalm;
    chants = _analyserTexteParoles(texte, nomFichier, videoPsalm: true);
  } else {
    format = BureauFormatParoles.texte;
    chants = _analyserTexteParoles(texte, nomFichier, videoPsalm: false);
  }
  return BureauResultatImportParoles(
    format: format,
    chants: chants,
    source: nomFichier,
    erreurs: [for (final chant in chants) ...chant.erreurs],
  );
}

const _extensionsParoles = {
  'txt',
  'text',
  'cho',
  'chopro',
  'chordpro',
  'pro',
  'xml',
  'abc',
  'song',
  'lyrics',
  'opensong',
  'openlyrics',
  '',
};

/// Analyse des paroles depuis des octets : zip récursif, sinon
/// décodage UTF-8 avec repli latin1.
BureauResultatImportParoles analyserParolesOctets(
  List<int> octets,
  String nomFichier,
) {
  if (_estZip(octets)) {
    final chants = <BureauChantImporte>[];
    final erreurs = <String>[];
    _parcourirZip(octets, nomFichier, 0, _extensionsParoles, erreurs, (
      chemin,
      contenu,
    ) {
      final resultat = analyserParoles(_decoderOctets(contenu), chemin);
      chants.addAll(resultat.chants);
      erreurs.addAll(resultat.erreurs);
    }, compteur: _CompteurZip());
    if (chants.isEmpty && erreurs.isEmpty) {
      erreurs.add('$nomFichier : aucun fichier de paroles dans le zip.');
    }
    return BureauResultatImportParoles(
      format: BureauFormatParoles.zip,
      chants: chants,
      erreurs: erreurs,
      source: nomFichier,
    );
  }
  return analyserParoles(_decoderOctets(octets), nomFichier);
}

// ---------------------------------------------------------------------------
// Bible : livres
// ---------------------------------------------------------------------------

/// Codes USFM dans l'ordre canonique protestant, puis deutérocanoniques
/// courants. Sert aux numéros de livre (CSV, Zefania bnumber).
const _livresOrdre = [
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
  'TOB',
  'JDT',
  'WIS',
  'SIR',
  'BAR',
  '1MA',
  '2MA',
];

/// Alias français, anglais et OSIS vers code USFM. Clés sans accents,
/// sans espaces, via _cleSimple.
const _aliasLivres = <String, String>{
  'genese': 'GEN',
  'genesis': 'GEN',
  'gen': 'GEN',
  'gn': 'GEN',
  'exode': 'EXO',
  'exodus': 'EXO',
  'exod': 'EXO',
  'exo': 'EXO',
  'ex': 'EXO',
  'levitique': 'LEV',
  'leviticus': 'LEV',
  'lev': 'LEV',
  'lv': 'LEV',
  'nombres': 'NUM',
  'numbers': 'NUM',
  'num': 'NUM',
  'nb': 'NUM',
  'deuteronome': 'DEU',
  'deuteronomy': 'DEU',
  'deut': 'DEU',
  'deu': 'DEU',
  'dt': 'DEU',
  'josue': 'JOS',
  'joshua': 'JOS',
  'josh': 'JOS',
  'jos': 'JOS',
  'juges': 'JDG',
  'judges': 'JDG',
  'judg': 'JDG',
  'jdg': 'JDG',
  'jg': 'JDG',
  'ruth': 'RUT',
  'rut': 'RUT',
  'rt': 'RUT',
  '1samuel': '1SA',
  '1sam': '1SA',
  '1sa': '1SA',
  '2samuel': '2SA',
  '2sam': '2SA',
  '2sa': '2SA',
  '1rois': '1KI',
  '1kings': '1KI',
  '1kgs': '1KI',
  '1ki': '1KI',
  '2rois': '2KI',
  '2kings': '2KI',
  '2kgs': '2KI',
  '2ki': '2KI',
  '1chroniques': '1CH',
  '1chronicles': '1CH',
  '1chr': '1CH',
  '1ch': '1CH',
  '2chroniques': '2CH',
  '2chronicles': '2CH',
  '2chr': '2CH',
  '2ch': '2CH',
  'esdras': 'EZR',
  'ezra': 'EZR',
  'ezr': 'EZR',
  'nehemie': 'NEH',
  'nehemiah': 'NEH',
  'neh': 'NEH',
  'esther': 'EST',
  'esth': 'EST',
  'est': 'EST',
  'job': 'JOB',
  'jb': 'JOB',
  'psaumes': 'PSA',
  'psaume': 'PSA',
  'psalms': 'PSA',
  'psalm': 'PSA',
  'psa': 'PSA',
  'ps': 'PSA',
  'proverbes': 'PRO',
  'proverbs': 'PRO',
  'prov': 'PRO',
  'pro': 'PRO',
  'pr': 'PRO',
  'ecclesiaste': 'ECC',
  'ecclesiastes': 'ECC',
  'eccl': 'ECC',
  'ecc': 'ECC',
  'cantique': 'SNG',
  'cantiquedescantiques': 'SNG',
  'song': 'SNG',
  'songofsongs': 'SNG',
  'sng': 'SNG',
  'ct': 'SNG',
  'esaie': 'ISA',
  'isaie': 'ISA',
  'isaiah': 'ISA',
  'isa': 'ISA',
  'es': 'ISA',
  'jeremie': 'JER',
  'jeremiah': 'JER',
  'jer': 'JER',
  'jr': 'JER',
  'lamentations': 'LAM',
  'lam': 'LAM',
  'lm': 'LAM',
  'ezechiel': 'EZK',
  'ezekiel': 'EZK',
  'ezek': 'EZK',
  'ezk': 'EZK',
  'daniel': 'DAN',
  'dan': 'DAN',
  'dn': 'DAN',
  'osee': 'HOS',
  'hosea': 'HOS',
  'hos': 'HOS',
  'os': 'HOS',
  'joel': 'JOL',
  'jol': 'JOL',
  'jl': 'JOL',
  'amos': 'AMO',
  'amo': 'AMO',
  'am': 'AMO',
  'abdias': 'OBA',
  'obadiah': 'OBA',
  'obad': 'OBA',
  'oba': 'OBA',
  'jonas': 'JON',
  'jonah': 'JON',
  'jon': 'JON',
  'michee': 'MIC',
  'micah': 'MIC',
  'mic': 'MIC',
  'mi': 'MIC',
  'nahum': 'NAM',
  'nah': 'NAM',
  'nam': 'NAM',
  'habacuc': 'HAB',
  'habakkuk': 'HAB',
  'hab': 'HAB',
  'sophonie': 'ZEP',
  'zephaniah': 'ZEP',
  'zeph': 'ZEP',
  'zep': 'ZEP',
  'aggee': 'HAG',
  'haggai': 'HAG',
  'hag': 'HAG',
  'ag': 'HAG',
  'zacharie': 'ZEC',
  'zechariah': 'ZEC',
  'zech': 'ZEC',
  'zec': 'ZEC',
  'malachie': 'MAL',
  'malachi': 'MAL',
  'mal': 'MAL',
  'matthieu': 'MAT',
  'matthew': 'MAT',
  'matt': 'MAT',
  'mat': 'MAT',
  'mt': 'MAT',
  'marc': 'MRK',
  'mark': 'MRK',
  'mrk': 'MRK',
  'mc': 'MRK',
  'mk': 'MRK',
  'luc': 'LUK',
  'luke': 'LUK',
  'luk': 'LUK',
  'lc': 'LUK',
  'lk': 'LUK',
  'jean': 'JHN',
  'john': 'JHN',
  'jhn': 'JHN',
  'jn': 'JHN',
  'actes': 'ACT',
  'actesdesapotres': 'ACT',
  'acts': 'ACT',
  'act': 'ACT',
  'ac': 'ACT',
  'romains': 'ROM',
  'romans': 'ROM',
  'rom': 'ROM',
  'rm': 'ROM',
  '1corinthiens': '1CO',
  '1corinthians': '1CO',
  '1cor': '1CO',
  '1co': '1CO',
  '2corinthiens': '2CO',
  '2corinthians': '2CO',
  '2cor': '2CO',
  '2co': '2CO',
  'galates': 'GAL',
  'galatians': 'GAL',
  'gal': 'GAL',
  'ga': 'GAL',
  'ephesiens': 'EPH',
  'ephesians': 'EPH',
  'eph': 'EPH',
  'ep': 'EPH',
  'philippiens': 'PHP',
  'philippians': 'PHP',
  'phil': 'PHP',
  'php': 'PHP',
  'colossiens': 'COL',
  'colossians': 'COL',
  'col': 'COL',
  '1thessaloniciens': '1TH',
  '1thessalonians': '1TH',
  '1thess': '1TH',
  '1th': '1TH',
  '2thessaloniciens': '2TH',
  '2thessalonians': '2TH',
  '2thess': '2TH',
  '2th': '2TH',
  '1timothee': '1TI',
  '1timothy': '1TI',
  '1tim': '1TI',
  '1ti': '1TI',
  '2timothee': '2TI',
  '2timothy': '2TI',
  '2tim': '2TI',
  '2ti': '2TI',
  'tite': 'TIT',
  'titus': 'TIT',
  'tit': 'TIT',
  'tt': 'TIT',
  'philemon': 'PHM',
  'phlm': 'PHM',
  'phm': 'PHM',
  'hebreux': 'HEB',
  'hebrews': 'HEB',
  'heb': 'HEB',
  'he': 'HEB',
  'jacques': 'JAS',
  'james': 'JAS',
  'jas': 'JAS',
  'jc': 'JAS',
  '1pierre': '1PE',
  '1peter': '1PE',
  '1pet': '1PE',
  '1pe': '1PE',
  '2pierre': '2PE',
  '2peter': '2PE',
  '2pet': '2PE',
  '2pe': '2PE',
  '1jean': '1JN',
  '1john': '1JN',
  '1jn': '1JN',
  '2jean': '2JN',
  '2john': '2JN',
  '2jn': '2JN',
  '3jean': '3JN',
  '3john': '3JN',
  '3jn': '3JN',
  'jude': 'JUD',
  'jud': 'JUD',
  'apocalypse': 'REV',
  'revelation': 'REV',
  'rev': 'REV',
  'ap': 'REV',
  'tobie': 'TOB',
  'tobit': 'TOB',
  'tob': 'TOB',
  'judith': 'JDT',
  'jdt': 'JDT',
  'sagesse': 'WIS',
  'wisdom': 'WIS',
  'wis': 'WIS',
  'siracide': 'SIR',
  'ecclesiastique': 'SIR',
  'sirach': 'SIR',
  'sir': 'SIR',
  'baruch': 'BAR',
  'bar': 'BAR',
  '1maccabees': '1MA',
  '1macc': '1MA',
  '1ma': '1MA',
  '2maccabees': '2MA',
  '2macc': '2MA',
  '2ma': '2MA',
};

/// Code USFM d'un nom, abréviation, code OSIS ou numéro de livre.
/// Null si inconnu.
String? _codeLivre(String valeur) {
  final texte = valeur.trim();
  if (texte.isEmpty) return null;
  final numero = int.tryParse(texte);
  if (numero != null) {
    return (numero >= 1 && numero <= _livresOrdre.length)
        ? _livresOrdre[numero - 1]
        : null;
  }
  final cle = _cleSimple(texte);
  final alias = _aliasLivres[cle];
  if (alias != null) return alias;
  final majuscules = texte.toUpperCase();
  if (_livresOrdre.contains(majuscules)) return majuscules;
  return null;
}

class _VersionEnCours {
  String code = '';
  bool codeExplicite = false;
  String nom = '';
  String langue = '';
  String licence = '';
  final Map<String, String> versets = {};
  final List<String> erreurs = [];

  void ajouter(
    String codeLivre,
    int chapitre,
    int verset,
    String texte,
    String source,
  ) {
    final propre = _nettoyerEspaces(texte);
    final cle = '$codeLivre.$chapitre.$verset';
    if (propre.isEmpty) {
      erreurs.add('$source : verset $cle vide, ignoré.');
      return;
    }
    if (versets.containsKey(cle)) {
      erreurs.add(
        '$source : verset $cle en double, première occurrence gardée.',
      );
      return;
    }
    versets[cle] = propre;
  }

  void fusionner(_VersionEnCours autre, String source) {
    // Code et nom ne sont pas repris : dans un zip de livres, ils
    // viendraient d'un nom de fichier livre (EXO.usfm), pas de la version.
    if (langue.isEmpty) langue = autre.langue;
    if (licence.isEmpty) licence = autre.licence;
    erreurs.addAll(autre.erreurs);
    autre.versets.forEach((cle, texte) {
      if (versets.containsKey(cle)) {
        erreurs.add(
          '$source : verset $cle en double, première occurrence gardée.',
        );
      } else {
        versets[cle] = texte;
      }
    });
  }

  BureauVersionBibleImportee terminer(String source) {
    final erreursFinales = [...erreurs];
    if (versets.isEmpty) {
      erreursFinales.add('$source : aucun verset lu.');
    }
    return BureauVersionBibleImportee(
      code: code,
      nom: nom,
      langue: langue,
      licence: licence,
      versets: versets,
      erreurs: erreursFinales,
    );
  }
}

void _metaDepuisNomFichier(_VersionEnCours version, String nomFichier) {
  final tige = _tige(nomFichier);
  if (version.code.isEmpty && tige.isNotEmpty) {
    version.code = tige.toUpperCase().replaceAll(RegExp(r'\s+'), '');
  }
  if (version.nom.isEmpty) version.nom = tige;
}

// --- USFM ------------------------------------------------------------------

/// USFM : \id, \c, \v. Notes \f...\f* et renvois \x...\x* retirés,
/// marqueurs en ligne (\w mot|strong=...\w*) réduits au mot.
_VersionEnCours _analyserUsfm(String contenu, String source) {
  final version = _VersionEnCours();
  String? livre;
  int? chapitre;
  String? cleEnCours;
  final tampon = StringBuffer();

  void cloreVerset() {
    if (cleEnCours != null) {
      final parties = cleEnCours!.split('.');
      version.ajouter(
        parties[0],
        int.parse(parties[1]),
        int.parse(parties[2]),
        tampon.toString(),
        source,
      );
    }
    cleEnCours = null;
    tampon.clear();
  }

  String nettoyer(String texte) {
    var resultat = texte
        .replaceAll(RegExp(r'\\f\s.*?\\f\*', dotAll: true), ' ')
        .replaceAll(RegExp(r'\\x\s.*?\\x\*', dotAll: true), ' ')
        .replaceAllMapped(
          RegExp(r'\\w\s+([^|\\]+)(?:\|[^\\]*)?\\w\*'),
          (m) => m.group(1) ?? '',
        )
        .replaceAll(RegExp(r'\\[a-zA-Z0-9]+\*?'), ' ');
    return resultat;
  }

  final lignes = contenu.split('\n');
  for (var i = 0; i < lignes.length; i++) {
    final ligne = lignes[i].trim();
    if (ligne.isEmpty) continue;
    final id = RegExp(r'^\\id\s+([A-Za-z0-9]+)\s*(.*)$').firstMatch(ligne);
    if (id != null) {
      cloreVerset();
      final brut = id.group(1)!.toUpperCase();
      livre = _codeLivre(brut) ?? brut;
      if (_codeLivre(brut) == null) {
        version.erreurs.add(
          '$source ligne ${i + 1} : livre « $brut » inconnu, code gardé tel quel.',
        );
      }
      chapitre = null;
      continue;
    }
    final chapitreMatch = RegExp(r'^\\c\s+(\d+)').firstMatch(ligne);
    if (chapitreMatch != null) {
      cloreVerset();
      chapitre = int.parse(chapitreMatch.group(1)!);
      continue;
    }
    // Plusieurs \v peuvent partager une ligne.
    if (ligne.contains(RegExp(r'\\v\s+\d+'))) {
      final morceaux = ligne.split(RegExp(r'(?=\\v\s+\d+)'));
      for (final morceau in morceaux) {
        final versetMatch = RegExp(
          r'^\\v\s+(\d+)(?:\s*[-–]\s*(\d+))?[a-z]?\s*(.*)$',
          dotAll: true,
        ).firstMatch(morceau.trim());
        if (versetMatch == null) {
          if (cleEnCours != null) tampon.write(' ${nettoyer(morceau)}');
          continue;
        }
        cloreVerset();
        if (livre == null) {
          version.erreurs.add(
            '$source ligne ${i + 1} : verset sans \\id, ignoré.',
          );
          continue;
        }
        if (chapitre == null) {
          version.erreurs.add(
            '$source ligne ${i + 1} : verset sans chapitre (\\c), ignoré.',
          );
          continue;
        }
        if (versetMatch.group(2) != null) {
          version.erreurs.add(
            '$source ligne ${i + 1} : plage de versets ${versetMatch.group(1)}-${versetMatch.group(2)} rangée au verset ${versetMatch.group(1)}.',
          );
        }
        cleEnCours = '$livre.$chapitre.${versetMatch.group(1)}';
        tampon.write(nettoyer(versetMatch.group(3) ?? ''));
      }
      continue;
    }
    if (RegExp(r'^\\(h|toc1|toc2|toc3|mt1|mt2|mt)\b').hasMatch(ligne)) {
      continue; // titres de livre, pas des versets
    }
    if (RegExp(r'^\\(ide|usfm|rem)\b').hasMatch(ligne)) {
      final remarque = ligne.replaceFirst(RegExp(r'^\\rem\s*'), '');
      if (ligne.startsWith(r'\rem') &&
          RegExp(
            r'licen[cs]e|copyright|©',
            caseSensitive: false,
          ).hasMatch(remarque) &&
          version.licence.isEmpty) {
        version.licence = remarque.trim();
      }
      continue;
    }
    if (cleEnCours != null) {
      tampon.write(' ${nettoyer(ligne)}');
    }
  }
  cloreVerset();
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- OSIS ------------------------------------------------------------------

/// OSIS XML : <verse osisID="Gen.1.1"> et jalons sID/eID.
/// Notes <note> retirées.
_VersionEnCours _analyserOsis(String contenu, String source) {
  final version = _VersionEnCours();
  final travail = RegExp(
    r'<osisText\b([^>]*)>',
    caseSensitive: false,
  ).firstMatch(contenu);
  if (travail != null) {
    final idTravail = _attributXml(travail.group(1)!, 'osisIDWork');
    if (idTravail.isNotEmpty) {
      version.code = idTravail.toUpperCase();
      version.codeExplicite = true;
    }
    version.langue = _attributXml(travail.group(1)!, 'lang');
  }
  final entete = _elementXml(contenu, 'header');
  if (entete.isNotEmpty) {
    version.nom = _nettoyerEspaces(_texteXml(_elementXml(entete, 'title')));
    version.licence = _nettoyerEspaces(
      _texteXml(_elementXml(entete, 'rights')),
    );
    if (version.langue.isEmpty) {
      version.langue = _nettoyerEspaces(
        _texteXml(_elementXml(entete, 'language')),
      );
    }
  }

  void ajouterOsis(String osisId, String texteBrut) {
    final premier = osisId.trim().split(RegExp(r'\s+')).first;
    if (premier.contains('-')) {
      version.erreurs.add(
        '$source : plage OSIS « $premier » rangée à son premier verset.',
      );
    }
    final parties = premier.split('-').first.split('.');
    if (parties.length < 3) {
      version.erreurs.add('$source : osisID « $osisId » illisible, ignoré.');
      return;
    }
    final code = _codeLivre(parties[0]);
    final chapitre = int.tryParse(parties[1]);
    final verset = int.tryParse(parties[2]);
    if (code == null || chapitre == null || verset == null) {
      version.erreurs.add('$source : osisID « $osisId » inconnu, ignoré.');
      return;
    }
    final sansNotes = texteBrut.replaceAll(
      RegExp(r'<note\b.*?</note\s*>', caseSensitive: false, dotAll: true),
      ' ',
    );
    version.ajouter(code, chapitre, verset, _texteXml(sansNotes), source);
  }

  // Forme conteneur.
  for (final correspondance in RegExp(
    r'<verse\b([^>]*\bosisID\s*=\s*"[^"]*"[^>]*)>(.*?)</verse\s*>',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(contenu)) {
    ajouterOsis(
      _attributXml(correspondance.group(1)!, 'osisID'),
      correspondance.group(2)!,
    );
  }
  // Forme jalon sID ... eID.
  for (final correspondance in RegExp(
    r'<verse\b[^>]*\bsID\s*=\s*"([^"]+)"[^>]*/>(.*?)<verse\b[^>]*\beID\s*=\s*"[^"]+"[^>]*/>',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(contenu)) {
    ajouterOsis(correspondance.group(1)!, correspondance.group(2)!);
  }
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- Zefania ---------------------------------------------------------------

/// Zefania XML : INFORMATION, BIBLEBOOK/CHAPTER/VERS.
_VersionEnCours _analyserZefania(String contenu, String source) {
  final version = _VersionEnCours();
  final racine = RegExp(
    r'<XMLBIBLE\b([^>]*)>',
    caseSensitive: false,
  ).firstMatch(contenu);
  if (racine != null) {
    version.nom = _attributXml(racine.group(1)!, 'biblename');
  }
  final information = _elementXml(contenu, 'INFORMATION');
  if (information.isNotEmpty) {
    final titre = _nettoyerEspaces(
      _texteXml(_elementXml(information, 'title')),
    );
    if (titre.isNotEmpty) version.nom = titre;
    version.langue = _nettoyerEspaces(
      _texteXml(_elementXml(information, 'language')),
    );
    version.licence = _nettoyerEspaces(
      _texteXml(_elementXml(information, 'rights')),
    );
    final identifiant = _nettoyerEspaces(
      _texteXml(_elementXml(information, 'identifier')),
    );
    if (identifiant.isNotEmpty) {
      version.code = identifiant.toUpperCase();
      version.codeExplicite = true;
    }
  }
  for (final livreMatch in RegExp(
    r'<BIBLEBOOK\b([^>]*)>(.*?)</BIBLEBOOK\s*>',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(contenu)) {
    final attributs = livreMatch.group(1)!;
    final nomCourt = _attributXml(attributs, 'bsname');
    final nomLong = _attributXml(attributs, 'bname');
    final numero = int.tryParse(_attributXml(attributs, 'bnumber'));
    final code =
        _codeLivre(nomCourt) ??
        _codeLivre(nomLong) ??
        (numero == null ? null : _codeLivre('$numero'));
    if (code == null) {
      version.erreurs.add(
        '$source : livre Zefania « ${nomLong.isEmpty ? nomCourt : nomLong} » inconnu, ignoré.',
      );
      continue;
    }
    for (final chapitreMatch in RegExp(
      r'<CHAPTER\b([^>]*)>(.*?)</CHAPTER\s*>',
      caseSensitive: false,
      dotAll: true,
    ).allMatches(livreMatch.group(2)!)) {
      final chapitre = int.tryParse(
        _attributXml(chapitreMatch.group(1)!, 'cnumber'),
      );
      if (chapitre == null) {
        version.erreurs.add(
          '$source : chapitre sans cnumber dans $code, ignoré.',
        );
        continue;
      }
      for (final versetMatch in RegExp(
        r'<VERS\b([^>]*)>(.*?)</VERS\s*>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(chapitreMatch.group(2)!)) {
        final verset = int.tryParse(
          _attributXml(versetMatch.group(1)!, 'vnumber'),
        );
        if (verset == null) {
          version.erreurs.add(
            '$source : verset sans vnumber dans $code.$chapitre, ignoré.',
          );
          continue;
        }
        final sansNotes = versetMatch
            .group(2)!
            .replaceAll(
              RegExp(
                r'<NOTE\b.*?</NOTE\s*>',
                caseSensitive: false,
                dotAll: true,
              ),
              ' ',
            );
        version.ajouter(code, chapitre, verset, _texteXml(sansNotes), source);
      }
    }
  }
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- Texte VPL -------------------------------------------------------------

/// Référence en tête de ligne : « GEN 1:1 », « Genèse 1:1 »,
/// « 1 Samuel 1.1 », « GEN.1.1 ». Retourne (code, chapitre, verset, texte).
(String, int, int, String)? _lireReferenceVpl(String ligne) {
  final compose = RegExp(
    r'^(cantique des cantiques|song of songs|actes des ap[oô]tres)\s+(\d+)\s*[:.]\s*(\d+)\s*[:\t ]?\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(ligne.trim());
  if (compose != null) {
    return (
      _codeLivre(compose.group(1)!)!,
      int.parse(compose.group(2)!),
      int.parse(compose.group(3)!),
      compose.group(4)!,
    );
  }
  final correspondance = RegExp(
    r'^([1-3]?\s*[A-Za-zÀ-ÖØ-öø-ÿ]+(?:\s+[A-Za-zÀ-ÖØ-öø-ÿ]+)?)[\s.]+(\d+)\s*[:.]\s*(\d+)\s*[:\t ]?\s+(.+)$',
  ).firstMatch(ligne.trim());
  if (correspondance == null) return null;
  var nomLivre = correspondance.group(1)!.trim();
  var code = _codeLivre(nomLivre);
  if (code == null && nomLivre.contains(' ')) {
    // « Jean 1:1 » lu avec un mot de trop, ou livre composé.
    final mots = nomLivre.split(RegExp(r'\s+'));
    code = _codeLivre(mots.first);
    if (code != null) return null; // référence ambiguë, pas un VPL net
    nomLivre = mots.join(' ');
  }
  if (code == null) return null;
  return (
    code,
    int.parse(correspondance.group(2)!),
    int.parse(correspondance.group(3)!),
    correspondance.group(4)!,
  );
}

bool _ressembleVpl(String contenu) {
  var total = 0;
  var reconnues = 0;
  for (final ligne in contenu.split('\n')) {
    if (ligne.trim().isEmpty) continue;
    total++;
    if (total > 40) break;
    if (_lireReferenceVpl(ligne) != null) reconnues++;
  }
  return total > 0 && reconnues >= 1 && reconnues * 2 >= total;
}

_VersionEnCours _analyserVpl(String contenu, String source) {
  final version = _VersionEnCours();
  final lignes = contenu.split('\n');
  for (var i = 0; i < lignes.length; i++) {
    final ligne = lignes[i].trim();
    if (ligne.isEmpty) continue;
    final reference = _lireReferenceVpl(ligne);
    if (reference == null) {
      version.erreurs.add(
        '$source ligne ${i + 1} : référence illisible, ligne ignorée.',
      );
      continue;
    }
    version.ajouter(
      reference.$1,
      reference.$2,
      reference.$3,
      reference.$4,
      source,
    );
  }
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- CSV -------------------------------------------------------------------

/// Découpe CSV avec guillemets, guillemets doublés et champs multilignes.
List<List<String>> _lireCsv(String contenu, String delimiteur) {
  final lignes = <List<String>>[];
  var champs = <String>[];
  final tampon = StringBuffer();
  var dansGuillemets = false;
  var i = 0;
  void cloreChamp() {
    champs.add(tampon.toString());
    tampon.clear();
  }

  void cloreLigne() {
    cloreChamp();
    if (champs.any((c) => c.trim().isNotEmpty)) lignes.add(champs);
    champs = <String>[];
  }

  while (i < contenu.length) {
    final caractere = contenu[i];
    if (dansGuillemets) {
      if (caractere == '"') {
        if (i + 1 < contenu.length && contenu[i + 1] == '"') {
          tampon.write('"');
          i += 2;
        } else {
          dansGuillemets = false;
          i++;
        }
      } else {
        tampon.write(caractere);
        i++;
      }
      continue;
    }
    if (caractere == '"' && tampon.isEmpty) {
      dansGuillemets = true;
      i++;
    } else if (contenu.startsWith(delimiteur, i)) {
      cloreChamp();
      i += delimiteur.length;
    } else if (caractere == '\n') {
      cloreLigne();
      i++;
    } else {
      tampon.write(caractere);
      i++;
    }
  }
  if (tampon.isNotEmpty || champs.isNotEmpty) cloreLigne();
  return lignes;
}

String _detecterDelimiteur(String contenu) {
  final premiere = contenu
      .split('\n')
      .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  var meilleur = ';';
  var meilleurCompte = -1;
  for (final candidat in [';', ',', '\t', '|']) {
    final compte = candidat.allMatches(premiere).length;
    if (compte > meilleurCompte) {
      meilleurCompte = compte;
      meilleur = candidat;
    }
  }
  return meilleur;
}

bool _ressembleCsv(String contenu, String nomFichier) {
  final ext = _extension(nomFichier);
  final premiere =
      contenu
          .split('\n')
          .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '')
          .toLowerCase();
  final enteteConnue = RegExp(
    r'\b(livre|book|chapitre|chapter|verset|verse|texte|text|reference|référence)\b',
  ).hasMatch(premiere);
  if (enteteConnue &&
      (premiere.contains(';') ||
          premiere.contains(',') ||
          premiere.contains('\t') ||
          premiere.contains('|'))) {
    return true;
  }
  if (ext == 'csv' || ext == 'tsv') return true;
  // Sans en-tête : au moins deux lignes à 4 champs livre;chap;verset;texte.
  var lignesConformes = 0;
  for (final ligne in contenu.split('\n').take(10)) {
    final champs = ligne.split(RegExp(r'[;,\t|]'));
    if (champs.length >= 4 &&
        _codeLivre(champs[0].trim()) != null &&
        int.tryParse(champs[1].trim()) != null &&
        int.tryParse(champs[2].trim()) != null) {
      lignesConformes++;
    }
  }
  return lignesConformes >= 2;
}

/// CSV : livre, chapitre, verset, texte, avec ou sans en-tête,
/// délimiteur ; , tabulation ou |. Forme référence + texte acceptée.
_VersionEnCours _analyserCsvBible(String contenu, String source) {
  final version = _VersionEnCours();
  final delimiteur = _detecterDelimiteur(contenu);
  final lignes = _lireCsv(contenu, delimiteur);
  if (lignes.isEmpty) {
    version.erreurs.add('$source : CSV vide.');
    _metaDepuisNomFichier(version, source);
    return version;
  }
  int? colonneLivre;
  int? colonneChapitre;
  int? colonneVerset;
  int? colonneTexte;
  int? colonneReference;
  var debut = 0;
  final entetes = lignes.first.map(_cleSimple).toList();
  for (var i = 0; i < entetes.length; i++) {
    switch (entetes[i]) {
      case 'livre':
      case 'book':
      case 'bookname':
      case 'bookid':
        colonneLivre = i;
      case 'chapitre':
      case 'chapter':
      case 'chap':
        colonneChapitre = i;
      case 'verset':
      case 'verse':
      case 'vers':
        colonneVerset = i;
      case 'texte':
      case 'text':
      case 'contenu':
        colonneTexte = i;
      case 'reference':
      case 'ref':
        colonneReference = i;
    }
  }
  if (colonneTexte != null &&
      (colonneReference != null ||
          (colonneLivre != null &&
              colonneChapitre != null &&
              colonneVerset != null))) {
    debut = 1;
  } else {
    colonneLivre = 0;
    colonneChapitre = 1;
    colonneVerset = 2;
    colonneTexte = 3;
    colonneReference = null;
  }
  for (var i = debut; i < lignes.length; i++) {
    final champs = lignes[i];
    String champ(int? colonne) =>
        (colonne == null || colonne >= champs.length)
            ? ''
            : champs[colonne].trim();
    if (colonneReference != null) {
      final reference = _lireReferenceVpl(
        '${champ(colonneReference)} ${champ(colonneTexte)}',
      );
      if (reference == null) {
        version.erreurs.add(
          '$source ligne ${i + 1} : référence CSV illisible, ligne ignorée.',
        );
        continue;
      }
      version.ajouter(
        reference.$1,
        reference.$2,
        reference.$3,
        reference.$4,
        source,
      );
      continue;
    }
    if (champs.length <= colonneTexte) {
      version.erreurs.add(
        '$source ligne ${i + 1} : colonnes manquantes, ligne ignorée.',
      );
      continue;
    }
    final code = _codeLivre(champ(colonneLivre));
    final chapitre = int.tryParse(champ(colonneChapitre));
    final verset = int.tryParse(champ(colonneVerset));
    if (code == null || chapitre == null || verset == null) {
      version.erreurs.add(
        '$source ligne ${i + 1} : livre, chapitre ou verset illisible, ligne ignorée.',
      );
      continue;
    }
    // Texte contenant le délimiteur sans guillemets : champs recollés.
    final texte = champs.sublist(colonneTexte).join(delimiteur).trim();
    version.ajouter(code, chapitre, verset, texte, source);
  }
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- JSON ------------------------------------------------------------------

String _chaineJson(Object? valeur) =>
    valeur == null ? '' : valeur.toString().trim();

int? _entierJson(Object? valeur) {
  if (valeur is int) return valeur;
  if (valeur is num) return valeur.toInt();
  return int.tryParse(_chaineJson(valeur));
}

/// JSON varié :
/// - objet version {code, nom, langue, licence, versets: {...} ou [...]},
/// - liste d'objets verset {livre, chapitre, verset, texte} ou
///   {reference, texte},
/// - objet imbriqué {GEN: {1: {1: texte}}} ou {GEN: [[texte, ...]]},
/// - {books: [{code, chapters: [{chapter, verses: [...]}]}]}.
_VersionEnCours _analyserJsonBible(String contenu, String source) {
  final version = _VersionEnCours();
  Object? racine;
  try {
    racine = jsonDecode(contenu);
  } on FormatException catch (e) {
    version.erreurs.add('$source : JSON illisible (${e.message}).');
    _metaDepuisNomFichier(version, source);
    return version;
  }

  void ajouterObjetVerset(Map<dynamic, dynamic> objet) {
    final texte = _chaineJson(
      objet['texte'] ?? objet['text'] ?? objet['contenu'] ?? objet['content'],
    );
    final referenceBrute = _chaineJson(
      objet['reference'] ?? objet['ref'] ?? objet['id'],
    );
    if (referenceBrute.isNotEmpty && texte.isNotEmpty) {
      final reference = _lireReferenceVpl('$referenceBrute $texte');
      if (reference != null) {
        version.ajouter(
          reference.$1,
          reference.$2,
          reference.$3,
          reference.$4,
          source,
        );
        return;
      }
    }
    final code = _codeLivre(
      _chaineJson(
        objet['livre'] ?? objet['book'] ?? objet['bookId'] ?? objet['book_id'],
      ),
    );
    final chapitre = _entierJson(objet['chapitre'] ?? objet['chapter']);
    final verset = _entierJson(objet['verset'] ?? objet['verse']);
    if (code == null || chapitre == null || verset == null || texte.isEmpty) {
      version.erreurs.add(
        '$source : objet verset JSON incomplet, ignoré : $objet',
      );
      return;
    }
    version.ajouter(code, chapitre, verset, texte, source);
  }

  void lireChapitres(String codeLivre, Object? chapitres) {
    if (chapitres is List) {
      for (var c = 0; c < chapitres.length; c++) {
        final chapitre = chapitres[c];
        if (chapitre is List) {
          for (var v = 0; v < chapitre.length; v++) {
            final element = chapitre[v];
            if (element is Map) {
              ajouterObjetVerset({
                'livre': codeLivre,
                'chapitre': c + 1,
                ...element,
              });
            } else {
              version.ajouter(
                codeLivre,
                c + 1,
                v + 1,
                _chaineJson(element),
                source,
              );
            }
          }
        } else if (chapitre is Map) {
          final numero =
              _entierJson(chapitre['chapitre'] ?? chapitre['chapter']) ?? c + 1;
          final versets = chapitre['versets'] ?? chapitre['verses'];
          if (versets is List) {
            for (var v = 0; v < versets.length; v++) {
              final element = versets[v];
              if (element is Map) {
                ajouterObjetVerset({
                  'livre': codeLivre,
                  'chapitre': numero,
                  ...element,
                });
              } else {
                version.ajouter(
                  codeLivre,
                  numero,
                  v + 1,
                  _chaineJson(element),
                  source,
                );
              }
            }
          } else if (versets is Map) {
            versets.forEach((cle, valeur) {
              final verset = int.tryParse('$cle');
              if (verset != null) {
                version.ajouter(
                  codeLivre,
                  numero,
                  verset,
                  _chaineJson(valeur),
                  source,
                );
              }
            });
          }
        }
      }
    } else if (chapitres is Map) {
      chapitres.forEach((cleChapitre, valeurChapitre) {
        final chapitre = int.tryParse('$cleChapitre');
        if (chapitre == null) return;
        if (valeurChapitre is Map) {
          valeurChapitre.forEach((cleVerset, texte) {
            final verset = int.tryParse('$cleVerset');
            if (verset != null) {
              version.ajouter(
                codeLivre,
                chapitre,
                verset,
                _chaineJson(texte),
                source,
              );
            }
          });
        } else if (valeurChapitre is List) {
          for (var v = 0; v < valeurChapitre.length; v++) {
            version.ajouter(
              codeLivre,
              chapitre,
              v + 1,
              _chaineJson(valeurChapitre[v]),
              source,
            );
          }
        }
      });
    }
  }

  void lireVersets(Object? versets) {
    if (versets is Map) {
      versets.forEach((cle, valeur) {
        final reference = _lireReferenceVpl('$cle ${_chaineJson(valeur)}');
        if (reference != null) {
          version.ajouter(
            reference.$1,
            reference.$2,
            reference.$3,
            reference.$4,
            source,
          );
        } else if (_codeLivre('$cle') != null) {
          lireChapitres(_codeLivre('$cle')!, valeur);
        } else {
          version.erreurs.add(
            '$source : clé JSON « $cle » illisible, ignorée.',
          );
        }
      });
    } else if (versets is List) {
      for (final element in versets) {
        if (element is Map) {
          ajouterObjetVerset(element);
        } else {
          version.erreurs.add('$source : élément JSON non objet, ignoré.');
        }
      }
    }
  }

  void lireLivre(Map<dynamic, dynamic> livre) {
    final code = _codeLivre(
      _chaineJson(
        livre['code'] ??
            livre['livre'] ??
            livre['book'] ??
            livre['name'] ??
            livre['nom'],
      ),
    );
    if (code == null) {
      version.erreurs.add(
        '$source : livre JSON inconnu, ignoré : ${livre['name'] ?? livre['nom'] ?? livre['code']}',
      );
      return;
    }
    lireChapitres(
      code,
      livre['chapitres'] ??
          livre['chapters'] ??
          livre['versets'] ??
          livre['verses'],
    );
  }

  if (racine is List) {
    for (final element in racine) {
      if (element is Map &&
          (element.containsKey('chapters') ||
              element.containsKey('chapitres'))) {
        lireLivre(element);
      } else if (element is Map) {
        ajouterObjetVerset(element);
      } else {
        version.erreurs.add('$source : élément JSON racine non objet, ignoré.');
      }
    }
  } else if (racine is Map) {
    version.code =
        _chaineJson(
          racine['code'] ?? racine['id'] ?? racine['abbreviation'],
        ).toUpperCase();
    version.codeExplicite = version.code.isNotEmpty;
    version.nom = _chaineJson(
      racine['nom'] ?? racine['name'] ?? racine['title'] ?? racine['titre'],
    );
    version.langue = _chaineJson(
      racine['langue'] ?? racine['language'] ?? racine['lang'],
    );
    version.licence = _chaineJson(
      racine['licence'] ??
          racine['license'] ??
          racine['rights'] ??
          racine['copyright'],
    );
    final livres = racine['livres'] ?? racine['books'];
    if (livres is List) {
      for (final livre in livres) {
        if (livre is Map) lireLivre(livre);
      }
    } else if (livres is Map) {
      lireVersets(livres);
    }
    final versets = racine['versets'] ?? racine['verses'] ?? racine['data'];
    if (versets != null) lireVersets(versets);
    if (livres == null && versets == null) {
      // Objet imbriqué direct {GEN: {...}, EXO: {...}} ou {GEN.1.1: texte}.
      lireVersets(racine);
    }
  } else {
    version.erreurs.add(
      '$source : JSON Bible non reconnu (racine ${racine.runtimeType}).',
    );
  }
  _metaDepuisNomFichier(version, source);
  return version;
}

// --- Entrées Bible ---------------------------------------------------------

/// Analyse une Bible depuis un texte. Format détecté sur le contenu,
/// l'extension ne sert que d'indice secondaire.
BureauResultatImportBible analyserBible(String contenu, String nomFichier) {
  final texte = _normaliserTexte(contenu);
  if (texte.trim().isEmpty) {
    return BureauResultatImportBible(
      format: BureauFormatBible.inconnu,
      source: nomFichier,
      erreurs: ['$nomFichier : fichier vide.'],
    );
  }
  final debut = texte.trimLeft();
  final minuscules = texte.toLowerCase();
  BureauFormatBible format;
  _VersionEnCours version;
  if (minuscules.contains('<xmlbible') || minuscules.contains('<biblebook')) {
    format = BureauFormatBible.zefania;
    version = _analyserZefania(texte, nomFichier);
  } else if (minuscules.contains('<osis') ||
      (minuscules.contains('<verse') && minuscules.contains('osisid'))) {
    format = BureauFormatBible.osis;
    version = _analyserOsis(texte, nomFichier);
  } else if (RegExp(r'\\id\s+[A-Za-z0-9]+').hasMatch(texte) ||
      (texte.contains(r'\c ') && texte.contains(r'\v '))) {
    format = BureauFormatBible.usfm;
    version = _analyserUsfm(texte, nomFichier);
  } else if (debut.startsWith('{') || debut.startsWith('[')) {
    format = BureauFormatBible.json;
    version = _analyserJsonBible(texte, nomFichier);
  } else if (_ressembleCsv(texte, nomFichier)) {
    format = BureauFormatBible.csv;
    version = _analyserCsvBible(texte, nomFichier);
  } else if (_ressembleVpl(texte)) {
    format = BureauFormatBible.vpl;
    version = _analyserVpl(texte, nomFichier);
  } else {
    return BureauResultatImportBible(
      format: BureauFormatBible.inconnu,
      source: nomFichier,
      erreurs: [
        '$nomFichier : format Bible non reconnu (ni USFM, OSIS, Zefania, VPL, CSV, JSON).',
      ],
    );
  }
  final terminee = version.terminer(nomFichier);
  return BureauResultatImportBible(
    format: format,
    versions: [terminee],
    erreurs: terminee.erreurs,
    source: nomFichier,
  );
}

const _extensionsBible = {
  'usfm',
  'sfm',
  'xml',
  'osis',
  'txt',
  'text',
  'vpl',
  'csv',
  'tsv',
  'json',
  '',
};

/// Analyse une Bible depuis des octets : zip récursif (fichiers texte
/// fusionnés par version, doublons signalés), sinon décodage UTF-8
/// avec repli latin1.
BureauResultatImportBible analyserBibleOctets(
  List<int> octets,
  String nomFichier,
) {
  if (!_estZip(octets)) {
    return analyserBible(_decoderOctets(octets), nomFichier);
  }
  final erreurs = <String>[];
  // Regroupement : code explicite différent = version séparée,
  // sinon fusion dans la version principale du zip.
  final parCode = <String, _VersionEnCours>{};
  _VersionEnCours? principale;
  _parcourirZip(octets, nomFichier, 0, _extensionsBible, erreurs, (
    chemin,
    contenu,
  ) {
    final texte = _normaliserTexte(_decoderOctets(contenu));
    if (texte.trim().isEmpty) {
      erreurs.add('$chemin : fichier vide dans le zip.');
      return;
    }
    // Réutilise la détection, puis refusionne depuis le résultat public
    // serait perteux : on repasse par les parseurs internes.
    final version = _analyserBibleInterne(texte, chemin, erreurs);
    if (version == null) return;
    if (version.codeExplicite && version.code.isNotEmpty) {
      final existante = parCode[version.code];
      if (existante == null) {
        parCode[version.code] = version;
      } else {
        existante.fusionner(version, chemin);
      }
    } else if (principale == null) {
      principale = version;
      // Le code tiré d'un nom de fichier livre (GEN.usfm) ne nomme pas
      // la version : celui du zip prend le relais.
      principale!.code = '';
      principale!.nom = '';
    } else {
      principale!.fusionner(version, chemin);
    }
  }, compteur: _CompteurZip());

  final versions = <BureauVersionBibleImportee>[];
  if (principale != null) {
    _metaDepuisNomFichier(principale!, nomFichier);
    versions.add(principale!.terminer(nomFichier));
  }
  for (final version in parCode.values) {
    versions.add(version.terminer(nomFichier));
  }
  if (versions.isEmpty && erreurs.isEmpty) {
    erreurs.add('$nomFichier : aucun fichier Bible dans le zip.');
  }
  return BureauResultatImportBible(
    format: BureauFormatBible.zip,
    versions: versions,
    erreurs: [...erreurs, for (final version in versions) ...version.erreurs],
    source: nomFichier,
  );
}

/// Détection + parseur interne, pour la fusion zip. Null si inconnu.
_VersionEnCours? _analyserBibleInterne(
  String texte,
  String source,
  List<String> erreurs,
) {
  final debut = texte.trimLeft();
  final minuscules = texte.toLowerCase();
  if (minuscules.contains('<xmlbible') || minuscules.contains('<biblebook')) {
    return _analyserZefania(texte, source);
  }
  if (minuscules.contains('<osis') ||
      (minuscules.contains('<verse') && minuscules.contains('osisid'))) {
    return _analyserOsis(texte, source);
  }
  if (RegExp(r'\\id\s+[A-Za-z0-9]+').hasMatch(texte) ||
      (texte.contains(r'\c ') && texte.contains(r'\v '))) {
    return _analyserUsfm(texte, source);
  }
  if (debut.startsWith('{') || debut.startsWith('[')) {
    return _analyserJsonBible(texte, source);
  }
  if (_ressembleCsv(texte, source)) return _analyserCsvBible(texte, source);
  if (_ressembleVpl(texte)) return _analyserVpl(texte, source);
  erreurs.add('$source : format Bible non reconnu dans le zip, ignoré.');
  return null;
}
