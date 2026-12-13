import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Nom entier sur une seule ligne, jamais coupé. La police se réduit
/// jusqu'à ce que le nom tienne dans la largeur disponible.
class NomUneLigne extends StatelessWidget {
  final String texte;
  final TextStyle style;
  final Alignment alignment;

  const NomUneLigne({
    super.key,
    required this.texte,
    required this.style,
    this.alignment = Alignment.centerLeft,
  });

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(texte, maxLines: 1, style: style),
    );
  }
}

/// Bouton rond gris des en-têtes. Icône Lucide grise au repos,
/// pastille bleue avec le compteur réel quand il est positif.
class BoutonRondGris extends StatelessWidget {
  final String icone;
  final String tooltip;
  final VoidCallback? onPressed;
  final int compteur;
  final double tailleIcone;

  const BoutonRondGris({
    super.key,
    required this.icone,
    required this.tooltip,
    required this.onPressed,
    this.compteur = 0,
    this.tailleIcone = 22,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Tooltip(
          message: tooltip,
          child: Material(
            color: PaletteEsc.boutonSecondaire,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                width: 48,
                height: 48,
                color: Colors.transparent,
                child: Center(
                  child: IconeLucide(
                    nom: icone,
                    taille: tailleIcone,
                    couleur: PaletteEsc.texteSecondaire,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (compteur > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: const BoxDecoration(
                color: PaletteEsc.bleu,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$compteur',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: PaletteEsc.blanc,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Création en haut à droite des listes. Plus gris, jamais bleu,
/// jamais flottant.
class BoutonCreationPlus extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;

  const BoutonCreationPlus({
    super.key,
    required this.onPressed,
    this.tooltip = 'Créer',
  });

  @override
  Widget build(BuildContext context) {
    return BoutonRondGris(
      icone: 'plus',
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

/// Action secondaire en trois points, grise.
class BoutonPointsSecondaire extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;

  const BoutonPointsSecondaire({
    super.key,
    required this.onPressed,
    this.tooltip = 'Plus d’actions',
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: PaletteEsc.boutonSecondaire,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Container(
            width: 48,
            height: 48,
            color: Colors.transparent,
            child: const Center(
              child: Icon(
                Icons.more_horiz,
                size: 24,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une seule action principale bleue, en bas, pour terminer.
class BoutonPrincipalBas extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const BoutonPrincipalBas({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(onPressed: onPressed, child: Text(label)),
        ),
      ),
    );
  }
}

/// En-tête des coquilles, lot 1. Fond blanc, nom entier sur une ligne
/// à gauche, messagerie et cloche à droite, recherche pilule grise
/// pleine largeur, marges de 20 px. Aucun hamburger.
class EnTeteEsc extends StatelessWidget {
  final String nom;
  final VoidCallback onMessagerie;
  final VoidCallback onNotifications;
  final VoidCallback onRecherche;
  final int messagesNonLus;
  final int notificationsNonLues;
  final String hintRecherche;

  const EnTeteEsc({
    super.key,
    required this.nom,
    required this.onMessagerie,
    required this.onNotifications,
    required this.onRecherche,
    this.messagesNonLus = 0,
    this.notificationsNonLues = 0,
    this.hintRecherche = 'Rechercher',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: PaletteEsc.blanc,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: NomUneLigne(
                      texte: nom,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  BoutonRondGris(
                    icone: 'messenger',
                    tooltip: 'Messagerie',
                    compteur: messagesNonLus,
                    onPressed: onMessagerie,
                  ),
                  const SizedBox(width: 8),
                  BoutonRondGris(
                    icone: 'bell',
                    tooltip: 'Notifications',
                    compteur: notificationsNonLues,
                    onPressed: onNotifications,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Material(
                color: PaletteEsc.surface,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onRecherche,
                  child: SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        const IconeLucide(
                          nom: 'search',
                          taille: 20,
                          couleur: PaletteEsc.texteSecondaire,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            hintRecherche,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
