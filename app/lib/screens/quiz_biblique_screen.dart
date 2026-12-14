import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/quiz_biblique.dart';
import '../services/quiz_biblique_service.dart';
import '../widgets/vitrine_esc.dart';

/// Quiz biblique membre, lot 7 maquette exacte.
///
/// Blanc pur, bleu seul accent, gris doux. Retour en mot, aucune
/// flèche. Chaque bouton fait au moins 44 px de haut, les choix
/// font 56 px. Une réponse touchée est verrouillée, aucun retour
/// en arrière sur la question. Après la réponse, le verset exact
/// et sa référence Louis Segond 1910 sont affichés. Mode paliers
/// solo, progression niveau par niveau, score par palier, aucun
/// duel, aucun classement.
class QuizBibliqueScreen extends StatefulWidget {
  /// Questions injectées en test. Sans injection, chargement
  /// depuis les assets Bible LSG 1910 embarqués.
  final List<QuestionQuiz>? questions;

  const QuizBibliqueScreen({super.key, this.questions});

  @override
  State<QuizBibliqueScreen> createState() => _QuizBibliqueScreenState();
}

class _QuizBibliqueScreenState extends State<QuizBibliqueScreen> {
  SessionQuiz? _session;
  Object? _erreur;
  bool _charge = false;
  bool _demarre = false;

  @override
  void initState() {
    super.initState();
    final injectees = widget.questions;
    if (injectees != null) {
      _session = SessionQuiz(injectees);
      _charge = true;
    } else {
      _charger();
    }
  }

  Future<void> _charger() async {
    if (mounted && _charge) {
      setState(() {
        _charge = false;
        _erreur = null;
      });
    }
    try {
      final questions = await chargerQuestionsQuiz();
      if (!mounted) return;
      setState(() {
        _session = SessionQuiz(questions);
        _charge = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e;
        _charge = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EnteteQuiz(onRetour: () => Navigator.of(context).maybePop()),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: PaletteEsc.surface,
                ),
                Expanded(child: _corps()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _corps() {
    if (!_charge) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erreur != null || _session == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Quiz indisponible pour le moment.',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                color: PaletteEsc.texte,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _charger,
                child: const Text('Réessayer'),
              ),
            ),
          ],
        ),
      );
    }
    final session = _session!;
    if (!_demarre) {
      return _EntreeQuiz(
        session: session,
        onJouer: () => setState(() => _demarre = true),
      );
    }
    if (session.terminee) {
      return _ScoreFinal(
        session: session,
        onRecommencer: () => setState(session.recommencer),
        onRetour: () => Navigator.of(context).maybePop(),
      );
    }
    return _QuestionEnCours(
      session: session,
      onRepondre: (index) => setState(() => session.repondre(index)),
      onSuivante: () => setState(session.suivante),
    );
  }
}

/// Entrée quiz sobre et frappante, blanc et bleu. Titre,
/// paliers, bouton Jouer visible. Aucun duel, aucun code.
class _EntreeQuiz extends StatelessWidget {
  final SessionQuiz session;
  final VoidCallback onJouer;

  const _EntreeQuiz({required this.session, required this.onJouer});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 104,
              height: 104,
              decoration: const BoxDecoration(
                color: PaletteEsc.bleuPale,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: IconeLucide(
                  nom: 'book-open',
                  taille: 48,
                  couleur: PaletteEsc.bleu,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Quiz biblique',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Dix questions, cinq paliers.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: _ChiffreEntreeQuiz(
                  valeur: '${session.total}',
                  libelle: 'Questions',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ChiffreEntreeQuiz(
                  valeur: '${session.nombrePaliers}',
                  libelle: 'Paliers',
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: _ChiffreEntreeQuiz(valeur: 'Solo', libelle: 'Mode'),
              ),
            ],
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: onJouer,
              style: FilledButton.styleFrom(
                backgroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.blanc,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const Text('Jouer'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChiffreEntreeQuiz extends StatelessWidget {
  final String valeur;
  final String libelle;

  const _ChiffreEntreeQuiz({required this.valeur, required this.libelle});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 76),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            valeur,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            libelle,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}

/// En tête sobre. Retour en mot à gauche, titre centré, aucune
/// flèche. Cible du mot Retour, 48 px de haut.
class _EnteteQuiz extends StatelessWidget {
  final VoidCallback onRetour;

  const _EnteteQuiz({required this.onRetour});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          TextButton(
            onPressed: onRetour,
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 48),
              foregroundColor: PaletteEsc.texteSecondaire,
            ),
            child: const Text('Retour'),
          ),
          const Expanded(
            child: Text(
              'Quiz biblique',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texte,
              ),
            ),
          ),
          const SizedBox(width: 64),
        ],
      ),
    );
  }
}

