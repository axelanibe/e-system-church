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
import 'dart:math';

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

/// Questions déjà tirées, sans répétition d'une partie à l'autre
/// tant que la banque entière de 80 n'a pas été passée, maquette.
final _dejaVuesQuiz = <String>{};

/// Charge cinq questions depuis la banque de 80, 21 personnages.
/// Structure reprise du questionnaire existant, personnage,
/// question, quatre choix, bonne réponse, référence et
/// explication. Le verset affiché après la réponse est lu dans
/// Louis Segond 1910 embarquée. Aucune question inventée, aucun
/// appel réseau. Rejouer tire cinq nouvelles questions.
Future<List<QuestionQuiz>> chargerQuestionsQuiz({
  BibleHorsLigneService? bible,
  DateTime? date,
}) async {
  final service = bible ?? BibleHorsLigneService();
  final livres = await service.getLivresBible(version: 'lsg1910');
  final parNom = <String, LivreBible>{
    for (final livre in livres) livre.nom: livre,
  };
  final brut =
      jsonDecode(await rootBundle.loadString('assets/quiz/questions.json'))
          as Map<String, dynamic>;
  final banque = (brut['questions'] as List).cast<Map<String, dynamic>>();
  if (banque.length < 80) {
    throw StateError('Banque quiz incomplète.');
  }
  final alea =
      date == null
          ? Random()
          : Random(date.year * 372 + date.month * 31 + date.day);
  var pool =
      banque.where((item) => !_dejaVuesQuiz.contains(item['question'])).toList()
        ..shuffle(alea);
  if (pool.length < 5) {
    final reste =
        banque
            .where((item) => _dejaVuesQuiz.contains(item['question']))
            .toList()
          ..shuffle(alea);
    pool = [...pool, ...reste.take(5 - pool.length)];
    _dejaVuesQuiz.clear();
  }
  final tirees = pool.take(5).toList();
  _dejaVuesQuiz.addAll(tirees.map((item) => item['question'] as String));
  final questions = <QuestionQuiz>[];
  for (final item in tirees) {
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
    final texte =
        chapitreBible.versets
            .where((v) => v.numero == verset)
            .map((v) => v.texte.trim())
            .firstOrNull;
    if (texte == null || texte.isEmpty) {
      throw StateError('Verset absent des données, $referenceTexte.');
    }
    final explication = _explicationsQuiz[item['question']] ?? '';
    if (explication.isEmpty) {
      throw StateError('Explication quiz absente, ${item['question']}');
    }
    questions.add(
      QuestionQuiz(
        reference: ReferenceQuiz(livre.code, chapitre, verset),
        livre: livre.nom,
        texteVerset: texte,
        personnage: item['personnage'] as String,
        question: item['question'] as String,
        referenceAffichee: referenceTexte,
        explication: explication,
        choix: (item['choix'] as List).cast<String>(),
        indexBonneReponse: item['bonneReponse'] as int,
      ),
    );
  }
  return questions;
}

