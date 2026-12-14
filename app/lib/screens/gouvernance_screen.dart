import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import 'action_sociale_screen.dart';
import 'fonctions_replacees_screen.dart';
import 'mandats_screen.dart';

/// Gouvernance, composants maquette. Mandats, Nominations,
/// Procès-verbaux, Documents, Action sociale. Lignes blanches,
/// titre seul, aucun petit carré ancien.
class GouvernanceScreen extends StatelessWidget {
  const GouvernanceScreen({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.surface,
        appBar: const AppBarMaquette(title: Text('Gouvernance')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
          children: [
            ListeMaquette(
              enfants: [
                LigneMaquette(
                  icone: 'scroll-text',
                  titre: 'Mandats',
                  onTap: () => _ouvrir(context, const MandatsScreen()),
                ),
                LigneMaquette(
                  icone: 'user-check',
                  titre: 'Nominations',
                  onTap:
                      () => _ouvrir(
                        context,
                        const MandatsScreen(ongletInitial: 1),
                      ),
                ),
                LigneMaquette(
                  icone: 'file-text',
                  titre: 'Procès-verbaux',
                  onTap:
                      () => _ouvrir(
                        context,
                        const MandatsScreen(ongletInitial: 2),
                      ),
                ),
                LigneMaquette(
                  icone: 'folder',
                  titre: 'Documents',
                  onTap: () => _ouvrir(context, const DocumentsScreen()),
                ),
                LigneMaquette(
                  icone: 'heart-handshake',
                  titre: 'Action sociale',
                  separateur: false,
                  onTap: () => _ouvrir(context, const ActionSocialeScreen()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
