import 'package:flutter/material.dart';

import '../widgets/fidele_home_sections.dart';

/// Accueil membre, lot 1. Contenu seul, sans Scaffold ni barre,
/// la coquille membre fournit l'écran et la barre du bas.
class FideleHomeScreen extends StatelessWidget {
  /// Aller à un onglet de la coquille, carte prête du dimanche.
  final ValueChanged<int>? onAllerOnglet;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  const FideleHomeScreen({super.key, this.onAllerOnglet, this.maintenant});

  @override
  Widget build(BuildContext context) {
    return FideleHomeContenu(
      titreOutils: 'Actions',
      onAllerOnglet: onAllerOnglet,
      maintenant: maintenant,
    );
  }
}
