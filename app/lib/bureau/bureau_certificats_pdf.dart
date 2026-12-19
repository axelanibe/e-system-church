import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

/// Données d'une page certificat, texte déjà substitué.
/// Variables remplacées côté écran avant génération.
class CertificatPagePdf {
  const CertificatPagePdf({
    required this.template,
    required this.couleur,
    required this.eglise,
    required this.titre,
    required this.intro,
    required this.nom,
    required this.texte,
    required this.lieuDate,
    required this.signataire1,
    required this.fonction1,
    this.signataire2 = '',
    this.fonction2 = '',
    this.deuxiemeSignature = true,
    this.styleSignature = 'cursive',
    this.sceau = true,
    this.numero = '',
    this.qrPayload,
    this.logoBytes,
    this.logoVisible = true,
    this.alignGauche = false,
    this.echelleTitre = 1,
    this.echelleNom = 1,
    this.couleurFond = 0xFFFFFFFF,
    this.couleurCadre,
    this.couleurTexte = 0xFF0D1C2E,
    this.couleurAccent,
    this.logoEchelle = 1,
    this.logoPositionX = 0,
    this.logoPositionY = 0,
    this.logoMarge = 6,
    this.logoFondBlanc = false,
    this.motif = 'aucun',
    this.motifBytes,
    this.motifTaille = 1,
    this.motifOpacite = 0.16,
    this.motifPositionX = 0,
    this.motifPositionY = 0,
    this.motifRepetition = false,
  });

  final String template;

  /// Couleur principale ARGB, bleu seulement côté écran.
  final int couleur;
  final String eglise;
  final String titre;
  final String intro;
  final String nom;
  final String texte;
  final String lieuDate;
  final String signataire1;
  final String fonction1;
  final String signataire2;
  final String fonction2;
  final bool deuxiemeSignature;
  final String styleSignature;
  final bool sceau;
  final String numero;

  /// URL de vérification ou numéro seul, null sans QR.
  final String? qrPayload;
  final Uint8List? logoBytes;
  final bool logoVisible;
  final bool alignGauche;
  final double echelleTitre;
  final double echelleNom;
  final int couleurFond;
  final int? couleurCadre;
  final int couleurTexte;
  final int? couleurAccent;
  final double logoEchelle;
  final double logoPositionX;
  final double logoPositionY;
  final double logoMarge;
  final bool logoFondBlanc;
  final String motif;
  final Uint8List? motifBytes;
  final double motifTaille;
  final double motifOpacite;
  final double motifPositionX;
  final double motifPositionY;
  final bool motifRepetition;
}

/// Taille contain, logo entier, jamais crop ni déformation.
(double, double) certificatTailleContain(
  double boiteLargeur,
  double boiteHauteur,
  double imageLargeur,
  double imageHauteur,
) {
  if (boiteLargeur <= 0 ||
      boiteHauteur <= 0 ||
      imageLargeur <= 0 ||
      imageHauteur <= 0) {
    return (0, 0);
  }
  final echelle = math.min(
    boiteLargeur / imageLargeur,
    boiteHauteur / imageHauteur,
  );
  return (imageLargeur * echelle, imageHauteur * echelle);
}

class _ImagePdf {
  const _ImagePdf(this.jpeg, this.largeur, this.hauteur, this.alpha);
  final Uint8List jpeg;
  final int largeur;
  final int hauteur;
  final Uint8List? alpha;
}

/// Zone sûre bas A4, points depuis le bas de page.
/// Signatures et sceau bas à 96, numéro et Vérifier bas
/// à 62, au-dessus du cadre intérieur le plus haut, 51.
/// Même géométrie aperçu écran galerie, éditeur et PDF.
const certificatBasSignatures = 96.0;
const certificatBasNumero = 62.0;

