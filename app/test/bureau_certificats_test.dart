import 'dart:convert';
import 'dart:typed_data';

import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_certificats_pdf.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'faux_api_service.dart';

/// Certificats bureau, maquette templates validée.
/// Galerie, éditeur, génération compte promotion manuel,
/// registre, PDF A4 paysage, captures 1440 et 1280.
/// Données fictives tests seulement, heure figée.

class _SourceCertificats
    implements BureauSource, BureauSourceLot2, BureauSourceLot3 {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 19, 6, 5),
    membresActifs: 3,
    lignes: const {
      BureauModule.documents: [
        BureauLigne('Statuts exemple', 'Statuts · archive', 'REF-001', 'doc1'),
      ],
    },
    membresLot2: const [
      BureauMembre(
        id: 'm1',
        nom: 'Marie Exemple',
        matricule: 'MEC-001',
        departement: 'Louange',
        cellule: 'Cellule Nord',
        statut: 'actif',
      ),
      BureauMembre(
        id: 'm2',
        nom: 'Jean Exemple',
        matricule: 'MEC-002',
        departement: 'Louange',
        cellule: 'Cellule Sud',
        statut: 'actif',
      ),
      BureauMembre(
        id: 'm3',
        nom: 'Sara Exemple',
        matricule: 'MEC-003',
        departement: 'Accueil',
        cellule: 'Cellule Nord',
        statut: 'actif',
      ),
    ],
  );

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [];
}

FauxApiService _apiSeed() {
  final api = FauxApiService();
  api.certificatsRegistreTest.addAll([
    {
      'id': 'cert-1',
      'numero': 'CERT-2026-0001',
      'beneficiaire_nom': 'Marie Exemple',
      'usage': 'bapteme',
      'template': 'royal',
      'source': 'compte',
      'promotion': 'Louange',
      'statut': 'remis',
      'date': '2026-12-14',
    },
    {
      'id': 'cert-2',
      'numero': 'CERT-2026-0002',
      'beneficiaire_nom': 'Jean Exemple',
      'usage': 'diplome',
      'template': 'laurier',
      'source': 'promotion',
      'promotion': 'Louange',
      'statut': 'genere',
      'date': '2026-12-15',
    },
  ]);
  return api;
}

