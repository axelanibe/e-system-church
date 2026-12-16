import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Bouton smart fidèle, unique pour tout l'espace fidèle.
/// Tout nouvel écran fidèle utilise ce bouton, jamais un bouton brut.
/// Cible 52 px, icône Lucide, libellé court, chiffre optionnel,
/// état chargement intégré, retour tactile immédiat.
enum BoutonSmartStyle { principal, secondaire, danger }

class BoutonSmartFidele extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  /// Nom d'icône Lucide, par exemple 'wallet', 'send', 'printer'.
  final String? icone;
  final BoutonSmartStyle style;
  final bool chargement;

  /// Chiffre affiché en pastille, par exemple un compteur.
  final int? chiffre;
  final bool pleinLargeur;

  /// Rangée de 4 boutons (carte) : libellé et marges réduits.
  final bool compact;

  const BoutonSmartFidele({
    super.key,
    required this.label,
    required this.onPressed,
    this.icone,
    this.style = BoutonSmartStyle.principal,
    this.chargement = false,
    this.chiffre,
    this.pleinLargeur = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final actif = onPressed != null && !chargement;
    final (fond, texte) = switch (style) {
      BoutonSmartStyle.principal => (PaletteEsc.bleu, PaletteEsc.blanc),
      BoutonSmartStyle.secondaire => (
        PaletteEsc.boutonSecondaire,
        PaletteEsc.texte,
      ),
      BoutonSmartStyle.danger => (PaletteEsc.rouge, PaletteEsc.blanc),
    };
    final contenu = Row(
      mainAxisSize: pleinLargeur ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (chargement)
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: texte),
          )
        else if (icone != null)
          IconeLucide(nom: icone!, taille: compact ? 15 : 20, couleur: texte),
        if (chargement || icone != null) SizedBox(width: compact ? 4 : 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: compact ? 11 : 15,
              fontWeight: FontWeight.w700,
              color: texte,
            ),
          ),
        ),
        if (chiffre != null && chiffre! > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: texte.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              chiffre! > 99 ? '99+' : '$chiffre',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: texte,
              ),
            ),
          ),
        ],
      ],
    );
    final bouton = FilledButton(
      onPressed: actif ? onPressed : null,
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        backgroundColor: fond,
        foregroundColor: texte,
        disabledBackgroundColor: fond.withValues(alpha: 0.45),
        disabledForegroundColor: texte,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 16),
      ),
      child: contenu,
    );
    return pleinLargeur
        ? SizedBox(width: double.infinity, child: bouton)
        : bouton;
  }
}
