import 'dart:convert';
import 'dart:typed_data';

/// PDF A4 simple, listes bureau, aucune dépendance nouvelle.
/// Texte latin1, accents français gardés, pagination réelle.
Uint8List pdfListeBureau({
  required String titre,
  required String sousTitre,
  required List<String> colonnes,
  required List<List<String>> lignes,
}) {
  const parPage = 38;
  final pages = <List<List<String>>>[];
  for (var i = 0; i < lignes.length || pages.isEmpty; i += parPage) {
    final fin = i + parPage > lignes.length ? lignes.length : i + parPage;
    pages.add(lignes.sublist(i, fin));
    if (fin >= lignes.length) break;
  }
  String esc(String s) =>
      s.replaceAll('\\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');
  String tronque(String s, int n) =>
      s.length <= n ? s : '${s.substring(0, n - 1)}…';
  final objets = <String>[];
  // 1 catalogue, 2 pages, 3 police, puis page+contenu par page.
  final refsPages = [for (var i = 0; i < pages.length; i++) '${4 + i * 2} 0 R'];
  objets.add('<< /Type /Catalog /Pages 2 0 R >>');
  objets.add(
    '<< /Type /Pages /Kids [${refsPages.join(' ')}] /Count ${pages.length} >>',
  );
  objets.add(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>',
  );
  final largeurs = [210.0, 130.0, 110.0, 95.0];
  for (var p = 0; p < pages.length; p++) {
    final contenu =
        StringBuffer()
          ..writeln('BT /F1 16 Tf 40 800 Td (${esc(tronque(titre, 60))}) Tj ET')
          ..writeln(
            'BT /F1 10 Tf 40 782 Td (${esc(tronque(sousTitre, 90))}) Tj ET',
          );
    var y = 752.0;
    var x = 40.0;
    for (var c = 0; c < colonnes.length && c < 4; c++) {
      contenu.writeln(
        'BT /F1 9 Tf ${x.toStringAsFixed(0)} ${y.toStringAsFixed(0)} Td (${esc(colonnes[c].toUpperCase())}) Tj ET',
      );
      x += largeurs[c];
    }
    y -= 8;
    contenu.writeln(
      '0.7 w 40 ${y.toStringAsFixed(0)} m 555 ${y.toStringAsFixed(0)} l S',
    );
    for (final ligne in pages[p]) {
      y -= 17;
      x = 40;
      for (var c = 0; c < ligne.length && c < 4; c++) {
        final max = (largeurs[c] / 5.2).floor();
        contenu.writeln(
          'BT /F1 9.5 Tf ${x.toStringAsFixed(0)} ${y.toStringAsFixed(0)} Td (${esc(tronque(ligne[c], max))}) Tj ET',
        );
        x += largeurs[c];
      }
    }
    contenu.writeln(
      'BT /F1 9 Tf 500 36 Td (Page ${p + 1} / ${pages.length}) Tj ET',
    );
    final flux = contenu.toString();
    objets.add(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
      '/Resources << /Font << /F1 3 0 R >> >> /Contents ${5 + p * 2} 0 R >>',
    );
    objets.add(
      '<< /Length ${latin1.encode(flux).length} >>\nstream\n$flux\nendstream',
    );
  }
  final sortie = BytesBuilder();
  void ecrire(String s) => sortie.add(latin1.encode(s));
  ecrire('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objets.length; i++) {
    offsets.add(sortie.length);
    ecrire('${i + 1} 0 obj\n${objets[i]}\nendobj\n');
  }
  final xref = sortie.length;
  ecrire('xref\n0 ${objets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    ecrire('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  ecrire(
    'trailer\n<< /Size ${objets.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF',
  );
  return sortie.toBytes();
}
