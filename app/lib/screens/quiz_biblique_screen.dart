import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/quiz_biblique.dart';
import '../services/quiz_biblique_service.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/vitrine_esc.dart';

/// Quiz biblique membre, lot 7 maquette exacte.
///
/// Blanc pur, bleu seul accent, gris doux. Retour en mot, aucune
/// flèche. Chaque bouton fait au moins 44 px de haut, les choix
/// font 56 px. Une réponse touchée est verrouillée, aucun retour
/// en arrière sur la question. Après la réponse, la référence et
/// l'explication sont affichées. Affiche Solo, bouton Commencer,
/// cinq questions tirées de la banque de 80, score et paliers
/// Débutant, En chemin, Confirmé, Excellent. Aucun duel, aucun
/// code, aucun classement.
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

  /// Rejouer tire cinq nouvelles questions, sans répétition tant
  /// que la banque entière n'a pas été passée. Questions injectées
  /// en test, la même session recommence.
  Future<void> _rejouer() async {
    if (widget.questions != null) {
      setState(() => _session?.recommencer());
      return;
    }
    setState(() {
      _charge = false;
      _erreur = null;
    });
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
        _demarre = false;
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
            BoutonSmartFidele(
              icone: 'refresh-cw',
              label: 'Réessayer',
              onPressed: _charger,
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
        onRecommencer: _rejouer,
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

/// Affiche quiz, disposition CONNEXION PROPHÉTIQUE, identité
/// blanc et bleu. Grande carte pleine largeur, icône, titre,
/// pastille Solo, bouton Commencer pleine largeur.
class _EntreeQuiz extends StatelessWidget {
  final SessionQuiz session;
  final VoidCallback onJouer;

  const _EntreeQuiz({required this.session, required this.onJouer});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PaletteEsc.blanc,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PaletteEsc.bleu, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleu,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                    child: IconeLucide(
                      nom: 'book-open',
                      taille: 26,
                      couleur: PaletteEsc.blanc,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Quiz biblique',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.texte,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleuPale,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Solo',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ChiffreQuiz(
                    valeur: '${session.total}',
                    libelle: 'Questions',
                  ),
                ),
                Expanded(
                  child: _ChiffreQuiz(
                    valeur: '${session.nombrePaliers}',
                    libelle: 'Paliers',
                  ),
                ),
                Expanded(
                  child: _ChiffreQuiz(
                    valeur: '${session.score}',
                    libelle: 'Score',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            BoutonSmartFidele(
              icone: 'play',
              label: 'Commencer',
              onPressed: onJouer,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChiffreQuiz extends StatelessWidget {
  final String valeur;
  final String libelle;
  const _ChiffreQuiz({required this.valeur, required this.libelle});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          valeur,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: PaletteEsc.texte,
          ),
        ),
        Text(
          libelle,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ],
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
                  'Question ${session.index + 1} sur ${session.total}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: PaletteEsc.bleuPale,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Solo',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleu,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Score ${session.score}',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: session.progression,
            minHeight: 6,
            backgroundColor: PaletteEsc.surface,
            color: PaletteEsc.bleu,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PaletteEsc.bordure),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (question.personnage.isNotEmpty) ...[
                  Text(
                    question.personnage.toUpperCase(),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  question.question,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: PaletteEsc.texte,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < question.choix.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _ChoixQuiz(
              lettre: 'ABCD'[i],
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

/// Un choix lettré A à D, pleine largeur, 52 px minimum.
/// Après verrouillage, bonne réponse en bleu pâle bordure bleue,
/// choix faux en rouge pâle, lettre et marque colorées, maquette.
class _ChoixQuiz extends StatelessWidget {
  final String lettre;
  final String libelle;
  final _EtatChoix etat;
  final VoidCallback? onTap;

  const _ChoixQuiz({
    required this.lettre,
    required this.libelle,
    required this.etat,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fond = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleuPale,
      _EtatChoix.mauvaise => const Color(0xFFFDECEA),
      _EtatChoix.repos => PaletteEsc.blanc,
      _EtatChoix.verrouille => PaletteEsc.blanc,
    };
    final couleurTexte = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleu,
      _EtatChoix.mauvaise => PaletteEsc.rouge,
      _EtatChoix.repos => PaletteEsc.texte,
      _EtatChoix.verrouille => PaletteEsc.texteSecondaire,
    };
    final bordure = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleu,
      _EtatChoix.mauvaise => PaletteEsc.rouge,
      _EtatChoix.repos => PaletteEsc.bordure,
      _EtatChoix.verrouille => PaletteEsc.bordure,
    };
    final fondLettre = switch (etat) {
      _EtatChoix.bonne => PaletteEsc.bleu,
      _EtatChoix.mauvaise => PaletteEsc.rouge,
      _EtatChoix.repos => const Color(0xFF0B3D91),
      _EtatChoix.verrouille => const Color(0xFF0B3D91),
    };
    return Material(
      color: fond,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: bordure, width: 2),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fondLettre,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  lettre,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.blanc,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  libelle,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: couleurTexte,
                  ),
                ),
              ),
              if (etat == _EtatChoix.bonne) ...[
                const SizedBox(width: 10),
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: PaletteEsc.bleu,
                    shape: BoxShape.circle,
                  ),
                  child: const IconeLucide(
                    nom: 'check',
                    taille: 16,
                    couleur: PaletteEsc.blanc,
                  ),
                ),
              ],
              if (etat == _EtatChoix.mauvaise) ...[
                const SizedBox(width: 10),
                const Text(
                  '×',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.rouge,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Après la réponse verrouillée, référence et explication,
/// maquette. Verset exact Louis Segond 1910 dessous.
class _RevelationVerset extends StatelessWidget {
  final SessionQuiz session;

  const _RevelationVerset({required this.session});

  @override
  Widget build(BuildContext context) {
    final question = session.questionActuelle;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PaletteEsc.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            session.bonneReponseDonnee ? 'Bonne réponse' : 'Pas cette fois',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            question.referenceTexte,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.bleu,
            ),
          ),
          if (question.explication.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              question.explication,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                height: 1.55,
                color: PaletteEsc.texte,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '« ${question.texteVerset} »',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              height: 1.5,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${question.referenceTexte} · Louis Segond 1910',
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}

/// Score final sur cinq, palier atteint, liste des paliers,
/// Rejouer tire cinq nouvelles questions, retour en mot.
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            decoration: BoxDecoration(
              color: PaletteEsc.blanc,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PaletteEsc.bordure),
            ),
            child: Column(
              children: [
                Text(
                  '${session.score} / ${session.total}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.bleu,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Score, solo',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteEsc.bleuPale,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    session.palierAtteint,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Paliers',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 10),
          for (final (min, max, libelle) in paliersQuiz)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color:
                    libelle == session.palierAtteint
                        ? PaletteEsc.bleuPale
                        : PaletteEsc.blanc,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PaletteEsc.bordure),
              ),
              child: Row(
                children: [
                  IconeLucide(
                    nom:
                        libelle == session.palierAtteint
                            ? 'check'
                            : 'book-open',
                    taille: 20,
                    couleur: PaletteEsc.bleu,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      libelle,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight:
                            libelle == session.palierAtteint
                                ? FontWeight.w800
                                : FontWeight.w600,
                        color:
                            libelle == session.palierAtteint
                                ? PaletteEsc.bleu
                                : PaletteEsc.texte,
                      ),
                    ),
                  ),
                  Text(
                    min == max
                        ? '$min sur ${session.total}'
                        : '$min à $max sur ${session.total}',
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
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: onRecommencer,
              style: FilledButton.styleFrom(
                backgroundColor: PaletteEsc.bleu,
                foregroundColor: PaletteEsc.blanc,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text('Rejouer'),
            ),
          ),
          const SizedBox(height: 12),
          BoutonSecondaireEsc(label: 'Retour', onPressed: onRetour),
        ],
      ),
    );
  }
}
