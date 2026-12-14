import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Petit bouton flottant bas droite de la maquette exacte.
///
/// Pilule bleue de 52 px de haut, libellé visible, au dessus de
/// la pilule du bas, toujours visible pendant le défilement.
/// Largeur bornée à l'écran, libellé sur une ligne. Créer avec le plus,
/// enregistrer avec la coche. Il remplace les boutons actuels
/// de création et d'enregistrement des écrans concernés.
///
/// Aucun ancien bouton flottant n'est repris ici.
class BoutonFlottantMaquette extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;

  /// Nom Lucide, plus pour créer, check pour enregistrer.
  final String icone;

  const BoutonFlottantMaquette({
    super.key,
    required this.onPressed,
    required this.tooltip,
    this.icone = 'plus',
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: PaletteEsc.bleu,
          borderRadius: BorderRadius.circular(999),
          elevation: 6,
          shadowColor: PaletteEsc.bleu.withValues(alpha: 0.34),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Container(
              constraints: BoxConstraints(
                minHeight: 52,
                maxWidth: MediaQuery.sizeOf(context).width - 30,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconeLucide(
                    nom: icone,
                    taille: 22,
                    couleur: PaletteEsc.blanc,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      tooltip,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.blanc,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Place le bouton flottant au dessus de la pilule du bas.
/// Droite 15 px, bas 92 px plus la zone sûre, comme la maquette.
class ZoneBoutonFlottantMaquette extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final String tooltip;
  final String icone;
  final bool visible;

  const ZoneBoutonFlottantMaquette({
    super.key,
    required this.child,
    required this.onPressed,
    required this.tooltip,
    this.icone = 'plus',
    this.visible = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    final bas = MediaQuery.of(context).padding.bottom;
    return Stack(
      children: [
        child,
        Positioned(
          right: 15,
          bottom: bas + 92,
          child: BoutonFlottantMaquette(
            tooltip: tooltip,
            icone: icone,
            onPressed: onPressed,
          ),
        ),
      ],
    );
  }
}

/// Retour en mot seulement, aucune flèche.
///
/// Mot bleu gras, cible de 44 px minimum, comme la maquette.
class RetourMotMaquette extends StatelessWidget {
  final VoidCallback? onPressed;

  const RetourMotMaquette({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Retour',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed ?? () => Navigator.of(context).maybePop(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: const Center(
              widthFactor: 1,
              child: Text(
                'Retour',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.bleu,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barre haute maquette exacte. Retour en mot seulement quand
/// l'écran est poussé, aucun retour à la racine, aucune flèche.
class AppBarMaquette extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final double? leadingWidth;
  final bool automaticallyImplyLeading;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const AppBarMaquette({
    super.key,
    this.title,
    this.actions,
    this.bottom,
    this.leading,
    this.leadingWidth,
    this.automaticallyImplyLeading = true,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final peutRetourner = Navigator.of(context).canPop();
    final retourAutomatique =
        leading == null && automaticallyImplyLeading && peutRetourner;
    return AppBar(
      title: title,
      actions: actions,
      bottom: bottom,
      leading: retourAutomatique ? const RetourMotMaquette() : leading,
      leadingWidth:
          retourAutomatique || leading is RetourMotMaquette ? 76 : leadingWidth,
      automaticallyImplyLeading: false,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
    );
  }
}
