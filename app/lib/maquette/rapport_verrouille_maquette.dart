import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../utils/modeles_financiers.dart';

/// Modèle de rapport verrouillé par le pays d'inscription.
///
/// Un seul modèle, aucun choix, aucun menu. Le pays stocké à
/// l'inscription décide, comme la maquette exacte. Le libellé
/// Verrouillé reste visible.
class RapportVerrouilleMaquette extends StatelessWidget {
  /// Code ISO du pays d'inscription stocké, par exemple CI.
  final String? paysIso;

  const RapportVerrouilleMaquette({super.key, required this.paysIso});

  /// Code du seul modèle permis pour ce pays.
  static String codeModelePourPays(String? paysIso) =>
      modeleFinancierPropose(paysIso);

  @override
  Widget build(BuildContext context) {
    final iso = (paysIso ?? '').trim().toUpperCase();
    final modele = modeleFinancierParCode(codeModelePourPays(iso));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const IconeLucide(
              nom: 'lock',
              taille: 18,
              couleur: PaletteEsc.bleu,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${modele.titre} · Verrouillé',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PaletteEsc.texte,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          modele.source,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ],
    );
  }
}
