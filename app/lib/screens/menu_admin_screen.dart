import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/rapport_annexe.dart';
import '../state/app_state.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_esc.dart';
import 'abonnement_screen.dart';
import 'activites_screen.dart';
import 'annexes_screen.dart';
import 'assistant_fidele_screen.dart';
import 'attestations_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'cartes_membres_screen.dart';
import 'enfants_screen.dart';
import 'cultes_direct_screen.dart';
import 'ecole_biblique_screen.dart';
import 'enseignements_audio_screen.dart';
import 'gouvernance_screen.dart';
import 'mon_eglise_identite_screen.dart';
import 'notifications_screen.dart';
import 'pastoral_screen.dart';
import 'patrimoine_screen.dart';
import 'prieres_screen.dart';
import 'settings_screen.dart';
import 'temoignages_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Menu admin, lot 1. Liste plate, titre seul, aucune carte
/// raccourci, aucun sous-titre. Groupes Gouvernance, Vie de
/// l'église, Mon espace. Code église en carte compacte en tête.
/// Bible dans les onglets, hors Menu. Assistant ici et dans la
/// recherche, jamais flottant. Une porte par fonction.
class MenuAdminScreen extends StatelessWidget {
  const MenuAdminScreen({super.key});

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            Theme(data: AppTheme.themeAdmin(Theme.of(context)), child: ecran),
      ),
    );
  }

  EntreeMenuEsc _entree(
    BuildContext context,
    String icone,
    String titre,
    String sousTitre,
    Widget ecran,
  ) {
    return EntreeMenuEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      onTap: () => _ouvrir(context, ecran),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;
    final estMere = church?.isMere ?? true;
    final sousTitre = [
      state.roleLabel,
      if ((church?.city ?? '').trim().isNotEmpty) church!.city!.trim(),
    ].join(' · ');
    return ListView(
      padding: const EdgeInsets.only(bottom: 104),
      children: [
        CarteEnteteMenu(
          avatar: ChurchAvatar(
            church: church,
            radius: 22,
            couleurRepli: PaletteEsc.bleu,
          ),
          nom: church?.name ?? 'e-System Church',
          sousTitre: sousTitre,
          badge: estMere ? 'Église mère' : 'Annexe',
        ),
        CarteCodeEglise(code: church?.code),
        GroupeMenuEsc(
          sousTitres: false,
          limite: null,
          titre: 'Gouvernance',
          entrees: [
            if (estMere)
              _entree(
                context,
                'network',
                'Mes annexes',
                'Réseau et rattachements',
                const AnnexesScreen(),
              )
            else
              _entree(
                context,
                'church',
                'Mon église mère',
                'Lecture seule, aucune bascule possible',
                const EgliseMereLectureSeuleScreen(),
              ),
            _entree(
              context,
              'church',
              'Mon église',
              'Présentation et identité de mon église',
              const MonEgliseIdentiteScreen(),
            ),
            _entree(
              context,
              'scale',
              'Gouvernance',
              'Mandats, nominations et procès-verbaux',
              const GouvernanceScreen(),
            ),
            _entree(
              context,
              'building-2',
              'Patrimoine',
              'Biens, salles, réservations et maintenance',
              const PatrimoineScreen(),
            ),
            _entree(
              context,
              'award',
              'Actes et certificats',
              'Baptêmes, mariages et attestations',
              const AttestationsScreen(),
            ),
            _entree(
              context,
              'id-card',
              'Membres',
              'Cartes, codes QR et impression',
              const CartesMembresScreen(),
            ),
            _entree(
              context,
              'bell',
              'Notifications',
              'Envois et file des notifications',
              const NotificationsScreen(),
            ),
          ],
        ),
        GroupeMenuEsc(
          sousTitres: false,
          limite: null,
          titre: 'Vie de l’église',
          entrees: [
            _entree(
              context,
              'graduation-cap',
              'École biblique',
              'Cours et parcours de formation',
              const EcoleBibliqueScreen(),
            ),
            _entree(
              context,
              'video',
              'Cultes en direct',
              'Conducteur chronométré et portes',
              const CultesDirectScreen(),
            ),
            _entree(
              context,
              'calendar-days',
              'Activités',
              'Sorties, réunions et formations',
              const ActivitesScreen(),
            ),
            _entree(
              context,
              'calendar-days',
              'Calendrier',
              'Événements de l’année',
              const CalendrierAnnuelScreen(),
            ),
            _entree(
              context,
              'users',
              'Écodim',
              'Enfants, classes et pointage',
              const EnfantsScreen(),
            ),
            _entree(
              context,
              'flame',
              'Prière',
              'Demandes, messages internes et chaîne',
              const PrieresScreen(),
            ),
            _entree(
              context,
              'circle-play',
              'Enseignements audio',
              'Publier et modérer les enseignements',
              const EnseignementsAudioScreen(),
            ),
            _entree(
              context,
              'message-square-heart',
              'Témoignages',
              'Témoignages modérés par l’église',
              const TemoignagesScreen(),
            ),
            _entree(
              context,
              'scan-line',
              'Radar pastoral',
              'Parcours, visites et accompagnement',
              const PastoralScreen(),
            ),
          ],
        ),
        GroupeMenuEsc(
          sousTitres: false,
          limite: null,
          titre: 'Mon espace',
          entrees: [
            _entree(
              context,
              'message-circle-question',
              'Assistant ESC',
              'Aide guidée',
              const AssistantFideleScreen(),
            ),
            _entree(
              context,
              'settings',
              'Réglages',
              'Profil, clés, rôles et paramètres',
              const SettingsScreen(),
            ),
            _entree(
              context,
              'credit-card',
              'Mon abonnement',
              'État et renouvellement de l’abonnement',
              const AbonnementScreen(),
            ),
            EntreeMenuEsc(
              icone: 'log-out',
              titre: 'Se déconnecter',
              destructif: true,
              onTap: () => context.read<AppState>().logout(),
            ),
          ],
        ),
      ],
    );
  }
}

