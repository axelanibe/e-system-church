import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'identite_institutionnelle_screen.dart';
import 'mon_eglise_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Mon église et identité, écran fusionné du lot 5. Une seule
/// entrée dans le Menu, deux sections existantes sans perte,
/// Présentation puis Identité. Retour visible, aucun flottant.
class MonEgliseIdentiteScreen extends StatefulWidget {
  const MonEgliseIdentiteScreen({super.key, this.sectionInitiale = 0});

  final int sectionInitiale;

  @override
  State<MonEgliseIdentiteScreen> createState() =>
      _MonEgliseIdentiteScreenState();
}

class _MonEgliseIdentiteScreenState extends State<MonEgliseIdentiteScreen> {
  late int _section;

  @override
  void initState() {
    super.initState();
    _section = widget.sectionInitiale.clamp(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Mon église')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Présentation')),
                ButtonSegment(value: 1, label: Text('Identité')),
              ],
              selected: {_section},
              onSelectionChanged:
                  (choix) => setState(() => _section = choix.first),
            ),
          ),
          Expanded(
            child:
                _section == 0
                    ? const MonEgliseScreen(sansAppBar: true)
                    : const IdentiteInstitutionnelleScreen(sansAppBar: true),
          ),
        ],
      ),
    );
  }
}
