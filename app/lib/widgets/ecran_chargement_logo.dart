import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../config/app_theme.dart';

/// Écran de chargement d'entrée (lot 6, demande d'Axel le
/// 13 décembre 2026) : animation du logo pro transparent, intact,
/// dans l'esprit d'une intro After Effects, en Flutter natif,
/// sans vidéo.
///
/// Déroulé, sobre et court : la colombe entre en fondu, échelle
/// douce et légère montée, le halo bleu apparaît derrière le
/// globe, les arcs se dessinent autour du logo, puis le nom et la
/// devise arrivent. Entrée de 1,6 seconde, ensuite une pulsation
/// légère en boucle pendant l'attente (échelle et halo).
///
/// Réduction des animations : si le système demande de les
/// réduire (MediaQuery.disableAnimations), tout s'affiche
/// directement dans l'état final, statique, sans boucle.
///
/// Aucun élément du logo n'est retiré ni retouché : l'image
/// `assets/logo-e-system-pro-transparent.png` est affichée telle
/// quelle, les arcs et le halo vivent autour d'elle.
class EcranChargementLogo extends StatefulWidget {
  const EcranChargementLogo({super.key});

  /// Durée de l'entrée, avant la pulsation d'attente.
  static const Duration dureeEntree = Duration(milliseconds: 1600);

  /// Durée d'un aller de la pulsation d'attente.
  static const Duration dureePulsation = Duration(milliseconds: 1800);

  static const String assetLogo = 'assets/logo-e-system-pro-transparent.png';

  @override
  State<EcranChargementLogo> createState() => _EcranChargementLogoState();
}

