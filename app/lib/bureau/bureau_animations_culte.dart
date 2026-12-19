import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bureau_palette_eglise.dart';
import 'bureau_projection_modele.dart';

/// Animations des treize temps du culte, copie maquette
/// validée. Palette église, défaut bleu blanc, logo intact.
/// Lecture, Pause, Rejouer, Douce, Normale, Animé, Fixe
/// sont pilotés par les réglages régie.

/// Sous-titre maquette de chaque temps.
String sousTitreMomentCulte(String moment) => switch (moment) {
  'Bienvenue' => 'Nous sommes heureux de vous accueillir',
  'Louange' => 'Chantons ensemble',
  'Adoration' => 'Nos cœurs devant Dieu',
  'Prière' => 'Parlons à Dieu',
  'Lecture' => 'Écoutons la Parole',
  'Prédication' => 'Recevons l’enseignement',
  'Témoignage' => 'Ce que Dieu a fait',
  'Annonces' => 'Les informations du jour',
  'Offrande' => 'Donnons avec joie',
  'Sainte Cène' => 'À la table du Seigneur',
  'Baptême' => 'Une vie nouvelle',
  'Bénédiction' => 'Que Dieu vous bénisse',
  'Au revoir' => 'À très bientôt',
  _ => '',
};

class BureauAnimationMoment extends StatefulWidget {
  const BureauAnimationMoment({
    super.key,
    required this.moment,
    required this.lecture,
    required this.douce,
    required this.fondAnime,
    required this.rejouer,
    this.reglages = const BureauReglagesProjection(),
  });

  final String moment;
  final bool lecture;
  final bool douce;
  final bool fondAnime;
  final int rejouer;
  final BureauReglagesProjection reglages;

  @override
  State<BureauAnimationMoment> createState() => _BureauAnimationMomentState();
}

