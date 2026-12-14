import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/bouton_flottant_maquette.dart';
import 'en_tete_esc.dart';
import 'vitrine_esc.dart';

/// Composants du lot 4. Cultes, présences, enfants et finances.
/// Blanc et bleu seul accent, listes plates, marges de 20 px,
/// icônes Lucide grises, noms entiers sur une ligne, cibles de
/// 48 px minimum, un seul bouton bleu par écran, en bas.

/// Segments défilants sobres, pour les libellés longs des
/// finances. Segment choisi bleu, texte blanc. Les autres en
/// gris sur surface grise. Hauteur 48 px, défilement horizontal
/// quand les libellés dépassent la largeur.
class SegmentsDefilantsEsc extends StatelessWidget {
  final List<String> libelles;
  final int index;
  final ValueChanged<int> onChanged;

  const SegmentsDefilantsEsc({
    super.key,
    required this.libelles,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < libelles.length; i++)
              Material(
                color: i == index ? PaletteEsc.bleu : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: Container(
                    color: Colors.transparent,
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: Text(
                        libelles[i],
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight:
                              i == index ? FontWeight.bold : FontWeight.w500,
                          color:
                              i == index
                                  ? PaletteEsc.blanc
                                  : PaletteEsc.texteSecondaire,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pastille de statut grise. Aucune couleur par statut, le texte
/// porte le sens. Le rouge reste aux refus et aux dépassements.
class PastilleStatutEsc extends StatelessWidget {
  final String libelle;
  final bool alerte;

  const PastilleStatutEsc({
    super.key,
    required this.libelle,
    this.alerte = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: PaletteEsc.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          libelle,
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: alerte ? PaletteEsc.rouge : PaletteEsc.texteSecondaire,
          ),
        ),
      ),
    );
  }
}

/// Ligne valeur en carte maquette. Carte blanche, rayon 16,
/// cercle surface, icône bleue, titre 15,5, sous titre 13,
/// valeur à droite, pastille de statut facultative.
/// Aucun carré ancien, aucune ligne plate sur fond gris.
class LigneValeurEsc extends StatelessWidget {
  final String? icone;
  final String titre;
  final String? sousTitre;
  final String? valeur;
  final String? statut;
  final bool statutAlerte;
  final VoidCallback? onTap;
  final bool separateur;

  const LigneValeurEsc({
    super.key,
    this.icone,
    required this.titre,
    this.sousTitre,
    this.valeur,
    this.statut,
    this.statutAlerte = false,
    this.onTap,
    this.separateur = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                if (icone != null) ...[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: PaletteEsc.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: IconeLucide(
                        nom: icone!,
                        taille: 22,
                        couleur: PaletteEsc.bleu,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        titre,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          height: 1.28,
                          color: PaletteEsc.texte,
                        ),
                      ),
                      if (sousTitre != null && sousTitre!.trim().isNotEmpty)
                        Text(
                          sousTitre!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            height: 1.28,
                            color: PaletteEsc.texteSecondaire,
                          ),
                        ),
                    ],
                  ),
                ),
                if (valeur != null || statut != null) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (valeur != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: NomUneLigne(
                            texte: valeur!,
                            alignment: Alignment.centerRight,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.texte,
                            ),
                          ),
                        ),
                      if (valeur != null && statut != null)
                        const SizedBox(height: 4),
                      if (statut != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: PastilleStatutEsc(
                            libelle: statut!,
                            alerte: statutAlerte,
                          ),
                        ),
                    ],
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

/// Compte exact d'une liste, texte gris, une ligne.
class CompteLignesEsc extends StatelessWidget {
  final String texte;

  const CompteLignesEsc({super.key, required this.texte});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: NomUneLigne(
        texte: texte,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: PaletteEsc.texteSecondaire,
        ),
      ),
    );
  }
}

/// Pagination honnête côté client. Dit combien de lignes sont
/// affichées sur le total réel, bouton gris pour la page suivante.
class PaginationEsc extends StatelessWidget {
  final int affichees;
  final int total;
  final VoidCallback onPlus;

  const PaginationEsc({
    super.key,
    required this.affichees,
    required this.total,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    if (affichees >= total) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Affichage $affichees sur $total',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
          const SizedBox(height: 8),
          BoutonSecondaireEsc(label: 'Afficher plus', onPressed: onPlus),
        ],
      ),
    );
  }
}

/// Rangée de pastilles de filtre défilantes, choisies en bleu.
class FiltresPastillesEsc extends StatelessWidget {
  final List<({String libelle, bool choisie, VoidCallback onTap})> pastilles;

  const FiltresPastillesEsc({super.key, required this.pastilles});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < pastilles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _PastilleFiltre(
              libelle: pastilles[i].libelle,
              choisie: pastilles[i].choisie,
              onTap: pastilles[i].onTap,
            ),
          ],
        ],
      ),
    );
  }
}

class _PastilleFiltre extends StatelessWidget {
  final String libelle;
  final bool choisie;
  final VoidCallback onTap;

  const _PastilleFiltre({
    required this.libelle,
    required this.choisie,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: choisie ? PaletteEsc.bleu : PaletteEsc.boutonSecondaire,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Center(
            child: Text(
              libelle,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                fontWeight: choisie ? FontWeight.bold : FontWeight.w500,
                color: choisie ? PaletteEsc.blanc : PaletteEsc.texte,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titre d'écran du lot 4, retour facultatif à gauche, titre
/// entier sur une ligne, trois points et plus gris à droite
/// quand ils sont fournis.
class TitreEcranLot4 extends StatelessWidget {
  final String titre;
  final bool afficheRetour;
  final VoidCallback? onPlus;
  final String tooltipPlus;
  final VoidCallback? onPoints;

  const TitreEcranLot4({
    super.key,
    required this.titre,
    this.afficheRetour = false,
    this.onPlus,
    this.tooltipPlus = 'Créer',
    this.onPoints,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (afficheRetour) ...[
          const RetourMotMaquette(),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: NomUneLigne(
            texte: titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        if (onPoints != null) ...[
          const SizedBox(width: 8),
          BoutonPointsSecondaire(onPressed: onPoints),
        ],
        if (onPlus != null) ...[
          const SizedBox(width: 8),
          BoutonCreationPlus(onPressed: onPlus, tooltip: tooltipPlus),
        ],
      ],
    );
  }
}
