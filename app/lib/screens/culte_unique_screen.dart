import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'centre_accueil_screen.dart';
import 'projection_tablette_screen.dart';

/// Interface Culte unique, maquette validée par Axel.
/// Accueil et Projection même écran, strict minimum visible,
/// rare replié, aucun doublon de porte.
class CulteUniqueScreen extends StatefulWidget {
  final bool bureau;
  final DateTime? heureFixe;

  const CulteUniqueScreen({super.key, this.bureau = false, this.heureFixe});

  @override
  State<CulteUniqueScreen> createState() => _CulteUniqueScreenState();
}

class _CulteUniqueScreenState extends State<CulteUniqueScreen> {
  static const _fond = Color(0xFFEEF3F8);
  static const _texte = Color(0xFF102A43);
  static const _doux = Color(0xFF5B7186);
  static const _bleu = Color(0xFF0B5CAD);
  static const _bordure = Color(0xFFD8E2EC);

  int _onglet = 0;

  String get _mode {
    final role = context.read<AppState>().role;
    return switch (role) {
      'regie_culte' => 'regie',
      'accueil_culte' => 'accueil',
      _ => 'responsable',
    };
  }

  String get _modeLibelle => switch (_mode) {
    'regie' => 'Régie',
    'accueil' => 'Accueil',
    _ => 'Responsable',
  };

  Widget _projection() => const ProjectionTabletteScreen(integre: true);

  Widget _accueil() => CentreAccueilScreen(
    integre: true,
    mode: _mode,
    heureFixe: widget.heureFixe,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fond,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, contraintes) {
            final telephone = contraintes.maxWidth < 700;
            final tablette = contraintes.maxWidth < 1100;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    telephone ? 14 : 24,
                    14,
                    telephone ? 14 : 24,
                    10,
                  ),
                  child: Row(
                    children: [
                      if (Navigator.of(context).canPop())
                        TextButton(
                          key: const ValueKey('culte-retour'),
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: const Text('Retour'),
                        ),
                      const Expanded(
                        child: Text(
                          'Culte',
                          maxLines: 1,
                          style: TextStyle(
                            color: _texte,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _bordure),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.circle,
                              size: 9,
                              color: Color(0xFFD64545),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              _modeLibelle,
                              key: const ValueKey('culte-mode'),
                              style: const TextStyle(
                                color: _texte,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (telephone) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _bordure),
                      ),
                      child: Row(
                        children: [
                          for (final (index, libelle, icone) in const [
                            (0, 'Projection', Icons.monitor_rounded),
                            (1, 'Accueil', Icons.people_rounded),
                          ])
                            Expanded(
                              child: InkWell(
                                key: ValueKey('culte-onglet-$index'),
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(() => _onglet = index),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _onglet == index
                                            ? _bleu
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        icone,
                                        size: 17,
                                        color:
                                            _onglet == index
                                                ? Colors.white
                                                : _doux,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        libelle,
                                        style: TextStyle(
                                          color:
                                              _onglet == index
                                                  ? Colors.white
                                                  : _doux,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: IndexedStack(
                      index: _onglet,
                      children: [_projection(), _accueil()],
                    ),
                  ),
                ] else
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: tablette ? 1 : 3, child: _projection()),
                        const VerticalDivider(width: 1, color: _bordure),
                        Expanded(flex: tablette ? 1 : 2, child: _accueil()),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
