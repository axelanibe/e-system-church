import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/bible_hors_ligne_service.dart';
import 'bureau_app.dart' show BureauCouleurs;
import 'bureau_projection_modele.dart';
import 'bureau_sortie.dart';

/// Régie projection lot 4, module secondaire bureau.
/// Bible Louis Segond 1910 exacte hors ligne, chants de
/// l'église, file programme, aperçu, direct, sortie
/// télévision double écran. Aucune écriture base en lecture.

const _or = Color(0xFFD4A72C);
const _nuitSortie = Color(0xFF07162E);

Color _fondSortie(BureauReglagesProjection r) => switch (r.fond) {
  BureauFondProjection.nuit => _nuitSortie,
  BureauFondProjection.blanc => Colors.white,
  BureauFondProjection.bleu => BureauCouleurs.nuit2,
};

Color _texteSortie(BureauReglagesProjection r) => switch (r.contraste) {
  BureauContrasteProjection.blancSurNuit =>
    r.fond == BureauFondProjection.blanc ? BureauCouleurs.texte : Colors.white,
  BureauContrasteProjection.nuitSurBlanc => BureauCouleurs.texte,
  BureauContrasteProjection.orSurNuit => _or,
};

/// Rendu télévision plein écran, aperçu et sortie partagés.
class BureauRenduDiapo extends StatelessWidget {
  const BureauRenduDiapo({
    super.key,
    required this.diapo,
    required this.reglages,
    required this.eglise,
    this.compact = false,
  });

