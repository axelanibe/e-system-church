import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import 'en_tete_esc.dart';

/// Proportions messagerie, lot 4 maquette exacte.
///
/// Disposition reprise de la messagerie de référence, identité
/// e-System Church seulement, blanc pur et bleu #1877F2. Aucun
/// contenu, aucun texte et aucune donnée de l'autre application.
/// Chaque bouton icône fait 44 de touche et 22 d'icône. Le retour
/// est le mot Retour, aucun chevron.

/// Bouton icône 44, icône 22.
class BoutonMessagerie44 extends StatelessWidget {
  const BoutonMessagerie44({
    super.key,
    this.icone,
    this.iconeMaterial,
    required this.tooltip,
    required this.onPressed,
    this.fondBleu = false,
  }) : assert(icone != null || iconeMaterial != null);

  final String? icone;
  final IconData? iconeMaterial;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool fondBleu;

  @override
  Widget build(BuildContext context) {
    final couleur = fondBleu ? PaletteEsc.blanc : PaletteEsc.texte;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: fondBleu ? PaletteEsc.bleu : PaletteEsc.blanc,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child:
                  icone != null
                      ? IconeLucide(nom: icone!, taille: 22, couleur: couleur)
                      : Icon(iconeMaterial, size: 22, color: couleur),
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar à initiales. Rayon 20 dans la liste, 18 en en-tête de
/// conversation, comme la disposition de référence.
class AvatarMessagerie extends StatelessWidget {
  const AvatarMessagerie({
    super.key,
    required this.nom,
    this.radius = 20,
    this.icone,
  });

  final String nom;
  final double radius;
  final String? icone;

  String get _initiales {
    final mots =
        nom
            .trim()
            .split(RegExp(r'\s+'))
            .where((mot) => mot.isNotEmpty)
            .toList();
    if (mots.isEmpty) return '?';
    if (mots.length == 1) return mots.first[0].toUpperCase();
    return (mots.first[0] + mots.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: PaletteEsc.boutonSecondaire,
      child:
          icone != null
              ? IconeLucide(nom: icone!, taille: 22, couleur: PaletteEsc.bleu)
              : Text(
                _initiales,
                style: TextStyle(
                  fontSize: radius >= 20 ? 14 : 12,
                  fontWeight: FontWeight.w800,
                  color: PaletteEsc.bleu,
                ),
              ),
    );
  }
}

/// Bande blanche du haut. Liste, titre 20 gras. Conversation,
/// avatar 18, nom 16 gras, sous-titre 12 gris.
class BandeMessagerie extends StatelessWidget {
  const BandeMessagerie({
    super.key,
    required this.titre,
    this.sousTitre,
    this.avatarNom,
    this.onRetour,
    this.actions = const [],
  });

  final String titre;
  final String? sousTitre;
  final String? avatarNom;
  final VoidCallback? onRetour;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final conversation = avatarNom != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc.withValues(alpha: 0.72),
        border: const Border(bottom: BorderSide(color: PaletteEsc.surface)),
      ),
      child: Row(
        children: [
          if (onRetour != null)
            RetourMotMaquette(onPressed: onRetour)
          else
            const SizedBox(width: 8),
          if (conversation) ...[
            AvatarMessagerie(nom: avatarNom!, radius: 18),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                NomUneLigne(
                  texte: titre,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: conversation ? 16 : 20,
                    fontWeight: FontWeight.w800,
                    color: PaletteEsc.texte,
                  ),
                ),
                if (sousTitre != null && sousTitre!.isNotEmpty)
                  Text(
                    sousTitre!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Titre de feuille basse, retour en mot et titre 17 gras.
class TitreFeuilleMessagerie extends StatelessWidget {
  const TitreFeuilleMessagerie({
    super.key,
    required this.titre,
    required this.onFermer,
  });

  final String titre;
  final VoidCallback onFermer;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        RetourMotMaquette(onPressed: onFermer),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            titre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: PaletteEsc.texte,
            ),
          ),
        ),
      ],
    );
  }
}

/// Ligne d'action de feuille, icône 22, touche pleine largeur.
class LigneActionMessagerie extends StatelessWidget {
  const LigneActionMessagerie({
    super.key,
    required this.icone,
    required this.titre,
    this.sousTitre,
    required this.onTap,
  });

  final String icone;
  final String titre;
  final String? sousTitre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: SizedBox(
        width: 44,
        child: Center(
          child: IconeLucide(
            nom: icone,
            taille: 22,
            couleur: PaletteEsc.texteSecondaire,
          ),
        ),
      ),
      title: Text(titre, style: const TextStyle(fontSize: 16)),
      subtitle: sousTitre == null ? null : Text(sousTitre!),
      onTap: onTap,
    );
  }
}

/// Surface verre du clavardage, maquette. Flou réel derrière,
/// blanc translucide, bordure blanche, ombre douce. Le contenu
/// reste visible derrière, aucun fond gris ajouté.
class VerreMessagerie extends StatelessWidget {
  const VerreMessagerie({
    super.key,
    required this.enfant,
    this.rayon = 16,
    this.marge = EdgeInsets.zero,
    this.onTap,
  });

  final Widget enfant;
  final double rayon;
  final EdgeInsets marge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final verre = ClipRRect(
      borderRadius: BorderRadius.circular(rayon),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: PaletteEsc.blanc.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(rayon),
            border: Border.all(color: PaletteEsc.blanc.withValues(alpha: 0.75)),
          ),
          child: Material(type: MaterialType.transparency, child: enfant),
        ),
      ),
    );
    return Container(
      margin: marge,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(rayon),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14050505),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child:
          onTap == null
              ? verre
              : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(rayon),
                  onTap: onTap,
                  child: verre,
                ),
              ),
    );
  }
}
