import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../state/app_state.dart';
import 'church_avatar.dart';
import '../screens/a_propos_screen.dart';
import '../screens/abonnement_screen.dart';
import '../screens/attestations_screen.dart';
import '../screens/gouvernance_screen.dart';
import '../screens/messages_admin_screen.dart';
import '../screens/patrimoine_screen.dart';
import '../screens/annexes_screen.dart';
import '../screens/mes_eglises_screen.dart';
import '../screens/settings_screen.dart';

/// Tiroir désengorgé (maquette Charismatic, mise en service,
/// 6 déc. 2026) : fond blanc, en-tête blanc avec carte Église mère
/// et bouton Changer d'église, sections en cartes blanches à
/// bordure, titres de section en petites majuscules atténuées.
/// Trois sections : « Réseau & publications » (Mes annexes),
/// « Administration » (Gouvernance, Patrimoine, Actes &
/// certificats, Messages admin, venus de Services, point F),
/// « Compte » (Réglages, Mon abonnement). L’Assistant n’est plus
/// dans le tiroir
/// (maquette, 6 déc. 2026) : il flotte sur l’accueil seulement,
/// sans arrière-fond, depuis la coque (HomeScreen).
/// paramètres (Paiements automatiques, File hors ligne, Qualité et
/// bascule, Sauvegarde et Drive) ne sont plus ici : elles vivent
/// dans Réglages, onglet Outils. « Mon abonnement » a quitté
/// l'onglet Outils de Réglages (correction web27, point N) : trop
/// caché en 5e onglet, il vit ici, section Compte, près de
/// Réglages. « Notifications » n'est plus ici non plus : la cloche
/// de l'en-tête et les réglages de notifications suffisent.
/// plus dans la grille Services : elle se rejoint ici et depuis la
/// section Mes annexes du tableau de bord, sans doublon. Le nombre
/// d’annexes n’est pas dans l’état de l’application, donc pas de
/// pastille sur l’entrée : l’écran charge la liste lui-même. La
/// Plateforme a sa propre connexion, elle ne se rejoint pas depuis
/// une église.
class TiroirCourt extends StatelessWidget {
  /// Aller à un onglet de la barre du bas (0 Accueil, 1 Membres,
  /// 2 Finances, 3 Modules).
  final void Function(int index) onAller;

