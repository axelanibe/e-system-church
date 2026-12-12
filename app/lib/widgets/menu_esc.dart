import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'en_tete_esc.dart';

/// Une entrée du Menu. Chaque entrée n'apparaît qu'une fois.
class EntreeMenuEsc {
  final String icone;
  final String titre;
  final String? sousTitre;
  final int? compteur;
  final bool destructif;
  final VoidCallback onTap;

  const EntreeMenuEsc({
    required this.icone,
    required this.titre,
    this.sousTitre,
    this.compteur,
    this.destructif = false,
    required this.onTap,
  });
}

/// Groupe plat du Menu, façon Facebook. Titre gris, liste blanche,
/// séparateurs fins, icônes Lucide grises.
class GroupeMenuEsc extends StatelessWidget {
  final String? titre;
  final List<EntreeMenuEsc> entrees;

  const GroupeMenuEsc({super.key, this.titre, required this.entrees});

  @override
  Widget build(BuildContext context) {
    if (entrees.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titre != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
            child: Text(
              titre!,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
        for (var i = 0; i < entrees.length; i++) ...[
          if (i > 0)
            const Divider(
              color: PaletteEsc.surface,
              thickness: 1,
              height: 1,
              indent: 76,
              endIndent: 20,
            ),
          _LigneMenu(entree: entrees[i]),
        ],
      ],
    );
  }
}

class _LigneMenu extends StatelessWidget {
  final EntreeMenuEsc entree;

  const _LigneMenu({required this.entree});

  @override
  Widget build(BuildContext context) {
    final couleur =
        entree.destructif ? PaletteEsc.rouge : PaletteEsc.texteSecondaire;
    return InkWell(
      onTap: entree.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PaletteEsc.boutonSecondaire,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: IconeLucide(
                    nom: entree.icone,
                    taille: 22,
                    couleur: couleur,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      entree.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color:
                            entree.destructif
                                ? PaletteEsc.rouge
                                : PaletteEsc.texte,
                      ),
                    ),
                    if (entree.sousTitre != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        entree.sousTitre!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (entree.compteur != null && entree.compteur! > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: const BoxDecoration(
                    color: PaletteEsc.bleu,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${entree.compteur}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.blanc,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              const IconeLucide(
                nom: 'chevron-right',
                taille: 20,
                couleur: PaletteEsc.texteSecondaire,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte en tête du Menu. Église ou fidèle, nom entier sur une ligne.
class CarteEnteteMenu extends StatelessWidget {
  final Widget avatar;
  final String nom;
  final String? sousTitre;
  final String? badge;

  /// Ouvre Identité pour l'admin, Profil pour le fidèle.
  final VoidCallback? onTap;

  /// Libellé à côté du chevron, Identité ou Profil.
  final String? action;

  const CarteEnteteMenu({
    super.key,
    required this.avatar,
    required this.nom,
    this.sousTitre,
    this.badge,
    this.onTap,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border.all(color: PaletteEsc.bordure),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: PaletteEsc.blanc,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                avatar,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NomUneLigne(
                        texte: nom,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      if (sousTitre != null &&
                          sousTitre!.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          sousTitre!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                      ],
                      if (badge != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: PaletteEsc.surface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: PaletteEsc.bleu,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  if (action != null)
                    Text(
                      action!,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  const IconeLucide(
                    nom: 'chevron-right',
                    taille: 20,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Recherche pilule du Menu, pleine largeur, marges de 20 px.
/// Mène à la recherche globale du rôle.
class RecherchePiluleMenu extends StatelessWidget {
  final VoidCallback onTap;

  const RecherchePiluleMenu({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Material(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            height: 48,
            child: Row(
              children: [
                SizedBox(width: 16),
                IconeLucide(
                  nom: 'search',
                  taille: 20,
                  couleur: PaletteEsc.texteSecondaire,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Rechercher',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 16,
                      color: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
                SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
