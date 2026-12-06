import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Bouton Messagerie en en-tête de la coquille admin (maquette ESC,
/// T3 en-tête) : même modèle que `_BoutonMessagerie` de l'espace
/// fidèle, adapté aux jetons admin (T1 couleurs, T2 icônes).
/// Pastille or avec le vrai nombre de conversations non lues,
/// cachée à zéro. Un toucher appelle [onPressed] : dans la coquille
/// admin, ouvrir la Messagerie (écran poussé, seule entrée depuis
/// la correction des écarts du 1er déc. 2026).
class BoutonMessagerieEnTete extends StatelessWidget {
  final int nonLus;
  final VoidCallback onPressed;

  const BoutonMessagerieEnTete({
    super.key,
    required this.nonLus,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onPressed,
          // Bulle Messenger exacte de Connexion Prophétique
          // (_svgMessagerie, coquille.dart) : bulle pleine avec
          // éclair, 22 px, en violet. Pas de point d'interrogation.
          icon: const IconeLucide(
            nom: 'messenger',
            taille: 22,
            couleur: PaletteAdmin.violet,
          ),
          tooltip: 'Messagerie',
        ),
        if (nonLus > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: const BoxDecoration(
                color: PaletteAdmin.or,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$nonLus',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: PaletteAdmin.violet,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
