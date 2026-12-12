import 'package:flutter/material.dart';

import 'en_tete_esc.dart';

/// Bouton Messagerie des en-têtes. Rond gris, icône Lucide grise,
/// pastille bleue avec le vrai nombre de conversations non lues.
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
