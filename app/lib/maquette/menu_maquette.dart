import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/church.dart';
import '../models/rapport_annexe.dart';
import '../screens/abonnement_screen.dart';
import '../screens/activites_screen.dart';
import '../screens/annexes_screen.dart';
import '../screens/assistant_fidele_screen.dart';
import '../screens/calendrier_annuel_screen.dart';
import '../screens/cartes_membres_screen.dart';
import '../screens/cultes_direct_screen.dart';
import '../screens/ecole_biblique_screen.dart';
import '../screens/enfants_screen.dart';
import '../screens/gouvernance_screen.dart';
import '../screens/mon_eglise_identite_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/patrimoine_screen.dart';
import '../screens/prieres_screen.dart';
import '../screens/reunions_conseil_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/temoignages_screen.dart';
import '../state/app_state.dart';
import 'composants.dart';
import 'tokens.dart';

/// Menu mère et annexe, maquette exacte, composants neufs.
/// Titre Menu, carte code bleue, groupes, lignes titre seul.
/// Aucun sous-titre. Aucun signe de navigation à droite.
/// Chaque ligne ouvre l'écran réel existant de la fonction.
class MaquetteMenu extends StatelessWidget {
  const MaquetteMenu({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (context) => ecran));
  }

  MaquetteLigneMenu _ligne(
    BuildContext context,
    String icone,
    String titre,
    Widget ecran, {
    String? badgeTexte,
    String? etiquette,
  }) {
    return MaquetteLigneMenu(
      icone: icone,
      titre: titre,
      badgeTexte: badgeTexte,
      etiquette: etiquette,
      onTap: () => _ouvrir(context, ecran),
    );
  }

  Widget _carteCode(BuildContext context, Church? church) {
    final nom = church?.nomAffiche ?? 'e-System Church';
    final code = church?.code ?? '';
    final codeFidele = church?.codeFidele ?? church?.codeFideleDerive ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        child: InkWell(
          borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
          onTap: () => _ouvrir(context, const MonEgliseIdentiteScreen()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const MaquetteLogo(taille: 40, surBleu: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: nom,
                        style: MaquetteTokens.texte(
                          taille: 14,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.blanc,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 14,
                        children: [
                          if (code.isNotEmpty)
                            Text(
                              code,
                              style: MaquetteTokens.texte(
                                taille: 12.5,
                                poids: FontWeight.w700,
                                couleur: MaquetteTokens.blanc.withValues(
                                  alpha: 0.92,
                                ),
                              ),
                            ),
                          if (codeFidele.isNotEmpty)
                            Text(
                              codeFidele,
                              style: MaquetteTokens.texte(
                                taille: 12.5,
                                poids: FontWeight.w700,
                                couleur: MaquetteTokens.blanc.withValues(
                                  alpha: 0.92,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;
    final estMere = church?.isMere ?? true;
    final jours = state.abonnement?.joursRestants;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
      children: [
        const MaquetteTitreEcran(titre: 'Menu'),
        _carteCode(context, church),
        MaquetteGroupeMenu(
          icone: 'scale',
          titre: 'Gouvernance',
          lignes: [
            _ligne(
              context,
              'users-round',
              'Conseil',
              const ReunionsConseilScreen(),
            ),
            if (estMere)
              _ligne(context, 'network', 'Mes annexes', const AnnexesScreen())
            else
              _ligne(
                context,
                'church',
                'Mon église mère',
                const MaquetteEgliseMere(),
                etiquette: 'Lecture seule',
              ),
            _ligne(
              context,
              'church',
              'Mon église',
              const MonEgliseIdentiteScreen(),
            ),
            _ligne(context, 'scale', 'Gouvernance', const GouvernanceScreen()),
            _ligne(
              context,
              'building-2',
              'Patrimoine',
              const PatrimoineScreen(),
            ),
            _ligne(context, 'id-card', 'Membres', const CartesMembresScreen()),
            _ligne(
              context,
              'bell',
              'Notifications',
              const NotificationsScreen(),
            ),
          ],
        ),
        MaquetteGroupeMenu(
          icone: 'church',
          titre: 'Vie de l’église',
          lignes: [
            _ligne(context, 'flame', 'Prière', const PrieresScreen()),
            _ligne(
              context,
              'message-square-heart',
              'Témoignages',
              const TemoignagesScreen(),
            ),
            _ligne(
              context,
              'calendar-days',
              'Calendrier',
              const CalendrierAnnuelScreen(),
            ),
            _ligne(context, 'calendar', 'Activités', const ActivitesScreen()),
            _ligne(
              context,
              'graduation-cap',
              'École biblique',
              const EcoleBibliqueScreen(),
            ),
            _ligne(
              context,
              'video',
              'Cultes en direct',
              const CultesDirectScreen(),
            ),
            _ligne(context, 'baby', 'Écodim', const EnfantsScreen()),
          ],
        ),
        MaquetteGroupeMenu(
          icone: 'wallet',
          titre: 'Compte',
          lignes: [
            _ligne(
              context,
              'credit-card',
              'Mon abonnement',
              const AbonnementScreen(),
              badgeTexte: jours == null ? null : '$jours j',
            ),
            _ligne(
              context,
              'sparkles',
              'Assistant',
              const AssistantFideleScreen(),
            ),
            _ligne(context, 'settings', 'Réglages', const SettingsScreen()),
            MaquetteLigneMenu(
              icone: 'log-out',
              titre: 'Se déconnecter',
              onTap: () => context.read<AppState>().logout(),
            ),
          ],
        ),
      ],
    );
  }
}

/// Mon église mère, lecture seule pour une annexe.
/// Données réelles de l'API. Aucun bouton de modification.
/// Aucune bascule. Retour par le mot Retour seul.
class MaquetteEgliseMere extends StatefulWidget {
  const MaquetteEgliseMere({super.key});

  @override
  State<MaquetteEgliseMere> createState() => _MaquetteEgliseMereState();
}

class _MaquetteEgliseMereState extends State<MaquetteEgliseMere> {
  late Future<EgliseMereContact> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaMere();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MaquetteTokens.surface,
      body: Column(
        children: [
          MaquetteBarreRetour(
            titre: 'Mon église mère',
            onRetour: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: FutureBuilder<EgliseMereContact>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: MaquetteTokens.bleu,
                    ),
                  );
                }
                if (snapshot.hasError || snapshot.data == null) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: MaquetteCarte(
                      enfant: Text(
                        'Église mère non lisible pour le moment.',
                        style: MaquetteTokens.texte(
                          taille: 14,
                          couleur: MaquetteTokens.gris,
                        ),
                      ),
                    ),
                  );
                }
                final mere = snapshot.data!;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
                  children: [
                    MaquetteCarte(
                      enfant: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const MaquetteLogo(taille: 44),
                          const SizedBox(height: 10),
                          Text(
                            mere.nom,
                            style: MaquetteTokens.texte(
                              taille: 17,
                              poids: FontWeight.w700,
                            ),
                          ),
                          if ((mere.email ?? '').isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              mere.email!,
                              style: MaquetteTokens.texte(
                                taille: 13.5,
                                couleur: MaquetteTokens.gris,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      'Votre annexe reste isolée. Aucune bascule vers '
                      'l’église mère n’est possible depuis cette vue.',
                      style: MaquetteTokens.texte(
                        taille: 15,
                        couleur: MaquetteTokens.gris,
                        hauteur: 1.5,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
