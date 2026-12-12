import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/rapport_annexe.dart';
import '../state/app_state.dart';
import '../widgets/church_avatar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_esc.dart';
import 'a_propos_screen.dart';
import 'a_traiter_screen.dart';
import 'abonnement_screen.dart';
import 'activites_screen.dart';
import 'annexes_screen.dart';
import 'assistant_fidele_screen.dart';
import 'attestations_screen.dart';
import 'bible_fidele_screen.dart';
import 'cartes_membres_screen.dart';
import 'cultes_direct_screen.dart';
import 'ecole_biblique_screen.dart';
import 'gouvernance_screen.dart';
import 'messages_admin_screen.dart';
import 'mon_eglise_identite_screen.dart';
import 'notifications_screen.dart';
import 'pastoral_screen.dart';
import 'patrimoine_screen.dart';
import 'prieres_screen.dart';
import 'recherche_globale_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'serviteurs_screen.dart';
import 'settings_screen.dart';
import 'temoignages_screen.dart';

/// Menu complet et définitif de la mère et de l'annexe, lot 5,
/// façon Facebook. Carte église en tête avec chevron Identité,
/// recherche pilule, groupes plats Mon église, Administration,
/// Vie de l'église, Compte. Chaque entrée une seule fois, aucun
/// doublon avec les onglets, départements absents, ils vivent
/// dans Membres. La mère voit Mes annexes. L'annexe ne le voit
/// pas, elle voit Mon église mère en lecture seule, isolation
/// visible, aucune bascule. À traiter mène à son écran dédié
/// avec le compteur réel partagé. Technique dans Réglages.
class MenuAdminScreen extends StatefulWidget {
  const MenuAdminScreen({super.key});

  @override
  State<MenuAdminScreen> createState() => _MenuAdminScreenState();
}

class _MenuAdminScreenState extends State<MenuAdminScreen> {
  int? _aTraiter;

  @override
  void initState() {
    super.initState();
    _chargerATraiter();
  }

  Future<void> _chargerATraiter() async {
    try {
      final elements = await chargerATraiter(context.read<AppState>());
      if (!mounted) return;
      setState(() => _aTraiter = compteurATraiter(elements));
    } catch (_) {
      // Sans donnée lisible, aucun compteur affiché.
    }
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder:
                (_) => Theme(
                  data: AppTheme.themeAdmin(Theme.of(context)),
                  child: ecran,
                ),
          ),
        )
        .then((_) => _chargerATraiter());
  }

  EntreeMenuEsc _entree(
    String icone,
    String titre,
    String sousTitre,
    Widget ecran, {
    int? compteur,
  }) {
    return EntreeMenuEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      compteur: compteur,
      onTap: () => _ouvrir(ecran),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final church = state.church;
    final estMere = church?.isMere ?? true;
    final sousTitre = [
      if ((church?.code ?? '').isNotEmpty) church!.code,
      state.roleLabel,
      if ((church?.city ?? '').trim().isNotEmpty) church!.city!.trim(),
    ].join(' · ');
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        CarteEnteteMenu(
          avatar: ChurchAvatar(
            church: church,
            radius: 26,
            couleurRepli: PaletteEsc.bleu,
          ),
          nom: church?.name ?? 'e-System Church',
          sousTitre: sousTitre,
          badge: estMere ? 'Église mère' : 'Annexe',
          action: 'Identité',
          onTap:
              () => _ouvrir(const MonEgliseIdentiteScreen(sectionInitiale: 1)),
        ),
        RecherchePiluleMenu(
          onTap: () => _ouvrir(const RechercheGlobaleScreen()),
        ),
        GroupeMenuEsc(
          titre: 'Mon église',
          entrees: [
            _entree(
              'church',
              'Mon église',
              'Présentation et identité de mon église',
              const MonEgliseIdentiteScreen(),
            ),
            if (estMere)
              _entree(
                'network',
                'Mes annexes',
                'Réseau, transferts et rattachements',
                const AnnexesScreen(),
              )
            else
              _entree(
                'church',
                'Mon église mère',
                'Lecture seule, aucune bascule possible',
                const EgliseMereLectureSeuleScreen(),
              ),
            _entree(
              'id-card',
              'Cartes des membres',
              'Cartes et codes QR des membres',
              const CartesMembresScreen(),
            ),
          ],
        ),
        GroupeMenuEsc(
          titre: 'Administration',
          entrees: [
            _entree(
              'circle-alert',
              'À traiter',
              'Validations et éléments en attente',
              const ATraiterScreen(),
              compteur: _aTraiter,
            ),
            _entree(
              'scale',
              'Gouvernance',
              'Mandats, procès-verbaux et documents',
              const GouvernanceScreen(),
            ),
            _entree(
              'building-2',
              'Patrimoine',
              'Biens, salles et maintenance',
              const PatrimoineScreen(),
            ),
            _entree(
              'award',
              'Actes et certificats',
              'Baptêmes, mariages et attestations',
              const AttestationsScreen(),
            ),
            _entree(
              'send',
              'Messages admin',
              'Messages de l’administration aux églises',
              const MessagesAdminScreen(),
            ),
            _entree(
              'bell',
              'Notifications',
              'Envois et file des notifications',
              const NotificationsScreen(),
            ),
          ],
        ),
        GroupeMenuEsc(
          titre: 'Vie de l’église',
          entrees: [
            _entree(
              'book-open',
              'Bible',
              'Lire la Bible',
              const _BibleMenuScreen(),
            ),
            _entree(
              'graduation-cap',
              'École biblique',
              'Cours et parcours de formation',
              const EcoleBibliqueScreen(),
            ),
            _entree(
              'video',
              'Cultes en direct',
              'Conducteur chronométré et portes',
              const CultesDirectScreen(),
            ),
            _entree(
              'calendar-days',
              'Activités',
              'Sorties, réunions et formations',
              const ActivitesScreen(),
            ),
            _entree(
              'calendar-check',
              'Serviteurs',
              'Affectations et planning',
              const ServiteursScreen(),
            ),
            _entree(
              'flame',
              'Prières',
              'Demandes de prière des membres',
              const PrieresScreen(),
            ),
            _entree(
              'message-square-heart',
              'Témoignages',
              'Témoignages modérés par l’église',
              const TemoignagesScreen(),
            ),
            _entree(
              'clock',
              'Rendez-vous',
              'Demandes et créneaux pastoraux',
              const RendezVousAdminScreen(),
            ),
            _entree(
              'heart-handshake',
              'Suivi pastoral',
              'Visites et accompagnements',
              const PastoralScreen(),
            ),
            _entree(
              'message-circle-question',
              'Assistant ESC',
              'Aide guidée dans l’application',
              const AssistantFideleScreen(),
            ),
          ],
        ),
        GroupeMenuEsc(
          titre: 'Compte',
          entrees: [
            _entree(
              'settings',
              'Réglages',
              'Profil, clés, rôles et paramètres',
              const SettingsScreen(),
            ),
            _entree(
              'credit-card',
              'Mon abonnement',
              'État et renouvellement de l’abonnement',
              const AbonnementScreen(),
            ),
            _entree(
              'info',
              'À propos',
              'À propos de e-System Church',
              const AProposScreen(),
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

/// Bible depuis le Menu. Écran Bible existant, retour visible.
class _BibleMenuScreen extends StatelessWidget {
  const _BibleMenuScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bible')),
      body: const BibleFideleScreen(),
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
      appBar: AppBar(title: const Text('Mon église mère')),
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
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              CarteEnteteMenu(
                avatar: const CircleAvatar(
                  radius: 26,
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
