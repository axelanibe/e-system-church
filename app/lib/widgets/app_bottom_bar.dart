import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Barre du bas du lot 1. Fond blanc, trait bleu sur l'onglet actif,
/// icônes et libellés gris au repos, bleus actifs. Cinq onglets au
/// maximum, libellés sur une ligne, jamais coupés. Pastille bleue
/// pour un compteur réel positif.
class BarreDuBas extends StatelessWidget {
  final List<NavigationDestination> destinations;
  final List<int?>? badges;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  const BarreDuBas({
    super.key,
    required this.destinations,
    this.badges,
    required this.selectedIndex,
    required this.onDestinationSelected,
  }) : assert(destinations.length <= 5, 'Barre du bas : 5 libellés maximum.'),
       assert(
         badges == null || badges.length == destinations.length,
         'Barre du bas : un badge par destination, dans le même ordre.',
       );

  @override
  Widget build(BuildContext context) {
    final basZoneSure = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border(top: BorderSide(color: PaletteEsc.bordure)),
      ),
      padding: EdgeInsets.only(bottom: basZoneSure),
      child: SizedBox(
        height: 64,
        child: Row(
          children: [
            for (var i = 0; i < destinations.length; i++)
              Expanded(child: _onglet(context, i)),
          ],
        ),
      ),
    );
  }

  Widget _onglet(BuildContext context, int index) {
    final destination = destinations[index];
    final actif = index == selectedIndex;
    final couleur = actif ? PaletteEsc.bleu : PaletteEsc.texteSecondaire;
    final badge = badges == null ? null : badges![index];
    final icone = actif
        ? (destination.selectedIcon ?? destination.icon)
        : destination.icon;
    return InkWell(
      onTap: () => onDestinationSelected(index),
      child: Column(
        children: [
          Container(
            height: 3,
            color: actif ? PaletteEsc.bleu : Colors.transparent,
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconTheme(
                      data: IconThemeData(color: couleur, size: 24),
                      child: icone,
                    ),
                    if (badge != null && badge > 0)
                      Positioned(
                        right: -10,
                        top: -6,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 18,
                            minHeight: 18,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: const BoxDecoration(
                            color: PaletteEsc.bleu,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$badge',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.blanc,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: actif ? FontWeight.bold : FontWeight.normal,
                      color: couleur,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