/// Mon église mère, lecture seule pour une annexe. Données réelles
/// de l'API, aucun bouton de modification, aucune bascule.
class EgliseMereLectureSeuleScreen extends StatefulWidget {
  const EgliseMereLectureSeuleScreen({super.key});

  @override
  State<EgliseMereLectureSeuleScreen> createState() =>
      _EgliseMereLectureSeuleScreenState();
}

class _EgliseMereLectureSeuleScreenState
    extends State<EgliseMereLectureSeuleScreen> {
  late Future<EgliseMereContact> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<AppState>().api.getMaMere();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final parentId = state.church?.parentChurchId;
    String? codeMere;
    for (final m in state.eglises) {
      if (m.church.id == parentId) {
        codeMere = m.church.code;
        break;
      }
    }
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Mon église mère')),
      body: FutureBuilder<EgliseMereContact>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoading();
          }
          if (snapshot.hasError || snapshot.data == null) {
            return const EmptyState(
              icon: Icons.church_outlined,
              message: 'Église mère non lisible pour le moment.',
            );
          }
          final mere = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
            children: [
              CarteEnteteMenu(
                avatar: const CircleAvatar(
                  radius: 22,
                  backgroundColor: PaletteEsc.boutonSecondaire,
                  child: Text(
                    'ESC',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: PaletteEsc.bleu,
                    ),
                  ),
                ),
                nom: mere.nom,
                sousTitre: [
                  if (codeMere != null && codeMere.isNotEmpty) codeMere,
                  if ((mere.email ?? '').isNotEmpty) mere.email!,
                ].join(' · '),
                badge: 'Lecture seule',
              ),
              const SizedBox(height: 16),
              const Text(
                'Votre annexe reste isolée. Aucune bascule vers '
                'l’église mère n’est possible depuis cette vue.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  color: PaletteEsc.texteSecondaire,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
