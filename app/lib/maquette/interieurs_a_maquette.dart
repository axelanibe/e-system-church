import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Intérieurs groupe A, points 75 à 85.
/// Cartes chiffres compactes, bouton smart compact,
/// trois points surplus. Mère et tutelle, même rendu.

class ChiffreCompact {
  const ChiffreCompact({
    required this.valeur,
    required this.libelle,
    this.icone,
    this.onTap,
    this.actif = false,
  });

  final String valeur;
  final String libelle;
  final String? icone;
  final VoidCallback? onTap;
  final bool actif;
}

/// Rangée de cartes chiffres compactes. Chiffre d'abord,
/// libellé court dessous, toucher facultatif.
class CartesChiffresCompactes extends StatelessWidget {
  const CartesChiffresCompactes({super.key, required this.chiffres});

  final List<ChiffreCompact> chiffres;

  @override
  Widget build(BuildContext context) {
    if (chiffres.isEmpty) return const SizedBox.shrink();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < chiffres.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _carte(chiffres[i])),
          ],
        ],
      ),
    );
  }

  Widget _carte(ChiffreCompact chiffre) {
    final contenu = Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chiffre.icone != null) ...[
                IconeLucide(
                  nom: chiffre.icone!,
                  taille: 16,
                  couleur: PaletteEsc.bleu,
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  chiffre.valeur,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: PaletteEsc.texte,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            chiffre.libelle,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.15,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: chiffre.onTap != null,
      selected: chiffre.actif,
      label: '${chiffre.valeur} ${chiffre.libelle}',
      child: Material(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: chiffre.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border:
                  chiffre.actif
                      ? Border.all(color: PaletteEsc.bleu, width: 1.6)
                      : null,
            ),
            child: contenu,
          ),
        ),
      ),
    );
  }
}

/// Bouton smart compact. Pilule bleue basse, icône et mot court.
class BoutonSmartCompact extends StatelessWidget {
  const BoutonSmartCompact({
    super.key,
    required this.libelle,
    required this.onTap,
    this.icone = 'plus',
    this.tooltip,
  });

  final String libelle;
  final VoidCallback? onTap;
  final String icone;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? libelle,
      child: Semantics(
        button: true,
        label: tooltip ?? libelle,
        child: Material(
          color: onTap == null ? PaletteEsc.boutonSecondaire : PaletteEsc.bleu,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconeLucide(
                    nom: icone,
                    taille: 18,
                    couleur: PaletteEsc.blanc,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    libelle,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Trois points surplus. Cercle blanc compact, cible 40.
class BoutonSurplusCompact extends StatelessWidget {
  const BoutonSurplusCompact({
    super.key,
    required this.onTap,
    this.tooltip = 'Plus d’actions',
    this.fondSurface = false,
  });

  final VoidCallback? onTap;
  final String tooltip;
  final bool fondSurface;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: fondSurface ? PaletteEsc.surface : PaletteEsc.blanc,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: IconeLucide(
                  nom: 'more-horizontal',
                  taille: 21,
                  couleur: PaletteEsc.texte,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
