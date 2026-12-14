import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../utils/modeles_financiers.dart';
import 'devise_verrouillee_maquette.dart';
import '../widgets/selecteur_indicatif_pays.dart';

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
    final pays = iso.isEmpty ? null : indicatifParIso(iso).nom;
    final devise = DeviseVerrouilleeMaquette.pourPays(iso);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: PaletteEsc.surface,
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: IconeLucide(
                nom: 'lock',
                taille: 22,
                couleur: PaletteEsc.bleu,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pays == null ? modele.titre : '$pays, ${modele.titre}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                    color: PaletteEsc.texte,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  devise == null
                      ? 'Pays d’inscription'
                      : 'Pays d’inscription, devise ${devise.libelle} (${devise.code}) verrouillée',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    height: 1.28,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  modele.preparation,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    height: 1.4,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  modele.source,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    height: 1.4,
                    color: PaletteEsc.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: PaletteEsc.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconeLucide(nom: 'lock', taille: 14, couleur: PaletteEsc.bleu),
                SizedBox(width: 4),
                Text(
                  'Verrouillé',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PaletteEsc.bleu,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
