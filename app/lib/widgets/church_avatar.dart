import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/church.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../utils/logo_eglise.dart';

/// Avatar de l'église active : logo (NetworkImage) quand l'église en a un,
/// sinon ses initiales sur fond de sa couleur principale. Le logo est
/// en premier plan (foregroundImage) : il couvre les initiales, qui ne
/// restent visibles qu'en repli si l'image ne charge pas.
///
/// Accessibilité (11 novembre 2026) : une église sans couleur, ou avec
/// une couleur claire comme l'or, avait des initiales blanches sur fond
/// clair, ratio ~1,5:1, invisibles. Le fond de repli est désormais le
/// violet profond, et la couleur du texte est celle, blanc ou violet profond,
/// dont le contraste avec le fond est le plus fort. Un seuil fixe sur la
/// luminosité ne suffit pas : l'or du logo #E8B820 a une luminosité
/// moyenne, mais du blanc dessus ne contraste qu'à 1,86:1, et du
/// violet profond dessus à 9,1:1.
///
/// [couleurRepli] : fond quand l'église n'a pas de couleur (maquette
/// ESC : l'espace admin passe son violet #2D0A5E, l'espace membre
/// garde le défaut).
class ChurchAvatar extends StatelessWidget {
  final Church? church;
  final double radius;
  final Color couleurRepli;

  const ChurchAvatar({
    super.key,
    required this.church,
    this.radius = 20,
    this.couleurRepli = AppTheme.violetProfond,
  });

  /// Contraste WCAG entre deux couleurs.
  static double _contraste(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final clair = l1 > l2 ? l1 : l2;
    final sombre = l1 > l2 ? l2 : l1;
    return (clair + 0.05) / (sombre + 0.05);
  }

  /// Couleur de texte la plus lisible sur [fond] : blanc ou violet profond.
  /// Ex. sur or #E8B820, le blanc ne vaut que 1,86:1, le violet profond
  /// 9,1:1, c'est le meilleur des deux.
  static Color texteSur(Color fond) =>
      _contraste(fond, Colors.white) >= _contraste(fond, PaletteAdmin.violet)
      ? Colors.white
      : PaletteAdmin.violet;

  @override
  Widget build(BuildContext context) {
    final c = church;
    if (c == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: couleurRepli,
        child: const Icon(Icons.church_outlined, color: Colors.white),
      );
    }
    // Fond de repli violet profond quand l'église n'a pas de couleur.
    final fond = c.couleur ?? couleurRepli;
    final logoUrl = c.logoUrl;
    // T12 (US16) : en mode économique, le logo réseau n'est pas chargé.
    // Lecture nullable : les tests pompent parfois l'avatar sans le
    // fournisseur de préférences, le mode économique vaut alors faux.
    final economique =
        context.watch<PreferencesLocales?>()?.modeEconomique ?? false;
    if (logoUrl != null && logoUrl.isNotEmpty && !economique) {
      final fullUrl =
          resoudreUrlLogoEglise(
            logoUrl,
            baseUrl: Provider.of<AppState?>(context)?.apiBaseUrl,
          )!;
      return CircleAvatar(
        radius: radius,
        backgroundColor: fond,
        // Premier plan, pas arrière-plan : avec backgroundImage,
        // le child (initiales) se peignait par-dessus le logo.
        foregroundImage: NetworkImage(fullUrl),
        onForegroundImageError: (_, __) {},
        child: Text(
          c.initiales,
          style: TextStyle(
            color: texteSur(fond),
            fontWeight: FontWeight.bold,
            fontSize: radius * 0.8,
          ),
        ),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: fond,
      child: Text(
        c.initiales,
        style: TextStyle(
          color: texteSur(fond),
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}

/// Logo église d'en-tête, maquette exacte. Carré arrondi 38,
/// rayon 10, image en contain sur fond transparent, aucun
/// recadrage. Sans logo, initiales blanches sur bleu.
class LogoEgliseEntete extends StatelessWidget {
  final Church? church;
  final double taille;

  const LogoEgliseEntete({super.key, required this.church, this.taille = 38});

  @override
  Widget build(BuildContext context) {
    final c = church;
    final economique =
        context.watch<PreferencesLocales?>()?.modeEconomique ?? false;
    final logoUrl = c?.logoUrl;
    if (c != null && logoUrl != null && logoUrl.isNotEmpty && !economique) {
      final fullUrl =
          resoudreUrlLogoEglise(
            logoUrl,
            baseUrl: Provider.of<AppState?>(context)?.apiBaseUrl,
          )!;
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          fullUrl,
          width: taille,
          height: taille,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _initiales(c),
        ),
      );
    }
    return _initiales(c);
  }

  Widget _initiales(Church? c) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: c?.couleur ?? PaletteEsc.bleu,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Text(
          c?.initiales ?? 'ESC',
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: PaletteEsc.blanc,
          ),
        ),
      ),
    );
  }
}
