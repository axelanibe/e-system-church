import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'identite_institutionnelle_screen.dart';
import 'mon_eglise_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';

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
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(title: Text('Mon église')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: SegmentsMaquette(
              libelles: const ['Présentation', 'Identité'],
              index: _section,
              onChanged: (i) => setState(() => _section = i),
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
