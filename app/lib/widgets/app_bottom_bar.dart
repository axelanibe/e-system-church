import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'en_tete_esc.dart';

/// Barre basse flottante pilule arrondie détachée des bords,
/// modèle capture Axel 13 décembre 2026. Blanche, ombre douce,
/// icônes seules, onglet actif pastille bleue pleine derrière
/// l'icône, libellé actif seulement s'il tient, dernier
/// emplacement avatar profil rond qui ouvre le Menu. Badges
/// chiffres gardés, zone sûre basse respectée.
class BarreDuBas extends StatelessWidget {
  final List<NavigationDestination> destinations;
  final List<int?>? badges;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  /// Avatar du dernier emplacement, photo église ou membre.
  final Widget? avatarMenu;

  const BarreDuBas({
    super.key,
    required this.destinations,
    this.badges,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.avatarMenu,
  }) : assert(destinations.length <= 6, 'Barre du bas : 6 onglets maximum.'),
       assert(
         badges == null || badges.length == destinations.length,
         'Barre du bas : un badge par destination, dans le même ordre.',
       );

  @override
  Widget build(BuildContext context) {
    final basZoneSure = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 6, 14, basZoneSure + 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              // Verre léger, aucun fond gris derrière, contenu visible.
              color: PaletteEsc.blanc.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: PaletteEsc.blanc.withValues(alpha: 0.65),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            padding: const EdgeInsets.all(5),
            child: Row(
              children: [
                for (var i = 0; i < destinations.length; i++)
                  Expanded(child: _onglet(context, i)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _onglet(BuildContext context, int index) {
    final destination = destinations[index];
    final actif = index == selectedIndex;
    final dernier = index == destinations.length - 1;
    final badge = badges == null ? null : badges![index];
    final icone = actif
        ? (destination.selectedIcon ?? destination.icon)
        : destination.icon;
    final contenu = dernier && avatarMenu != null
        ? avatarMenu!
        : IconTheme(
            data: IconThemeData(
              color: actif ? PaletteEsc.bleu : PaletteEsc.texteSecondaire,
              size: 22,
            ),
            child: icone,
          );
    return Semantics(
      button: true,
      selected: actif,
      label: destination.label,
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('onglet-${destination.label}'),
          borderRadius: BorderRadius.circular(999),
          onTap: () => onDestinationSelected(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: actif
                  ? PaletteEsc.bleu.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(height: 26, child: Center(child: contenu)),
                    if (badge != null && badge > 0)
                      Positioned(
                        right: -12,
                        top: -5,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 18,
                            minHeight: 18,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: PaletteEsc.bleu,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            texteCompteurBadge(badge),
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
                if (actif)
                  Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleu,
                      height: 1,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar profil rond du dernier emplacement, initiales sur bleu
/// quand aucune photo n'est fournie.
class AvatarMenuBarre extends StatelessWidget {
  final String nom;
  final String? photoUrl;
  const AvatarMenuBarre({super.key, required this.nom, this.photoUrl});

  @override
  Widget build(BuildContext context) {
    final mots = nom.trim().split(RegExp(r'\s+'))
      ..removeWhere((m) => m.isEmpty);
    final initiales = mots.isEmpty
        ? 'ESC'
        : mots.take(2).map((m) => m[0].toUpperCase()).join();
    return CircleAvatar(
      radius: 18,
      backgroundColor: PaletteEsc.bleu.withValues(alpha: 0.14),
      backgroundImage: (photoUrl != null && photoUrl!.isNotEmpty)
          ? NetworkImage(photoUrl!)
          : null,
      child: (photoUrl != null && photoUrl!.isNotEmpty)
          ? null
          : Text(
              initiales,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.bleu,
              ),
            ),
    );
  }
}
