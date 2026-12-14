// Chargement des questions du quiz biblique, lot 7.
//
// Le texte de chaque verset et le nom de chaque livre sont lus
// dans les assets Bible Louis Segond 1910 déjà embarqués, par le
// service Bible hors ligne existant. Rien n'est recopié à la main
// ici. Si un verset de la banque est absent des données, une
// erreur est levée et aucune question inventée ne le remplace.
// Source, assets/bible/SOURCES.md, eBible.org fraLSG, domaine
// public.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/bible.dart';
import '../models/quiz_biblique.dart';
import 'bible_hors_ligne_service.dart';

/// Écarts fixes dans le canon pour les trois autres choix. Le nom
/// affiché vient toujours de livres.json, jamais d'une liste
/// recopiée.
const _ecartsChoix = <int>[7, 19, 31];

/// Construit les questions d'une session depuis le canon et les
/// chapitres chargés. Fonction pure, testable sans asset.
/// [livres] est le canon dans l'ordre, [texteVerset] rend le texte
/// exact d'une référence ou null si le verset est absent.
/// [decalage] fait tourner l'ordre de la banque, par jour.
List<QuestionQuiz> construireQuestionsQuiz({
  required List<LivreBible> livres,
  required String? Function(ReferenceQuiz reference) texteVerset,
  int decalage = 0,
}) {
  if (livres.length < 4) {
    throw StateError('Canon incomplet pour le quiz.');
  }
  final indexParCode = <String, int>{
    for (var i = 0; i < livres.length; i++) livres[i].code: i,
  };
  final questions = <QuestionQuiz>[];
  for (var rang = 0; rang < banqueQuizBiblique.length; rang++) {
    final reference =
        banqueQuizBiblique[(rang + decalage) % banqueQuizBiblique.length];
    final indexLivre = indexParCode[reference.code];
    if (indexLivre == null) {
      throw StateError('Livre absent du canon, ${reference.code}.');
    }
    final texte = texteVerset(reference)?.trim() ?? '';
    if (texte.isEmpty) {
      throw StateError(
        'Verset absent des données, ${reference.code} '
        '${reference.chapitre}:${reference.verset}.',
      );
    }
    final livre = livres[indexLivre];
    final autres = <String>[
      for (final ecart in _ecartsChoix)
        livres[(indexLivre + ecart) % livres.length].nom,
    ];
    final positionBonne = rang % 4;
    final choix = <String>[];
    var prochainAutre = 0;
    for (var i = 0; i < 4; i++) {
      if (i == positionBonne) {
        choix.add(livre.nom);
      } else {
        choix.add(autres[prochainAutre++]);
      }
    }
    questions.add(
      QuestionQuiz(
        reference: reference,
        livre: livre.nom,
        texteVerset: texte,
        choix: choix,
        indexBonneReponse: positionBonne,
      ),
    );
  }
  return questions;
}

const _aliasLivresQuiz = <String, String>{
  '1 Samuel': 'Premier livre de Samuel',
  '1 Rois': 'Premier livre des Rois',
  '2 Rois': 'Second livre des Rois',
  'Matthieu': 'Évangile selon Matthieu',
  'Marc': 'Évangile selon Marc',
  'Luc': 'Évangile selon Luc',
  'Jean': 'Évangile selon Jean',
  'Actes': 'Actes des Apôtres',
};

/// Charge dix questions depuis la banque e-System séparée.
/// Structure reprise du questionnaire existant, personnage,
/// question, quatre choix, bonne réponse et référence. Le verset
/// affiché après la réponse est lu dans Louis Segond 1910
/// embarquée. Aucune question inventée, aucun appel réseau.
Future<List<QuestionQuiz>> chargerQuestionsQuiz({
  BibleHorsLigneService? bible,
  DateTime? date,
}) async {
  final service = bible ?? BibleHorsLigneService();
  final livres = await service.getLivresBible(version: 'lsg1910');
  final parNom = <String, LivreBible>{
    for (final livre in livres) livre.nom: livre,
  };
  final brut = jsonDecode(
    await rootBundle.loadString('assets/quiz/questions.json'),
  ) as Map<String, dynamic>;
  final banque = (brut['questions'] as List).cast<Map<String, dynamic>>();
  if (banque.length < 10) {
    throw StateError('Banque quiz incomplète.');
  }
  final maintenant = date ?? DateTime.now();
  final jourAnnee = maintenant
      .difference(DateTime(maintenant.year, 1, 1))
      .inDays;
  final questions = <QuestionQuiz>[];
  for (var rang = 0; rang < 10; rang++) {
    final item = banque[(jourAnnee + rang * 8) % banque.length];
    final referenceTexte = item['reference'] as String;
    final match = RegExp(r'^(.+?) (\d+):(\d+)$').firstMatch(referenceTexte);
    if (match == null) {
      throw StateError('Référence quiz illisible, $referenceTexte.');
    }
    final nomLivre = _aliasLivresQuiz[match.group(1)] ?? match.group(1)!;
    final livre = parNom[nomLivre];
    if (livre == null) {
      throw StateError('Livre quiz absent du canon, $nomLivre.');
    }
    final chapitre = int.parse(match.group(2)!);
    final verset = int.parse(match.group(3)!);
    final chapitreBible = await service.getChapitreBible(
      code: livre.code,
      chapitre: chapitre,
      version: 'lsg1910',
    );
    final texte = chapitreBible.versets
        .where((v) => v.numero == verset)
        .map((v) => v.texte.trim())
        .firstOrNull;
    if (texte == null || texte.isEmpty) {
      throw StateError('Verset absent des données, $referenceTexte.');
    }
    questions.add(
      QuestionQuiz(
        reference: ReferenceQuiz(livre.code, chapitre, verset),
        livre: livre.nom,
        texteVerset: texte,
        personnage: item['personnage'] as String,
        question: item['question'] as String,
        referenceAffichee: referenceTexte,
        choix: (item['choix'] as List).cast<String>(),
        indexBonneReponse: item['bonneReponse'] as int,
      ),
    );
  }
  return questions;
}
