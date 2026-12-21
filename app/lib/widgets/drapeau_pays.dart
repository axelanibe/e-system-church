import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Drapeau dessiné, jamais émoji. Les polices de capture et
/// certains appareils rendent les émojis drapeaux en rectangles
/// vides, le drapeau doit rester visible partout.
class DrapeauPays extends StatelessWidget {
  final String iso;
  final double largeur;
  const DrapeauPays({super.key, required this.iso, this.largeur = 34});

  @override
  Widget build(BuildContext context) {
    final code = iso.trim().toUpperCase();
    return Semantics(
      container: true,
      label: 'Drapeau $code',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: largeur,
          height: largeur * 2 / 3,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFCED0D4), width: 0.7),
            borderRadius: BorderRadius.circular(4),
          ),
          child: CustomPaint(painter: _DrapeauPainter(code)),
        ),
      ),
    );
  }
}

class _DrapeauPainter extends CustomPainter {
  final String iso;
  const _DrapeauPainter(this.iso);

  static const _r = Color(0xFFD80621);
  static const _w = Color(0xFFFFFFFF);
  static const _b = Color(0xFF00247D);
  static const _bleu = Color(0xFF0055A4);
  static const _vert = Color(0xFF009A44);
  static const _jaune = Color(0xFFFCDD09);
  static const _noir = Color(0xFF000000);
  static const _orange = Color(0xFFFF8200);

  void _rect(
    Canvas c,
    Size s,
    double x,
    double y,
    double w,
    double h,
    Color couleur,
  ) {
    c.drawRect(
      Rect.fromLTWH(x * s.width, y * s.height, w * s.width, h * s.height),
      Paint()..color = couleur,
    );
  }

  void _v(Canvas c, Size s, List<Color> couleurs) {
    final n = couleurs.length;
    for (var i = 0; i < n; i++) {
      _rect(c, s, i / n, 0, 1 / n, 1, couleurs[i]);
    }
  }

  void _h(Canvas c, Size s, List<Color> couleurs) {
    final n = couleurs.length;
    for (var i = 0; i < n; i++) {
      _rect(c, s, 0, i / n, 1, 1 / n, couleurs[i]);
    }
  }

  void _disque(
    Canvas c,
    Size s,
    double x,
    double y,
    double rayon,
    Color couleur,
  ) {
    c.drawCircle(
      Offset(x * s.width, y * s.height),
      rayon * s.height,
      Paint()..color = couleur,
    );
  }

  void _croixNordique(
    Canvas c,
    Size s,
    Color fond,
    Color croix, [
    Color? bord,
  ]) {
    _rect(c, s, 0, 0, 1, 1, fond);
    if (bord != null) {
      _rect(c, s, 0.26, 0, 0.20, 1, bord);
      _rect(c, s, 0, 0.40, 1, 0.20, bord);
    }
    _rect(c, s, 0.30, 0, 0.12, 1, croix);
    _rect(c, s, 0, 0.44, 1, 0.12, croix);
  }