/// PDF certificats A4 paysage, une page par certificat.
/// Même motif que bureau_pdf, aucune dépendance lourde.
/// QR réel dessiné module par module, logo importé embarqué.
Uint8List pdfCertificatsA4Paysage(List<CertificatPagePdf> pages) {
  final liste =
      pages.isEmpty
          ? const [
            CertificatPagePdf(
              template: 'royal',
              couleur: 0xFF1463D8,
              eglise: '',
              titre: 'Certificat',
              intro: '',
              nom: '',
              texte: '',
              lieuDate: '',
              signataire1: '',
              fonction1: '',
            ),
          ]
          : pages;
  final objets = <List<int>>[];
  void ajouter(String s) => objets.add(latin1.encode(s));
  final images = <({_ImagePdf? logo, _ImagePdf? motif})>[
    for (final page in liste)
      (
        logo:
            page.logoVisible
                ? _imagePdf(page.logoBytes, transparent: !page.logoFondBlanc)
                : null,
        motif: page.motif == 'personnel' ? _imagePdf(page.motifBytes) : null,
      ),
  ];
  final refsPages = <String>[];
  var prochain = 7;
  final numeros =
      <
        ({
          int page,
          int contenu,
          int? logo,
          int? logoAlpha,
          int? motif,
          int? motifAlpha,
        })
      >[];
  for (final image in images) {
    final page = prochain++;
    final contenu = prochain++;
    final logo = image.logo == null ? null : prochain++;
    final logoAlpha = image.logo?.alpha == null ? null : prochain++;
    final motif = image.motif == null ? null : prochain++;
    final motifAlpha = image.motif?.alpha == null ? null : prochain++;
    numeros.add((
      page: page,
      contenu: contenu,
      logo: logo,
      logoAlpha: logoAlpha,
      motif: motif,
      motifAlpha: motifAlpha,
    ));
    refsPages.add('$page 0 R');
  }
  ajouter('<< /Type /Catalog /Pages 2 0 R >>');
  ajouter(
    '<< /Type /Pages /Kids [${refsPages.join(' ')}] /Count ${liste.length} >>',
  );
  ajouter(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
  );
  ajouter(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>',
  );
  ajouter(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Times-Italic /Encoding /WinAnsiEncoding >>',
  );
  ajouter(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Times-Bold /Encoding /WinAnsiEncoding >>',
  );
  void ajouterImage(_ImagePdf image, int? alphaRef) {
    final smask = alphaRef == null ? '' : ' /SMask $alphaRef 0 R';
    final entete = latin1.encode(
      '<< /Type /XObject /Subtype /Image /Width ${image.largeur} '
      '/Height ${image.hauteur} /ColorSpace /DeviceRGB '
      '/BitsPerComponent 8 /Filter /DCTDecode$smask '
      '/Length ${image.jpeg.length} >>\nstream\n',
    );
    objets.add([...entete, ...image.jpeg, ...latin1.encode('\nendstream')]);
    if (image.alpha != null) {
      final enteteAlpha = latin1.encode(
        '<< /Type /XObject /Subtype /Image /Width ${image.largeur} '
        '/Height ${image.hauteur} /ColorSpace /DeviceGray '
        '/BitsPerComponent 8 /Length ${image.alpha!.length} >>\nstream\n',
      );
      objets.add([
        ...enteteAlpha,
        ...image.alpha!,
        ...latin1.encode('\nendstream'),
      ]);
    }
  }

  for (var i = 0; i < liste.length; i++) {
    final page = liste[i];
    final n = numeros[i];
    final image = images[i];
    final xobjets = <String>[
      if (n.logo != null) '/Logo ${n.logo} 0 R',
      if (n.motif != null) '/Motif ${n.motif} 0 R',
    ];
    final ressources = StringBuffer(
      '<< /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R >>',
    );
    if (xobjets.isNotEmpty) {
      ressources.write(' /XObject << ${xobjets.join(' ')} >>');
    }
    ressources.write(
      ' /ExtGState << /MotifAlpha << /Type /ExtGState /ca ${page.motifOpacite.clamp(0, 1).toDouble().toStringAsFixed(3)} /CA ${page.motifOpacite.clamp(0, 1).toDouble().toStringAsFixed(3)} >> >> >>',
    );
    ajouter(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 842 595] /Resources $ressources /Contents ${n.contenu} 0 R >>',
    );
    assert(objets.length == n.page);
    final flux = _contenuPage(page, logo: image.logo, motif: image.motif);
    ajouter(
      '<< /Length ${latin1.encode(flux).length} >>\nstream\n$flux\nendstream',
    );
    if (image.logo != null) ajouterImage(image.logo!, n.logoAlpha);
    if (image.motif != null) ajouterImage(image.motif!, n.motifAlpha);
  }
  final sortie = BytesBuilder();
  sortie.add(latin1.encode('%PDF-1.4\n'));
  final offsets = <int>[];
  for (var i = 0; i < objets.length; i++) {
    offsets.add(sortie.length);
    sortie.add(latin1.encode('${i + 1} 0 obj\n'));
    sortie.add(objets[i]);
    sortie.add(latin1.encode('\nendobj\n'));
  }
  final xref = sortie.length;
  final fin =
      StringBuffer()
        ..writeln('xref')
        ..writeln('0 ${objets.length + 1}')
        ..writeln('0000000000 65535 f ');
  for (final o in offsets) {
    fin.writeln('${o.toString().padLeft(10, '0')} 00000 n ');
  }
  fin
    ..writeln('trailer')
    ..writeln('<< /Size ${objets.length + 1} /Root 1 0 R >>')
    ..writeln('startxref')
    ..writeln('$xref')
    ..write('%%EOF');
  sortie.add(latin1.encode(fin.toString()));
  return sortie.toBytes();
}

