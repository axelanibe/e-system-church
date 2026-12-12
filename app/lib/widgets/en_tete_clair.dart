import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'en_tete_esc.dart';

/// En-tête clair des écrans poussés. Fond blanc, titre entier sur une
/// ligne à gauche, retour visible quand [leading] est donné, actions
/// à droite, marges de 20 px, bordure basse fine.
class EnTeteClair extends StatelessWidget {
  final String titre;
  final String? sousTitre;
  final double tailleTitre;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? selecteur;
  final Color couleurFond;
  final Color couleurBordure;

  const EnTeteClair({
    super.key,
    required this.titre,
    this.sousTitre,
    this.tailleTitre = 19,
    this.leading,
    this.actions = const [],
    this.selecteur,
    this.couleurFond = PaletteEsc.blanc,
    this.couleurBordure = PaletteEsc.bordure,
  });

  @override
  Widget build(BuildContext context) {
    final sousTitre = this.sousTitre;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: couleurFond,
        border: Border(bottom: BorderSide(color: couleurBordure)),
      ),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NomUneLigne(
                  texte: titre,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: tailleTitre,
                    fontWeight: FontWeight.bold,
                    color: PaletteEsc.texte,
                  ),
                ),
                if (sousTitre != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    sousTitre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ],
                if (selecteur != null) ...[
                  const SizedBox(height: 4),
                  selecteur!,
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) const SizedBox(width: 12),
          ...actions,
        ],
      ),
    );
  }
}
