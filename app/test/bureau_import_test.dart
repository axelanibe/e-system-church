import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:esystem_church/bureau/bureau_import.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> zipDe(Map<String, Object> fichiers) {
  final archive = Archive();
  fichiers.forEach((nom, contenu) {
    final octets = contenu is List<int> ? contenu : utf8.encode('$contenu');
    archive.addFile(ArchiveFile(nom, octets.length, octets));
  });
  return ZipEncoder().encode(archive)!;
}

void main() {
  group('paroles texte et VideoPsalm', () {
    test('texte libre, titre, copyright, deux chants', () {
      final resultat = analyserParoles(
        'Chant fictif un\n'
            '\n'
            'Première ligne inventée\n'
            'Deuxième ligne inventée\n'
            '\n'
            'Refrain inventé ici\n'
            '© 2020 Éditions Fictives\n'
            '\n'
            '\n'
            'Chant fictif deux\n'
            '\n'
            'Autre ligne inventée\n',
        'chants.txt',
      );
      expect(resultat.format, BureauFormatParoles.texte);
      expect(resultat.chants, hasLength(2));
      expect(resultat.chants.first.titre, 'Chant fictif un');
      expect(resultat.chants.first.copyright, contains('Éditions Fictives'));
      expect(resultat.chants.first.paroles, contains('Refrain inventé ici'));
      expect(resultat.chants.first.paroles, isNot(contains('©')));
      expect(resultat.chants.last.titre, 'Chant fictif deux');
    });

    test('VideoPsalm V1 C. R., strophes et chants séparés', () {
      final resultat = analyserParoles(
        'Hymne fictif\n'
            'V1\n'
            'Couplet inventé un\n'
            '\n'
            'C.\n'
            'Refrain inventé\n'
            '\n'
            'V2\n'
            'Couplet inventé deux\n'
            'Copyright 2019 Maison Fictive\n'
            '\n'
            '\n'
            'Second hymne fictif\n'
            'R.\n'
            'Refrain du second\n',
        'videopsalm.txt',
      );
      expect(resultat.format, BureauFormatParoles.videoPsalm);
      expect(resultat.chants, hasLength(2));
      final chant = resultat.chants.first;
      expect(chant.titre, 'Hymne fictif');
      expect(chant.paroles, contains('Couplet 1\nCouplet inventé un'));
      expect(chant.paroles, contains('Refrain\nRefrain inventé'));
      expect(chant.paroles, contains('Couplet 2'));
      expect(chant.copyright, contains('Maison Fictive'));
      expect(
        resultat.chants.last.paroles,
        contains('Refrain\nRefrain du second'),
      );
    });
  });

  group('paroles ChordPro et SongSelect', () {
    test('ChordPro directives, accords retirés, sections', () {
      final resultat = analyserParoles(
        '{title: Chant fictif}\n'
            '{artist: Auteure Fictive}\n'
            '{copyright: © 2021 Éditions Fictives}\n'
            '{ccli: 1234567}\n'
            '{key: G}\n'
            '{start_of_verse}\n'
            '[G]Ligne inventée [Am7]avec accords\n'
            '{end_of_verse}\n'
            '{start_of_chorus}\n'
            '[C]Refrain inventé [D/F#]ici\n'
            '{end_of_chorus}\n',
        'chant.cho',
      );
      expect(resultat.format, BureauFormatParoles.chordPro);
      final chant = resultat.chants.single;
      expect(chant.titre, 'Chant fictif');
      expect(chant.auteur, 'Auteure Fictive');
      expect(chant.ccli, '1234567');
      expect(chant.tonalite, 'G');
      expect(chant.paroles, contains('Couplet 1\nLigne inventée avec accords'));
      expect(chant.paroles, contains('Refrain\nRefrain inventé ici'));
      expect(chant.paroles, isNot(contains('[G]')));
    });

    test('SongSelect sections, CCLI, pied retiré', () {
      final resultat = analyserParoles(
        'Chant fictif SongSelect\n'
            'Auteur Fictif\n'
            '\n'
            '[Verse 1]\n'
            'Ligne inventée du couplet\n'
            '\n'
            '[Chorus]\n'
            'Ligne inventée du refrain\n'
            '\n'
            '© 2022 Éditions Fictives\n'
            'CCLI Song # 7654321\n'
            'For use solely with the SongSelect Terms of Use\n'
            'CCLI License # 999999\n',
        'songselect.txt',
      );
      expect(resultat.format, BureauFormatParoles.songSelect);
      final chant = resultat.chants.single;
      expect(chant.titre, 'Chant fictif SongSelect');
      expect(chant.auteur, 'Auteur Fictif');
      expect(chant.ccli, '7654321');
      expect(chant.copyright, contains('Éditions Fictives'));
      expect(chant.paroles, contains('Couplet 1'));
      expect(chant.paroles, contains('Refrain'));
      expect(chant.paroles, isNot(contains('For use solely')));
      expect(chant.paroles, isNot(contains('CCLI')));
    });
  });

  group('paroles ABC Open Hymnal', () {
    test('T C K W couplets numérotés, w ignoré, deux chants', () {
      final resultat = analyserParoles(
        'X:1\n'
            'T:Hymne fictif ABC\n'
            'C:Paroles : Auteure Fictive\n'
            'C:© 2018 Éditions Fictives\n'
            'M:4/4\n'
            'K:G\n'
            'GABc d2 |\n'
            'w:Sy-lla-bes in-ven-tées\n'
            'W:1. Premier couplet inventé\n'
            'W:suite du couplet inventé\n'
            'W:\n'
            'W:2. Second couplet inventé\n'
            'W:\n'
            'W:Refrain\n'
            'W:Refrain inventé ABC\n'
            '\n'
            'X:2\n'
            'T:Autre hymne fictif\n'
            'K:D\n'
            'W:Paroles inventées du second\n',
        'OpenHymnalFictif.abc',
      );
      expect(resultat.format, BureauFormatParoles.abc);
      expect(resultat.chants, hasLength(2));
      final chant = resultat.chants.first;
      expect(chant.titre, 'Hymne fictif ABC');
      expect(chant.auteur, contains('Auteure Fictive'));
      expect(chant.copyright, contains('Éditions Fictives'));
      expect(chant.tonalite, 'G');
      expect(chant.paroles, contains('Couplet 1\nPremier couplet inventé'));
      expect(chant.paroles, contains('Couplet 2\nSecond couplet inventé'));
      expect(chant.paroles, contains('Refrain\nRefrain inventé ABC'));
      expect(chant.paroles, isNot(contains('Syllabes')));
      expect(resultat.chants.last.titre, 'Autre hymne fictif');
      expect(resultat.chants.last.tonalite, 'D');
    });

    test('ABC sans W, secours w reconstruit', () {
      final resultat = analyserParoles(
        'X:1\n'
            'T:Hymne secours fictif\n'
            'K:C\n'
            'CDE F |\n'
            'w:Pa-ro-les in-ven-tées ici\n',
        'secours.abc',
      );
      expect(resultat.format, BureauFormatParoles.abc);
      expect(resultat.chants.single.paroles, 'Paroles inventées ici');
    });
  });

  group('paroles XML', () {
    test('OpenLyrics propriétés et versets', () {
      final resultat = analyserParoles(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<song xmlns="http://openlyrics.info/namespace/2009/song" lang="fr">'
            '<properties>'
            '<titles><title>Chant fictif OL</title></titles>'
            '<authors><author>Auteure Fictive</author></authors>'
            '<copyright>© 2020 Éditions Fictives</copyright>'
            '<ccliNo>1112223</ccliNo>'
            '<key>A</key>'
            '<songbooks><songbook name="Recueil Fictif"/></songbooks>'
            '</properties>'
            '<lyrics>'
            '<verse name="v1"><lines>Ligne inventée OL<br/>suite inventée</lines></verse>'
            '<verse name="c"><lines>Refrain inventé OL</lines></verse>'
            '</lyrics></song>',
        'chant.xml',
      );
      expect(resultat.format, BureauFormatParoles.openLyrics);
      final chant = resultat.chants.single;
      expect(chant.titre, 'Chant fictif OL');
      expect(chant.auteur, 'Auteure Fictive');
      expect(chant.ccli, '1112223');
      expect(chant.recueil, 'Recueil Fictif');
      expect(chant.langue, 'fr');
      expect(chant.tonalite, 'A');
      expect(
        chant.paroles,
        contains('Couplet 1\nLigne inventée OL\nsuite inventée'),
      );
      expect(chant.paroles, contains('Refrain\nRefrain inventé OL'));
    });

    test('OpenSong sections et lignes accords', () {
      final resultat = analyserParoles(
        '<song><title>Chant fictif OS</title>'
            '<author>Auteur Fictif</author>'
            '<copyright>© 2019 Éditions Fictives</copyright>'
            '<ccli>4445556</ccli><key>E</key>'
            '<lyrics>[V1]\n'
            '. G        C\n'
            ' Ligne inventée OS\n'
            '[C]\n'
            ' Refrain inventé OS\n'
            '</lyrics></song>',
        'chant.opensong',
      );
      expect(resultat.format, BureauFormatParoles.openSong);
      final chant = resultat.chants.single;
      expect(chant.titre, 'Chant fictif OS');
      expect(chant.ccli, '4445556');
      expect(chant.tonalite, 'E');
      expect(chant.paroles, contains('Couplet 1\nLigne inventée OS'));
      expect(chant.paroles, contains('Refrain\nRefrain inventé OS'));
      expect(chant.paroles, isNot(contains('G        C')));
    });
  });

  group('paroles octets, zip, encodage', () {
    test('zip récursif avec zip imbriqué', () {
      final interne = zipDe({
        'interne.txt': 'Chant interne fictif\n\nLigne interne inventée\n',
      });
      final resultat = analyserParolesOctets(
        zipDe({
          'a/chant.cho': '{title: Chant zip fictif}\n[G]Ligne zip inventée\n',
          'b/interne.zip': interne,
          'image.png': [1, 2, 3],
        }),
        'paroles.zip',
      );
      expect(resultat.format, BureauFormatParoles.zip);
      expect(resultat.chants, hasLength(2));
      expect(
        resultat.chants.map((c) => c.titre),
        containsAll(['Chant zip fictif', 'Chant interne fictif']),
      );
      expect(
        resultat.chants
            .firstWhere((c) => c.titre == 'Chant interne fictif')
            .source,
        contains('interne.zip/interne.txt'),
      );
    });

    test('latin1 en repli', () {
      final octets = latin1.encode(
        'Chant accentué fictif\n\nLigne inventée à côté\n',
      );
      final resultat = analyserParolesOctets(octets, 'latin1.txt');
      expect(resultat.chants.single.titre, 'Chant accentué fictif');
      expect(resultat.chants.single.paroles, contains('inventée à côté'));
    });

    test('fichier vide signalé', () {
      final resultat = analyserParoles('  \n', 'vide.txt');
      expect(resultat.format, BureauFormatParoles.inconnu);
      expect(resultat.erreurs.single, contains('fichier vide'));
    });
  });

  group('Bible USFM OSIS Zefania', () {
    test('USFM id c v, notes retirées, doublon signalé', () {
      final resultat = analyserBible(
        r'\id GEN'
            '\n'
            r'\h Genèse fictive'
            '\n'
            r'\c 1'
            '\n'
            r'\p \v 1 Texte inventé du premier verset.'
            '\n'
            r'\v 2 Texte inventé du second \f + \fr 1.2 \ft Note fictive.\f* verset.'
            '\n'
            r'\v 2 Doublon inventé.'
            '\n'
            r'\id EXO'
            '\n'
            r'\c 2'
            '\n'
            r'\v 3 Texte inventé autre livre.'
            '\n',
        'FIC.usfm',
      );
      expect(resultat.format, BureauFormatBible.usfm);
      final version = resultat.version!;
      expect(version.code, 'FIC');
      expect(version.versets['GEN.1.1'], 'Texte inventé du premier verset.');
      expect(version.versets['GEN.1.2'], contains('second'));
      expect(version.versets['GEN.1.2'], isNot(contains('Note fictive')));
      expect(version.versets['EXO.2.3'], isNotNull);
      expect(version.livres, ['GEN', 'EXO']);
      expect(version.totalVersets, 3);
      expect(version.erreurs.join(), contains('GEN.1.2 en double'));
      expect(version.licence, isEmpty);
    });

    test('OSIS conteneur et jalon', () {
      final resultat = analyserBible(
        '<osis><osisText osisIDWork="FIC" xml:lang="fr">'
            '<header><work><title>Version fictive</title>'
            '<rights>Licence fictive</rights></work></header>'
            '<div type="book" osisID="Gen"><chapter osisID="Gen.1">'
            '<verse osisID="Gen.1.1">Texte inventé OSIS un.</verse>'
            '<verse sID="Gen.1.2"/>Texte inventé OSIS deux.'
            '<verse eID="Gen.1.2"/>'
            '</chapter></div></osisText></osis>',
        'fic.osis.xml',
      );
      expect(resultat.format, BureauFormatBible.osis);
      final version = resultat.version!;
      expect(version.code, 'FIC');
      expect(version.nom, 'Version fictive');
      expect(version.langue, 'fr');
      expect(version.licence, 'Licence fictive');
      expect(version.versets['GEN.1.1'], 'Texte inventé OSIS un.');
      expect(version.versets['GEN.1.2'], 'Texte inventé OSIS deux.');
    });

    test('Zefania INFORMATION BIBLEBOOK CHAPTER VERS', () {
      final resultat = analyserBible(
        '<XMLBIBLE biblename="Version fictive Z">'
            '<INFORMATION><title>Version fictive Z</title>'
            '<language>fr</language><rights>Licence fictive Z</rights>'
            '<identifier>FICZ</identifier></INFORMATION>'
            '<BIBLEBOOK bnumber="1" bname="Genesis" bsname="Gen">'
            '<CHAPTER cnumber="1">'
            '<VERS vnumber="1">Texte inventé Zefania.</VERS>'
            '</CHAPTER></BIBLEBOOK></XMLBIBLE>',
        'ficz.xml',
      );
      expect(resultat.format, BureauFormatBible.zefania);
      final version = resultat.version!;
      expect(version.code, 'FICZ');
      expect(version.langue, 'fr');
      expect(version.licence, 'Licence fictive Z');
      expect(version.versets['GEN.1.1'], 'Texte inventé Zefania.');
    });
  });

  group('Bible VPL CSV JSON', () {
    test('VPL références variées', () {
      final resultat = analyserBible(
        'GEN 1:1 Texte inventé VPL un.\n'
            'Genèse 1:2 Texte inventé VPL deux.\n'
            '1 Samuel 2:3 Texte inventé VPL trois.\n'
            'JHN.3.16 Texte inventé VPL quatre.\n',
        'FIC.vpl',
      );
      expect(resultat.format, BureauFormatBible.vpl);
      final version = resultat.version!;
      expect(
        version.versets.keys,
        containsAll(['GEN.1.1', 'GEN.1.2', '1SA.2.3', 'JHN.3.16']),
      );
    });

    test('CSV point-virgule avec en-tête et guillemets', () {
      final resultat = analyserBible(
        'livre;chapitre;verset;texte\n'
            'Genèse;1;1;"Texte inventé ; avec point-virgule"\n'
            'EXO;2;3;Texte inventé CSV deux\n',
        'fic.csv',
      );
      expect(resultat.format, BureauFormatBible.csv);
      expect(
        resultat.version!.versets['GEN.1.1'],
        'Texte inventé ; avec point-virgule',
      );
      expect(resultat.version!.versets['EXO.2.3'], 'Texte inventé CSV deux');
    });

    test('CSV virgule sans en-tête', () {
      final resultat = analyserBible(
        'GEN,1,1,Texte inventé sans en-tête\n'
            'GEN,1,2,Autre texte inventé\n',
        'fic.csv',
      );
      expect(resultat.format, BureauFormatBible.csv);
      expect(resultat.version!.totalVersets, 2);
    });

    test('JSON objet version et versets en map', () {
      final resultat = analyserBible(
        jsonEncode({
          'code': 'FICJ',
          'nom': 'Version fictive JSON',
          'langue': 'fr',
          'licence': 'Licence fictive JSON',
          'versets': {
            'GEN.1.1': 'Texte inventé JSON un.',
            'GEN.1.2': 'Texte inventé JSON deux.',
          },
        }),
        'ficj.json',
      );
      expect(resultat.format, BureauFormatBible.json);
      final version = resultat.version!;
      expect(version.code, 'FICJ');
      expect(version.nom, 'Version fictive JSON');
      expect(version.licence, 'Licence fictive JSON');
      expect(version.totalVersets, 2);
    });

    test('JSON liste objets et imbriqué livres', () {
      final liste = analyserBible(
        jsonEncode([
          {
            'livre': 'Genèse',
            'chapitre': 1,
            'verset': 1,
            'texte': 'Inventé liste.',
          },
          {'reference': 'EXO 2:3', 'texte': 'Inventé référence.'},
        ]),
        'liste.json',
      );
      expect(liste.version!.versets.keys, containsAll(['GEN.1.1', 'EXO.2.3']));

      final imbrique = analyserBible(
        jsonEncode({
          'books': [
            {
              'code': 'GEN',
              'chapters': [
                ['Inventé imbriqué un.', 'Inventé imbriqué deux.'],
              ],
            },
          ],
        }),
        'imbrique.json',
      );
      expect(imbrique.version!.versets['GEN.1.2'], 'Inventé imbriqué deux.');

      final direct = analyserBible(
        jsonEncode({
          'GEN': {
            '1': {'1': 'Inventé direct.'},
          },
        }),
        'direct.json',
      );
      expect(direct.version!.versets['GEN.1.1'], 'Inventé direct.');
    });

    test('format inconnu et JSON cassé signalés', () {
      final inconnu = analyserBible('Bonjour le monde\nRien ici\n', 'x.txt');
      expect(inconnu.format, BureauFormatBible.inconnu);
      expect(inconnu.erreurs.single, contains('non reconnu'));

      final casse = analyserBible('{pas du json', 'x.json');
      expect(casse.format, BureauFormatBible.json);
      expect(casse.erreurs.join(), contains('JSON illisible'));
    });
  });

  group('Bible zip et encodage', () {
    test('zip récursif, livres USFM fusionnés, doublon signalé', () {
      final interne = zipDe({
        'EXO.usfm': '\\id EXO\n\\c 1\n\\v 1 Texte inventé Exode zip.\n',
      });
      final resultat = analyserBibleOctets(
        zipDe({
          'GEN.usfm':
              '\\id GEN\n\\c 1\n\\v 1 Texte inventé Genèse zip.\n'
              '\\v 1 Doublon inventé zip.\n',
          'livres.zip': interne,
          'notes.md': 'à ignorer',
        }),
        'FICZIP.zip',
      );
      expect(resultat.format, BureauFormatBible.zip);
      final version = resultat.version!;
      expect(version.code, 'FICZIP');
      expect(version.versets.keys, containsAll(['GEN.1.1', 'EXO.1.1']));
      expect(version.erreurs.join(), contains('GEN.1.1 en double'));
    });

    test('latin1 en repli', () {
      final octets = latin1.encode('GEN 1:1 Texte inventé accentué.\n');
      final resultat = analyserBibleOctets(octets, 'FIC.vpl');
      expect(resultat.version!.versets['GEN.1.1'], contains('accentué'));
    });
  });
}
