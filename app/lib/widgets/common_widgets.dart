import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../services/api_service.dart';

/// Indicateur de chargement centré.
class AppLoading extends StatelessWidget {
  const AppLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

/// Attente visible pendant le réveil du serveur, connexion seulement.
/// Petit indicateur et texte court, rien quand le message est null.
class MessageAttenteConnexion extends StatelessWidget {
  const MessageAttenteConnexion({super.key, required this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final texte = message;
    if (texte == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              texte,
              style: const TextStyle(
                color: PaletteEsc.texteSecondaire,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Message exact d'échec de connexion, décidé par le statut et le
/// code serveur, jamais par une recherche dans le texte. Internet
/// n'est nommé que si l'appareil est déclaré hors ligne, le message
/// transport le porte alors. Serveur endormi, message serveur gardé.
String messageErreurConnexion(Object error) {
  if (error is ApiException) {
    if (error.code == 'hors_ligne' || error.code == 'serveur_injoignable') {
      if (error.message.startsWith('Serveur')) return error.message;
      return 'Pas de connexion internet. Vérifiez votre connexion et réessayez.';
    }
    if (error.statusCode == 423 || error.code == 'locked') {
      final secondes = error.retryAfterSeconds;
      if (secondes != null && secondes > 0) {
        if (secondes < 60) {
          return 'Compte verrouillé. Réessayez dans $secondes '
              '${secondes == 1 ? 'seconde' : 'secondes'}.';
        }
        final minutes = (secondes / 60).ceil();
        return 'Compte verrouillé. Réessayez dans $minutes '
            '${minutes == 1 ? 'minute' : 'minutes'}.';
      }
      if (error.message.trim().isNotEmpty &&
          !error.message.startsWith('Erreur ')) {
        return error.message;
      }
      return 'Compte verrouillé. Réessayez dans 15 minutes.';
    }
    if (error.code == 'invalid_credentials' ||
        (error.statusCode == 401 && error.code == null)) {
      return 'Identifiant ou mot de passe incorrect.';
    }
    if (error.code == 'code_2fa_invalide') {
      return 'Code de double authentification incorrect.';
    }
    const codesExact = {
      'invalid_input',
      'password_not_set',
      'pas_acces_plateforme',
      'plateforme_seulement',
      'no_church',
      'invalid_church',
      'code_2fa_requis',
    };
    if (codesExact.contains(error.code) &&
        error.message.trim().isNotEmpty &&
        !error.message.startsWith('Erreur ')) {
      return error.message;
    }
    if ((error.statusCode ?? 0) >= 500 || error.code == 'reponse_illisible') {
      return 'Le serveur ne répond pas correctement. Réessayez.';
    }
    if (error.message.trim().isNotEmpty &&
        !error.message.startsWith('Erreur ')) {
      return error.message;
    }
    return 'Quelque chose ne va pas. Réessayez.';
  }
  final bas = error.toString().toLowerCase();
  if (bas.contains('load failed') ||
      bas.contains('socketexception') ||
      bas.contains('failed host lookup') ||
      bas.contains('network is unreachable') ||
      bas.contains('connection refused') ||
      bas.contains('clientexception')) {
    return 'Pas de connexion internet. Vérifiez votre connexion et réessayez.';
  }
  return 'Quelque chose ne va pas. Réessayez.';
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
  // Écritures techniques serveur, jamais visibles client.
  // État simple court seulement, aucun nom de variable, hébergeur,
  // protocole ni prestataire.
  const marqueursTechniques = [
    'payment_secrets_key',
    'google_client',
    'oauth',
    'render',
    'prestataire',
    'fournisseur non configuré',
    'non configuré',
    'non configurée',
    'smtp',
    'webhook',
    'chiffrement des secrets',
    'secret de signature',
    'clé api',
    'stripe',
    'firebase',
    'vapid',
  ];
  if (marqueursTechniques.any(bas.contains)) {
    return 'Indisponible pour le moment.';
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
    return 'Identifiant ou mot de passe incorrect.';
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
    return 'Quelque chose ne va pas. Réessayez.';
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
              couleur: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(messageErreurSimple(message), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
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

/// Ligne Retour en mot seulement, aucune flèche.
/// Mot bleu gras, cible de 44 px minimum, action à droite
/// gardée quand elle est donnée.
class LigneRetour extends StatelessWidget {
  final VoidCallback onPressed;

  /// Action affichée à droite, après un espaceur.
  final Widget? action;

  const LigneRetour({super.key, required this.onPressed, this.action});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Semantics(
          button: true,
          label: 'Retour',
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: const Center(
                  widthFactor: 1,
                  child: Text(
                    'Retour',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (action != null) ...[const Spacer(), action!],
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
  }) : assert(
         icon != null || icone != null,
         'EmptyState : icon ou icone requis',
       );

  @override
  Widget build(BuildContext context) {
    // Maquette exacte, aucun petit carré, aucune carte vide.
    // Icône seule, message court, action seulement si utile.
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icone != null
                ? IconTheme(
                  data: const IconThemeData(
                    color: PaletteEsc.texteSecondaire,
                    size: 22,
                  ),
                  child: icone!,
                )
                : Icon(icon!, size: 22, color: PaletteEsc.texteSecondaire),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 4),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: PaletteEsc.texteSecondaire,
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
    );
  }
}

/// Titre de section maquette, 17 noir, casse normale.
class SectionTitle extends StatelessWidget {
  final String title;
  final double taille;

  const SectionTitle({super.key, required this.title, this.taille = 17});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: taille,
          fontWeight: FontWeight.w700,
          color: PaletteEsc.texte,
          letterSpacing: -0.15,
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
      label: Text(
        label,
        style: const TextStyle(fontSize: AppFontSizes.s11_5),
      ), // Maquette : .badge 11,5.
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
  }) : assert(
         icon != null || iconeLucide != null,
         'StatCard : icon ou iconeLucide requis',
       );

  @override
  Widget build(BuildContext context) {
    final card = Card(
      child: Padding(
        // Vertical 12 : la pastille d'icône de 32 px tient dans
        // les grilles plates (ratio 1,9) sans débordement.
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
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
                    color: (color ?? PaletteAdmin.violet).withValues(
                      alpha: 0.1,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child:
                      iconeLucide != null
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
                  color:
                      variation == '+0'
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
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(fontSize: AppFontSizes.s11_5),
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
      backgroundColor: PaletteEsc.texte,
    ),
  );
}

/// Affiche une confirmation dans un SnackBar.
void showSuccess(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
