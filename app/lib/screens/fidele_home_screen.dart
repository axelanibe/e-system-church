import 'package:flutter/material.dart';

import '../widgets/fidele_home_sections.dart';

/// Accueil fidèle, lot 2. Contenu seul, sans Scaffold ni barre,
/// la coquille fidèle fournit l'écran et la barre du bas. Toute
/// la logique vit dans [FideleHomeContenu].
class FideleHomeScreen extends StatelessWidget {
  const FideleHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FideleHomeContenu(titreOutils: 'Actions rapides');
  }
}
