import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

/// Indicateur de chargement centré.
class AppLoading extends StatelessWidget {
  const AppLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

/// Traduit une erreur technique en phrase simple en français, pour une
/// personne qui n'a aucune notion de technologie. Une phrase déjà claire
/// est gardée telle quelle, le reste devient un message générique
/// compréhensible. Ex. « ClientException: Load failed » devient
/// « Pas de connexion internet. Vérifiez votre connexion et réessayez. »
String messageErreurSimple(Object error) {
  final brut = error.toString();
  final bas = brut.toLowerCase();
  if (bas.contains('load failed') ||
      bas.contains('socketexception') ||
      bas.contains('failed host lookup') ||
      bas.contains('network is unreachable') ||
      bas.contains('connection refused')) {
    return 'Pas de connexion internet. Vérifiez votre connexion et réessayez.';
  }
  if (bas.contains('invalid_code') || bas.contains('code inconnu')) {
    return 'Code d’église inconnu. Demandez-le à votre pasteur.';
  }
  if (bas.contains('email_taken')) {
    return 'Cet e-mail est déjà utilisé.';
  }
  if (bas.contains('401') ||
      bas.contains('unauthorized') ||
      bas.contains('mot de passe incorrect') ||
      bas.contains('e-mail ou mot de passe')) {
    return 'E-mail ou mot de passe incorrect.';
  }
  if (bas.contains('403') || bas.contains('forbidden')) {
    return 'Vous n’avez pas accès à cette fonction.';
  }
  if (bas.contains('404') || bas.contains('not found')) {
    return 'Introuvable. Vérifiez et réessayez.';
  }
  if (bas.contains('409')) {
    return 'Cette information existe déjà.';
  }
  if (bas.contains('foreign key') ||
      bas.contains('violates') ||
      bas.contains('constraint')) {
    return 'Impossible de supprimer : cet élément est encore utilisé ailleurs.';
  }
  if (bas.contains('exception') ||
      bas.contains('error') ||
      bas.contains('failed') ||
      bas.contains('null check') ||
      bas.contains('typeerror')) {
    return 'Quelque chose ne va pas. Vérifiez votre connexion et réessayez.';
  }
  // Dernier recours : on garde le message seulement s'il est court
  // et lisible (le serveur renvoie parfois un message en français) ;
  // sinon un message générique, jamais le texte technique brut.
  if (brut.length <= 120 &&
      !bas.contains('exception') &&
      !bas.contains('dio') &&
      !bas.contains('stack') &&
      !bas.contains('error') &&
      !bas.contains('failed') &&
      !RegExp(r'^\d{3}\b').hasMatch(brut.trim())) {
    return brut;
  }
  return 'Quelque chose ne va pas. Réessayez.';
}

/// Panneau d'erreur avec bouton « Réessayer ».
class AppError extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const AppError({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconeLucide(
                nom: 'circle-alert',
                taille: 48,
                couleur: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text(messageErreurSimple(message), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Réessayer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Bandeau persistant « lecture seule » (T13, D04) : abonnement expiré,
/// consultation possible, écritures bloquées. À placer en tête des
/// coquilles admin et fidèle, sous l'en-tête, tant que l'état est actif.
/// Le texte reprend celui de l'écran Mon abonnement, sans rien inventer.
class BandeauLectureSeule extends StatelessWidget {
  const BandeauLectureSeule({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: PaletteAdmin.orClair,
      child: Row(
        children: [
          const IconeLucide(
            nom: 'lock',
            taille: 18,
            couleur: PaletteAdmin.ambre,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Abonnement expiré : l’application est en lecture seule. '
              'Renouvelez-le pour modifier à nouveau.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: PaletteAdmin.violet,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligne Retour (maquette Charismatic, mise en service,
/// 6 déc. 2026) : bouton flèche 36 px, fond blanc, bordure
/// #E7E1F2, coins 12, flèche violet #2D0A5E, libellé « Retour »
/// 12 px semi-gras violet. En tête d'un sous-écran d'onglet
/// (Membres, Finances) ou d'une feuille modale, elle revient à
/// l'écran principal, jamais à l'accueil de l'onglet.
class LigneRetour extends StatelessWidget {
  final VoidCallback onPressed;

  /// Action affichée à droite, après un espaceur (maquette :
  /// bouton + de création dans la barre de retour). Sans action,
  /// le rendu ne change pas.
  final Widget? action;

  const LigneRetour({super.key, required this.onPressed, this.action});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: PaletteAdmin.bordure),
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: const IconeLucide(
              nom: 'arrow-left',
              taille: 16,
              couleur: PaletteAdmin.violet,
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Text(
          'Retour',
          style: TextStyle(
            fontSize: AppFontSizes.s12,
            fontWeight: FontWeight.w600,
            color: PaletteAdmin.violet,
          ),
        ),
        if (action != null) ...[
          const Spacer(),
          action!,
        ],
      ],
    );
  }
}

/// État vide (liste sans élément).
class EmptyState extends StatelessWidget {
  final IconData? icon;

  /// Icône widget (SVG [IconeLucide] de la maquette, T2 icônes) :
  /// quand elle est donnée, elle remplace [icon]. L'un des deux est
  /// requis.
  final Widget? icone;
  final String message;

  /// Deuxième ligne de l'état vide, sous le message (ex. aide à la
  /// création). Absente quand elle n'est pas donnée.
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    this.icon,
    this.icone,
    required this.message,
    this.description,
    this.actionLabel,
    this.onAction,
  }) : assert(icon != null || icone != null,
            'EmptyState : icon ou icone requis');

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: PaletteAdmin.surfaceDouce,
                  borderRadius:
                      BorderRadius.circular(AppRadii.md),
                ),
                child: Center(
                  child: icone != null
                      ? IconTheme(
                          data: const IconThemeData(
                            color: PaletteAdmin.violet,
                            size: 22,
                          ),
                          child: icone!,
                        )
                      : Icon(icon!,
                          size: 22, color: PaletteAdmin.violet),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                // Maquette : titre d'état vide 14 px (15 pour .empty .et,
                // 13 pour .emptyline) ; 14 est la valeur la plus courante.
                style: const TextStyle(fontSize: 14),
              ),
              if (description != null) ...[
                const SizedBox(height: 4),
                Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Titre de section (majuscules légères, espacement).
/// Maquette : 11,5 px (.sect) par défaut ; les titres mis en avant
/// (15 px) passent [taille].
class SectionTitle extends StatelessWidget {
  final String title;
  final double taille;

  const SectionTitle({super.key, required this.title, this.taille = 11.5});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: taille,
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 1.2,
            ),
      ),
    );
  }
}

/// Petite pastille colorée de statut.
class StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const StatusChip({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label,
          style: const TextStyle(fontSize: AppFontSizes.s11_5)), // Maquette : .badge 11,5.
      backgroundColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }
}

/// Carte de statistique de l'artefact : libellé en haut, sur une
/// seule ligne, valeur en mono en dessous. Le libellé et la valeur
/// se rétrécissent au lieu d'être coupés au bord de la carte.
/// L'icône est gardée au constructeur pour compatibilité, mais
/// l'artefact n'en montre pas, elle n'est plus affichée.
/// Maquette : libellé 10 px (.stat .sl), valeur 17 px (.stat .sv),
/// sauf les chiffres du tableau de bord (22 px, [tailleValeur]).
/// [variation] : texte déjà signé (« +3 », « -2 », « +0 »), null
/// quand il n'y a rien à comparer ; vert quand ça monte, rouge quand
/// ça descend, atténué quand c'est stable.
class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;

  /// Nom Lucide (maquette) : quand il est donné, il remplace [icon].
  final String? iconeLucide;
  final Color? color;

  /// Couleur de la valeur (maquette) : texte sombre par défaut.
  final Color? couleurValeur;
  final String? aide;
  final String? variation;
  final VoidCallback? onTap;
  final double tailleValeur;
  final double tailleLibelle;

  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.iconeLucide,
    this.color,
    this.couleurValeur,
    this.aide,
    this.variation,
    this.onTap,
    this.tailleValeur = 18,
    this.tailleLibelle = AppFontSizes.s10,
  }) : assert(icon != null || iconeLucide != null,
            'StatCard : icon ou iconeLucide requis');

  @override
  Widget build(BuildContext context) {
    final card = Card(
      child: Padding(
        // Vertical 12 : la pastille d'icône de 32 px tient dans
        // les grilles plates (ratio 1,9) sans débordement.
        padding:
            const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Maquette Charismatic OS : libellé à gauche, icône
            // dans une pastille douce à droite. L'icône était
            // demandée par le paramètre mais jamais affichée.
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label.toUpperCase(),
                      maxLines: 1,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontSize: tailleLibelle,
                            color: PaletteAdmin.violet.withValues(alpha: 0.7),
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: (color ?? PaletteAdmin.violet)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: iconeLucide != null
                      ? IconeLucide(
                          nom: iconeLucide!,
                          taille: 17,
                          couleur: color ?? PaletteAdmin.violet,
                        )
                      : Icon(
                          icon!,
                          size: 14,
                          color: color ?? PaletteAdmin.violet,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                // Maquette : valeur 18 px Inter extra-gras #1A1423,
                // pas de JetBrainsMono violet.
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: tailleValeur,
                  fontWeight: FontWeight.w800,
                  color: couleurValeur ?? PaletteAdmin.texte,
                ),
              ),
            ),
            if (variation != null) ...[
              const SizedBox(height: 2),
              Text(
                variation!,
                maxLines: 1,
                style: TextStyle(
                  fontSize: AppFontSizes.s11_5,
                  fontWeight: FontWeight.bold,
                  color: variation == '+0'
                      ? PaletteAdmin.violet.withValues(alpha: 0.6)
                      : variation!.startsWith('-')
                          ? PaletteAdmin.rouge
                          : PaletteAdmin.vert,
                ),
              ),
            ],
            if (aide != null) ...[
              const SizedBox(height: 2),
              Text(
                aide!,
                // 3 lignes : le tableau de bord réserve la hauteur
                // pour 3 lignes d'aide (grille 2 colonnes, ratio
                // 1,25) ; à 1 ligne les aides étaient tronquées.
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontSize: AppFontSizes.s11_5),
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: card,
    );
  }
}

/// Affiche une erreur d'API dans un SnackBar.
void showApiError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(messageErreurSimple(error)),
      backgroundColor: Theme.of(context).colorScheme.error,
    ),
  );
}

/// Affiche une confirmation dans un SnackBar.
void showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
