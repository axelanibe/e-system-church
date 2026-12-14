import 'dart:convert';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/quiz_biblique.dart';
import 'package:esystem_church/screens/quiz_biblique_screen.dart';
import 'package:esystem_church/services/quiz_biblique_service.dart';
import 'package:esystem_church/services/verset_du_jour.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot 7, quiz biblique fidèle. Source exacte dans les assets LSG
/// 1910, réponse verrouillée, score, progression, écran 390 px,
/// boutons de 44 px minimum, retour en mot sans flèche.

QuestionQuiz _question(String livre, String texte, int bonne) {
  final choix = <String>['Exode', 'Lévitique', 'Nombres', 'Deutéronome'];
  choix[bonne] = livre;
  return QuestionQuiz(
    reference: const ReferenceQuiz('GEN', 1, 1),
    livre: livre,
    texteVerset: texte,
    choix: choix,
    indexBonneReponse: bonne,
  );
}

List<QuestionQuiz> _deuxQuestions() => [
  _question('Genèse', 'Au commencement, Dieu créa les cieux et la terre.', 0),
  _question('Psaumes', 'Cantique de David. Test de session.', 2),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('source exacte', () {
    test('banque e-System séparée, structure questionnaire existant', () async {
      final brut = jsonDecode(
        await rootBundle.loadString('assets/quiz/questions.json'),
      ) as Map<String, dynamic>;
      final questions = (brut['questions'] as List)
          .cast<Map<String, dynamic>>();
      expect(questions.length, 80);
      expect(
        questions.map((q) => q['personnage']).toSet().length,
        21,
      );
      for (final question in questions) {
        expect(question['personnage'], isNotEmpty);
        expect(question['question'], isNotEmpty);
        expect((question['choix'] as List).length, 4);
        expect(
          (question['choix'] as List).toSet().length,
          4,
          reason: question['question'] as String,
        );
        expect(question['bonneReponse'], inInclusiveRange(0, 3));
        expect(
          question['reference'],
          matches(RegExp(r'^.+ \d+:\d+$')),
        );
      }
    });

    test('texte exact lu dans les assets LSG 1910', () async {
      final questions = await chargerQuestionsQuiz(date: DateTime(2026, 1, 1));
      expect(questions.length, 10);
      for (final question in questions) {
        final ref = question.reference;
        final brut =
            jsonDecode(
                  await rootBundle.loadString(
                    'assets/bible/lsg1910/${ref.code}.json',
                  ),
                )
                as Map<String, dynamic>;
        final chapitres = brut['chapitres'] as List;
        final versets = chapitres[ref.chapitre - 1] as List;
        expect(
          question.texteVerset,
          (versets[ref.verset - 1] as String).trim(),
          reason: question.referenceTexte,
        );
        expect(question.personnage, isNotEmpty);
        expect(question.question, isNotEmpty);
        expect(question.choix.length, 4);
        expect(question.choix.toSet().length, 4);
      }
    });

    test('verset absent, erreur, aucune question inventée', () async {
      final livres = await chargerQuestionsQuiz(date: DateTime(2026, 1, 1));
      expect(livres, isNotEmpty);
      expect(
        () => construireQuestionsQuiz(
          livres: [
            for (var i = 0; i < 66; i++)
              // Canon de test minimal, noms distincts.
              _livreTest(i),
          ],
          texteVerset: (_) => null,
        ),
        throwsStateError,
      );
    });
  });

  group('verrouillage et score', () {
    test('réponse verrouillée, second choix sans effet', () {
      final session = SessionQuiz(_deuxQuestions());
      expect(session.progression, 0);
      expect(session.suivante(), isFalse, reason: 'sans réponse');
      expect(session.repondre(1), isTrue, reason: 'mauvais choix accepté');
      expect(session.score, 0);
      expect(session.progression, 0.5);
      expect(session.repondre(0), isFalse, reason: 'déjà verrouillée');
      expect(session.choixVerrouille, 1);
      expect(session.score, 0);
      expect(session.suivante(), isTrue);
      expect(session.index, 1);
      expect(session.repondue, isFalse);
      expect(session.repondre(2), isTrue, reason: 'bonne réponse');
      expect(session.score, 1);
      expect(session.suivante(), isTrue);
      expect(session.terminee, isTrue);
      expect(session.progression, 1);
      expect(session.repondre(0), isFalse, reason: 'session terminée');
      session.recommencer();
      expect(session.index, 0);
      expect(session.score, 0);
      expect(session.terminee, isFalse);
    });

    test('choix hors limites refusé', () {
      final session = SessionQuiz(_deuxQuestions());
      expect(session.repondre(4), isFalse);
      expect(session.repondre(-1), isFalse);
      expect(session.repondue, isFalse);
    });
  });

  group('paliers solo', () {
    List<QuestionQuiz> dixQuestions() => [
      for (var i = 0; i < 10; i++)
        _question('Genèse', 'Verset de test numéro $i.', 0),
    ];

    test('cinq paliers de deux, progression niveau par niveau', () {
      final session = SessionQuiz(dixQuestions());
      expect(session.nombrePaliers, 5);
      expect(session.palierActuel, 1);
      expect(session.questionDansPalier, 1);
      expect(session.finDePalier, isFalse);
      expect(session.progressionPalier, 0);
      session.repondre(0);
      expect(session.progressionPalier, 0.5);
      expect(session.palierTermine(1), isFalse);
      session.suivante();
      expect(session.palierActuel, 1);
      expect(session.questionDansPalier, 2);
      expect(session.finDePalier, isTrue);
      session.repondre(0);
      expect(session.palierTermine(1), isTrue);
      expect(session.palierReussi(1), isTrue);
      expect(session.scorePalier(1), 2);
      expect(session.paliersReussis, 1);
      session.suivante();
      expect(session.palierActuel, 2);
      expect(session.questionDansPalier, 1);
      session.repondre(1);
      session.suivante();
      session.repondre(0);
      expect(session.palierTermine(2), isTrue);
      expect(session.palierReussi(2), isFalse, reason: 'une faute au palier');
      expect(session.scorePalier(2), 1);
      expect(session.paliersReussis, 1);
      expect(session.score, 3);
      session.recommencer();
      expect(session.palierActuel, 1);
      expect(session.paliersReussis, 0);
      expect(session.scorePalier(1), 0);
    });

    test('dernier palier plus court si total impair', () {
      final session = SessionQuiz([
        for (var i = 0; i < 5; i++) _question('Genèse', 'Verset $i.', 0),
      ]);
      expect(session.nombrePaliers, 3);
      expect(session.taillePalier(3), 1);
      expect(session.taillePalier(4), 0);
    });
  });

  group('écran 390 px', () {
    Future<void> pomper(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: QuizBibliqueScreen(questions: _deuxQuestions()),
        ),
      );
      await tester.pump();
    }

    testWidgets('question, verrouillage, verset et référence après', (
      tester,
    ) async {
      await pomper(tester);
      expect(find.text('Quiz biblique'), findsWidgets);
      expect(find.text('Jouer'), findsOneWidget);
      expect(find.text('Solo'), findsOneWidget);
      await tester.tap(find.text('Jouer'));
      await tester.pump();
      expect(find.text('Retour'), findsOneWidget);
      expect(find.text('Palier 1 sur 1'), findsOneWidget);
      expect(find.textContaining('question 1 sur 2'), findsOneWidget);
      expect(find.text('Score : 0'), findsOneWidget);
      expect(find.textContaining('Au commencement, Dieu créa'), findsNothing);
      expect(
        find.textContaining('Genèse 1:1'),
        findsNothing,
        reason: 'référence cachée avant la réponse',
      );
      final fleches = tester
          .widgetList<IconeLucide>(find.byType(IconeLucide))
          .where((icone) => icone.nom.contains('arrow'));
      expect(fleches, isEmpty, reason: 'aucune flèche');
      expect(tester.takeException(), isNull);

      for (final libelle in ['Genèse', 'Lévitique', 'Nombres', 'Deutéronome']) {
        final taille = tester.getSize(find.text(libelle));
        expect(taille.height, greaterThan(0));
        final zone = tester.getSize(
          find
              .ancestor(of: find.text(libelle), matching: find.byType(InkWell))
              .first,
        );
        expect(zone.height, greaterThanOrEqualTo(44), reason: libelle);
      }
      final retour = tester.getSize(
        find.ancestor(
          of: find.text('Retour'),
          matching: find.byType(TextButton),
        ),
      );
      expect(retour.height, greaterThanOrEqualTo(44));

      await tester.tap(find.text('Lévitique'));
      await tester.pump();
      expect(find.textContaining('Bonne réponse : Genèse'), findsOneWidget);
      expect(
        find.textContaining('Au commencement, Dieu créa'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Genèse 1:1 · Louis Segond 1910'),
        findsOneWidget,
      );
      expect(find.text('Score : 0'), findsOneWidget);

      await tester.tap(find.text('Genèse'));
      await tester.pump();
      expect(
        find.text('Score : 0'),
        findsOneWidget,
        reason: 'choix verrouillé, le score ne bouge plus',
      );
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Question suivante'));
      await tester.tap(find.text('Question suivante'));
      await tester.pump();
      expect(find.textContaining('question 2 sur 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Psaumes'));
      await tester.tap(find.text('Psaumes'));
      await tester.pump();
      expect(find.text('Score : 1'), findsOneWidget);
      await tester.ensureVisible(find.text('Voir le score'));
      await tester.tap(find.text('Voir le score'));
      await tester.pump();
      expect(find.text('Score final'), findsOneWidget);
      expect(find.text('1 sur 2'), findsWidgets);
      expect(find.text('Paliers réussis : 0 sur 1'), findsOneWidget);
      expect(find.textContaining('duel'), findsNothing);
      expect(find.textContaining('classement'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Recommencer'));
      await tester.pump();
      expect(find.text('Palier 1 sur 1'), findsOneWidget);
      expect(find.textContaining('question 1 sur 2'), findsOneWidget);
      expect(find.text('Score : 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deux paliers, palier suivant, bilan par palier', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: QuizBibliqueScreen(
            questions: [
              _question('Genèse', 'Premier verset de test.', 0),
              _question('Genèse', 'Deuxième verset de test.', 0),
              _question('Genèse', 'Troisième verset de test.', 0),
              _question('Genèse', 'Quatrième verset de test.', 0),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Jouer'), findsOneWidget);
      await tester.tap(find.text('Jouer'));
      await tester.pump();
      expect(find.text('Palier 1 sur 2'), findsOneWidget);
      await tester.tap(find.text('Genèse'));
      await tester.pump();
      await tester.ensureVisible(find.text('Question suivante'));
      await tester.tap(find.text('Question suivante'));
      await tester.pump();
      await tester.ensureVisible(find.text('Genèse'));
      await tester.tap(find.text('Genèse'));
      await tester.pump();
      expect(find.textContaining('Palier 1 réussi'), findsOneWidget);
      await tester.ensureVisible(find.text('Palier suivant'));
      await tester.tap(find.text('Palier suivant'));
      await tester.pump();
      expect(find.text('Palier 2 sur 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Lévitique'));
      await tester.tap(find.text('Lévitique'));
      await tester.pump();
      await tester.ensureVisible(find.text('Question suivante'));
      await tester.tap(find.text('Question suivante'));
      await tester.pump();
      await tester.ensureVisible(find.text('Genèse'));
      await tester.tap(find.text('Genèse'));
      await tester.pump();
      expect(find.textContaining('Palier 2 terminé'), findsOneWidget);
      await tester.ensureVisible(find.text('Voir le score'));
      await tester.tap(find.text('Voir le score'));
      await tester.pump();
      expect(find.text('3 sur 4'), findsOneWidget);
      expect(find.text('Paliers réussis : 1 sur 2'), findsOneWidget);
      expect(find.text('Palier 1'), findsOneWidget);
      expect(find.text('Palier 2'), findsOneWidget);
      expect(find.textContaining('duel'), findsNothing);
      expect(find.textContaining('classement'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

LivreBible _livreTest(int index) {
  final codes = [...codesCanonBible];
  return LivreBible(
    code: codes[index],
    nom: 'Livre $index',
    testament: 'ancien',
    chapitres: 1,
  );
}
