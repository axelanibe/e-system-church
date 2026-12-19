import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:esystem_church/bureau/bureau_reference_bible_champ.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _livresFr = [
  BureauLivreReference('GEN', 'Genèse', 'Genèse'),
  BureauLivreReference('PSA', 'Psaumes', 'Psaumes'),
  BureauLivreReference('MAT', 'Matthieu', 'Évangile selon Matthieu'),
  BureauLivreReference('JHN', 'Jean', 'Évangile selon Jean'),
  BureauLivreReference('JAS', 'Jacques', 'Épître de Jacques'),
  BureauLivreReference('JUD', 'Jude', 'Épître de Jude'),
  BureauLivreReference('1JN', '1 Jean', 'Première épître de Jean'),
  BureauLivreReference('2JN', '2 Jean', 'Seconde épître de Jean'),
];

const _livresEn = [
  BureauLivreReference('GEN', 'Genesis', 'Genesis'),
  BureauLivreReference('PSA', 'Psalms', 'Psalms'),
  BureauLivreReference('MAT', 'Matthew', 'Matthew'),
  BureauLivreReference('JHN', 'John', 'John'),
  BureauLivreReference('JAS', 'James', 'James'),
  BureauLivreReference('JUD', 'Jude', 'Jude'),
  BureauLivreReference('1JN', '1 John', '1 John'),
  BureauLivreReference('2JN', '2 John', '2 John'),
];

void main() {
  test('toute écriture référence reconnue, français anglais', () {
    final variantes = <String, String>{
      '1 Jean 3:1-5': '1 Jean 3:1-5',
      '1 Jean 3 V1-5': '1 Jean 3:1-5',
      '1 Jean 3 v 1-5': '1 Jean 3:1-5',
      '1J3:1-5': '1 Jean 3:1-5',
      '1 J 3 1-5': '1 Jean 3:1-5',
      '1 Jean chapitre 3 versets 1 à 5': '1 Jean 3:1-5',
      '1Jn3v1-5': '1 Jean 3:1-5',
      'Jn3.16': 'Jean 3:16',
      'Jean 3,16': 'Jean 3:16',
      'Psaume 23.1': 'Psaumes 23:1',
      '  1   Jean   3   V   1 - 5  ': '1 Jean 3:1-5',
      'Mathieu 1:1-3': 'Matthieu 1:1-3',
      'Genese 1:1': 'Genèse 1:1',
    };
    for (final entree in variantes.entries) {
      final completion = completionReference(entree.key, _livresFr);
      expect(completion, isNotNull, reason: entree.key);
      expect(completion!.complete, isTrue, reason: entree.key);
      expect(completion.ambigu, isFalse, reason: entree.key);
      expect(completion.suggestion.saisie, entree.value, reason: entree.key);
    }
    expect(completionReference('1 J', _livresFr)?.suggestion.saisie, '1 Jean ');
    expect(completionReference('1 J', _livresEn)?.suggestion.saisie, '1 John ');
    expect(
      completionReference(
        '1 John chapter 3 verses 1 to 5',
        _livresEn,
      )?.suggestion.saisie,
      '1 John 3:1-5',
    );
    expect(completionReference('J', _livresFr)?.ambigu, isTrue);
    expect(completionReference('J 3:16', _livresFr)?.ambigu, isTrue);
    expect(analyserPlageSeule('3 V1-5', '1 Jean')?.versetFin, 5);
    expect(analyserPlageSeule('3,16', 'Jean')?.verset, 16);
  });

  testWidgets('1 J espace complète, référence complète automatique', (
    tester,
  ) async {
    final controleur = TextEditingController();
    final completes = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: BureauChampReferenceBible(
              controller: controleur,
              livres: _livresFr,
              labelText: 'Référence biblique',
              autofocus: true,
              onReferenceComplete: completes.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), '1 J');
    await tester.pump();
    expect(find.text('1 Jean'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1 J ');
    await tester.pump();
    expect(controleur.text, '1 Jean ');
    await tester.enterText(find.byType(TextField), '1 Jean 3 V1-5');
    await tester.pump();
    expect(controleur.text, '1 Jean 3:1-5');
    await tester.pump(const Duration(milliseconds: 400));
    expect(completes, ['1 Jean 3:1-5']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Entrée complète, ambiguïté signalée sans bloquer', (
    tester,
  ) async {
    final controleur = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: BureauChampReferenceBible(
              controller: controleur,
              livres: _livresFr,
              autofocus: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'J');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('reference-bible-ambiguite')),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), '1 J');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(controleur.text, '1 Jean ');
    expect(tester.takeException(), isNull);
  });
}