  const TiroirCourt({super.key, required this.onAller});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ecran),
    );
  }

  /// Entrée claire, style de la maquette d'Axel : icône violet
  /// profond sur fond teinté 6 %, titre semi-bold, sous-titre
  /// atténué, petit chevron discret. Le `Expanded(column: false)`
  /// de la maquette est une erreur (Expanded n'a pas ce paramètre),
  /// il n'est pas repris.
  Widget _entree({
    required String icone,
    required String titre,
    required String sousTitre,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: PaletteAdmin.violet.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: IconeLucide(nom: icone, couleur: PaletteAdmin.violet, taille: 16),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: PaletteAdmin.violet,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sousTitre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w400,
                      color: PaletteAdmin.texteAttenue,
                    ),
                  ),
                ],
              ),
            ),
            const IconeLucide(
              nom: 'chevron-right',
              couleur: PaletteAdmin.texteAttenue,
              taille: 18,
            ),
          ],
        ),
      ),
    );
  }

  /// Titre d’une section du tiroir : petites majuscules atténuées,
  /// comme dans la maquette (texte secondaire, 11 px).
  Widget _titreSection(String titre) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        titre.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: PaletteAdmin.texteAttenue,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  /// Une section du tiroir : carte blanche à bordure claire, coins
  /// arrondis, entrées séparées par un filet, comme la maquette.
  Widget _carteSection(List<Widget> entrees) {
    final enfants = <Widget>[];
    for (var i = 0; i < entrees.length; i++) {
      if (i > 0) {
        enfants.add(const Divider(
          color: PaletteAdmin.bordure,
          height: 1,
          indent: 16,
          endIndent: 16,
        ));
      }
      enfants.add(entrees[i]);
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: PaletteAdmin.bordure),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: enfants,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;
    return Drawer(
      elevation: 0,
      // Maquette Charismatic : tiroir blanc, les cartes de
      // section restent blanches à bordure claire.
      backgroundColor: Colors.white,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ChurchAvatar(
                      church: church,
                      radius: 20,
                      couleurRepli: PaletteAdmin.violet,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Nom long sur une seule ligne : la police
                          // se réduit jusqu'à ce que le nom entier
                          // tienne (FittedBox, maquette 6 déc. 2026).
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              church?.name ?? 'e-System Church',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: AppFontSizes.s14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${church?.code ?? ''} · ${state.roleLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppFontSizes.s12,
                              color: PaletteAdmin.texteAttenue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const IconeLucide(nom: 'x', couleur: PaletteAdmin.violet),
                      tooltip: 'Fermer',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                // Carte Église mère (maquette) : ville réelle quand
                // elle est connue, jamais inventée, pastille Actuelle.
                if (church?.isMere ?? false) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: PaletteAdmin.fond,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: PaletteAdmin.bordure),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Église mère',
                                style: TextStyle(
                                  fontSize: AppFontSizes.s12_5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: PaletteAdmin.violet,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Actuelle',
                                style: TextStyle(
                                  fontSize: AppFontSizes.s11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if ((church?.city ?? '').trim().isNotEmpty)
                          Text(
                            church!.city!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppFontSizes.s12,
                              color: PaletteAdmin.texteAttenue,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // « Changer d’église » masqué pour une mère (correction
                // web27, protocole d'isolation) : une mère ne bascule
                // pas vers une annexe, le bouton n'a pas sa place
                // dans son tiroir. Il reste visible pour une annexe,
                // qui peut basculer. Le garde de _changerEglise
                // reste en place comme second verrou.
                if (!(church?.isMere ?? false))
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () =>
                          _ouvrir(context, const MesEglisesScreen()),
                      style: OutlinedButton.styleFrom(
                        side:
                            const BorderSide(color: PaletteAdmin.violet),
                        foregroundColor: PaletteAdmin.violet,
                      ),
                      child: const Text('Changer d’église'),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(color: PaletteAdmin.bordure, height: 1),
          _titreSection('Réseau & publications'),
          _carteSection([
            _entree(
              icone: 'network',
              titre: 'Mes annexes',
              sousTitre: 'Réseau, transferts et rattachements',
              onTap: () => _ouvrir(context, const AnnexesScreen()),
            ),
          ]),
          _titreSection('Administration'),
          _carteSection([
            _entree(
              icone: 'scale',
              titre: 'Gouvernance',
              sousTitre: 'Mandats, procès-verbaux, documents.',
              onTap: () => _ouvrir(context, const GouvernanceScreen()),
            ),
            _entree(
              icone: 'building-2',
              titre: 'Patrimoine',
              sousTitre: 'Biens, salles et maintenance.',
              onTap: () => _ouvrir(context, const PatrimoineScreen()),
            ),
            _entree(
              icone: 'award',
              titre: 'Actes & certificats',
              sousTitre: 'Baptêmes, mariages et attestations.',
              onTap: () => _ouvrir(context, const AttestationsScreen()),
            ),
            _entree(
              icone: 'send',
              titre: 'Messages admin',
              sousTitre: 'Messages de l’administration aux églises',
              onTap: () =>
                  _ouvrir(context, const MessagesAdminScreen()),
            ),
          ]),
          _titreSection('Compte'),
          _carteSection([
            _entree(
              icone: 'settings',
              titre: 'Réglages',
              sousTitre: 'Profil, clés, rôles et paramètres',
              onTap: () => _ouvrir(context, const SettingsScreen()),
            ),
            _entree(
              icone: 'credit-card',
              titre: 'Mon abonnement',
              sousTitre: 'État et renouvellement de l’abonnement.',
              onTap: () => _ouvrir(context, const AbonnementScreen()),
            ),
          ]),
          const SizedBox(height: 12),
          const Divider(color: PaletteAdmin.bordure, height: 1),
          _entree(
            icone: 'info',
            titre: 'À propos de e-System Church',
            sousTitre: 'L’église sans frontières',
            // Écran partagé avec l'espace membre : enveloppé ici
            // seulement, sur le chemin admin (correction écarts
            // web20). Le tiroir est déjà sous le thème admin.
            onTap: () => _ouvrir(
              context,
              Theme(
                data: AppTheme.themeAdmin(Theme.of(context)),
                child: const AProposScreen(),
              ),
            ),
          ),
          ListTile(
            leading: const IconeLucide(nom: 'log-out', couleur: PaletteAdmin.rouge),
            title: const Text(
              'Se déconnecter',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: PaletteAdmin.rouge,
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            onTap: () async {
              Navigator.of(context).pop();
              await context.read<AppState>().logout();
            },
          ),
        ],
      ),
    );
  }
}