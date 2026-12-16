import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/composants.dart';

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

/// Texte d'une pastille compteur, plafonné à 99+.
String texteCompteurBadge(int compteur) => compteur > 99 ? '99+' : '$compteur';

/// Bouton rond gris des en-têtes. Icône Lucide grise au repos,
/// pastille bleue avec le compteur réel quand il est positif.
class BoutonRondGris extends StatelessWidget {
  final String icone;
  final String tooltip;
  final VoidCallback? onPressed;
  final int compteur;
  final double tailleIcone;
  final String? libelle;

  const BoutonRondGris({
    super.key,
    required this.icone,
    required this.tooltip,
    required this.onPressed,
    this.compteur = 0,
    this.tailleIcone = 22,
    this.libelle,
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
            shape:
                libelle == null
                    ? const CircleBorder()
                    : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 44,
                  maxHeight: 44,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: libelle == null ? 0 : 14,
                ),
                color: Colors.transparent,
                child: Center(
                  widthFactor: 1,
                  child:
                      libelle == null
                          ? IconeLucide(
                            nom: icone,
                            taille: tailleIcone,
                            couleur: PaletteEsc.texte,
                          )
                          : Text(
                            libelle!,
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PaletteEsc.texte,
                            ),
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
              decoration: BoxDecoration(
                color: PaletteEsc.bleu,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: PaletteEsc.blanc, width: 2),
              ),
              child: Text(
                texteCompteurBadge(compteur),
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

/// Petit bouton flottant de création, bas droite, au dessus de la
/// pilule de navigation. Touche 48, icône plus 22, une seule porte.
class BoutonFlottantCreation extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;

  const BoutonFlottantCreation({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: PaletteEsc.bleu,
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: const Color(0x33000000),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: IconeLucide(
                  nom: 'plus',
                  taille: 22,
                  couleur: PaletteEsc.blanc,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Place le bouton flottant au dessus de la pilule basse, contenu
/// défilant dessous avec marge basse suffisante.
class ZoneBoutonFlottantCreation extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool visible;

  const ZoneBoutonFlottantCreation({
    super.key,
    required this.child,
    required this.onPressed,
    required this.tooltip,
    this.visible = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    final bas = MediaQuery.of(context).padding.bottom;
    return Stack(
      children: [
        child,
        Positioned(
          right: 20,
          bottom: bas + 90,
          child: BoutonFlottantCreation(tooltip: tooltip, onPressed: onPressed),
        ),
      ],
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
              child: Icon(Icons.more_horiz, size: 22, color: PaletteEsc.texte),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une seule icône Imprimer par écran, bleue pleine, en en-tête
/// à droite. Touche 44, icône 22, maquette exacte.
class BoutonImprimer extends StatelessWidget {
  final VoidCallback? onPressed;

  const BoutonImprimer({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Imprimer',
      child: Semantics(
        button: true,
        label: 'Imprimer',
        child: Material(
          color: PaletteEsc.bleu,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: const SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: IconeLucide(
                  nom: 'printer',
                  taille: 22,
                  couleur: PaletteEsc.blanc,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Petit Enregistrer aligné à côté d'Imprimer, même contenant
/// d'en-tête, gris. Touche 44, icône 22. Aucun gros bouton
/// enregistrer séparé sur les listes et détails.
class BoutonEnregistrerPetit extends StatelessWidget {
  final VoidCallback? onPressed;

  const BoutonEnregistrerPetit({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return BoutonRondGris(
      icone: 'save',
      tooltip: 'Enregistrer',
      onPressed: onPressed,
    );
  }
}

/// Une seule action principale bleue, en bas, pour terminer.
class BoutonPrincipalBas extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  const BoutonPrincipalBas({
    super.key,
    required this.label,
    required this.onPressed,
    this.danger = false,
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
          child: FilledButton(
            onPressed: onPressed,
            style:
                danger
                    ? FilledButton.styleFrom(
                      backgroundColor: PaletteEsc.rouge,
                      foregroundColor: PaletteEsc.blanc,
                    )
                    : null,
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

/// En-tête des coquilles, maquette exacte, fixe au dessus du
/// contenu défilant. Logo église 38, nom entier 15 gras, sous
/// ligne commune et code 12, boutons ronds touche 44 icône 22,
/// rendez-vous et cloche, recherche 44 rayon 14. Marges 14,
/// bordure fine en bas. Aucun hamburger.
class EnTeteEsc extends StatelessWidget {
  final String nom;
  final String? sousTitre;
  final Widget? logo;
  final VoidCallback? onLogo;

  /// Messagerie en en-tête, admin seulement. Le membre a
  /// l'onglet Clavardage, aucune seconde porte ici.
  final VoidCallback? onMessagerie;

  final VoidCallback? onRendezVous;
  final int rendezVousEnAttente;
  final VoidCallback onNotifications;
  final VoidCallback onRecherche;
  final int messagesNonLus;
  final int notificationsNonLues;
  final String hintRecherche;

  const EnTeteEsc({
    super.key,
    required this.nom,
    this.sousTitre,
    this.logo,
    this.onLogo,
    this.onMessagerie,
    this.onRendezVous,
    this.rendezVousEnAttente = 0,
    required this.onNotifications,
    required this.onRecherche,
    this.messagesNonLus = 0,
    this.notificationsNonLues = 0,
    this.hintRecherche = 'Rechercher',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: PaletteEsc.blanc,
        border: Border(bottom: BorderSide(color: PaletteEsc.ligne)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (logo != null) ...[
                    LogoAccueilMaquette(onTap: onLogo, child: logo!),
                    const SizedBox(width: 9),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NomUneLigne(
                          texte: nom,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            height: 1.12,
                            fontWeight: FontWeight.bold,
                            color: PaletteEsc.texte,
                          ),
                        ),
                        if (sousTitre != null && sousTitre!.isNotEmpty)
                          Text(
                            sousTitre!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              height: 1.18,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (onMessagerie != null) ...[
                    BoutonRondGris(
                      icone: 'messenger',
                      tooltip: 'Messagerie',
                      compteur: messagesNonLus,
                      onPressed: onMessagerie,
                    ),
                    const SizedBox(width: 7),
                  ],
                  if (onRendezVous != null) ...[
                    BoutonRondGris(
                      icone: 'calendar-clock',
                      tooltip: 'Rendez-vous',
                      compteur: rendezVousEnAttente,
                      onPressed: onRendezVous,
                    ),
                    const SizedBox(width: 7),
                  ],
                  BoutonRondGris(
                    icone: 'bell',
                    tooltip: 'Notifications',
                    compteur: notificationsNonLues,
                    onPressed: onNotifications,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Material(
                color: PaletteEsc.surface,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onRecherche,
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        const SizedBox(width: 13),
                        const IconeLucide(
                          nom: 'search',
                          taille: 22,
                          couleur: PaletteEsc.texteSecondaire,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hintRecherche,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              color: PaletteEsc.texteSecondaire,
                            ),
                          ),
                        ),
                        const SizedBox(width: 13),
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