/// Image décodée entière, alpha conservé si demandé.
_ImagePdf? _imagePdf(Uint8List? bytes, {bool transparent = true}) {
  if (bytes == null || bytes.isEmpty) return null;
  try {
    final decode = img.decodeImage(bytes);
    if (decode == null) return null;
    var image = decode;
    if (image.width > 640 || image.height > 640) {
      final (w, h) = certificatTailleContain(
        640,
        640,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      image = img.copyResize(image, width: w.round(), height: h.round());
    }
    Uint8List? alpha;
    final rgb = img.Image(width: image.width, height: image.height);
    var alphaUtile = false;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        if (pixel.a < 255) alphaUtile = true;
        if (transparent) {
          rgb.setPixelRgb(x, y, pixel.r, pixel.g, pixel.b);
        } else {
          final a = pixel.a / 255;
          rgb.setPixelRgb(
            x,
            y,
            pixel.r * a + 255 * (1 - a),
            pixel.g * a + 255 * (1 - a),
            pixel.b * a + 255 * (1 - a),
          );
        }
      }
    }
    if (transparent && alphaUtile) {
      alpha = Uint8List(image.width * image.height);
      var i = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          alpha[i++] = image.getPixel(x, y).a.toInt().clamp(0, 255);
        }
      }
    }
    return _ImagePdf(
      img.encodeJpg(rgb, quality: 90),
      image.width,
      image.height,
      alpha,
    );
  } catch (_) {
    return null;
  }
}

String _propre(String s) => s
    .replaceAll('’', "'")
    .replaceAll('‘', "'")
    .replaceAll('«', '"')
    .replaceAll('»', '"')
    .replaceAll('—', '-')
    .replaceAll('–', '-')
    .replaceAll('…', '...')
    .replaceAll('œ', 'oe')
    .replaceAll('Œ', 'OE')
    .replaceAll(RegExp(r'[^\x00-\xFF]'), '');

String _esc(String s) => _propre(
  s,
).replaceAll('\\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');

double _largeur(String s, double taille, {bool gras = false}) {
  var total = 0.0;
  for (final c in _propre(s).split('')) {
    total += switch (c) {
      ' ' => 0.28,
      'i' || 'j' || 'l' || 'I' || '.' || ',' || "'" || '|' => 0.26,
      'm' || 'w' || 'M' || 'W' => 0.86,
      _ when c.toUpperCase() == c && c.toLowerCase() != c => 0.68,
      _ => 0.52,
    };
  }
  return total * taille * (gras ? 1.06 : 1);
}

List<String> _lignes(String texte, double taille, double maxLargeur) {
  final mots = _propre(texte).split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
  final lignes = <String>[];
  var courante = '';
  for (final mot in mots) {
    final essai = courante.isEmpty ? mot : '$courante $mot';
    if (_largeur(essai, taille) > maxLargeur && courante.isNotEmpty) {
      lignes.add(courante);
      courante = mot;
    } else {
      courante = essai;
    }
  }
  if (courante.isNotEmpty) lignes.add(courante);
  return lignes.isEmpty ? const [''] : lignes;
}