class _EcranChargementLogoState extends State<EcranChargementLogo>
    with TickerProviderStateMixin {
  late final AnimationController _entree;
  late final AnimationController _pulsation;
  bool _demarre = false;
  bool _reduit = false;

  @override
  void initState() {
    super.initState();
    _entree = AnimationController(
      vsync: this,
      duration: EcranChargementLogo.dureeEntree,
    )..addStatusListener((statut) {
      // Entrée terminée : la pulsation légère prend le relais
      // pendant l'attente, en boucle aller retour.
      if (statut == AnimationStatus.completed && !_reduit) {
        _pulsation.repeat(reverse: true);
      }
    });
    _pulsation = AnimationController(
      vsync: this,
      duration: EcranChargementLogo.dureePulsation,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduit = MediaQuery.disableAnimationsOf(context);
    if (_reduit) {
      // État final statique, aucune boucle.
      _entree.stop();
      _pulsation.stop();
      _entree.value = 1;
      _pulsation.value = 0;
    } else if (!_demarre) {
      _demarre = true;
      _entree.forward();
    }
  }

  @override
  void dispose() {
    _entree.dispose();
    _pulsation.dispose();
    super.dispose();
  }

  double _intervalle(double t, double debut, double fin, Curve courbe) {
    final brut = ((t - debut) / (fin - debut)).clamp(0.0, 1.0);
    return courbe.transform(brut);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: Semantics(
        label: 'Chargement ${AppConfig.appName}',
        child: Center(
          child: LayoutBuilder(
            builder: (context, contraintes) {
              final cote = math.min(272.0, contraintes.maxWidth - 48);
              return AnimatedBuilder(
                animation: Listenable.merge([_entree, _pulsation]),
                builder: (context, _) {
                  final t = _entree.value;
                  final p = _pulsation.value;
                  // Colombe : fondu, échelle douce, légère montée.
                  final opaciteLogo = _intervalle(t, 0, 0.55, Curves.easeOut);
                  final echelleEntree =
                      0.86 + 0.14 * _intervalle(t, 0, 0.8, Curves.easeOutCubic);
                  final montee =
                      18 * (1 - _intervalle(t, 0, 0.7, Curves.easeOutCubic));
                  // Pulsation d'attente : très légère, échelle et halo.
                  final echelle = echelleEntree * (1 + 0.015 * p);
                  final halo =
                      _intervalle(t, 0.15, 0.9, Curves.easeOut) *
                      (0.55 + 0.25 * p);
                  // Arcs dessinés autour du logo, après son entrée.
                  final arcs = _intervalle(t, 0.25, 1, Curves.easeInOut);
                  // Nom et devise en fin d'entrée.
                  final texte = _intervalle(t, 0.55, 1, Curves.easeOut);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: cote,
                        height: cote,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              key: const Key('arcs-chargement'),
                              size: Size.square(cote),
                              painter: _PeintreArcsHalo(
                                progressionArcs: arcs,
                                intensiteHalo: halo,
                              ),
                            ),
                            Transform.translate(
                              offset: Offset(0, montee),
                              child: Transform.scale(
                                scale: echelle,
                                child: Opacity(
                                  key: const Key('logo-chargement'),
                                  opacity: opaciteLogo,
                                  child: Image.asset(
                                    EcranChargementLogo.assetLogo,
                                    width: cote * 0.72,
                                    height: cote * 0.72,
                                    fit: BoxFit.contain,
                                    errorBuilder:
                                        (_, _, _) => Icon(
                                          Icons.church_outlined,
                                          size: cote * 0.4,
                                          color: PaletteEsc.bleu,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: texte,
                        child: Transform.translate(
                          offset: Offset(0, 10 * (1 - texte)),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                AppConfig.appName,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: PaletteEsc.bleu,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                AppConfig.appSlogan,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  color: PaletteEsc.texteSecondaire,
                                ),
                              ),
                              const SizedBox(height: 20),
                              _PointsAttente(
                                visible: texte,
                                phase: p,
                                anime: !_reduit,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Trois points discrets pendant l'attente. Statiques quand les
/// animations sont réduites.
class _PointsAttente extends StatelessWidget {
  final double visible;
  final double phase;
  final bool anime;

  const _PointsAttente({
    required this.visible,
    required this.phase,
    required this.anime,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: visible,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: PaletteEsc.bleu.withValues(
                  alpha:
                      anime
                          ? 0.25 +
                              0.75 *
                                  (1 - (phase * 2 - i * 0.5).abs()).clamp(
                                    0.0,
                                    1.0,
                                  )
                          : 0.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Halo bleu doux derrière le globe et trois arcs qui se
/// dessinent autour du logo intact, dans les bleus du logo.
class _PeintreArcsHalo extends CustomPainter {
  final double progressionArcs;
  final double intensiteHalo;

  const _PeintreArcsHalo({
    required this.progressionArcs,
    required this.intensiteHalo,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final rayonMax = size.width / 2;

    // Halo : dégradé radial bleu, fondu vers le blanc.
    if (intensiteHalo > 0) {
      final peintureHalo =
          Paint()
            ..shader = RadialGradient(
              colors: [
                PaletteEsc.bleu.withValues(alpha: 0.22 * intensiteHalo),
                PaletteEsc.bleu.withValues(alpha: 0.08 * intensiteHalo),
                PaletteEsc.bleu.withValues(alpha: 0),
              ],
              stops: const [0, 0.55, 1],
            ).createShader(Rect.fromCircle(center: centre, radius: rayonMax));
      canvas.drawCircle(centre, rayonMax, peintureHalo);
    }

    if (progressionArcs <= 0) return;

    // Trois arcs concentriques, départs et longueurs décalés,
    // dessinés progressivement, bouts arrondis.
    final arcs = <(double, double, double, double, Color)>[
      // (rayon relatif, départ rad, longueur rad, épaisseur, couleur)
      (0.94, -math.pi * 0.72, math.pi * 1.15, 3.5, PaletteEsc.bleu),
      (
        0.85,
        math.pi * 0.18,
        math.pi * 0.95,
        2.8,
        PaletteEsc.bleu.withValues(alpha: 0.75),
      ),
      (
        0.76,
        -math.pi * 0.15,
        math.pi * 0.7,
        2.2,
        PaletteEsc.bleu.withValues(alpha: 0.55),
      ),
    ];
    for (final (rayonRelatif, depart, longueur, epaisseur, couleur) in arcs) {
      final peinture =
          Paint()
            ..color = couleur.withValues(
              alpha: (couleur.a * progressionArcs).clamp(0.0, 1.0),
            )
            ..style = PaintingStyle.stroke
            ..strokeWidth = epaisseur
            ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: rayonMax * rayonRelatif),
        depart,
        longueur * progressionArcs,
        false,
        peinture,
      );
    }
  }

  @override
  bool shouldRepaint(_PeintreArcsHalo ancien) =>
      ancien.progressionArcs != progressionArcs ||
      ancien.intensiteHalo != intensiteHalo;
}
