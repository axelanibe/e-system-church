import 'package:esystem_church/config/app_config.dart';
import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../maquette/composants.dart';
import 'church_avatar.dart';

/// Logo pro e-System Church, colombe et globe, fond transparent,
/// modèle intact, traits bas gauche gardés. Affiché en contain,
/// aucun recadrage, aucune pastille derrière. Validé par Axel le
/// 13 décembre 2026, remplace l'ancienne icône ESC sur l'entrée
/// vitrine et la plateforme.
class LogoApp extends StatefulWidget {
  final double taille;

  /// Animation douce d'entrée, fondu et échelle légère.
  /// Respecte le réglage système animations réduites.
  final bool anime;

  const LogoApp({super.key, this.taille = 54, this.anime = false});

  @override
  State<LogoApp> createState() => _LogoAppState();
}

class _LogoAppState extends State<LogoApp> with SingleTickerProviderStateMixin {
  late final AnimationController _controleur = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.anime) _controleur.forward();
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/logo-e-system-pro-transparent.png',
      width: widget.taille,
      height: widget.taille,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    if (!widget.anime || MediaQuery.of(context).disableAnimations) {
      return image;
    }
    final courbe = CurvedAnimation(
      parent: _controleur,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: courbe,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.92, end: 1).animate(courbe),
        child: image,
      ),
    );
  }
}

/// En-tête d'un espace connecté (accueil administrateur, accueil
/// fidèle) : nom et logo de l'église connectée. Une fois l'église
/// ou ses membres connectés, le logo e-System Church ne s'affiche
/// plus en grand : c'est le nom de leur église avec leur logo
/// (règle d'Axel, 14 novembre 2026). Sans logo, les initiales
/// (ChurchAvatar) ; sans église connectée, repli sur la marque
/// e-System Church. La pastille ESC (EnTeteClair, en haut à droite)
/// reste visible.
///
/// Maquette, écran 36 (annexe, admin) : quand l'église est une
/// annexe, on affiche en plus le rôle (« Admin d'église »), le badge
/// « Annexe » et « Église mère : <nom> · <code> ». Le nom et le code
/// de la mère sont déjà dans l'état (les églises de l'utilisateur) :
/// la ligne n'apparaît que si la mère s'y trouve, rien n'est inventé.
class EnteteEspace extends StatelessWidget {
  final Church? eglise;

  /// Fond de repli de l'avatar de l'église quand elle n'a pas de
  /// couleur (maquette ESC : le tableau de bord admin passe son
  /// violet #2D0A5E).
  final Color couleurAvatarRepli;
  final VoidCallback? onLogo;

  const EnteteEspace({
    super.key,
    required this.eglise,
    this.couleurAvatarRepli = PaletteAdmin.violet,
    this.onLogo,
  });

  @override
  Widget build(BuildContext context) {
    final eglise = this.eglise;
    if (eglise == null) return EnteteMarque(onLogo: onLogo);
    final codeVille = [
      eglise.code,
      eglise.city,
    ].where((v) => (v ?? '').isNotEmpty).join(' · ');
    // Église mère, depuis les églises de l'état (annexe, admin
    // seulement : l'en-tête fidèle ne change pas).
    final state = context.watch<AppState>();
    Church? mere;
    if (!eglise.isMere && state.isAdmin) {
      final parentId = eglise.parentChurchId;
      for (final m in state.eglises) {
        if (m.church.id == parentId) {
          mere = m.church;
          break;
        }
      }
    }
    return Row(
      children: [
        LogoAccueilMaquette(
          onTap: onLogo,
          child: ChurchAvatar(
            church: eglise,
            radius: 27,
            couleurRepli: couleurAvatarRepli,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Nom long sur une seule ligne : la police se réduit
              // jusqu'à ce que le nom entier tienne (FittedBox,
              // maquette 6 déc. 2026).
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  eglise.nomAffiche,
                  maxLines: 1,
                  // Maquette, écran 36 : nom d'église 15 px EXPL.
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              if (codeVille.isNotEmpty)
                Text(
                  codeVille,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // Maquette, écran 36 : code 11,5 px EXPL.
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 11.5),
                ),
              if (mere != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Chip(
                      label: Text(
                        'Annexe',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: PaletteAdmin.violet,
                          fontWeight: FontWeight.bold,
                          // Maquette, écran 36 : pastille 11,5 px.
                          fontSize: 11.5,
                        ),
                      ),
                      backgroundColor: PaletteAdmin.orClair,
                      side: BorderSide.none,
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.roleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // Maquette, écran 36 : rôle 11,5 px EXPL.
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Église mère : ${mere.name} · ${mere.code}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // Maquette, écran 36 : ligne mère 12 px EXPL.
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// En-tête de marque : logo + nom + devise, comme sur les écrans
/// d'accueil de la projection couleurs du logo. Ne sert plus que
/// de repli quand aucune église n'est connectée (EnteteEspace),
/// et sur les pages publiques.
class EnteteMarque extends StatelessWidget {
  const EnteteMarque({super.key, this.onLogo});

  final VoidCallback? onLogo;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        LogoAccueilMaquette(
          onTap: onLogo,
          child: const LogoApp(taille: 54),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppConfig.appName,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              Text(
                AppConfig.appSlogan,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
