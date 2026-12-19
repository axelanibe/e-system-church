import 'dart:convert';
import 'dart:io';

import 'package:esystem_church/services/impression_pdf.dart';
import 'package:esystem_church/services/ocr_recu.dart';
import 'package:esystem_church/services/ocr_recu_io.dart'
    show executeurCommandeOcrPourTest, ocrMobileForcePourTest;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    moteurImpressionPourTest = null;
    executeurCommandeOcrPourTest = null;
    ocrMobileForcePourTest = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('google_mlkit_text_recognizer'),
          null,
        );
  });

  group('impression directe PDF', () {
    test('octets transmis au moteur, nom sans extension', () async {
      String? nomVu;
      Uint8List? octetsVus;
      moteurImpressionPourTest = (nom, octets) async {
        nomVu = nom;
        octetsVus = octets;
        return true;
      };
      final pdf = Uint8List.fromList(latin1.encode('%PDF-1.4 Exemple'));
      final ok = await imprimerPdfDirect(nom: 'recu-REC-1.pdf', octets: pdf);
      expect(ok, isTrue);
      expect(nomVu, 'recu-REC-1');
      expect(octetsVus, pdf);
    });

    test('annulation dialogue retourne faux', () async {
      moteurImpressionPourTest = (nom, octets) async => false;
      final ok = await imprimerPdfDirect(
        nom: 'Liste membres',
        octets: Uint8List.fromList(latin1.encode('%PDF-1.4 Exemple')),
      );
      expect(ok, isFalse);
    });

    test('octets non PDF refusés avant moteur', () async {
      var appele = false;
      moteurImpressionPourTest = (nom, octets) async {
        appele = true;
        return true;
      };
      await expectLater(
        imprimerPdfDirect(nom: 'x', octets: Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
      expect(appele, isFalse);
    });
  });

  group('extraction champs reçu', () {
    test('total, date française, référence', () {
      final champs = extraireChampsRecu(
        'Reçu de don\nRéférence : REC-2026-0042\n'
        'Date : 12 décembre 2026\nTotal : 25 000 FCFA',
      );
      expect(champs.montant, 25000);
      expect(champs.dateIso, '2026-12-12');
      expect(champs.reference, 'REC-2026-0042');
    });

    test('montant devise espaces fines, date chiffres', () {
      final champs = extraireChampsRecu(
        'Wave\nTransaction CI261212.0930.A12345\n'
        '07/12/2026\n125\u202f000 F CFA',
      );
      expect(champs.montant, 125000);
      expect(champs.dateIso, '2026-12-07');
      expect(champs.reference, 'CI261212.0930.A12345');
    });

    test('total préféré au plus grand montant devise', () {
      final champs = extraireChampsRecu(
        'Objectif 500 000 FCFA\nTotal à payer : 10.000 FCFA',
      );
      expect(champs.montant, 10000);
    });

    test('rien inventé sans étiquette ni devise', () {
      final champs = extraireChampsRecu('Merci pour votre visite 12345');
      expect(champs.vide, isTrue);
    });

    test('date impossible rejetée', () {
      final champs = extraireChampsRecu('Date 31/02/2026 Total 5000 FCFA');
      expect(champs.dateIso, isNull);
      expect(champs.montant, 5000);
    });
  });

  group('OCR bureau Tesseract', () {
    test('absent, message clair saisie manuelle', () async {
      executeurCommandeOcrPourTest = (exe, args) async {
        throw ProcessException(exe, args, 'introuvable');
      };
      final resultat = await lireTexteImageLocale(
        Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        nomFichier: 'recu.jpg',
      );
      expect(resultat.disponible, isFalse);
      expect(resultat.message, contains('Tesseract absent'));
      expect(resultat.message, contains('Saisie manuelle'));
    });

    test('langue française absente, message clair', () async {
      executeurCommandeOcrPourTest = (exe, args) async {
        return ProcessResult(1, 0, 'List of available languages:\neng\n', '');
      };
      final resultat = await lireTexteImageLocale(
        Uint8List.fromList([0x89, 0x50]),
        nomFichier: 'recu.png',
      );
      expect(resultat.disponible, isFalse);
      expect(resultat.message, contains('Langue française'));
    });

    test('lecture fra, champs extraits, temporaire supprimé', () async {
      String? cheminVu;
      List<String>? argumentsVus;
      executeurCommandeOcrPourTest = (exe, args) async {
        if (args.contains('--list-langs')) {
          return ProcessResult(1, 0, 'eng\nfra\n', '');
        }
        cheminVu = args.first;
        argumentsVus = args;
        expect(File(args.first).existsSync(), isTrue);
        return ProcessResult(
          1,
          0,
          'Référence REC-9\n12/12/2026\nTotal 25 000 FCFA',
          '',
        );
      };
      final resultat = await lireTexteImageLocale(
        Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        nomFichier: 'recu.jpg',
      );
      expect(resultat.disponible, isTrue);
      expect(resultat.champs.montant, 25000);
      expect(resultat.champs.dateIso, '2026-12-12');
      expect(resultat.champs.reference, 'REC-9');
      expect(argumentsVus, containsAllInOrder(['stdout', '-l', 'fra']));
      expect(cheminVu, isNotNull);
      expect(File(cheminVu!).existsSync(), isFalse);
    });
  });

  group('OCR mobile ML Kit', () {
    test('canal latin, texte local, temporaire supprimé', () async {
      ocrMobileForcePourTest = true;
      final appels = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('google_mlkit_text_recognizer'),
            (appel) async {
              appels.add(appel);
              if (appel.method == 'vision#startTextRecognizer') {
                final arguments = appel.arguments as Map;
                expect(arguments['script'], 0);
                final image = arguments['imageData'] as Map;
                expect(File(image['path'] as String).existsSync(), isTrue);
                return {
                  'text': 'Total 40 000 FCFA\n05/12/2026',
                  'blocks': <dynamic>[],
                };
              }
              return null;
            },
          );
      final resultat = await lireTexteImageLocale(
        Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        nomFichier: 'recu.jpg',
      );
      expect(resultat.disponible, isTrue);
      expect(resultat.champs.montant, 40000);
      expect(resultat.champs.dateIso, '2026-12-05');
      expect(
        appels.map((a) => a.method),
        containsAllInOrder([
          'vision#startTextRecognizer',
          'vision#closeTextRecognizer',
        ]),
      );
    });

    test('moteur mobile absent, repli manuel', () async {
      ocrMobileForcePourTest = true;
      final resultat = await lireTexteImageLocale(
        Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        nomFichier: 'recu.jpg',
      );
      expect(resultat.disponible, isFalse);
      expect(resultat.message, contains('Saisie manuelle'));
    });
  });
}