class _QuestionEnCours extends StatelessWidget {
  final SessionQuiz session;
  final ValueChanged<int> onRepondre;
  final VoidCallback onSuivante;

  const _QuestionEnCours({
    required this.session,
    required this.onRepondre,
    required this.onSuivante,
  });

  @override
  Widget build(BuildContext context) {
    final question = session.questionActuelle;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Palier ${session.palierActuel} sur '
                  '${session.nombrePaliers}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
              Text(
                'Score : ${session.score}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Question ${session.questionDansPalier} sur '
            '${session.taillePalier(session.palierActuel)} du palier, '
            'question ${session.index + 1} sur ${session.total}',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 10),
          _SegmentsPaliers(session: session),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: session.progression,
            minHeight: 6,
            backgroundColor: PaletteEsc.surface,
            color: PaletteEsc.bleu,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 24),
          if (question.personnage.isNotEmpty) ...[
            Text(
              question.personnage,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: PaletteEsc.bleu,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            question.question,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < question.choix.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _ChoixQuiz(
              libelle: question.choix[i],
              etat: _etatChoix(session, i),
              onTap: session.repondue ? null : () => onRepondre(i),
            ),
          ],
          if (session.repondue) ...[
            const SizedBox(height: 20),
            _RevelationVerset(session: session),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: onSuivante,
                child: Text(
                  session.derniereQuestion
                      ? 'Voir le score'
                      : session.finDePalier
                      ? 'Palier suivant'
                      : 'Question suivante',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  _EtatChoix _etatChoix(SessionQuiz session, int index) {
    if (!session.repondue) return _EtatChoix.repos;
    if (index == session.questionActuelle.indexBonneReponse) {
      return _EtatChoix.bonne;
    }
    if (index == session.choixVerrouille) return _EtatChoix.mauvaise;
    return _EtatChoix.verrouille;
  }
}

enum _EtatChoix { repos, bonne, mauvaise, verrouille }

/// Un choix, pleine largeur, 56 px minimum. Après verrouillage,
/// la bonne réponse passe en bleu, le mauvais choix touché passe
/// en rouge, les autres restent gris et intouchables.
class _ChoixQuiz extends StatelessWidget {
  final String libelle;
  final _EtatChoix etat;
  final VoidCallback? onTap;

  const _ChoixQuiz({
    required this.libelle,
    required this.etat,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fond = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleu,
      _EtatChoix.mauvaise => PaletteEsc.blanc,
      _EtatChoix.repos => PaletteEsc.surface,
      _EtatChoix.verrouille => PaletteEsc.surface,
    };
    final couleurTexte = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.blanc,
      _EtatChoix.mauvaise => PaletteEsc.rouge,
      _EtatChoix.repos => PaletteEsc.texte,
      _EtatChoix.verrouille => PaletteEsc.texteSecondaire,
    };
    final bordure = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleu,
      _EtatChoix.mauvaise => PaletteEsc.rouge,
      _EtatChoix.repos => PaletteEsc.bordure,
      _EtatChoix.verrouille => PaletteEsc.surface,
    };
    return Material(
      color: fond,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: bordure),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  libelle,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: couleurTexte,
                  ),
                ),
              ),
              if (etat == _EtatChoix.bonne) ...[
                const SizedBox(width: 12),
                const IconeLucide(
                  nom: 'check',
                  taille: 20,
                  couleur: PaletteEsc.blanc,
                ),
              ],
              if (etat == _EtatChoix.mauvaise) ...[
                const SizedBox(width: 12),
                const IconeLucide(
                  nom: 'x',
                  taille: 20,
                  couleur: PaletteEsc.rouge,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Après la réponse verrouillée, verset exact et référence.
class _RevelationVerset extends StatelessWidget {
  final SessionQuiz session;

  const _RevelationVerset({required this.session});

  @override
  Widget build(BuildContext context) {
    final question = session.questionActuelle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          session.bonneReponseDonnee
              ? 'Bonne réponse'
              : 'Bonne réponse : ${question.choix[question.indexBonneReponse]}',
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PaletteEsc.texte,
          ),
        ),
        const SizedBox(height: 8),
        BlocGrisEsc(
          enfant: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '« ${question.texteVerset} »',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  height: 1.4,
                  color: PaletteEsc.texte,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${question.referenceTexte} · Louis Segond 1910',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
        ),
        if (session.finDePalier) ...[
          const SizedBox(height: 12),
          Text(
            session.palierReussi(session.palierActuel)
                ? 'Palier ${session.palierActuel} réussi, '
                    '${session.scorePalier(session.palierActuel)} sur '
                    '${session.taillePalier(session.palierActuel)}'
                : 'Palier ${session.palierActuel} terminé, '
                    '${session.scorePalier(session.palierActuel)} sur '
                    '${session.taillePalier(session.palierActuel)}',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.bleu,
            ),
          ),
        ],
      ],
    );
  }
}