/// Explications de la banque maquette, par question, 80 entrées.
/// Affichées après la réponse verrouillée, sous la référence.
const _explicationsQuiz = <String, String>{
  'Dans quel jardin Dieu plaça-t-il Adam ?':
      'L\'Éternel Dieu planta un jardin en Éden, et il y mit l\'homme qu\'il avait formé.',
  'Comment Dieu forma-t-il la femme ?':
      'Dieu fit une femme de la côte qu\'il avait prise de l\'homme.',
  'Quel animal parla à Ève pour la tenter ?':
      'Le serpent était le plus rusé de tous les animaux des champs.',
  'De quel arbre Adam et Ève ne devaient-ils pas manger ?':
      'Dieu avait ordonné de ne pas manger de l\'arbre de la connaissance du bien et du mal.',
  'Que Dieu ordonna-t-il à Noé de construire ?':
      'Dieu dit à Noé : fais-toi une arche de bois de gopher.',
  'Combien de fils Noé avait-il ?':
      'Noé engendra trois fils : Sem, Cham et Japhet.',
  'Quel oiseau Noé lâcha-t-il en premier après le déluge ?':
      'Noé lâcha un corbeau, qui sortit et revint jusqu\'à ce que les eaux aient séché.',
  'Quel signe Dieu plaça-t-il dans la nue comme signe de son alliance ?':
      'Dieu dit : j\'ai placé mon arc dans la nue, il servira de signe d\'alliance.',
  'Quel était le nom d\'Abraham avant que Dieu le change ?':
      'Dieu dit : on ne t\'appellera plus Abram, ton nom sera Abraham.',
  'De quelle ville Abraham partit-il avec sa famille ?':
      'Térach prit Abram et sa famille, et ils sortirent d\'Ur en Chaldée.',
  'Qui était la femme d\'Abraham ?':
      'Le nom de la femme d\'Abram était Saraï, devenue Sara.',
  'Sur quelle montagne Abraham offrit-il Isaac ?':
      'Dieu dit : va au pays de Morija, et là offre ton fils en holocauste.',
  'Qui étaient les parents d\'Isaac ?':
      'Abraham donna le nom d\'Isaac au fils qui lui était né de Sara.',
  'Quel âge avait Abraham quand Isaac naquit ?':
      'Abraham était âgé de cent ans à la naissance d\'Isaac, son fils.',
  'Qui Isaac épousa-t-il ?':
      'Isaac conduisit Rébecca dans la tente de Sara, sa mère ; il prit Rébecca pour femme.',
  'Quels jumeaux Isaac et Rébecca eurent-ils ?':
      'Il y avait deux jumeaux dans son sein : le premier fut appelé Ésaü, le second Jacob.',
  'Quel nouveau nom Jacob reçut-il après son combat de nuit ?':
      'Dieu lui dit : ton nom ne sera plus Jacob, mais Israël.',
  'Que vit Jacob dans son songe à Béthel ?':
      'Jacob vit une échelle dressée sur la terre, dont le sommet touchait au ciel.',
  'Combien de fils Jacob eut-il ?':
      'Les fils de Jacob étaient au nombre de douze.',
  'Pour épouser quelle femme Jacob travailla-t-il sept ans chez Laban ?':
      'Jacob servit sept années pour Rachel, qui lui parurent comme quelques jours.',
  'Que fit Jacob pour son fils Joseph ?':
      'Israël aimait Joseph et lui fit une tunique de plusieurs couleurs.',
  'Qui acheta Joseph comme esclave en Égypte ?':
      'Potiphar, officier de Pharaon, acheta Joseph des mains des Ismaélites.',
  'Quel don Joseph reçut-il de Dieu en Égypte ?':
      'Joseph dit à Pharaon : ce n\'est pas moi, c\'est Dieu qui donnera une réponse favorable.',
  'Combien d\'étoiles Joseph vit-il se prosterner dans son songe, en plus du soleil et de la lune ?':
      'Le soleil, la lune et onze étoiles se prosternaient devant Joseph.',
  'Où la mère de Moïse cacha-t-elle son bébé ?':
      'Elle prit une caisse de jonc, y mit l\'enfant et la déposa parmi les roseaux du fleuve.',
  'Qui adopta Moïse bébé ?':
      'La fille de Pharaon dit : je l\'ai retiré des eaux, et elle lui donna le nom de Moïse.',
  'Comment Dieu parla-t-il à Moïse pour la première fois ?':
      'L\'ange de l\'Éternel apparut à Moïse dans une flamme de feu, au milieu d\'un buisson.',
  'Quelle mer s\'ouvrit devant les Israélites poursuivis par Pharaon ?':
      'Moïse étendit sa main sur la mer, et l\'Éternel refoula la mer toute la nuit.',
  'À qui Josué succéda-t-il pour conduire Israël ?':
      'Après la mort de Moïse, l\'Éternel parla à Josué, son serviteur.',
  'Quelle ville tomba après que le peuple eut marché autour de ses murailles ?':
      'Le peuple poussa un grand cri, la muraille s\'écroula, et la ville fut prise.',
  'Combien d\'espions Josué envoya-t-il secrètement à Jéricho ?':
      'Josué envoya secrètement deux espions, en leur disant : examinez le pays et Jéricho.',
  'Qui a dit : « Moi et ma maison, nous servirons l\'Éternel » ?':
      'Josué déclara devant tout le peuple : moi et ma maison, nous servirons l\'Éternel.',
  'Qui oint David comme roi ?':
      'Samuel prit la corne d\'huile et oignit David au milieu de ses frères.',
  'De quel instrument David jouait-il devant Saül ?':
      'David prenait la harpe et en jouait, et Saül respirait alors plus à l\'aise.',
  'Dans quelle ville vivait la famille de David ?':
      'David était fils d\'un Éphratien de Bethléhem en Juda, nommé Isaï.',
  'Avec quoi David vainquit-il Goliath ?':
      'David triompha du Philistin avec une fronde et une pierre.',
  'Que demanda Salomon à Dieu à Gabaon ?':
      'Salomon demanda un cœur intelligent pour juger le peuple de Dieu.',
  'Que construisit Salomon à Jérusalem ?':
      'Salomon commença de bâtir la maison de l\'Éternel à Jérusalem.',
  'Qui vint de loin pour éprouver la sagesse de Salomon ?':
      'La reine de Séba, ayant entendu parler de Salomon, vint pour l\'éprouver par des énigmes.',
  'Quel livre commence par « Proverbes de Salomon, fils de David » ?':
      'Le livre s\'ouvre ainsi : Proverbes de Salomon, fils de David, roi d\'Israël.',
  'Qui nourrissait Élie au torrent de Kerith ?':
      'Les corbeaux apportaient à Élie du pain et de la viande, le matin et le soir.',
  'Sur quelle montagne Élie affronta-t-il les prophètes de Baal ?':
      'Élie rassembla tout le peuple et les prophètes de Baal sur le mont Carmel.',
  'Comment Élie fut-il enlevé au ciel ?':
      'Un char de feu et des chevaux de feu séparèrent Élie et Élisée, et Élie monta au ciel dans un tourbillon.',
  'Qui Dieu désigna-t-il comme prophète à la place d\'Élie ?':
      'Dieu dit à Élie : tu oindras Élisée pour prophète à ta place.',
  'Quel roi emmena Daniel captif à Babylone ?':
      'Nebucadnetsar, roi de Babylone, vint contre Jérusalem et l\'assiégea.',
  'Où Daniel fut-il jeté parce qu\'il continuait de prier Dieu ?':
      'Le roi ordonna qu\'on amenât Daniel et qu\'on le jetât dans la fosse aux lions.',
  'Comment Daniel fut-il protégé dans la fosse ?':
      'Daniel dit au roi : mon Dieu a envoyé son ange et fermé la gueule des lions.',
  'Que Daniel lut-il sur la muraille du palais de Belschatsar ?':
      'Voici l\'écriture qui a été tracée : Compté, compté, pesé et divisé.',
  'Quel animal Samson tua-t-il à mains nues ?':
      'L\'Esprit de l\'Éternel saisit Samson, qui déchira le lion comme un chevreau.',
  'D\'où venait la force extraordinaire de Samson ?':
      'Samson déclara : le rasoir n\'a point passé sur ma tête, car je suis nazaréen de Dieu.',
  'À qui Samson confia-t-il le secret de sa force ?':
      'Samson ouvrit tout son cœur à Delila et lui dit le secret de sa force.',
  'À qui Ruth dit-elle : « Ton peuple sera mon peuple, et ton Dieu sera mon Dieu » ?':
      'Ruth répondit à Naomi : où tu iras j\'irai, ton peuple sera mon peuple.',
  'Dans le champ de qui Ruth glanait-elle les épis ?':
      'Ruth alla glaner dans le champ de Boaz, de la famille d\'Élimélec.',
  'Qui Ruth épousa-t-elle à Bethléhem ?':
      'Boaz prit Ruth pour femme, et elle devint la mère d\'Obed.',
  'De quel roi Esther devint-elle la reine ?':
      'Le roi aima Esther et la fit reine à la place de Vasthi.',
  'Qui éleva Esther comme sa propre fille ?':
      'Mardochée élevait Esther, fille de son oncle, car elle n\'avait ni père ni mère.',
  'Qui chercha à détruire tous les Juifs du royaume ?':
      'Haman chercha à détruire le peuple de Mardochée, tous les Juifs du royaume.',
  'Dans quelle ville Dieu envoya-t-il Jonas prêcher ?':
      'Dieu dit : lève-toi, va à Ninive, la grande ville, et crie contre elle.',
  'Vers quelle ville Jonas s\'enfuit-il pour échapper à sa mission ?':
      'Jonas se leva pour s\'enfuir à Tarsis, loin de la face de l\'Éternel.',
  'Combien de temps Jonas resta-t-il dans le ventre du grand poisson ?':
      'Jonas fut dans le ventre du poisson trois jours et trois nuits.',
  'Quel ange annonça à Marie la naissance de Jésus ?':
      'L\'ange Gabriel fut envoyé par Dieu dans une ville de Galilée, auprès de Marie.',
  'Qui était le mari de Marie ?':
      'Jacob engendra Joseph, l\'époux de Marie, de laquelle est né Jésus.',
  'Où Marie coucha-t-elle Jésus après sa naissance ?':
      'Marie enfanta son fils premier-né, l\'emmaillota et le coucha dans une crèche.',
  'Quelle parente Marie alla-t-elle visiter après l\'annonce de l\'ange ?':
      'Marie entra dans la maison de Zacharie et salua Élisabeth.',
  'Qui étaient les parents de Jean-Baptiste ?':
      'L\'ange dit à Zacharie : ta femme Élisabeth t\'enfantera un fils, et tu lui donneras le nom de Jean.',
  'De quoi Jean-Baptiste se nourrissait-il dans le désert ?':
      'Jean se nourrissait de sauterelles et de miel sauvage.',
  'Dans quel fleuve Jean baptisait-il ?':
      'Les gens se faisaient baptiser par Jean dans le fleuve du Jourdain.',
  'Comment Jean désigna-t-il Jésus en le voyant venir ?':
      'Jean vit Jésus venant à lui et dit : voici l\'Agneau de Dieu, qui ôte le péché du monde.',
  'Où Jésus fut-il baptisé par Jean ?':
      'Jésus vint de Nazareth en Galilée et fut baptisé par Jean dans le Jourdain.',
  'Quel fut le premier signe de Jésus selon l\'évangile de Jean ?':
      'Tel fut, à Cana en Galilée, le premier des signes que fit Jésus.',
  'Combien de pains un garçon avait-il avant que Jésus nourrisse les cinq mille ?':
      'Il y avait là un jeune garçon qui avait cinq pains d\'orge et deux poissons.',
  'Qui Jésus ressuscita-t-il à Béthanie, quatre jours après sa mort ?':
      'Jésus cria d\'une voix forte : Lazare, sors ! Et le mort sortit.',
  'Quel était le métier de Pierre avant de suivre Jésus ?':
      'Jésus vit Simon, appelé Pierre, et André son frère, qui jetaient un filet dans la mer : ils étaient pêcheurs.',
  'Combien de fois Pierre renia-t-il Jésus avant que le coq chante ?':
      'Jésus lui dit : cette nuit même, avant que le coq chante, tu me renieras trois fois.',
  'Que fit Pierre quand Jésus l\'appela hors de la barque ?':
      'Pierre sortit de la barque et marcha sur l\'eau pour aller vers Jésus.',
  'Lors de quelle fête Pierre prêcha-t-il, et environ trois mille âmes furent-elles baptisées ?':
      'Le jour de la Pentecôte, ceux qui acceptèrent la parole de Pierre furent baptisés : environ trois mille âmes.',
  'Quel était le nom de Paul avant sa conversion ?':
      'Alors Saul, appelé aussi Paul, rempli du Saint-Esprit, fixa les regards sur le magicien.',
  'Sur la route de quelle ville Jésus apparut-il à Saul ?':
      'Comme Saul approchait de Damas, tout à coup une lumière venant du ciel resplendit autour de lui.',
  'Avec qui Paul partit-il pour son premier voyage missionnaire ?':
      'Le Saint-Esprit dit : mettez-moi à part Barnabas et Saul pour l\'œuvre à laquelle je les ai appelés.',
  'De quelle ville Paul dit-il être citoyen ?':
      'Paul dit : je suis Juif, de Tarse en Cilicie, citoyen d\'une ville qui n\'est pas sans importance.',
};
