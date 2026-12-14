import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'action_sociale_screen.dart';
import 'mandats_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Gouvernance : Mandats, Nominations, Procès-verbaux et Action
/// sociale. Chaque cellule ouvre son écran, avec retour partout.
/// Les trois premières cellules ouvrent le hub Mandats et
/// nominations, à l’onglet correspondant. Documents générique
/// retiré de l’entrée, écran et API gardés dormants, aucune
/// donnée supprimée.
///
/// Présentation : les accès sont regroupés en grille 2 colonnes
/// dans une seule carte, pastille d’icône et libellé.
class GouvernanceScreen extends StatelessWidget {
  const GouvernanceScreen({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }

  Widget _cellule({
    required BuildContext context,
    required String icone,
    required String titre,
    required Widget ecran,
  }) {
    return InkWell(
      onTap: () => _ouvrir(context, ecran),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: PaletteAdmin.fond,
          border: Border.all(color: PaletteAdmin.bordure),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: PaletteAdmin.surfaceDouce,
                borderRadius: BorderRadius.circular(12),
              ),
              child: IconeLucide(
                nom: icone,
                taille: 18,
                couleur: PaletteAdmin.violet,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                titre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        appBar: const AppBarMaquette(title: Text('Gouvernance')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.6,
                  children: [
                    _cellule(
                      context: context,
                      icone: 'scroll-text',
                      titre: 'Mandats',
                      ecran: const MandatsScreen(),
                    ),
                    _cellule(
                      context: context,
                      icone: 'user-check',
                      titre: 'Nominations',
                      ecran: const MandatsScreen(ongletInitial: 1),
                    ),
                    _cellule(
                      context: context,
                      icone: 'file-text',
                      titre: 'Procès-verbaux',
                      ecran: const MandatsScreen(ongletInitial: 2),
                    ),
                    _cellule(
                      context: context,
                      icone: 'heart-handshake',
                      titre: 'Action sociale',
                      ecran: const ActionSocialeScreen(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
