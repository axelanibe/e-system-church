import 'package:flutter/material.dart';

import 'en_tete_esc.dart';

/// Bouton Messagerie des en-têtes. Vraie bulle de conversation
/// pleine, comme la messagerie de référence, jamais une icône
/// générique en contour. Rond gris, bulle 22, pastille bleue avec
/// le vrai nombre de non lus, masquée à zéro, 99+ au-delà.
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
    return BoutonRondGris(
      icone: 'messenger',
      tooltip: 'Messagerie',
      compteur: nonLus,
      onPressed: onPressed,
    );
  }
}