  void _etoile(
    Canvas c,
    Size s,
    double x,
    double y,
    double rayon,
    Color couleur,
  ) {
    final centre = Offset(x * s.width, y * s.height);
    final r = rayon * s.height;
    final chemin = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final dist = i.isEven ? r : r * 0.45;
      final p = centre + Offset(math.cos(angle) * dist, math.sin(angle) * dist);
      if (i == 0) {
        chemin.moveTo(p.dx, p.dy);
      } else {
        chemin.lineTo(p.dx, p.dy);
      }
    }
    chemin.close();
    c.drawPath(chemin, Paint()..color = couleur);
  }

  void _feuilleErable(Canvas c, Size s) {
    // Feuille d'érable stylisée, onze pointes simplifiées.
    final cx = s.width / 2;
    final cy = s.height / 2;
    final u = s.height / 2;
    final points = <Offset>[
      const Offset(0, -0.95),
      const Offset(0.14, -0.55),
      const Offset(0.42, -0.78),
      const Offset(0.40, -0.38),
      const Offset(0.78, -0.45),
      const Offset(0.58, -0.12),
      const Offset(0.88, 0.02),
      const Offset(0.52, 0.18),
      const Offset(0.62, 0.52),
      const Offset(0.28, 0.38),
      const Offset(0.16, 0.72),
      const Offset(0.07, 0.72),
      const Offset(0.07, 0.98),
      const Offset(-0.07, 0.98),
      const Offset(-0.07, 0.72),
      const Offset(-0.16, 0.72),
      const Offset(-0.28, 0.38),
      const Offset(-0.62, 0.52),
      const Offset(-0.52, 0.18),
      const Offset(-0.88, 0.02),
      const Offset(-0.58, -0.12),
      const Offset(-0.78, -0.45),
      const Offset(-0.40, -0.38),
      const Offset(-0.42, -0.78),
      const Offset(-0.14, -0.55),
    ];
    final chemin = Path();
    for (var i = 0; i < points.length; i++) {
      final p = Offset(cx + points[i].dx * u, cy + points[i].dy * u);
      if (i == 0) {
        chemin.moveTo(p.dx, p.dy);
      } else {
        chemin.lineTo(p.dx, p.dy);
      }
    }
    chemin.close();
    c.drawPath(chemin, Paint()..color = _r);
  }

  @override
  void paint(Canvas c, Size s) {
    switch (iso) {
      case 'CA':
        _rect(c, s, 0, 0, 1, 1, _w);
        _rect(c, s, 0, 0, 0.25, 1, _r);
        _rect(c, s, 0.75, 0, 0.25, 1, _r);
        _feuilleErable(c, s);
      case 'CI':
        _v(c, s, [_orange, _w, _vert]);
      case 'FR':
        _v(c, s, [_bleu, _w, _r]);
      case 'BE':
        _v(c, s, [_noir, _jaune, _r]);
      case 'IT':
        _v(c, s, [_vert, _w, _r]);
      case 'IE':
        _v(c, s, [_vert, _w, _orange]);
      case 'RO':
        _v(c, s, [_b, _jaune, _r]);
      case 'ML':
        _v(c, s, [_vert, _jaune, _r]);
      case 'PE':
        _v(c, s, [_r, _w, _r]);
      case 'MX':
        _v(c, s, [_vert, _w, _r]);
        _disque(c, s, 0.5, 0.5, 0.16, const Color(0xFF8C6A3F));
      case 'DE':
        _h(c, s, [_noir, _r, _jaune]);
      case 'NL':
        _h(c, s, [_r, _w, _bleu]);
      case 'AT':
        _h(c, s, [_r, _w, _r]);
      case 'PL':
        _h(c, s, [_w, _r]);
      case 'ID':
        _h(c, s, [_r, _w]);
      case 'CO':
        _rect(c, s, 0, 0, 1, 0.5, _jaune);
        _rect(c, s, 0, 0.5, 1, 0.25, _b);
        _rect(c, s, 0, 0.75, 1, 0.25, _r);
      case 'ES':
        _rect(c, s, 0, 0, 1, 1, _r);
        _rect(c, s, 0, 0.25, 1, 0.5, _jaune);
      case 'AR':
        _h(c, s, [const Color(0xFF74ACDF), _w, const Color(0xFF74ACDF)]);
        _disque(c, s, 0.5, 0.5, 0.14, _jaune);
      case 'IN':
        _h(c, s, [_orange, _w, _vert]);
        _disque(c, s, 0.5, 0.5, 0.13, _b);
        _disque(c, s, 0.5, 0.5, 0.09, _w);
      case 'NE':
        _h(c, s, [_orange, _w, _vert]);
        _disque(c, s, 0.5, 0.5, 0.13, _orange);
      case 'BF':
        _h(c, s, [_r, _vert]);
        _etoile(c, s, 0.5, 0.5, 0.18, _jaune);
      case 'SN':
        _v(c, s, [_vert, _jaune, _r]);
        _etoile(c, s, 0.5, 0.5, 0.16, _vert);
      case 'GW':
        _rect(c, s, 0, 0, 0.4, 1, _r);
        _rect(c, s, 0.4, 0, 0.6, 0.5, _jaune);
        _rect(c, s, 0.4, 0.5, 0.6, 0.5, _vert);
        _etoile(c, s, 0.2, 0.5, 0.16, _noir);
      case 'TG':
        for (var i = 0; i < 5; i++) {
          _rect(c, s, 0, i / 5, 1, 1 / 5, i.isEven ? _vert : _jaune);
        }
        _rect(c, s, 0, 0, 0.42, 0.6, _r);
        _etoile(c, s, 0.21, 0.3, 0.15, _w);
      case 'BJ':
        _rect(c, s, 0, 0, 0.4, 1, _vert);
        _rect(c, s, 0.4, 0, 0.6, 0.5, _jaune);
        _rect(c, s, 0.4, 0.5, 0.6, 0.5, _r);
      case 'CH':
        _rect(c, s, 0, 0, 1, 1, _r);
        _rect(c, s, 0.42, 0.18, 0.16, 0.64, _w);
        _rect(c, s, 0.26, 0.42, 0.48, 0.16, _w);
      case 'DK':
        _croixNordique(c, s, _r, _w);
      case 'SE':
        _croixNordique(c, s, _bleu, _jaune);
      case 'FI':
        _croixNordique(c, s, _w, _bleu);
      case 'NO':
        _croixNordique(c, s, _r, _b, _w);
      case 'JP':
        _rect(c, s, 0, 0, 1, 1, _w);
        _disque(c, s, 0.5, 0.5, 0.3, _r);
      case 'GR':
        for (var i = 0; i < 9; i++) {
          _rect(c, s, 0, i / 9, 1, 1 / 9, i.isEven ? _bleu : _w);
        }
        _rect(c, s, 0, 0, 0.37, 5 / 9, _bleu);
        _rect(c, s, 0.145, 0, 0.08, 5 / 9, _w);
        _rect(c, s, 0, 0.235, 0.37, 0.09, _w);
      case 'GB':
        _rect(c, s, 0, 0, 1, 1, _b);
        final p =
            Paint()
              ..color = _w
              ..strokeWidth = s.height * 0.18;
        c.drawLine(Offset.zero, Offset(s.width, s.height), p);
        c.drawLine(Offset(s.width, 0), Offset(0, s.height), p);
        _rect(c, s, 0.40, 0, 0.20, 1, _w);
        _rect(c, s, 0, 0.40, 1, 0.20, _w);
        _rect(c, s, 0.44, 0, 0.12, 1, _r);
        _rect(c, s, 0, 0.44, 1, 0.12, _r);
      case 'US':
        for (var i = 0; i < 7; i++) {
          _rect(c, s, 0, i / 7, 1, 1 / 7, i.isEven ? _r : _w);
        }
        _rect(c, s, 0, 0, 0.42, 4 / 7, _b);
        for (var ligne = 0; ligne < 3; ligne++) {
          for (var col = 0; col < 4; col++) {
            _etoile(c, s, 0.07 + col * 0.095, 0.11 + ligne * 0.17, 0.045, _w);
          }
        }
      case 'BR':
        _rect(c, s, 0, 0, 1, 1, _vert);
        final losange =
            Path()
              ..moveTo(s.width * 0.5, s.height * 0.08)
              ..lineTo(s.width * 0.92, s.height * 0.5)
              ..lineTo(s.width * 0.5, s.height * 0.92)
              ..lineTo(s.width * 0.08, s.height * 0.5)
              ..close();
        c.drawPath(losange, Paint()..color = _jaune);
        _disque(c, s, 0.5, 0.5, 0.24, _b);
      case 'CL':
        _rect(c, s, 0, 0, 1, 0.5, _w);
        _rect(c, s, 0, 0.5, 1, 0.5, _r);
        _rect(c, s, 0, 0, 0.34, 0.5, _b);
        _etoile(c, s, 0.17, 0.25, 0.13, _w);
      case 'DO':
        _rect(c, s, 0, 0, 0.44, 0.42, _b);
        _rect(c, s, 0.56, 0, 0.44, 0.42, _r);
        _rect(c, s, 0, 0.58, 0.44, 0.42, _r);
        _rect(c, s, 0.56, 0.58, 0.44, 0.42, _b);
      case 'HT':
        _v(c, s, [_b, _r]);
        _rect(c, s, 0.38, 0.30, 0.24, 0.40, _w);
      case 'KR':
        _rect(c, s, 0, 0, 1, 1, _w);
        _disque(c, s, 0.5, 0.5, 0.28, _r);
        c.drawArc(
          Rect.fromCircle(
            center: Offset(s.width / 2, s.height / 2),
            radius: s.height * 0.28,
          ),
          0,
          math.pi,
          false,
          Paint()..color = _bleu,
        );
      case 'PH':
        _rect(c, s, 0, 0, 1, 0.5, _bleu);
        _rect(c, s, 0, 0.5, 1, 0.5, _r);
        final triangle =
            Path()
              ..moveTo(0, 0)
              ..lineTo(s.width * 0.42, s.height / 2)
              ..lineTo(0, s.height)
              ..close();
        c.drawPath(triangle, Paint()..color = _w);
        _disque(c, s, 0.13, 0.5, 0.11, _jaune);
      case 'PT':
        _rect(c, s, 0, 0, 0.4, 1, _vert);
        _rect(c, s, 0.4, 0, 0.6, 1, _r);
        _disque(c, s, 0.4, 0.5, 0.16, _jaune);
      case 'AU':
      case 'NZ':
        _rect(c, s, 0, 0, 1, 1, _b);
        _rect(c, s, 0.16, 0, 0.08, 0.5, _w);
        _rect(c, s, 0, 0.20, 0.4, 0.10, _w);
        _rect(c, s, 0.18, 0, 0.04, 0.5, _r);
        _rect(c, s, 0, 0.22, 0.4, 0.06, _r);
        _etoile(c, s, 0.72, 0.3, 0.09, _w);
        _etoile(c, s, 0.62, 0.68, 0.07, _w);
        _etoile(c, s, 0.82, 0.72, 0.07, _w);
      default:
        _rect(c, s, 0, 0, 1, 1, _w);
        _rect(c, s, 0, 0, 1, 0.18, const Color(0xFF1877F2));
        final texte = TextPainter(
          text: TextSpan(
            text: iso.length == 2 ? iso : '—',
            style: TextStyle(
              fontSize: s.height * 0.42,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1877F2),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        texte.paint(
          c,
          Offset(
            (s.width - texte.width) / 2,
            (s.height - texte.height) / 2 + s.height * 0.08,
          ),
        );
    }
  }

  @override
  bool shouldRepaint(_DrapeauPainter old) => old.iso != iso;
}