class _BureauAnimationMomentState extends State<BureauAnimationMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controleur = AnimationController(
    vsync: this,
    duration: _duree,
  );

  Duration get _duree => Duration(seconds: widget.douce ? 14 : 8);

  bool get _actif => widget.fondAnime && widget.lecture;

  @override
  void initState() {
    super.initState();
    if (_actif) _controleur.repeat();
  }

  @override
  void didUpdateWidget(BureauAnimationMoment ancien) {
    super.didUpdateWidget(ancien);
    if (widget.douce != ancien.douce) {
      _controleur.duration = _duree;
    }
    if (widget.rejouer != ancien.rejouer) {
      _controleur.value = 0;
    }
    if (_actif) {
      if (!_controleur.isAnimating) _controleur.repeat();
    } else {
      _controleur.stop();
    }
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduit = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return AnimatedBuilder(
      animation: _controleur,
      builder: (context, _) {
        final phase = (!widget.fondAnime || reduit) ? 0.32 : _controleur.value;
        return CustomPaint(
          key: ValueKey('animation-moment-${widget.moment}'),
          painter: _PeintreMoment(
            widget.moment,
            phase,
            paletteEglise(widget.reglages),
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _PeintreMoment extends CustomPainter {
  _PeintreMoment(this.moment, this.phase, this.palette);

  final String moment;
  final double phase;
  final BureauPaletteEgliseSpec palette;

  Color get _ciel => palette.accentClair;
  Color get _glace => palette.texteDoux;
  Color get _bleu => palette.accentClair;
  Color get _bleuProfond => palette.accent;
  Color get _blancDoux => palette.texte;

  double get _t => phase * math.pi * 2;
  double _sin(double decalage) => math.sin(_t + decalage);
  double _cycle(double decalage) => (phase + decalage) % 1.0;

  Paint _trait(Color couleur, double epaisseur, [double opacite = 1]) =>
      Paint()
        ..color = couleur.withValues(alpha: opacite)
        ..style = PaintingStyle.stroke
        ..strokeWidth = epaisseur
        ..strokeCap = StrokeCap.round;

  Paint _plein(Color couleur, [double opacite = 1]) =>
      Paint()..color = couleur.withValues(alpha: opacite);

  @override
  void paint(Canvas canvas, Size size) {
    _halo(canvas, size);
    _etoiles(canvas, size);
    _coins(canvas, size);
    // Motif maquette 420 x 300, centré, moitié haute.
    final largeur = math.min(size.width * 0.44, size.height * 0.96);
    final hauteur = largeur * 300 / 420;
    final origine = Offset((size.width - largeur) / 2, size.height * 0.045);
    canvas.save();
    canvas.translate(origine.dx, origine.dy);
    canvas.scale(largeur / 420, hauteur / 300);
    switch (moment) {
      case 'Bienvenue':
        _bienvenue(canvas);
      case 'Louange':
        _louange(canvas);
      case 'Adoration':
        _adoration(canvas);
      case 'Prière':
        _priere(canvas);
      case 'Lecture':
        _lecture(canvas);
      case 'Prédication':
        _predication(canvas);
      case 'Témoignage':
        _temoignage(canvas);
      case 'Annonces':
        _annonces(canvas);
      case 'Offrande':
        _offrande(canvas);
      case 'Sainte Cène':
        _sainteCene(canvas);
      case 'Baptême':
        _bapteme(canvas);
      case 'Bénédiction':
        _benediction(canvas);
      case 'Au revoir':
        _auRevoir(canvas);
    }
    canvas.restore();
  }

  void _halo(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height * 0.34);
    final rayon = size.width * 0.46;
    canvas.drawCircle(
      centre,
      rayon,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _ciel.withValues(alpha: 0.30 + 0.08 * _sin(0)),
            _ciel.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: centre, radius: rayon)),
    );
  }

  void _etoiles(Canvas canvas, Size size) {
    const points = [
      (0.06, 0.12),
      (0.14, 0.30),
      (0.88, 0.16),
      (0.94, 0.38),
      (0.24, 0.08),
      (0.76, 0.09),
      (0.04, 0.58),
      (0.96, 0.64),
      (0.34, 0.16),
      (0.66, 0.20),
    ];
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final opacite = 0.25 + 0.35 * (0.5 + 0.5 * _sin(i * 0.9));
      canvas.drawCircle(
        Offset(size.width * p.$1, size.height * p.$2),
        math.max(1.6, size.width * 0.0022),
        _plein(_glace, opacite),
      );
    }
  }

  void _coins(Canvas canvas, Size size) {
    final m = size.width * 0.024;
    final l = size.width * 0.032;
    final p = _trait(Colors.white, math.max(1.6, size.width * 0.0028), 0.28);
    for (final (x, y, sx, sy) in [
      (m, m, 1.0, 1.0),
      (size.width - m, m, -1.0, 1.0),
      (m, size.height - m, 1.0, -1.0),
      (size.width - m, size.height - m, -1.0, -1.0),
    ]) {
      canvas.drawLine(Offset(x, y), Offset(x + l * sx, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + l * sy), p);
    }
  }

  void _particules(
    Canvas canvas,
    List<(double, double, double)> liste, {
    bool montent = true,
  }) {
    for (var i = 0; i < liste.length; i++) {
      final p = liste[i];
      final c = _cycle(i * 0.17);
      final dy = montent ? 26 - 90 * c : -30 + 88 * c;
      final opacite = (c < 0.25 ? c / 0.25 : (1 - c) / 0.75).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(p.$1, p.$2 + dy),
        p.$3,
        _plein(_glace, 0.85 * opacite),
      );
    }
  }

  void _rayons(
    Canvas canvas,
    Offset centre,
    double r1,
    double r2,
    List<double> angles,
    Color couleur,
    double epaisseur,
  ) {
    final rotation = phase * math.pi * 2 / 6;
    for (final a in angles) {
      final angle = a + rotation * 0.12;
      canvas.drawLine(
        centre + Offset(math.cos(angle) * r1, math.sin(angle) * r1),
        centre + Offset(math.cos(angle) * r2, math.sin(angle) * r2),
        _trait(couleur, epaisseur, 0.8),
      );
    }
  }

  void _bienvenue(Canvas canvas) {
    _rayons(
      canvas,
      const Offset(210, 218),
      128,
      158,
      [-2.6, -2.0, -1.57, -1.14, -0.54],
      _ciel,
      5,
    );
    for (final (r, c, o) in [(114.0, _bleu, 0.55), (88.0, _glace, 0.8)]) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(210, 218), radius: r),
        math.pi,
        math.pi,
        false,
        _trait(c, 4, o),
      );
    }
    final respire = 1 + 0.035 * _sin(0);
    canvas.save();
    canvas.translate(210, 218);
    canvas.scale(respire);
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 62),
      math.pi,
      math.pi,
      true,
      _plein(_ciel),
    );
    canvas.restore();
    canvas.drawLine(
      const Offset(52, 218),
      const Offset(368, 218),
      _trait(Colors.white, 4, 0.85),
    );
    canvas.drawLine(
      const Offset(96, 242),
      const Offset(324, 242),
      _trait(_bleu, 4, 0.5),
    );
    _particules(canvas, [(120, 150, 4), (300, 140, 5), (210, 84, 4)]);
  }

  void _louange(Canvas canvas) {
    const hauteurs = [
      70.0,
      116.0,
      88.0,
      150.0,
      104.0,
      168.0,
      92.0,
      132.0,
      76.0,
    ];
    for (var i = 0; i < hauteurs.length; i++) {
      final facteur = 0.55 + 0.45 * (0.5 + 0.5 * _sin(i * 0.85));
      final h = hauteurs[i] * facteur;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(66 + i * 34, 238 - h, 18, h),
          const Radius.circular(9),
        ),
        _plein(i.isOdd ? _bleu : _ciel),
      );
    }
    _note(canvas, const Offset(116, 72), _glace, _sin(0) * 6);
    _note(canvas, const Offset(312, 58), Colors.white, _sin(2) * 6);
    canvas.drawLine(
      const Offset(48, 250),
      const Offset(372, 250),
      _trait(Colors.white, 4, 0.5),
    );
  }

  void _note(Canvas canvas, Offset o, Color couleur, double dy) {
    canvas.save();
    canvas.translate(o.dx, o.dy + dy);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 26, height: 18),
      _plein(couleur),
    );
    canvas.drawRect(const Rect.fromLTWH(10, -46, 5, 48), _plein(couleur));
    final chemin =
        Path()
          ..moveTo(10, -46)
          ..quadraticBezierTo(34, -42, 32, -22)
          ..quadraticBezierTo(22, -35, 10, -35)
          ..close();
    canvas.drawPath(chemin, _plein(couleur));
    canvas.restore();
  }

  void _adoration(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final c = _cycle(i / 3);
      canvas.drawCircle(
        const Offset(210, 150),
        118 * (0.72 + 0.4 * c),
        _trait([_ciel, _bleu, _glace][i], 3, 0.85 * (1 - c)),
      );
    }
    canvas.drawCircle(
      const Offset(210, 150),
      82,
      _trait(Colors.white, 2, 0.35),
    );
    canvas.save();
    canvas.translate(210, 210);
    canvas.scale(1 + 0.04 * _sin(0), 1 + 0.07 * _sin(1));
    canvas.translate(-210, -210);
    final flamme =
        Path()
          ..moveTo(210, 66)
          ..cubicTo(238, 108, 252, 132, 252, 168)
          ..arcToPoint(
            const Offset(168, 168),
            radius: const Radius.circular(42),
          )
          ..cubicTo(168, 132, 184, 108, 210, 66)
          ..close();
    canvas.drawPath(flamme, _plein(_ciel));
    final coeur =
        Path()
          ..moveTo(210, 122)
          ..cubicTo(226, 146, 232, 158, 232, 178)
          ..arcToPoint(
            const Offset(188, 178),
            radius: const Radius.circular(22),
          )
          ..cubicTo(188, 158, 196, 144, 210, 122)
          ..close();
    canvas.drawPath(coeur, _plein(Colors.white));
    canvas.restore();
    _particules(canvas, [(110, 96, 4), (312, 92, 4), (92, 196, 3)]);
  }

  void _priere(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final x = 168.0 + i * 42;
      final chemin =
          Path()
            ..moveTo(x, 236)
            ..cubicTo(x - 18, 190, x + 18, 160, x, 112)
            ..cubicTo(x - 12, 80, x + 4, 56, x - 2, 28);
      _pointilles(canvas, chemin, [_glace, Colors.white, _bleu][i]);
    }
    for (final (y, c, o) in [(268.0, _ciel, 1.0), (282.0, _bleu, 0.75)]) {
      final arc =
          Path()
            ..moveTo(96, y)
            ..cubicTo(130, y - 42, 168, y - 24, 210, y - 24)
            ..cubicTo(252, y - 24, 290, y - 42, 324, y);
      canvas.drawPath(arc, _trait(c, 7, o));
    }
    _particules(canvas, [(140, 190, 4), (210, 170, 5), (282, 190, 4)]);
  }

  void _pointilles(Canvas canvas, Path chemin, Color couleur) {
    final metrique = chemin.computeMetrics().first;
    var distance = (phase * 64) % 16;
    while (distance < metrique.length) {
      final segment = metrique.extractPath(distance, distance + 7);
      canvas.drawPath(segment, _trait(couleur, 4, 0.85));
      distance += 16;
    }
  }

  void _livre(Canvas canvas, double haut, {bool pageAnimee = false}) {
    final gauche =
        Path()
          ..moveTo(210, haut)
          ..cubicTo(168, haut - 24, 118, haut - 28, 74, haut - 12)
          ..lineTo(74, haut + 110)
          ..cubicTo(118, haut + 94, 168, haut + 98, 210, haut + 122)
          ..close();
    final droite =
        Path()
          ..moveTo(210, haut)
          ..cubicTo(252, haut - 24, 302, haut - 28, 346, haut - 12)
          ..lineTo(346, haut + 110)
          ..cubicTo(302, haut + 94, 252, haut + 98, 210, haut + 122)
          ..close();
    canvas.drawPath(gauche, _plein(_blancDoux));
    canvas.drawPath(droite, _plein(const Color(0xFFE8F0FF)));
    if (pageAnimee) {
      final f = 0.5 + 0.5 * _sin(0);
      canvas.save();
      canvas.translate(210, 0);
      canvas.scale(1 - 0.72 * f, 1);
      canvas.translate(-210, 0);
      canvas.drawPath(droite, _plein(_glace, 0.55 + 0.35 * f));
      canvas.restore();
    }
    final lignes = _trait(const Color(0xFF33507F), 5, 0.6);
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        Offset(98, haut + 14 + i * 26),
        Offset(184, haut + 26 + i * 26),
        lignes,
      );
      canvas.drawLine(
        Offset(238, haut + 26 + i * 26),
        Offset(322, haut + 14 + i * 26),
        lignes,
      );
    }
    canvas.drawLine(
      Offset(210, haut),
      Offset(210, haut + 122),
      _trait(_ciel, 5),
    );
  }

  void _lecture(Canvas canvas) {
    final faisceau =
        Path()
          ..moveTo(210, 18)
          ..lineTo(150, 150)
          ..lineTo(270, 150)
          ..close();
    canvas.drawPath(
      faisceau,
      _plein(_glace, 0.22 + 0.16 * (0.5 + 0.5 * _sin(0))),
    );
    _livre(canvas, 128, pageAnimee: true);
    _particules(canvas, [(150, 84, 4), (272, 78, 4), (210, 52, 5)]);
  }

  void _predication(Canvas canvas) {
    final faisceau =
        Path()
          ..moveTo(186, 10)
          ..lineTo(234, 10)
          ..lineTo(318, 236)
          ..lineTo(102, 236)
          ..close();
    canvas.drawPath(
      faisceau,
      _plein(_glace, 0.24 + 0.16 * (0.5 + 0.5 * _sin(0))),
    );
    canvas.drawCircle(
      const Offset(210, 26),
      15,
      _plein(_ciel, 0.6 + 0.4 * (0.5 + 0.5 * _sin(2))),
    );
    canvas.save();
    canvas.translate(0, 68);
    canvas.scale(0.82, 0.72);
    canvas.translate(46, 0);
    _livre(canvas, 128);
    canvas.restore();
    _particules(canvas, [
      (176, 120, 4),
      (238, 96, 3),
      (210, 156, 4),
    ], montent: false);
  }

  void _coeur(
    Canvas canvas,
    Offset centre,
    double taille,
    Color couleur, [
    double opacite = 1,
  ]) {
    final s = taille;
    final chemin =
        Path()
          ..moveTo(centre.dx, centre.dy + s * 0.9)
          ..cubicTo(
            centre.dx - s * 1.5,
            centre.dy - s * 0.2,
            centre.dx - s * 0.9,
            centre.dy - s * 1.2,
            centre.dx - s * 0.45,
            centre.dy - s * 1.2,
          )
          ..cubicTo(
            centre.dx - s * 0.15,
            centre.dy - s * 1.2,
            centre.dx,
            centre.dy - s * 0.95,
            centre.dx,
            centre.dy - s * 0.7,
          )
          ..cubicTo(
            centre.dx,
            centre.dy - s * 0.95,
            centre.dx + s * 0.15,
            centre.dy - s * 1.2,
            centre.dx + s * 0.45,
            centre.dy - s * 1.2,
          )
          ..cubicTo(
            centre.dx + s * 0.9,
            centre.dy - s * 1.2,
            centre.dx + s * 1.5,
            centre.dy - s * 0.2,
            centre.dx,
            centre.dy + s * 0.9,
          )
          ..close();
    canvas.drawPath(chemin, _plein(couleur, opacite));
  }

  void _temoignage(Canvas canvas) {
    final chemin =
        Path()
          ..moveTo(52, 258)
          ..cubicTo(120, 258, 118, 188, 186, 188)
          ..cubicTo(254, 188, 250, 118, 318, 112);
    _pointilles(canvas, chemin, _ciel);
    canvas.drawCircle(const Offset(52, 258), 9, _plein(_bleu));
    canvas.drawCircle(const Offset(186, 188), 9, _plein(_glace));
    final dy = _sin(0) * 6;
    canvas.save();
    canvas.translate(0, dy);
    final bulle =
        Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(260, 30, 128, 84),
              const Radius.circular(16),
            ),
          )
          ..moveTo(288, 114)
          ..lineTo(288, 140)
          ..lineTo(314, 114)
          ..close();
    canvas.drawPath(bulle, _plein(_blancDoux));
    _coeur(canvas, const Offset(324, 74), 20, _ciel);
    canvas.restore();
    _particules(canvas, [(96, 150, 4), (250, 240, 4), (150, 96, 3)]);
  }

  void _annonces(Canvas canvas) {
    final dy = _sin(0) * 5;
    canvas.save();
    canvas.translate(0, dy);
    final cone =
        Path()
          ..moveTo(84, 128)
          ..lineTo(238, 64)
          ..lineTo(238, 226)
          ..lineTo(84, 176)
          ..close();
    canvas.drawPath(cone, _plein(_ciel));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(58, 122, 34, 62),
        const Radius.circular(12),
      ),
      _plein(_blancDoux),
    );
    final poignee =
        Path()
          ..moveTo(118, 182)
          ..lineTo(136, 248)
          ..quadraticBezierTo(150, 262, 164, 242)
          ..lineTo(150, 190)
          ..close();
    canvas.drawPath(poignee, _plein(_bleu));
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(238, 145), width: 32, height: 162),
      _plein(_glace),
    );
    canvas.restore();
    for (var i = 0; i < 3; i++) {
      final c = _cycle(i / 3);
      final r = 52.0 + i * 34 + 14 * c;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(238, 145), radius: r),
        -0.9,
        1.8,
        false,
        _trait([Colors.white, _bleu, _glace][i], 8, 0.9 * (1 - c * 0.7)),
      );
    }
  }

  void _offrande(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final c = _cycle(i / 3);
      final x = [210.0, 146.0, 276.0][i];
      _coeur(
        canvas,
        Offset(x, 150 - 70 * c),
        17,
        [_ciel, _glace, _bleu][i],
        (1 - c).clamp(0.15, 1.0),
      );
    }
    final panier =
        Path()
          ..moveTo(104, 176)
          ..lineTo(316, 176)
          ..lineTo(292, 260)
          ..quadraticBezierTo(288, 272, 276, 272)
          ..lineTo(144, 272)
          ..quadraticBezierTo(132, 272, 128, 260)
          ..close();
    canvas.drawPath(panier, _plein(_bleuProfond));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(92, 158, 236, 26),
        const Radius.circular(13),
      ),
      _plein(_ciel),
    );
    final stries = _trait(const Color(0xFF12325E), 6, 0.8);
    canvas.drawLine(const Offset(150, 192), const Offset(160, 258), stries);
    canvas.drawLine(const Offset(210, 192), const Offset(210, 262), stries);
    canvas.drawLine(const Offset(270, 192), const Offset(260, 258), stries);
    canvas.drawLine(const Offset(118, 222), const Offset(302, 222), stries);
  }

  void _sainteCene(Canvas canvas) {
    final c = _cycle(0);
    canvas.drawCircle(
      const Offset(210, 140),
      112 * (0.9 + 0.18 * c),
      _trait(_ciel, 3, 0.8 * (1 - c)),
    );
    canvas.drawCircle(const Offset(210, 140), 92, _trait(Colors.white, 2, 0.3));
    final dy = _sin(0) * 5;
    canvas.save();
    canvas.translate(0, dy);
    final coupe =
        Path()
          ..moveTo(158, 62)
          ..lineTo(262, 62)
          ..cubicTo(262, 114, 240, 146, 210, 146)
          ..cubicTo(180, 146, 158, 114, 158, 62)
          ..close();
    canvas.drawPath(coupe, _plein(_ciel));
    final vin =
        Path()
          ..moveTo(168, 76)
          ..lineTo(252, 76)
          ..cubicTo(250, 112, 236, 132, 210, 132)
          ..cubicTo(184, 132, 170, 112, 168, 76)
          ..close();
    canvas.drawPath(vin, _plein(const Color(0xFF1D4ED8)));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(202, 146, 16, 58),
        const Radius.circular(7),
      ),
      _plein(_ciel),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(210, 216), width: 104, height: 24),
      _plein(_glace),
    );
    canvas.restore();
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(104, 232), width: 104, height: 52),
      _plein(const Color(0xFFEAF3FF)),
    );
    final traits = _trait(_ciel, 5);
    canvas.drawLine(const Offset(82, 220), const Offset(94, 234), traits);
    canvas.drawLine(const Offset(106, 216), const Offset(118, 230), traits);
    for (final o in [
      const Offset(316, 206),
      const Offset(340, 220),
      const Offset(306, 230),
      const Offset(328, 244),
    ]) {
      canvas.drawCircle(o, 14, _plein(const Color(0xFF2563EB)));
    }
    _particules(canvas, [(140, 80, 4), (286, 74, 4), (210, 36, 4)]);
  }

  void _bapteme(Canvas canvas) {
    final dy = _sin(0) * 6;
    canvas.save();
    canvas.translate(0, dy);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(210, 104), width: 104, height: 60),
      _plein(_blancDoux),
    );
    canvas.drawCircle(const Offset(258, 84), 17, _plein(_blancDoux));
    final bec =
        Path()
          ..moveTo(272, 80)
          ..lineTo(298, 86)
          ..lineTo(274, 96)
          ..close();
    canvas.drawPath(bec, _plein(_ciel));
    final aile =
        Path()
          ..moveTo(196, 92)
          ..cubicTo(176, 48, 138, 34, 104, 44)
          ..cubicTo(128, 76, 158, 98, 196, 104)
          ..close();
    canvas.drawPath(aile, _plein(const Color(0xFFDBEAFE)));
    final queue =
        Path()
          ..moveTo(162, 118)
          ..lineTo(104, 146)
          ..lineTo(150, 152)
          ..lineTo(118, 176)
          ..lineTo(176, 140)
          ..close();
    canvas.drawPath(queue, _plein(const Color(0xFFDBEAFE)));
    canvas.restore();
    final faisceau =
        Path()
          ..moveTo(196, 128)
          ..lineTo(224, 128)
          ..lineTo(252, 216)
          ..lineTo(168, 216)
          ..close();
    canvas.drawPath(faisceau, _plein(_glace, 0.3));
    for (var i = 0; i < 3; i++) {
      final y = 226.0 + i * 28;
      final decalage = _sin(i * 1.4) * 14;
      final vague = Path()..moveTo(-20 + decalage, y);
      for (var x = 0; x < 7; x++) {
        vague.relativeQuadraticBezierTo(35, -22, 70, 0);
      }
      canvas.drawPath(
        vague,
        _trait([_bleu, _ciel, _glace][i], 8, 0.95 - i * 0.1),
      );
    }
    _particules(canvas, [(150, 168, 4), (272, 162, 4)], montent: false);
  }

  void _benediction(Canvas canvas) {
    _rayons(
      canvas,
      const Offset(210, 122),
      62,
      104,
      [-2.6, -2.0, -1.57, -1.14, -0.54],
      _ciel,
      6,
    );
    final respire = 1 + 0.04 * _sin(0);
    canvas.drawCircle(const Offset(210, 122), 46 * respire, _plein(_ciel));
    canvas.drawCircle(const Offset(210, 122), 32 * respire, _plein(_glace));
    for (final (y, c, o) in [(262.0, Colors.white, 1.0), (282.0, _bleu, 0.8)]) {
      final arc =
          Path()
            ..moveTo(84, y)
            ..cubicTo(128, y - 46, 168, y - 26, 210, y - 26)
            ..cubicTo(252, y - 26, 292, y - 46, 336, y);
      canvas.drawPath(arc, _trait(c, 8, o));
    }
    _particules(canvas, [
      (128, 150, 4),
      (292, 150, 4),
      (210, 180, 4),
    ], montent: false);
  }

  void _auRevoir(Canvas canvas) {
    final dx = _sin(0) * 16;
    final oiseau = _trait(Colors.white, 5);
    for (final (x, y, s) in [(96.0, 74.0, 28.0), (262.0, 52.0, 22.0)]) {
      final chemin =
          Path()
            ..moveTo(x + dx, y)
            ..quadraticBezierTo(x + dx + s / 2, y - s / 2, x + dx + s, y)
            ..quadraticBezierTo(x + dx + s * 1.5, y - s / 2, x + dx + s * 2, y);
      canvas.drawPath(chemin, oiseau);
    }
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(210, 224), radius: 100),
      math.pi,
      math.pi,
      false,
      _trait(_glace, 4, 0.7),
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(210, 224), radius: 58),
      math.pi,
      math.pi,
      true,
      _plein(const Color(0xFFDBEAFE)),
    );
    canvas.drawLine(
      const Offset(44, 224),
      const Offset(376, 224),
      _trait(Colors.white, 4, 0.85),
    );
    canvas.drawLine(
      const Offset(186, 224),
      const Offset(156, 288),
      _trait(_ciel, 5, 0.8),
    );
    canvas.drawLine(
      const Offset(234, 224),
      const Offset(264, 288),
      _trait(_ciel, 5, 0.8),
    );
    canvas.drawLine(
      const Offset(96, 252),
      const Offset(324, 252),
      _trait(_bleu, 4, 0.45),
    );
    _particules(canvas, [(120, 140, 3), (302, 132, 3), (210, 92, 4)]);
  }

  @override
  bool shouldRepaint(_PeintreMoment ancien) =>
      ancien.moment != moment ||
      ancien.phase != phase ||
      ancien.palette.accent != palette.accent ||
      ancien.palette.fond != palette.fond;
}
