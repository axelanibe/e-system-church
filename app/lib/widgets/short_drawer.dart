import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import 'church_avatar.dart';
import 'mere_badge.dart';
import '../screens/a_propos_screen.dart';
import '../screens/abonnement_screen.dart';
import '../screens/annonces_screen.dart';
import '../screens/annexes_screen.dart';
import '../screens/file_hors_ligne_screen.dart';
import '../screens/mes_eglises_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/paiements_screen.dart';
import '../screens/qualite_bascule_screen.dart';
import '../screens/rapports_recus_screen.dart';
import '../screens/settings_screen.dart';

/// Tiroir désengorgé (maquette ESC, tiroir latéral) : surface plate
/// façon Facebook, sections en cartes blanches à bordure, titres de
/// section en petites majuscules atténuées. Trois sections :
/// « Réseau & publications » (Mes annexes, Rapports reçus, Annonces
/// récentes), « Outils », « Compte ». « Mes annexes » n’est plus dans
/// la grille Modules (retrait T5b, décision d’Axel, 30 nov. 2026,
/// 14 h 40) : elle se rejoint ici et depuis la section Mes annexes
/// du tableau de bord, sans doublon. Le nombre d’annexes n’est pas
/// dans l’état de l’application, donc pas de pastille sur l’entrée :
/// l’écran charge la liste lui-même. Les fonctions retirées restent
/// accessibles depuis leur écran parent : Cultes et Présences depuis
/// Modules, Suivi pastoral, Rendez-vous, Prières, Serviteurs et
/// Gouvernance depuis Modules. La Plateforme a sa propre connexion,
/// elle ne se rejoint pas depuis une église. L’en-tête montre
/// l’église courante ; le toucher change d’église (même espace
/// seulement, règle de bascule).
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
    required IconData icone,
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
              child: Icon(icone, color: PaletteAdmin.violet, size: 20),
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
            const Icon(
              Icons.chevron_right_rounded,
              color: PaletteAdmin.texteAttenue,
              size: 18,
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
    final codeVille = [church?.code, church?.city]
        .where((v) => (v ?? '').isNotEmpty)
        .join(' · ');
    return Drawer(
      elevation: 0,
      // Maquette ESC : fond #F8F6FC sur tout le tiroir, comme les
      // écrans admin (correction écarts web20).
      backgroundColor: PaletteAdmin.fond,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          InkWell(
            onTap: () => _ouvrir(context, const MesEglisesScreen()),
            child: Container(
              // Fond explicite #F8F6FC sur toute la zone d'en-tête
              // (avatar, nom, Église mère) : sans lui, la zone
              // dépend du fond du tiroir et restait #EEECF2 en
              // ligne (restes web21). Les cartes de section
              // restent blanches, comme la maquette.
              color: PaletteAdmin.fond,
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
                        radius: 24,
                        couleurRepli: PaletteAdmin.violet,
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close,
                            color: PaletteAdmin.violet),
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    church?.name ?? 'e-System Church',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    // Maquette, écran 20 : 16 px.
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontSize: 16),
                  ),
                  if (church?.isMere ?? false) ...[
                    const SizedBox(height: 6),
                    const MereBadge(),
                  ],
                  const SizedBox(height: 4),
                  if (codeVille.isNotEmpty)
                    Text(
                      codeVille,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Maquette, écran 20 : 12 px.
                      style: AppTheme.styleCode.copyWith(fontSize: 12, color: PaletteAdmin.violet),
                    ),
                  Text(
                    state.user?.fullName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // Maquette, écran 20 : 12 px.
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontSize: 12),
                  ),
                  Text(
                    state.roleLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // Maquette, écran 20 : 12 px.
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(
                            color: PaletteAdmin.texteAttenue,
                            fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(
                        Icons.swap_horiz_outlined,
                        size: 16,
                        color: PaletteAdmin.violet,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Changer d’église',
                        style: TextStyle(
                          color: PaletteAdmin.texteAttenue,
                          // Maquette, écran 20 : 12,5 px.
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(color: PaletteAdmin.bordure, height: 1),
          _titreSection('Réseau & publications'),
          _carteSection([
            _entree(
              icone: Icons.account_tree_outlined,
              titre: 'Mes annexes',
              sousTitre: 'Réseau, transferts et rattachements',
              onTap: () => _ouvrir(context, const AnnexesScreen()),
            ),
            _entree(
              icone: Icons.description_outlined,
              titre: 'Rapports reçus',
              sousTitre: 'Bilans envoyés par vos églises annexes',
              onTap: () =>
                  _ouvrir(context, const RapportsRecusScreen()),
            ),
            _entree(
              icone: Icons.campaign_outlined,
              titre: 'Annonces récentes',
              sousTitre: 'Dernières annonces du réseau',
              onTap: () => _ouvrir(context, const AnnoncesScreen()),
            ),
          ]),
          _titreSection('Outils'),
          _carteSection([
            _entree(
              icone: Icons.notifications_outlined,
              titre: 'Notifications',
              sousTitre: 'Alertes et messages aux membres',
              onTap: () =>
                  _ouvrir(context, const NotificationsScreen()),
            ),
            _entree(
              icone: Icons.credit_card_outlined,
              titre: 'Paiements automatiques',
              sousTitre: 'Échéances programmées',
              onTap: () => _ouvrir(context, const PaiementsScreen()),
            ),
            _entree(
              icone: Icons.cloud_off_outlined,
              titre: 'File hors ligne',
              sousTitre: 'Actions en attente de synchronisation',
              onTap: () =>
                  _ouvrir(context, const FileHorsLigneScreen()),
            ),
            _entree(
              icone: Icons.verified_outlined,
              titre: 'Qualité et bascule',
              sousTitre: 'Contrôles et bascule de version',
              onTap: () =>
                  _ouvrir(context, const QualiteBasculeScreen()),
            ),
          ]),
          _titreSection('Compte'),
          _carteSection([
            if (state.isAdmin)
              _entree(
                icone: Icons.payments_outlined,
                titre: 'Mon abonnement',
                sousTitre: 'État et renouvellement de l’abonnement',
                onTap: () =>
                    _ouvrir(context, const AbonnementScreen()),
              ),
            _entree(
              icone: Icons.settings_outlined,
              titre: 'Réglages',
              sousTitre: 'Profil, clés, rôles et paramètres',
              onTap: () => _ouvrir(context, const SettingsScreen()),
            ),
          ]),
          const SizedBox(height: 12),
          const Divider(color: PaletteAdmin.bordure, height: 1),
          _entree(
            icone: Icons.info_outline,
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
            leading: const Icon(Icons.logout, color: PaletteAdmin.rouge),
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
