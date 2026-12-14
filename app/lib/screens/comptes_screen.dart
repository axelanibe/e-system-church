import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../widgets/en_tete_esc.dart';
import '../widgets/membres_esc.dart';
import 'comptes_bancaires_screen.dart';
import 'etat_comptes_marchands_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Comptes fusionnés. Segments Bancaires et Marchands, corps
/// existants réutilisés sans Scaffold. Bancaires garde création,
/// modification et suppression. Marchands reste en lecture seule,
/// les clés restent dans Réglages.
class ComptesScreen extends StatefulWidget {
  const ComptesScreen({super.key});

  @override
  State<ComptesScreen> createState() => _ComptesScreenState();
}

class _ComptesScreenState extends State<ComptesScreen> {
  int _segment = 0;
  final _bancairesKey = GlobalKey<ComptesBancairesScreenState>();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
        backgroundColor: PaletteEsc.blanc,
        appBar: AppBarMaquette(
          title: const Text('Comptes'),
          actions: [
            if (_segment == 0 &&
                state.canReadFinances &&
                state.canManageFinances)
              Padding(
                padding: const EdgeInsets.only(right: 20),
                child: BoutonCreationPlus(
                  tooltip: 'Nouveau compte',
                  onPressed: () => _bancairesKey.currentState?.creerCompte(),
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: SegmentsEsc(
                libelles: const ['Bancaires', 'Marchands'],
                index: _segment,
                onChanged: (i) => setState(() => _segment = i),
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _segment,
                children: [
                  ComptesBancairesScreen(
                    key: _bancairesKey,
                    sansScaffold: true,
                  ),
                  const EtatComptesMarchandsScreen(sansScaffold: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