Widget _app(FauxApiService api) {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    city: 'Abidjan',
  );
  final etat = AppState.pourTests(
    api: api,
    user: const AppUser(
      id: 'u1',
      fullName: 'Pasteur Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: 'admin_eglise',
    eglises: const [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: _SourceCertificats(),
        heureFixe: DateTime(2026, 12, 19, 6, 9),
        moduleInitial: BureauModule.documents,
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pomper(WidgetTester tester, FauxApiService api) async {
  await tester.pumpWidget(_app(api));
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(BureauCoquille)),
    );
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
}

Future<void> _ouvrirCertificats(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(SegmentedButton<int>).first,
      matching: find.text('Certificats'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('douze templates, cinq usages, défaut chacun, payload QR', () {
    expect(templatesCertificatsBureau, hasLength(12));
    expect(usagesCertificatsBureau, hasLength(5));
    expect(usagesCertificatsBureau.map((u) => u.$3).toSet(), {
      'royal',
      'cercles',
      'arche',
      'laurier',
      'vague',
    });
    expect(
      payloadVerificationCertificat(
        'https://api.exemple.local/',
        'CERT-2026-0001',
      ),
      'https://api.exemple.local/certificats/verification/CERT-2026-0001',
    );
    expect(payloadVerificationCertificat('', 'CERT-1'), 'CERT-1');
  });

  test('PDF multipage A4 paysage, numéro, QR, logo importé', () {
    final logo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );
    CertificatPagePdf page(String nom, String numero) => CertificatPagePdf(
      template: 'royal',
      couleur: 0xFF1463D8,
      eglise: 'Temple Exemple',
      titre: 'Certificat de baptême',
      intro: 'Ce certificat atteste que',
      nom: nom,
      texte: 'a reçu le baptême le 19 décembre 2026 à Abidjan.',
      lieuDate: 'Abidjan, le 19 décembre 2026',
      signataire1: 'Pasteur Exemple',
      fonction1: 'Pasteur principal',
      signataire2: 'Responsable Exemple',
      fonction2: 'Responsable du département',
      numero: numero,
      qrPayload: payloadVerificationCertificat(
        'https://api.exemple.local',
        numero,
      ),
      logoBytes: logo,
    );
    final pdf = pdfCertificatsA4Paysage([
      page('Marie Exemple', 'CERT-2026-0001'),
      page('Jean Exemple', 'CERT-2026-0002'),
      page('Sara Exemple', 'CERT-2026-0003'),
    ]);
    final texte = latin1.decode(pdf, allowInvalid: true);
    expect(texte.startsWith('%PDF-1.4'), isTrue);
    expect('/MediaBox [0 0 842 595]'.allMatches(texte), hasLength(3));
    expect(texte, contains('CERT-2026-0002'));
    expect(texte, contains('/Subtype /Image'));
    expect(pdf.length, greaterThan(6000));
    for (final t in templatesCertificatsBureau) {
      final seul = pdfCertificatsA4Paysage([
        CertificatPagePdf(
          template: t.$1,
          couleur: 0xFF0F4FA8,
          eglise: 'Temple Exemple',
          titre: 'Certificat',
          intro: 'Ce certificat atteste que',
          nom: 'Marie Exemple',
          texte: 'Texte exemple.',
          lieuDate: 'Abidjan, le 19 décembre 2026',
          signataire1: 'Pasteur Exemple',
          fonction1: 'Pasteur principal',
          numero: 'CERT-2026-0009',
          qrPayload: 'CERT-2026-0009',
        ),
      ]);
      expect(latin1.decode(seul, allowInvalid: true), contains('/Count 1'));
    }
  });

  test('logo entier contain, couleurs motif personnel PDF', () {
    expect(certificatTailleContain(210, 72, 400, 100), (210, 52.5));
    expect(certificatTailleContain(210, 72, 100, 400), (18, 72));
    expect(certificatTailleContain(210, 72, 100, 100), (72, 72));
    Uint8List png(int w, int h, {bool transparent = false}) {
      final image = img.Image(width: w, height: h, numChannels: 4);
      img.fill(
        image,
        color: img.ColorRgba8(20, 80, 180, transparent ? 0 : 255),
      );
      if (transparent) {
        img.fillRect(
          image,
          x1: w ~/ 4,
          y1: h ~/ 4,
          x2: w * 3 ~/ 4,
          y2: h * 3 ~/ 4,
          color: img.ColorRgba8(180, 30, 40, 255),
        );
      }
      return img.encodePng(image);
    }

    for (final logo in [
      png(400, 100),
      png(100, 400),
      png(160, 160),
      png(300, 120, transparent: true),
      png(300, 120),
    ]) {
      final pdf = pdfCertificatsA4Paysage([
        CertificatPagePdf(
          template: 'royal',
          couleur: 0xFF7A1F2B,
          couleurFond: 0xFFFFF8EE,
          couleurCadre: 0xFF7A1F2B,
          couleurTexte: 0xFF35151B,
          couleurAccent: 0xFFB7791F,
          eglise: 'Temple Exemple',
          titre: 'Certificat',
          intro: 'Atteste',
          nom: 'Marie Exemple',
          texte: 'Texte.',
          lieuDate: 'Abidjan',
          signataire1: 'Pasteur',
          fonction1: 'Principal',
          logoBytes: logo,
          logoEchelle: 1.4,
          logoMarge: 10,
          motif: 'personnel',
          motifBytes: png(80, 80, transparent: true),
          motifTaille: 0.8,
          motifOpacite: 0.2,
          motifRepetition: true,
        ),
      ]);
      final flux = latin1.decode(pdf, allowInvalid: true);
      expect(flux, contains('/Logo'));
      expect(flux, contains('/Motif'));
      expect(flux, contains('/MotifAlpha'));
      expect(flux, isNot(contains('54.000 0 0 54.000')));
    }
    final transparent = pdfCertificatsA4Paysage([
      CertificatPagePdf(
        template: 'royal',
        couleur: 0xFF1463D8,
        eglise: 'T',
        titre: 'C',
        intro: '',
        nom: 'N',
        texte: '',
        lieuDate: '',
        signataire1: '',
        fonction1: '',
        logoBytes: png(300, 120, transparent: true),
      ),
    ]);
    expect(latin1.decode(transparent, allowInvalid: true), contains('/SMask'));
  });

  test('PDF zone sûre bas, aucun texte sous le cadre', () {
    // Coordonnées A4 relues dans le flux PDF, tous templates.
    // Fonction bas 96, numéro et Vérifier bas 62, cadre
    // intérieur le plus haut 51, aucun texte recouvert.
    final motif = RegExp(
      r'BT /F\d+ ([\d.]+) Tf ([\d.]+) ([\d.]+) Td \(([^)]*)\) Tj ET',
    );
    for (final template in templatesCertificatsBureau) {
      final pdf = pdfCertificatsA4Paysage([
        CertificatPagePdf(
          template: template.$1,
          couleur: 0xFF1463D8,
          eglise: 'Temple Exemple',
          titre: 'Certificat de baptême',
          intro: 'Ce certificat atteste que',
          nom: 'Marie Exemple',
          texte:
              'a reçu le baptême par immersion le 19 décembre 2026 '
              'à Abidjan, au sein de Temple Exemple. Nous rendons '
              'grâce à Dieu pour ce pas de foi.',
          lieuDate: 'Abidjan, le 19 décembre 2026',
          signataire1: 'Pasteur Exemple',
          fonction1: 'Pasteur principal',
          signataire2: 'Responsable',
          fonction2: 'Responsable du département',
          numero: 'CERT-2026-0001',
          qrPayload: 'CERT-2026-0001',
        ),
      ]);
      final flux = latin1.decode(pdf, allowInvalid: true);
      final textes = {
        for (final m in motif.allMatches(flux))
          m.group(4)!: (double.parse(m.group(2)!), double.parse(m.group(3)!)),
      };
      for (final e in textes.entries) {
        expect(
          e.value.$2,
          greaterThanOrEqualTo(certificatBasNumero),
          reason: '${template.$1} ${e.key} y=${e.value.$2}',
        );
      }
      expect(textes['Pasteur principal']!.$2, greaterThanOrEqualTo(100));
      expect(
        textes['Responsable du département']!.$2,
        greaterThanOrEqualTo(100),
      );
      expect(textes['CERTIFIE']!.$2, greaterThanOrEqualTo(120));
      expect(textes['Vérifier']!.$2, certificatBasNumero + 8);
      final numero =
          textes.entries
              .firstWhere((e) => e.key.contains('CERT-2026-0001'))
              .value;
      expect(numero.$2, certificatBasNumero + 8);
      expect(
        numero.$1,
        greaterThanOrEqualTo(
          template.$1 == 'bande'
              ? 152
              : template.$1 == 'arche'
              ? 98
              : 58,
        ),
        reason: template.$1,
      );
      // Chemins décor valides, vague et arche non blancs.
      expect(flux, isNot(contains('0 74 c')));
      expect(flux, isNot(contains('86 360 c')));
      expect(flux, isNot(contains('100 358 c')));
      // Texte principal présent entier, horizon compris.
      expect(flux, contains('baptême par immersion'));
      expect(flux, contains('Abidjan, le 19 décembre 2026'));
    }
  });

  test('faux API modèles, génération numérotée, statuts registre', () async {
    final api = FauxApiService();
    final modele = await api.creerModeleCertificat({
      'nom': 'Royal Baptême',
      'usage': 'bapteme',
      'template': 'royal',
      'defaut_usage': 'bapteme',
      'configuration': {'titre': 'Certificat de baptême'},
    });
    expect(await api.getModelesCertificats(), hasLength(1));
    await api.modifierModeleCertificat('${modele['id']}', {
      'nom': 'Royal Baptême corrigé',
    });
    expect(
      (await api.getModelesCertificats()).single['nom'],
      'Royal Baptême corrigé',
    );
    final emis = await api.genererCertificats({
      'usage': 'bapteme',
      'template': 'royal',
      'beneficiaires': [
        {'nom': 'Marie Exemple', 'source': 'compte', 'member_id': 'm1'},
        {'nom': 'Invité Exemple', 'source': 'manuel'},
      ],
    });
    expect(emis, hasLength(2));
    expect(emis.first['numero'], matches(RegExp(r'^CERT-\d{4}-0001$')));
    expect(emis.last['statut'], 'genere');
    await api.modifierCertificatRegistre(
      '${emis.first['id']}',
      statut: 'remis',
    );
    expect(await api.getCertificatsRegistre(statut: 'remis'), hasLength(1));
    await api.modifierCertificatRegistre(
      '${emis.last['id']}',
      statut: 'revoque',
    );
    expect(
      (await api.getCertificatsRegistre(q: 'Invité')).single['statut'],
      'revoque',
    );
    await api.supprimerModeleCertificat('${modele['id']}');
    expect(await api.getModelesCertificats(), isEmpty);
  });

  testWidgets('porte Documents, onglet Certificats, galerie et éditeur', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    final api = _apiSeed();
    await _pomper(tester, api);
    expect(find.text('Documents et actes'), findsWidgets);
    expect(find.text('Statuts exemple'), findsWidgets);
    await _ouvrirCertificats(tester);
    expect(find.text('Certificats et diplômes'), findsOneWidget);
    expect(find.text('Usage du certificat'), findsOneWidget);
    for (final usage in const [
      'Baptême',
      'Anniversaire',
      'Mariage',
      'Diplôme',
      'Promotion',
    ]) {
      expect(find.text(usage), findsWidgets, reason: usage);
    }
    expect(find.text('12'), findsWidgets);
    expect(find.text('Royal Classique'), findsWidgets);
    expect(find.text('Choisir et modifier'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    expect(find.text('A4 paysage · 297 × 210 mm'), findsOneWidget);
    expect(find.text('Nom de l’église'), findsOneWidget);
    expect(find.text('{{promotion}}'), findsOneWidget);
    expect(find.text('Palettes prêtes'), findsOneWidget);
    expect(find.text('Couleur libre'), findsOneWidget);
    expect(find.text('Motif'), findsWidgets);
    expect(find.byKey(const Key('certificat-logo-zone-sure')), findsWidgets);
    expect(find.text('Importer le logo de l’église'), findsOneWidget);
    expect(find.text('Sceau de l’église'), findsOneWidget);
    expect(find.text('Enregistrer le modèle'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Enregistrer le modèle'));
    await tester.tap(find.text('Enregistrer le modèle'));
    await tester.pumpAndSettle();
    expect(find.text('Nom du modèle'), findsOneWidget);
    await tester.tap(find.text('Enregistrer').last);
    await tester.pumpAndSettle();
    expect(api.modelesCertificatsTest, hasLength(1));
    expect(find.text('Modèle enregistré.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('génération compte, lot promotion, manuel, registre', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    final api = _apiSeed();
    await _pomper(tester, api);
    await _ouvrirCertificats(tester);
    await tester.tap(find.text('Générer').first);
    await tester.pumpAndSettle();
    expect(find.text('Qui reçoit le certificat'), findsOneWidget);
    expect(find.text('Marie Exemple'), findsWidgets);
    await tester.tap(find.text('Marie Exemple').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ajouter à la liste'));
    await tester.pumpAndSettle();
    expect(find.text('1 certificat'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Promotion, lot'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Louange').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tout cocher'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ajouter le lot à la liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter le lot à la liste'));
    await tester.pumpAndSettle();
    // Marie déjà présente, Jean ajouté par le lot Louange.
    expect(find.text('2 certificats'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ajout manuel'));
    await tester.pumpAndSettle();
    final champs = find.byType(TextField);
    await tester.enterText(champs.at(0), 'Invité');
    await tester.enterText(champs.at(1), 'Exemple');
    await tester.tap(find.text('Ajouter à la liste'));
    await tester.pumpAndSettle();
    expect(find.text('3 certificats'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Générer et inscrire au registre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Générer et inscrire au registre'));
    await tester.pumpAndSettle();
    expect(api.certificatsRegistreTest, hasLength(5));
    expect(find.text('Imprimer'), findsOneWidget);
    expect(find.text('Enregistrer le PDF'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Registre').first);
    await tester.pumpAndSettle();
    expect(find.text('CERT-2026-0001'), findsWidgets);
    expect(find.text('Numéro'), findsOneWidget);
    expect(find.text('Vérifier'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('éditeur zone sûre bas, aucun texte recouvert', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await _pomper(tester, _apiSeed());
    await _ouvrirCertificats(tester);
    await tester.ensureVisible(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    final certificat = tester.getRect(
      find
          .ancestor(
            of: find.text('N° CERT-…'),
            matching: find.byType(AspectRatio),
          )
          .first,
    );
    final s = certificat.width / 842;
    Rect rectTexte(String texte) => tester.getRect(find.text(texte).first);
    // Fonctions signatures bas à 96, au-dessus du cadre.
    for (final fonction in const [
      'Responsable du département',
      'Pasteur principal',
    ]) {
      expect(
        rectTexte(fonction).bottom,
        lessThanOrEqualTo(certificat.bottom - 94 * s),
        reason: fonction,
      );
    }
    // Sceau bas à 96, numéro et Vérifier bas à 62.
    expect(
      rectTexte('E-SYSTEM\nCHURCH\nCERTIFIÉ').bottom,
      lessThan(certificat.bottom - 96 * s),
    );
    final numero = rectTexte('N° CERT-…');
    final verifier = rectTexte('Vérifier');
    expect(numero.bottom, lessThanOrEqualTo(certificat.bottom - 60 * s));
    expect(verifier.bottom, lessThanOrEqualTo(certificat.bottom - 60 * s));
    expect(numero.left, greaterThanOrEqualTo(certificat.left + 56 * s));
    // Numéro sous les fonctions, aucun chevauchement.
    expect(
      numero.top,
      greaterThan(rectTexte('Responsable du département').bottom),
    );
    final qr = tester.getRect(find.byType(QrImageView).first);
    expect(qr.right, lessThanOrEqualTo(certificat.right - 56 * s));
    expect(qr.bottom, lessThanOrEqualTo(certificat.bottom - 72 * s));
    expect(tester.takeException(), isNull);
  });

  for (final largeur in const [1440, 1280]) {
    testWidgets('capture bureau_certificats_$largeur', (tester) async {
      await _taille(
        tester,
        Size(largeur.toDouble(), largeur == 1440 ? 900 : 800),
      );
      await _pomper(tester, _apiSeed());
      await _ouvrirCertificats(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile('goldens/bureau_certificats_$largeur.png'),
      );
    });
  }

  testWidgets('capture bureau_certificats_editeur_1440', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await _pomper(tester, _apiSeed());
    await _ouvrirCertificats(tester);
    await tester.ensureVisible(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir et modifier').first);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, 900),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_certificats_editeur_1440.png'),
    );
  });
}