  final BureauDiapo diapo;
  final BureauReglagesProjection reglages;
  final String eglise;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (diapo.type == BureauDiapoType.noir) {
      return const ColoredBox(color: Colors.black);
    }
    if (diapo.type == BureauDiapoType.logo) {
      // Pause et logo direct, fond blanc pur toujours.
      // Noir seulement par choix explicite de la régie.
      return ColoredBox(
        key: const ValueKey('logo-pause-fond-blanc'),
        color: Colors.white,
        child: LayoutBuilder(
          builder: (context, contraintes) {
            final base =
                (contraintes.maxHeight / (compact ? 9.5 : 11)) *
                reglages.taille;
            return _LogoPauseAnime(
              eglise: eglise,
              hauteur: contraintes.maxHeight,
              largeur: contraintes.maxWidth,
              tailleTexte: base.clamp(13.0, 96.0),
              compact: compact,
            );
          },
        ),
      );
    }
    final fond = _fondSortie(reglages);
    final texte = _texteSortie(reglages);
    final alignement = reglages.centre ? TextAlign.center : TextAlign.left;
    return ColoredBox(
      color: fond,
      child: LayoutBuilder(
        builder: (context, contraintes) {
          final base =
              (contraintes.maxHeight / (compact ? 9.5 : 11)) * reglages.taille;
          final tailleTexte = base.clamp(13.0, 96.0);
          final marge = contraintes.maxWidth * 0.07;
          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: marge,
              vertical: contraintes.maxHeight * 0.07,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment:
                  reglages.centre
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
              children: [
                if (diapo.section.isNotEmpty)
                  Text(
                    diapo.section.toUpperCase(),
                    textAlign: alignement,
                    style: TextStyle(
                      color: _or,
                      fontSize: tailleTexte * 0.42,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                    ),
                  ),
                if (diapo.type == BureauDiapoType.minuteur) ...[
                  _MinuteurTexte(
                    diapo: diapo,
                    taille: tailleTexte * 2.2,
                    couleur: texte,
                  ),
                  if (diapo.titre.isNotEmpty)
                    Text(
                      diapo.titre,
                      textAlign: alignement,
                      style: TextStyle(
                        color: texte,
                        fontSize: tailleTexte * 0.7,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ] else ...[
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        diapo.texte,
                        textAlign: alignement,
                        style: TextStyle(
                          color: texte,
                          fontSize: tailleTexte,
                          height: 1.32,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: contraintes.maxHeight * 0.045),
                  Text(
                    diapo.type == BureauDiapoType.verset
                        ? '${diapo.titre} · Louis Segond 1910'
                        : diapo.titre,
                    textAlign: alignement,
                    style: TextStyle(
                      color: _or,
                      fontSize: tailleTexte * 0.52,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Logo pro intact, grand centré, fond blanc pur.
/// Fondu entrée, pulsation légère, arcs discrets, boucle calme.
class _LogoPauseAnime extends StatefulWidget {
  const _LogoPauseAnime({
    required this.eglise,
    required this.hauteur,
    required this.largeur,
    required this.tailleTexte,
    required this.compact,
  });

  final String eglise;
  final double hauteur;
  final double largeur;
  final double tailleTexte;
  final bool compact;

  @override
  State<_LogoPauseAnime> createState() => _LogoPauseAnimeState();
}

class _LogoPauseAnimeState extends State<_LogoPauseAnime>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controleur;

  @override
  void initState() {
    super.initState();
    _controleur = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animationsReduites =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final hauteurLogo = widget.hauteur * (widget.compact ? 0.56 : 0.62);
    final largeurLogo = math.min(hauteurLogo, widget.largeur * 0.72);
    return AnimatedBuilder(
      animation: _controleur,
      builder: (context, _) {
        final phase = animationsReduites ? 0.5 : _controleur.value;
        final fondu = animationsReduites
            ? 1.0
            : Curves.easeOut.transform((phase / 0.22).clamp(0.0, 1.0));
        final pulsation = animationsReduites
            ? 1.0
            : 1 + math.sin(phase * math.pi * 2) * 0.012;
        return Opacity(
          key: const ValueKey('logo-pause-blanc-anime'),
          opacity: fondu,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.largeur * 0.06,
                vertical: widget.hauteur * 0.035,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: largeurLogo * 1.18,
                    height: hauteurLogo * 1.08,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: Size(largeurLogo * 1.14, hauteurLogo * 1.04),
                          painter: _ArcsLogoPainter(
                            phase: phase,
                            animationsReduites: animationsReduites,
                          ),
                        ),
                        Transform.scale(
                          scale: pulsation,
                          child: Image.asset(
                            'assets/logo-e-system-pro-transparent.png',
                            width: largeurLogo,
                            height: hauteurLogo,
                            fit: BoxFit.contain,
                            semanticLabel: 'Logo e-System Church',
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: widget.hauteur * 0.025),
                  Text(
                    widget.eglise,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: BureauCouleurs.texte,
                      fontSize: widget.tailleTexte * 0.78,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArcsLogoPainter extends CustomPainter {
  const _ArcsLogoPainter({
    required this.phase,
    required this.animationsReduites,
  });

  final double phase;
  final bool animationsReduites;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final rayon = math.min(size.width, size.height) * 0.48;
    final rotation = animationsReduites ? 0.0 : phase * math.pi * 2;
    final arcs = <(Color, double, double, double)>[
      (BureauCouleurs.bleu, 0.34, rotation, 1.15),
      (_or, 0.28, -rotation * 0.72 + 2.2, 0.82),
      (BureauCouleurs.nuit2, 0.18, rotation * 0.55 + 4.1, 0.58),
    ];
    for (final (couleur, opacite, debut, balayage) in arcs) {
      final pinceau = Paint()
        ..color = couleur.withValues(alpha: opacite)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, rayon * 0.018)
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: rayon),
        debut,
        balayage,
        false,
        pinceau,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcsLogoPainter ancien) =>
      ancien.phase != phase || ancien.animationsReduites != animationsReduites;
}

class _MinuteurTexte extends StatefulWidget {
  const _MinuteurTexte({
    required this.diapo,
    required this.taille,
    required this.couleur,
  });
  final BureauDiapo diapo;
  final double taille;
  final Color couleur;

  @override
  State<_MinuteurTexte> createState() => _MinuteurTexteState();
}

class _MinuteurTexteState extends State<_MinuteurTexte> {
  Timer? _tic;

  @override
  void initState() {
    super.initState();
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reste = widget.diapo.resteSecondes(DateTime.now());
    final minutes = reste ~/ 60;
    final secondes = (reste % 60).toString().padLeft(2, '0');
    return Text(
      '$minutes:$secondes',
      style: TextStyle(
        color: widget.couleur,
        fontSize: widget.taille,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Application de la fenêtre télévision, second écran.
class BureauSortieApp extends StatelessWidget {
  const BureauSortieApp({super.key, required this.etat});
  final ValueListenable<BureauEtatSortie> etat;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: ValueListenableBuilder<BureauEtatSortie>(
          valueListenable: etat,
          builder:
              (context, valeur, _) => BureauRenduDiapo(
                diapo: valeur.diapo,
                reglages: valeur.reglages,
                eglise: valeur.eglise,
              ),
        ),
      ),
    );
  }
}

class BureauRegieProjection extends StatefulWidget {
  const BureauRegieProjection({
    super.key,
    required this.eglise,
    required this.cleCache,
    this.bible,
    this.heureFixe,
  });

  final String eglise;

  /// Clé cache local par église, programme et chants hors ligne.
  final String cleCache;
  final BibleHorsLigneService? bible;
  final DateTime? heureFixe;

  @override
  State<BureauRegieProjection> createState() => _BureauRegieProjectionState();
}

class _BureauRegieProjectionState extends State<BureauRegieProjection> {
  final _stockage = const FlutterSecureStorage();
  late final BibleHorsLigneService _bible =
      widget.bible ?? BibleHorsLigneService();
  final _recherche = TextEditingController();
  final _chantTitre = TextEditingController();
  final _chantParoles = TextEditingController();
  final _annonceTitre = TextEditingController();
  final _annonceTexte = TextEditingController();
  final _focus = FocusNode();

  int _onglet = 0;
  bool _chargementBible = true;
  String _message = '';
  List<BureauDiapo> _resultats = const [];
  List<BureauDiapo> _programme = const [BureauDiapo.logo];
  List<BureauDiapo> _recents = const [];
  List<BureauChant> _chants = const [];
  BureauDiapo _apercu = BureauDiapo.logo;
  BureauDiapo _direct = BureauDiapo.logo;
  int _indexDirect = 0;
  bool _pause = false;
  BureauReglagesProjection _reglages = const BureauReglagesProjection();
  List<BureauEcranSortie> _ecrans = const [];
  BureauEcranSortie? _ecranChoisi;
  BureauFenetreSortie? _fenetre;
  int _minutes = 5;

  @override
  void initState() {
    super.initState();
    _demarrer();
  }

  @override
  void dispose() {
    _recherche.dispose();
    _chantTitre.dispose();
    _chantParoles.dispose();
    _annonceTitre.dispose();
    _annonceTexte.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _demarrer() async {
    // Bible d'abord, cache et écrans en parallèle sans bloquer.
    unawaited(_lireCache());
    unawaited(_chargerEcrans());
    await _versetDemarrage();
  }

  Future<void> _lireCache() async {
    try {
      final brut = await _stockage.read(key: widget.cleCache);
      if (brut == null || brut.isEmpty) return;
      final json = jsonDecode(brut) as Map<String, dynamic>;
      List<BureauDiapo> diapos(String cle) => [
        for (final e in (json[cle] as List? ?? const []))
          BureauDiapo.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
      if (!mounted) return;
      setState(() {
        final programme = diapos('programme');
        if (programme.isNotEmpty) _programme = programme;
        _recents = diapos('recents');
        _chants = [
          for (final e in (json['chants'] as List? ?? const []))
            BureauChant.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        if (json['reglages'] is Map) {
          _reglages = BureauReglagesProjection.fromJson(
            Map<String, dynamic>.from(json['reglages'] as Map),
          );
        }
        _apercu = _programme.first;
        _direct = _programme.first;
      });
    } catch (_) {
      // Cache absent ou illisible, régie neuve sans perte.
    }
  }

  Future<void> _sauverCache() async {
    try {
      await _stockage.write(
        key: widget.cleCache,
        value: jsonEncode({
          'programme': [for (final d in _programme) d.toJson()],
          'recents': [for (final d in _recents) d.toJson()],
          'chants': [for (final c in _chants) c.toJson()],
          'reglages': _reglages.toJson(),
        }),
      );
    } catch (_) {
      // Hors ligne local indisponible, régie continue.
    }
  }

  Future<void> _chargerEcrans() async {
    try {
      final ecrans = await ecransSortie();
      if (!mounted) return;
      setState(() {
        _ecrans = ecrans;
        _ecranChoisi =
            ecrans.where((e) => !e.principal).firstOrNull ?? ecrans.firstOrNull;
      });
    } catch (_) {
      if (mounted) setState(() => _ecrans = const []);
    }
  }

  Future<void> _versetDemarrage() async {
    try {
      final chapitre = await _bible.getChapitreBible(code: 'GEN', chapitre: 1);
      if (!mounted) return;
      final verset = BureauDiapo(
        type: BureauDiapoType.verset,
        titre: 'Genèse 1:1',
        texte: chapitre.versets.first.texte,
      );
      setState(() {
        _resultats = [
          for (final v in chapitre.versets.take(12))
            BureauDiapo(
              type: BureauDiapoType.verset,
              titre: 'Genèse 1:${v.numero}',
              texte: v.texte,
            ),
        ];
        if (_programme.length == 1 &&
            _programme.first.type == BureauDiapoType.logo) {
          _programme = [BureauDiapo.logo, verset];
        }
        _apercu = verset;
        _chargementBible = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _chargementBible = false;
          _message = 'Bible hors ligne indisponible.';
        });
      }
    }
  }

  Future<void> _chercher() async {
    final saisie = _recherche.text.trim();
    if (saisie.isEmpty) return;
    setState(() {
      _chargementBible = true;
      _message = '';
    });
    try {
      final reference = analyserReference(saisie);
      if (reference != null) {
        final livres = await _bible.getLivresBible();
        final cible = normaliserProjection(reference.livre);
        final livre =
            livres.where((l) {
              return normaliserProjection(l.nomCourt) == cible ||
                  normaliserProjection(l.nom) == cible ||
                  normaliserProjection(l.code) == cible;
            }).firstOrNull ??
            livres
                .where(
                  (l) => normaliserProjection(l.nomCourt).startsWith(cible),
                )
                .firstOrNull;
        if (livre == null) throw const FormatException('Livre introuvable.');
        final chapitre = await _bible.getChapitreBible(
          code: livre.code,
          chapitre: reference.chapitre,
        );
        final versets =
            reference.verset == null
                ? chapitre.versets
                : chapitre.versets
                    .where((v) => v.numero == reference.verset)
                    .toList();
        if (versets.isEmpty) {
          throw const FormatException('Verset introuvable.');
        }
        if (!mounted) return;
        setState(() {
          _resultats = [
            for (final v in versets)
              BureauDiapo(
                type: BureauDiapoType.verset,
                titre: '${livre.nomCourt} ${reference.chapitre}:${v.numero}',
                texte: v.texte,
              ),
          ];
          _apercu = _resultats.first;
          _chargementBible = false;
        });
        return;
      }
      final trouves = await _bible.rechercherBible(saisie);
      if (!mounted) return;
      setState(() {
        _resultats = [
          for (final r in trouves.take(30))
            BureauDiapo(
              type: BureauDiapoType.verset,
              titre: '${r.livre} ${r.chapitre}:${r.verset}',
              texte: r.texte,
            ),
        ];
        if (_resultats.isNotEmpty) _apercu = _resultats.first;
        _message = _resultats.isEmpty ? 'Aucun verset trouvé.' : '';
        _chargementBible = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargementBible = false;
        _message = e is FormatException ? e.message : 'Recherche impossible.';
      });
    }
  }

  /// Pause, logo e-System Church affiché, jamais noir vide.
  /// Le direct dessous est gardé, reprise exacte au retour.
  /// Noir seulement choix explicite régie.
  BureauDiapo get _diapoAffichee => _pause ? BureauDiapo.logo : _direct;

  BureauEtatSortie get _etatSortie => BureauEtatSortie(
    diapo: _diapoAffichee,
    reglages: _reglages,
    eglise: widget.eglise,
  );

  void _envoyerFenetre() {
    final fenetre = _fenetre;
    if (fenetre != null) unawaited(fenetre.envoyer(_etatSortie));
  }

  void _mettreDirect(BureauDiapo diapo, {int? index}) {
    final pret =
        diapo.type == BureauDiapoType.minuteur
            ? diapo.demarrerMinuteur(widget.heureFixe ?? DateTime.now())
            : diapo;
    setState(() {
      _direct = pret;
      _apercu = diapo;
      _pause = false;
      if (index != null) _indexDirect = index;
      _recents =
          [
            diapo,
            ..._recents.where(
              (d) => d.titre != diapo.titre || d.texte != diapo.texte,
            ),
          ].take(12).toList();
    });
    _envoyerFenetre();
    unawaited(_sauverCache());
  }

  void _ajouterProgramme(BureauDiapo diapo) {
    setState(() => _programme = [..._programme, diapo]);
    unawaited(_sauverCache());
  }

  void _suivant(int pas) {
    if (_pause || _programme.isEmpty) return;
    final index = (_indexDirect + pas).clamp(0, _programme.length - 1);
    _mettreDirect(_programme[index], index: index);
  }

  Future<void> _ouvrirSortie() async {
    final ecran = _ecranChoisi;
    if (ecran == null) {
      setState(
        () => _message = 'Aucun second écran détecté. Branche la télévision.',
      );
      return;
    }
    try {
      final fenetre = await ouvrirFenetreSortie(ecran, _etatSortie);
      if (!mounted) return;
      setState(() {
        _fenetre = fenetre;
        _message = 'Sortie ouverte sur ${ecran.nom}.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = 'Sortie double écran, logiciel natif seulement.',
        );
      }
    }
  }

  Future<void> _fermerSortie() async {
    await _fenetre?.fermer();
    if (mounted) setState(() => _fenetre = null);
  }

  void _pleinEcranLocal() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (context) => _SortieLocale(
              etat: _etatSortie,
              suivant: () => _suivant(1),
              precedent: () => _suivant(-1),
              noir: () => _mettreDirect(BureauDiapo.noir),
            ),
      ),
    );
  }

  KeyEventResult _clavier(FocusNode node, KeyEvent evenement) {
    if (evenement is! KeyDownEvent) return KeyEventResult.ignored;
    final touche = evenement.logicalKey;
    if (touche == LogicalKeyboardKey.arrowRight ||
        touche == LogicalKeyboardKey.arrowDown ||
        touche == LogicalKeyboardKey.space) {
      _suivant(1);
      return KeyEventResult.handled;
    }
    if (touche == LogicalKeyboardKey.arrowLeft ||
        touche == LogicalKeyboardKey.arrowUp) {
      _suivant(-1);
      return KeyEventResult.handled;
    }
    if (touche == LogicalKeyboardKey.escape ||
        touche == LogicalKeyboardKey.keyB) {
      _mettreDirect(BureauDiapo.noir);
      return KeyEventResult.handled;
    }
    if (touche == LogicalKeyboardKey.keyP) {
      setState(() => _pause = !_pause);
      _envoyerFenetre();
      return KeyEventResult.handled;
    }
    if (touche == LogicalKeyboardKey.keyL) {
      _mettreDirect(BureauDiapo.logo);
      return KeyEventResult.handled;
    }
    if (touche == LogicalKeyboardKey.enter) {
      _mettreDirect(_apercu);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: BureauCouleurs.bleu,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: BureauCouleurs.bleuFonce,
            side: const BorderSide(color: BureauCouleurs.bordure),
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _clavier,
        child: LayoutBuilder(
          builder: (context, contraintes) {
            final compact = contraintes.maxWidth < 1080;
            final gauche = compact ? 272.0 : 308.0;
            final droite = compact ? 264.0 : 292.0;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: gauche, child: _panneauSources()),
                const SizedBox(width: 12),
                Expanded(child: _panneauMoniteurs()),
                const SizedBox(width: 12),
                SizedBox(width: droite, child: _panneauProgramme()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _panneau(String titre, Widget enfant, {Widget? action}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BureauCouleurs.bordure),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 38,
            child: Row(
              children: [
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: BureauCouleurs.texte,
                    ),
                  ),
                ),
                if (action != null) action,
                const SizedBox(width: 8),
              ],
            ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          Expanded(child: enfant),
        ],
      ),
    );
  }

  Widget _segment(String libelle, bool actif, VoidCallback onTap) {
    return Material(
      color: actif ? BureauCouleurs.bleuDoux : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(
          color: actif ? BureauCouleurs.bleu : BureauCouleurs.bordure,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(
          height: 32,
          child: Center(
            child: Text(
              libelle,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color:
                    actif ? BureauCouleurs.bleuFonce : BureauCouleurs.attenue,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panneauSources() {
    const onglets = ['Bible', 'Chants', 'Annonce', 'Récents'];
    return _panneau(
      'Sources',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
            child: Row(
              children: [
                for (var i = 0; i < onglets.length; i++) ...[
                  Expanded(
                    child: _segment(onglets[i], _onglet == i, () {
                      setState(() => _onglet = i);
                    }),
                  ),
                  if (i < onglets.length - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          Expanded(
            child: switch (_onglet) {
              0 => _sourceBible(),
              1 => _sourceChants(),
              2 => _sourceAnnonces(),
              _ => _listeDiapos(_recents, vide: 'Aucun récent.'),
            },
          ),
        ],
      ),
    );
  }

  Widget _sourceBible() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _recherche,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Jean 3:16',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _chercher(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: FilledButton(
                  onPressed: _chargementBible ? null : _chercher,
                  child: const Text('Chercher', maxLines: 1, softWrap: false),
                ),
              ),
            ],
          ),
        ),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              _message,
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.rouge,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        Expanded(
          child:
              _chargementBible
                  ? const Center(child: CircularProgressIndicator())
                  : _listeDiapos(_resultats, vide: 'Aucun verset.'),
        ),
      ],
    );
  }

  Widget _listeDiapos(List<BureauDiapo> diapos, {required String vide}) {
    if (diapos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          vide,
          style: const TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      itemCount: diapos.length,
      itemBuilder: (context, i) {
        final d = diapos[i];
        final actif = d.titre == _apercu.titre && d.texte == _apercu.texte;
        return Material(
          color: actif ? BureauCouleurs.bleuDoux : Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _apercu = d),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.section.isEmpty
                              ? d.libelle
                              : '${d.libelle} · ${d.section}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: BureauCouleurs.texte,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          d.texte,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: BureauCouleurs.attenue,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ajouter au programme',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _ajouterProgramme(d),
                    icon: const Icon(Icons.playlist_add_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Envoyer en direct',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _mettreDirect(d),
                    icon: const Icon(
                      Icons.play_arrow_rounded,
                      size: 19,
                      color: BureauCouleurs.bleu,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _sourceChants() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      children: [
        TextField(
          controller: _chantTitre,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Titre du chant',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _chantParoles,
          minLines: 5,
          maxLines: 7,
          decoration: const InputDecoration(
            labelText: 'Paroles, ligne vide entre sections',
            hintText: 'Couplet 1\n…\n\nRefrain\n…',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _enregistrerChant,
                child: const Text('Enregistrer'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  final diapos = sectionsChant(
                    _chantTitre.text.trim(),
                    _chantParoles.text,
                  );
                  for (final d in diapos) {
                    _ajouterProgramme(d);
                  }
                  if (diapos.isNotEmpty) {
                    setState(() => _apercu = diapos.first);
                  }
                },
                child: const Text('Au programme'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final chant in _chants) ...[
          Text(
            chant.titre,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          for (final d in chant.diapos)
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(d.section, style: const TextStyle(fontSize: 12.5)),
                subtitle: Text(
                  d.texte,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: IconButton(
                  tooltip: 'Ajouter au programme',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _ajouterProgramme(d),
                  icon: const Icon(Icons.playlist_add_rounded, size: 18),
                ),
                onTap: () => setState(() => _apercu = d),
              ),
            ),
          const Divider(height: 18),
        ],
        if (_chants.isEmpty)
          const Text(
            'Aucun chant enregistré.',
            style: TextStyle(color: BureauCouleurs.attenue, fontSize: 13),
          ),
      ],
    );
  }

  void _enregistrerChant() {
    final titre = _chantTitre.text.trim();
    final paroles = _chantParoles.text.trim();
    if (titre.isEmpty || paroles.isEmpty) {
      setState(() => _message = 'Titre et paroles requis.');
      return;
    }
    setState(() {
      _chants = [
        BureauChant(titre: titre, paroles: paroles),
        ..._chants.where((c) => c.titre != titre),
      ];
      _message = '';
    });
    unawaited(_sauverCache());
  }

  Widget _sourceAnnonces() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      children: [
        TextField(
          controller: _annonceTitre,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Titre annonce',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _annonceTexte,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Texte annonce',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () {
                  final d = BureauDiapo(
                    type: BureauDiapoType.annonce,
                    titre: _annonceTitre.text.trim(),
                    texte: _annonceTexte.text.trim(),
                  );
                  if (d.texte.isEmpty) return;
                  _ajouterProgramme(d);
                  setState(() => _apercu = d);
                },
                child: const Text('Au programme'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  final d = BureauDiapo(
                    type: BureauDiapoType.annonce,
                    titre: _annonceTitre.text.trim(),
                    texte: _annonceTexte.text.trim(),
                  );
                  if (d.texte.isNotEmpty) _mettreDirect(d);
                },
                child: const Text('Direct'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'Minuteur',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final minutes in [2, 5, 10, 15]) ...[
              Expanded(
                child: ChoiceChip(
                  label: Text('$minutes min'),
                  selected: _minutes == minutes,
                  selectedColor: BureauCouleurs.bleuDoux,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _minutes = minutes),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () {
            final d = BureauDiapo(
              type: BureauDiapoType.minuteur,
              titre:
                  _annonceTitre.text.trim().isEmpty
                      ? 'Le culte commence bientôt'
                      : _annonceTitre.text.trim(),
              dureeSecondes: _minutes * 60,
            );
            _ajouterProgramme(d);
            setState(() => _apercu = d);
          },
          icon: const Icon(Icons.timer_rounded, size: 18),
          label: const Text('Minuteur au programme'),
        ),
      ],
    );
  }

  Widget _moniteur(String libelle, BureauDiapo diapo, Color pastille) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: pastille,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              libelle,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: BureauCouleurs.texte,
              ),
            ),
            const Spacer(),
            Text(
              diapo.libelle,
              style: const TextStyle(
                fontSize: 12,
                color: BureauCouleurs.attenue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: BureauRenduDiapo(
              diapo: diapo,
              reglages: _reglages,
              eglise: widget.eglise,
              compact: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _panneauMoniteurs() {
    return _panneau(
      'Régie',
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _moniteur('Aperçu', _apercu, _or)),
            const SizedBox(height: 12),
            Expanded(
              child: _moniteur(
                _pause ? 'Direct · pause logo' : 'Direct télévision',
                _diapoAffichee,
                BureauCouleurs.rouge,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _mettreDirect(_apercu),
                    icon: const Icon(Icons.play_arrow_rounded, size: 19),
                    label: const Text('Envoyer en direct'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleuDoux,
                    foregroundColor: BureauCouleurs.bleuFonce,
                  ),
                  tooltip: 'Précédent · flèche gauche',
                  onPressed: () => _suivant(-1),
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleuDoux,
                    foregroundColor: BureauCouleurs.bleuFonce,
                  ),
                  tooltip: 'Suivant · espace',
                  onPressed: () => _suivant(1),
                  icon: const Icon(Icons.skip_next_rounded),
                ),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleuDoux,
                    foregroundColor: BureauCouleurs.bleuFonce,
                  ),
                  tooltip: _pause ? 'Reprendre' : 'Pause logo',
                  onPressed: () {
                    setState(() => _pause = !_pause);
                    _envoyerFenetre();
                  },
                  icon: Icon(
                    _pause ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  ),
                ),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleuDoux,
                    foregroundColor: BureauCouleurs.bleuFonce,
                  ),
                  tooltip: 'Écran noir · B',
                  onPressed: () => _mettreDirect(BureauDiapo.noir),
                  icon: const Icon(Icons.tv_off_rounded),
                ),
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: BureauCouleurs.bleuDoux,
                    foregroundColor: BureauCouleurs.bleuFonce,
                  ),
                  tooltip: 'Logo église · L',
                  onPressed: () => _mettreDirect(BureauDiapo.logo),
                  icon: const Icon(Icons.church_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Flèches et espace, programme · Entrée, direct · P, pause logo · B, noir · L, logo',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: BureauCouleurs.attenue),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panneauProgramme() {
    return _panneau(
      'Programme du culte',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child:
                _programme.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Programme vide.',
                        style: TextStyle(color: BureauCouleurs.attenue),
                      ),
                    )
                    : ListView.builder(
                      itemCount: _programme.length,
                      itemBuilder: (context, i) {
                        final d = _programme[i];
                        final direct = i == _indexDirect;
                        return Material(
                          color:
                              direct
                                  ? BureauCouleurs.bleuDoux
                                  : Colors.transparent,
                          child: InkWell(
                            onTap: () => setState(() => _apercu = d),
                            onDoubleTap: () => _mettreDirect(d, index: i),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor:
                                        direct
                                            ? BureauCouleurs.bleu
                                            : BureauCouleurs.bordure,
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            direct
                                                ? Colors.white
                                                : BureauCouleurs.texte,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          d.libelle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          d.section.isEmpty
                                              ? d.texte
                                              : d.section,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: BureauCouleurs.attenue,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Monter',
                                    visualDensity: VisualDensity.compact,
                                    onPressed:
                                        i == 0 ? null : () => _deplacer(i, -1),
                                    icon: const Icon(
                                      Icons.arrow_upward_rounded,
                                      size: 16,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Descendre',
                                    visualDensity: VisualDensity.compact,
                                    onPressed:
                                        i == _programme.length - 1
                                            ? null
                                            : () => _deplacer(i, 1),
                                    icon: const Icon(
                                      Icons.arrow_downward_rounded,
                                      size: 16,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Retirer',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        _programme = [..._programme]
                                          ..removeAt(i);
                                        if (_indexDirect >= _programme.length) {
                                          _indexDirect =
                                              _programme.isEmpty
                                                  ? 0
                                                  : _programme.length - 1;
                                        }
                                      });
                                      unawaited(_sauverCache());
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
          ),
          const Divider(height: 1, color: BureauCouleurs.bordure),
          _reglagesSortie(),
        ],
      ),
    );
  }

  void _deplacer(int index, int pas) {
    setState(() {
      final liste = [..._programme];
      final item = liste.removeAt(index);
      liste.insert(index + pas, item);
      _programme = liste;
    });
    unawaited(_sauverCache());
  }

  Widget _reglagesSortie() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Sortie télévision',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (_ecrans.isEmpty)
            const Text(
              'Aucun écran détecté ici. Plein écran local disponible.',
              style: TextStyle(fontSize: 12, color: BureauCouleurs.attenue),
            )
          else
            DropdownButtonFormField<BureauEcranSortie>(
              initialValue: _ecranChoisi,
              isDense: true,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                labelText: 'Écran de sortie',
              ),
              items: [
                for (final e in _ecrans)
                  DropdownMenuItem(value: e, child: Text(e.libelle)),
              ],
              onChanged: (e) => setState(() => _ecranChoisi = e),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _fenetre == null ? _ouvrirSortie : _fermerSortie,
                  icon: Icon(
                    _fenetre == null ? Icons.tv_rounded : Icons.tv_off_rounded,
                    size: 18,
                  ),
                  label: Text(_fenetre == null ? 'Sortie' : 'Fermer'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pleinEcranLocal,
                  icon: const Icon(Icons.fullscreen_rounded, size: 18),
                  label: const Text(
                    'Plein écran',
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Taille',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              Expanded(
                child: Slider(
                  activeColor: BureauCouleurs.bleu,
                  thumbColor: BureauCouleurs.bleu,
                  value: _reglages.taille,
                  min: 0.7,
                  max: 1.6,
                  divisions: 18,
                  onChanged: (v) {
                    setState(() => _reglages = _reglages.copie(taille: v));
                    _envoyerFenetre();
                  },
                  onChangeEnd: (_) => unawaited(_sauverCache()),
                ),
              ),
              Text(
                '${(_reglages.taille * 100).round()} %',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          Row(
            children: [
              for (final fond in BureauFondProjection.values) ...[
                Expanded(
                  child: _segment(
                    switch (fond) {
                      BureauFondProjection.nuit => 'Nuit',
                      BureauFondProjection.blanc => 'Blanc',
                      BureauFondProjection.bleu => 'Bleu',
                    },
                    _reglages.fond == fond &&
                        _reglages.contraste !=
                            BureauContrasteProjection.orSurNuit,
                    () {
                      setState(
                        () =>
                            _reglages = _reglages.copie(
                              fond: fond,
                              contraste:
                                  fond == BureauFondProjection.blanc
                                      ? BureauContrasteProjection.nuitSurBlanc
                                      : BureauContrasteProjection.blancSurNuit,
                            ),
                      );
                      _envoyerFenetre();
                      unawaited(_sauverCache());
                    },
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: _segment(
                  'Or',
                  _reglages.contraste == BureauContrasteProjection.orSurNuit,
                  () {
                    setState(
                      () =>
                          _reglages = _reglages.copie(
                            fond: BureauFondProjection.nuit,
                            contraste: BureauContrasteProjection.orSurNuit,
                          ),
                    );
                    _envoyerFenetre();
                    unawaited(_sauverCache());
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sortie plein écran sur cet écran, Échap pour revenir.
class _SortieLocale extends StatefulWidget {
  const _SortieLocale({
    required this.etat,
    required this.suivant,
    required this.precedent,
    required this.noir,
  });
  final BureauEtatSortie etat;
  final VoidCallback suivant;
  final VoidCallback precedent;
  final VoidCallback noir;

  @override
  State<_SortieLocale> createState() => _SortieLocaleState();
}

class _SortieLocaleState extends State<_SortieLocale> {
  late BureauDiapo _diapo = widget.etat.diapo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, evenement) {
          if (evenement is! KeyDownEvent) return KeyEventResult.ignored;
          final touche = evenement.logicalKey;
          if (touche == LogicalKeyboardKey.escape) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.arrowRight ||
              touche == LogicalKeyboardKey.space) {
            widget.suivant();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.arrowLeft) {
            widget.precedent();
            return KeyEventResult.handled;
          }
          if (touche == LogicalKeyboardKey.keyB) {
            setState(() => _diapo = BureauDiapo.noir);
            widget.noir();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          onTap: widget.suivant,
          child: BureauRenduDiapo(
            diapo: _diapo,
            reglages: widget.etat.reglages,
            eglise: widget.etat.eglise,
          ),
        ),
      ),
    );
  }
}