double _tailleAjustee(
  String texte,
  double taille,
  double maxLargeur, {
  bool gras = false,
}) {
  var t = taille;
  while (t > 7 && _largeur(texte, t, gras: gras) > maxLargeur) {
    t -= 0.5;
  }
  return t;
}

String _contenuPage(CertificatPagePdf p, {_ImagePdf? logo, _ImagePdf? motif}) {
  const l = 842.0;
  const h = 595.0;
  (double, double, double) rgb(int valeur) => (
    ((valeur >> 16) & 0xFF) / 255,
    ((valeur >> 8) & 0xFF) / 255,
    (valeur & 0xFF) / 255,
  );
  final cadre = rgb(p.couleurCadre ?? p.couleur);
  final accent = rgb(p.couleurAccent ?? p.couleur);
  final fond = rgb(p.couleurFond);
  final texteCouleur = rgb(p.couleurTexte);
  final r = cadre.$1;
  final g = cadre.$2;
  final b = cadre.$3;
  String c(double a) => a.toStringAsFixed(3);
  final s = StringBuffer();
  void remplissage(double rr, double gg, double bb) =>
      s.writeln('${c(rr)} ${c(gg)} ${c(bb)} rg');
  void trait(double rr, double gg, double bb) =>
      s.writeln('${c(rr)} ${c(gg)} ${c(bb)} RG');
  void rect(double x, double y, double w, double hh, {bool plein = false}) =>
      s.writeln('${c(x)} ${c(y)} ${c(w)} ${c(hh)} re ${plein ? 'f' : 'S'}');
  void ligne(double x1, double y1, double x2, double y2) =>
      s.writeln('${c(x1)} ${c(y1)} m ${c(x2)} ${c(y2)} l S');
  void cercle(double cx, double cy, double rayon, {bool plein = false}) {
    const k = 0.5523;
    final d = rayon * k;
    s.writeln(
      '${c(cx + rayon)} ${c(cy)} m '
      '${c(cx + rayon)} ${c(cy + d)} ${c(cx + d)} ${c(cy + rayon)} '
      '${c(cx)} ${c(cy + rayon)} c '
      '${c(cx - d)} ${c(cy + rayon)} ${c(cx - rayon)} ${c(cy + d)} '
      '${c(cx - rayon)} ${c(cy)} c '
      '${c(cx - rayon)} ${c(cy - d)} ${c(cx - d)} ${c(cy - rayon)} '
      '${c(cx)} ${c(cy - rayon)} c '
      '${c(cx + d)} ${c(cy - rayon)} ${c(cx + rayon)} ${c(cy - d)} '
      '${c(cx + rayon)} ${c(cy)} c ${plein ? 'f' : 'S'}',
    );
  }

  void texte(
    String t,
    double y,
    double taille, {
    String police = 'F1',
    bool gras = false,
    double? x,
    bool centre = true,
    (double, double, double)? couleur,
  }) {
    if (t.trim().isEmpty) return;
    final largeur = _largeur(t, taille, gras: gras);
    final px = x ?? (centre && !p.alignGauche ? (l - largeur) / 2 : 110);
    final cc = couleur ?? texteCouleur;
    remplissage(cc.$1, cc.$2, cc.$3);
    s.writeln(
      'BT /$police ${c(taille)} Tf ${c(px)} ${c(y)} Td (${_esc(t)}) Tj ET',
    );
  }

  remplissage(fond.$1, fond.$2, fond.$3);
  rect(0, 0, l, h, plein: true);
  if (motif != null) {
    final taille = 260 * p.motifTaille.clamp(0.3, 3).toDouble();
    final (mw, mh) = certificatTailleContain(
      taille,
      taille,
      motif.largeur.toDouble(),
      motif.hauteur.toDouble(),
    );
    s.writeln('q /MotifAlpha gs');
    if (p.motifRepetition) {
      for (var x = -mw; x < l + mw; x += mw) {
        for (var y = -mh; y < h + mh; y += mh) {
          s.writeln(
            'q ${c(mw)} 0 0 ${c(mh)} ${c(x + p.motifPositionX)} ${c(y + p.motifPositionY)} cm /Motif Do Q',
          );
        }
      }
    } else {
      s.writeln(
        'q ${c(mw)} 0 0 ${c(mh)} ${c((l - mw) / 2 + p.motifPositionX)} ${c((h - mh) / 2 + p.motifPositionY)} cm /Motif Do Q',
      );
    }
    s.writeln('Q');
  } else if (p.motif != 'aucun') {
    s.writeln('q /MotifAlpha gs');
    trait(accent.$1, accent.$2, accent.$3);
    remplissage(accent.$1, accent.$2, accent.$3);
    final pas = 54 / p.motifTaille.clamp(0.3, 3).toDouble();
    if (p.motif == 'points') {
      for (var x = pas / 2; x < l; x += pas) {
        for (var y = pas / 2; y < h; y += pas) {
          cercle(x + p.motifPositionX, y + p.motifPositionY, 3, plein: true);
        }
      }
    } else if (p.motif == 'lignes') {
      s.writeln('1 w');
      for (var x = -h; x < l + h; x += pas) {
        ligne(
          x + p.motifPositionX,
          p.motifPositionY,
          x + h + p.motifPositionX,
          h + p.motifPositionY,
        );
      }
    } else if (p.motif == 'cercles') {
      s.writeln('1.2 w');
      for (var rayon = pas; rayon < 620; rayon += pas) {
        cercle(l / 2 + p.motifPositionX, h / 2 + p.motifPositionY, rayon);
      }
    } else if (p.motif == 'feuilles') {
      for (var x = pas; x < l; x += pas * 1.6) {
        for (var y = pas; y < h; y += pas * 1.6) {
          cercle(x + p.motifPositionX, y + p.motifPositionY, 10, plein: true);
          cercle(
            x + 14 + p.motifPositionX,
            y + 10 + p.motifPositionY,
            7,
            plein: true,
          );
        }
      }
    } else if (p.motif == 'croix') {
      s.writeln('2 w');
      for (var x = pas; x < l; x += pas * 1.8) {
        for (var y = pas; y < h; y += pas * 1.8) {
          ligne(
            x + p.motifPositionX,
            y - 14 + p.motifPositionY,
            x + p.motifPositionX,
            y + 18 + p.motifPositionY,
          );
          ligne(
            x - 10 + p.motifPositionX,
            y + 6 + p.motifPositionY,
            x + 10 + p.motifPositionX,
            y + 6 + p.motifPositionY,
          );
        }
      }
    }
    s.writeln('Q');
  }
  trait(r, g, b);
  remplissage(r, g, b);
  switch (p.template) {
    case 'vague':
      s.writeln('1.2 w');
      rect(26, 26, l - 52, h - 52);
      remplissage(r, g, b);
      s.writeln(
        '0 0 m 0 74 l 180 118 300 26 470 58 c 640 90 720 44 842 84 c '
        '842 0 l h f',
      );
      remplissage(fond.$1, fond.$2, fond.$3);
      s.writeln(
        '0 0 m 0 40 l 200 82 330 8 500 34 c 650 56 740 22 842 48 c '
        '842 0 l h f',
      );
    case 'minimal':
      // Filets hors texte, même géométrie que l'écran.
      s.writeln('0.8 w');
      ligne(110, h - 105, l - 110, h - 105);
      ligne(110, 54, l - 110, 54);
    case 'arche':
      s.writeln('1.6 w');
      s.writeln(
        '86 54 m 86 360 l 86 500 240 548 421 548 c 602 548 756 500 '
        '756 360 c 756 54 l S',
      );
      s.writeln('0.7 w');
      s.writeln(
        '100 66 m 100 358 l 100 488 248 534 421 534 c 594 534 742 488 '
        '742 358 c 742 66 l S',
      );
    case 'geometrique':
      remplissage(r, g, b);
      s.writeln('0 595 m 250 595 l 0 430 l h f');
      s.writeln('842 0 m 592 0 l 842 165 l h f');
      remplissage(fond.$1, fond.$2, fond.$3);
      s.writeln('0 595 m 170 595 l 0 478 l h f');
      s.writeln('842 0 m 672 0 l 842 118 l h f');
      trait(r, g, b);
      s.writeln('1 w');
      rect(34, 34, l - 68, h - 68);
    case 'sceau_central':
      trait(0.78, 0.86, 0.97);
      s.writeln('2 w');
      cercle(l / 2, h / 2 + 16, 168);
      s.writeln('0.8 w');
      cercle(l / 2, h / 2 + 16, 146);
      trait(r, g, b);
      s.writeln('1.2 w');
      rect(28, 28, l - 56, h - 56);
    case 'lignes':
      s.writeln('0.6 w');
      for (var i = 0; i < 4; i++) {
        rect(30 + i * 7, 30 + i * 7, l - 60 - i * 14, h - 60 - i * 14);
      }
    case 'cercles':
      trait(0.72, 0.83, 0.96);
      s.writeln('1.4 w');
      for (final rayon in const [70.0, 112.0, 154.0]) {
        cercle(66, h - 40, rayon);
        cercle(l - 66, 40, rayon);
      }
      trait(r, g, b);
      s.writeln('1 w');
      rect(28, 28, l - 56, h - 56);
    case 'bande':
      remplissage(r, g, b);
      rect(0, 0, 118, h, plein: true);
      remplissage(fond.$1, fond.$2, fond.$3);
      rect(118, 0, 5, h, plein: true);
      trait(r, g, b);
      s.writeln('1 w');
      rect(140, 28, l - 168, h - 56);
    case 'cadre_epais':
      s.writeln('14 w');
      rect(20, 20, l - 40, h - 40);
      s.writeln('0.8 w');
      rect(42, 42, l - 84, h - 84);
    case 'laurier':
      s.writeln('1.2 w');
      rect(30, 30, l - 60, h - 60);
      remplissage(r, g, b);
      for (var i = 0; i < 9; i++) {
        final a = math.pi * (0.72 + i * 0.07);
        cercle(
          l / 2 + math.cos(a) * 300,
          128 + math.sin(a) * 62,
          6,
          plein: true,
        );
        cercle(
          l / 2 - math.cos(a) * 300,
          128 + math.sin(a) * 62,
          6,
          plein: true,
        );
      }
    case 'horizon':
      remplissage(r, g, b);
      rect(0, h - 104, l, 104, plein: true);
      remplissage(fond.$1, fond.$2, fond.$3);
      cercle(l / 2, h - 104, 44, plein: true);
      trait(r, g, b);
      s.writeln('1.4 w');
      cercle(l / 2, h - 104, 44);
      rect(28, 28, l - 56, 20);
    default: // royal
      s.writeln('2.2 w');
      rect(28, 28, l - 56, h - 56);
      s.writeln('0.8 w');
      rect(40, 40, l - 80, h - 80);
      remplissage(r, g, b);
      for (final (cx, cy) in const [
        (28.0, 28.0),
        (28.0, h - 28),
        (l - 28, 28.0),
        (l - 28, h - 28),
      ]) {
        cercle(cx, cy, 9, plein: true);
      }
  }

  final decalage = p.template == 'bande' ? 62.0 : 0.0;
  final centreX = l / 2 + decalage;
  void texteCentre(
    String t,
    double y,
    double taille, {
    String police = 'F1',
    bool gras = false,
    (double, double, double)? couleur,
  }) {
    final largeur = _largeur(t, taille, gras: gras);
    texte(
      t,
      y,
      taille,
      police: police,
      gras: gras,
      couleur: couleur,
      x: p.alignGauche ? 110 + decalage : centreX - largeur / 2,
    );
  }

  // Horizon, logo dans le médaillon du bandeau, église dessous.
  // Autres templates, logo en tête, église dessous.
  var y = p.template == 'horizon' ? 432.0 : h - 92;
  if (logo != null && p.logoVisible) {
    final boiteW =
        (p.template == 'horizon' ? 92.0 : 210.0) *
        p.logoEchelle.clamp(0.4, 1.8).toDouble();
    final boiteH = 56.0 * p.logoEchelle.clamp(0.4, 1.8).toDouble();
    final (lw, lh) = certificatTailleContain(
      boiteW,
      boiteH,
      logo.largeur.toDouble(),
      logo.hauteur.toDouble(),
    );
    final cx = centreX + p.logoPositionX;
    final haut = (p.template == 'horizon' ? h - 68 : h - 52) + p.logoPositionY;
    final x = cx - lw / 2;
    final yLogo = haut - lh;
    if (p.logoFondBlanc) {
      remplissage(1, 1, 1);
      rect(
        x - p.logoMarge,
        yLogo - p.logoMarge,
        lw + p.logoMarge * 2,
        lh + p.logoMarge * 2,
        plein: true,
      );
    }
    s.writeln('q ${c(lw)} 0 0 ${c(lh)} ${c(x)} ${c(yLogo)} cm /Logo Do Q');
    if (p.template != 'horizon') y = yLogo - 24;
  } else if (p.logoVisible) {
    trait(accent.$1, accent.$2, accent.$3);
    s.writeln('1.4 w');
    if (p.template == 'horizon') {
      texteCentre('e', h - 114, 26, police: 'F4', gras: true, couleur: accent);
    } else {
      cercle(
        centreX + p.logoPositionX,
        y + 16 + p.logoPositionY,
        24 * p.logoEchelle.clamp(0.4, 1.8).toDouble(),
      );
      texteCentre(
        'e',
        y + 6 + p.logoPositionY,
        26,
        police: 'F4',
        gras: true,
        couleur: accent,
      );
      y -= 30;
    }
  }
  texteCentre(
    p.eglise.toUpperCase(),
    y,
    _tailleAjustee(p.eglise.toUpperCase(), 13, 600, gras: true),
    gras: true,
    couleur: accent,
  );
  y -= 44 * p.echelleTitre;
  // Titre et nom sur une ligne, réduits si longs, jamais coupés.
  final tailleTitre = _tailleAjustee(
    p.titre,
    34 * p.echelleTitre,
    620,
    gras: true,
  );
  texteCentre(
    p.titre,
    y,
    tailleTitre,
    police: 'F4',
    gras: true,
    couleur: texteCouleur,
  );
  y -= 40 * p.echelleTitre;
  y -= 2;
  texteCentre(p.intro, y, _tailleAjustee(p.intro, 14, 600), police: 'F3');
  y -= 52 * p.echelleNom;
  final tailleNom = _tailleAjustee(p.nom, 38 * p.echelleNom, 640);
  texteCentre(p.nom, y, tailleNom, police: 'F3', gras: true);
  y -= 44 * p.echelleNom;
  trait(accent.$1, accent.$2, accent.$3);
  s.writeln('1 w');
  final demi = math.min(230.0, _largeur(p.nom, 38 * p.echelleNom) / 2 + 34);
  ligne(centreX - demi, y + 16, centreX + demi, y + 16);
  y -= 16;
  // Texte réduit si besoin, dernière ligne au-dessus du lieu,
  // lieu au-dessus du sceau, aucun recouvrement du bloc bas.
  var tailleTexte = 14.5;
  var lignesTexte = _lignes(p.texte, tailleTexte, 600);
  while (tailleTexte > 10 &&
      (lignesTexte.length > 5 ||
          y - (lignesTexte.length - 1) * tailleTexte * 1.45 < 214)) {
    tailleTexte -= 0.5;
    lignesTexte = _lignes(p.texte, tailleTexte, 600);
  }
  for (final ligneTexte in lignesTexte.take(5)) {
    if (y < 210) break;
    texteCentre(ligneTexte, y, tailleTexte);
    y -= tailleTexte * 1.45;
  }
  texteCentre(
    p.lieuDate,
    198,
    _tailleAjustee(p.lieuDate, 12.5, 600),
    police: 'F3',
  );

  // Signatures bas zone sûre, sceau centre, numéro et QR.
  // Fonction ligne de base 102, bas du bloc 96. Sceau centre
  // 138, rayon 42, bas 96, haut 180, lieu ligne de base 198.
  void signature(String nom, String fonction, double cx) {
    if (nom.trim().isEmpty) return;
    if (p.styleSignature != 'sans') {
      final police = p.styleSignature == 'serif' ? 'F4' : 'F3';
      final taille = _tailleAjustee(
        nom,
        19,
        220,
        gras: p.styleSignature == 'serif',
      );
      texte(
        nom,
        144,
        taille,
        police: police,
        gras: p.styleSignature == 'serif',
        x: cx - _largeur(nom, taille) / 2,
        couleur: accent,
      );
    }
    trait(0.35, 0.45, 0.6);
    s.writeln('0.8 w');
    final demiLigne =
        (p.template == 'bande' || p.template == 'arche') ? 64.0 : 92.0;
    ligne(cx - demiLigne, 132, cx + demiLigne, 132);
    final tailleNom = _tailleAjustee(nom, 12, 220, gras: true);
    texte(
      nom,
      117,
      tailleNom,
      gras: true,
      x: cx - _largeur(nom, tailleNom, gras: true) / 2,
    );
    final tailleFonction = _tailleAjustee(fonction, 10.5, 220);
    texte(
      fonction,
      102,
      tailleFonction,
      x: cx - _largeur(fonction, tailleFonction) / 2,
      couleur: (0.35, 0.42, 0.55),
    );
  }

  signature(
    p.signataire1,
    p.fonction1,
    p.deuxiemeSignature ? 596 + decalage : centreX,
  );
  if (p.deuxiemeSignature) {
    signature(p.signataire2, p.fonction2, 246 + decalage);
  }
  if (p.sceau) {
    trait(accent.$1, accent.$2, accent.$3);
    s.writeln('1.8 w');
    cercle(centreX, 138, 42);
    s.writeln('0.8 w');
    cercle(centreX, 138, 34);
    texteCentre('E-SYSTEM', 148, 8.5, gras: true, couleur: accent);
    texteCentre('CHURCH', 136, 8.5, gras: true, couleur: accent);
    texteCentre('CERTIFIE', 124, 7.5, couleur: accent);
  }
  if (p.numero.isNotEmpty) {
    final libelle = 'N° ${p.numero}';
    final taille = _tailleAjustee(libelle, 10.5, 220, gras: true);
    final xNumero = switch (p.template) {
      'bande' => 152.0,
      'arche' => 98.0,
      _ => 58.0,
    };
    remplissage(1, 1, 1);
    rect(
      xNumero - 6,
      certificatBasNumero,
      _largeur(libelle, taille, gras: true) + 12,
      16,
      plein: true,
    );
    texte(
      libelle,
      certificatBasNumero + 8,
      taille,
      gras: true,
      x: xNumero,
      couleur: (0.35, 0.42, 0.55),
    );
  }
  final payload = p.qrPayload;
  if (payload != null && payload.isNotEmpty) {
    try {
      final qr = QrImage(
        QrCode.fromData(
          data: payload,
          errorCorrectLevel: QrErrorCorrectLevel.M,
        ),
      );
      const taille = 58.0;
      final module = taille / qr.moduleCount;
      final x0 = p.template == 'arche' ? l - 96 - taille : l - 58 - taille;
      const y0 = 78.0;
      remplissage(1, 1, 1);
      rect(x0 - 4, y0 - 4, taille + 8, taille + 8, plein: true);
      remplissage(0.05, 0.11, 0.18);
      for (var rang = 0; rang < qr.moduleCount; rang++) {
        var col = 0;
        while (col < qr.moduleCount) {
          if (!qr.isDark(rang, col)) {
            col++;
            continue;
          }
          final debut = col;
          while (col < qr.moduleCount && qr.isDark(rang, col)) {
            col++;
          }
          rect(
            x0 + debut * module,
            y0 + taille - (rang + 1) * module,
            (col - debut) * module,
            module,
            plein: true,
          );
        }
      }
      remplissage(1, 1, 1);
      rect(
        x0 + (taille - _largeur('Vérifier', 8.5)) / 2 - 6,
        certificatBasNumero,
        _largeur('Vérifier', 8.5) + 12,
        14,
        plein: true,
      );
      texte(
        'Vérifier',
        certificatBasNumero + 8,
        8.5,
        x: x0 + (taille - _largeur('Vérifier', 8.5)) / 2,
        couleur: (0.35, 0.42, 0.55),
      );
    } catch (_) {
      // Payload trop long, numéro imprimé reste la preuve.
    }
  }
  return s.toString();
}