/// Segments des paliers. Bleu si réussi, gris foncé si terminé
/// sans réussite, gris clair si à venir, bordure bleue sur le
/// palier en cours.
class _SegmentsPaliers extends StatelessWidget {
  final SessionQuiz session;

  const _SegmentsPaliers({required this.session});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var palier = 1; palier <= session.nombrePaliers; palier++) ...[
          if (palier > 1) const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color:
                    session.palierReussi(palier)
                        ? PaletteEsc.bleu
                        : session.palierTermine(palier)
                        ? PaletteEsc.texteSecondaire
                        : PaletteEsc.boutonSecondaire,
                borderRadius: BorderRadius.circular(4),
                border:
                    palier == session.palierActuel && !session.terminee
                        ? Border.all(color: PaletteEsc.bleu, width: 1.5)
                        : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Score final, paliers réussis, bilan par palier, recommencer
/// ou retour en mot. Un seul bouton bleu, le retour. Aucun
/// classement, parcours solo seulement.
class _ScoreFinal extends StatelessWidget {
  final SessionQuiz session;
  final VoidCallback onRecommencer;
  final VoidCallback onRetour;

  const _ScoreFinal({
    required this.session,
    required this.onRecommencer,
    required this.onRetour,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: session.progression,
            minHeight: 6,
            backgroundColor: PaletteEsc.surface,
            color: PaletteEsc.bleu,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 32),
          const Text(
            'Score final',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${session.score} sur ${session.total}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.bleu,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Paliers réussis : ${session.paliersReussis} sur '
            '${session.nombrePaliers}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 20),
          _SegmentsPaliers(session: session),
          const SizedBox(height: 16),
          for (var palier = 1; palier <= session.nombrePaliers; palier++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  IconeLucide(
                    nom: session.palierReussi(palier) ? 'check' : 'x',
                    taille: 20,
                    couleur:
                        session.palierReussi(palier)
                            ? PaletteEsc.bleu
                            : PaletteEsc.texteSecondaire,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Palier $palier',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  Text(
                    '${session.scorePalier(palier)} sur '
                    '${session.taillePalier(palier)}',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 24),
          BoutonSecondaireEsc(label: 'Recommencer', onPressed: onRecommencer),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: onRetour,
              child: const Text('Retour'),
            ),
          ),
        ],
      ),
    );
  }
}
