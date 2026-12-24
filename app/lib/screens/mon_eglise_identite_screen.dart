import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../state/app_state.dart';
import 'mon_eglise_screen.dart';

/// Mon église, côté église. Aucun segment Présentation ou
/// Identité, aucune écriture explicative. L'identité réelle,
/// les codes et le QR vivent dans MonEgliseScreen.
class MonEgliseIdentiteScreen extends StatelessWidget {
  const MonEgliseIdentiteScreen({super.key, this.sectionInitiale = 0});

  /// Gardé pour les appels existants. Aucun segment à ouvrir.
  final int sectionInitiale;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: const RetourMotMaquette(),
        title: Text(
          context.read<AppState>().church?.organisation.libellePossessif ??
              'Mon église',
      ),
      ),
      body: const MonEgliseScreen(sansAppBar: true),
    );
  }
}
