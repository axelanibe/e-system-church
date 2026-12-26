import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/announcement.dart';
import '../models/bible.dart';
import '../models/contribution.dart';
import '../models/cultes.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/plateforme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_esc.dart';
import 'abonnement_screen.dart';
import 'activites_screen.dart';
import 'annexes_screen.dart';
import 'assistant_fidele_screen.dart';
import 'attestations_screen.dart';
import 'bible_fidele_screen.dart';
import 'camps_fidele_screen.dart';
import 'chaine_priere_screen.dart';
import 'comptes_screen.dart';
import 'cotisations_screen.dart';
import 'cultes_direct_screen.dart';
import 'cultes_screen.dart';
import 'departements_screen.dart';
import 'ecole_biblique_screen.dart';
import 'finances_complement_screen.dart';
import 'fonctions_replacees_screen.dart';
import 'gouvernance_screen.dart';
import 'journal_screen.dart';
import 'member_detail_screen.dart';
import 'cartes_membres_screen.dart';
import 'member_form_screen.dart';
import 'mes_attestations_screen.dart';
import 'mon_eglise_identite_screen.dart';
import 'notifications_screen.dart';
import 'parametres_fidele_screen.dart';
import 'pastoral_screen.dart';
import 'patrimoine_screen.dart';
import 'prieres_screen.dart';
import 'receipt_screen.dart';
import 'rendez_vous_admin_screen.dart';
import 'rendez_vous_screen.dart';
import 'settings_screen.dart';
import 'temoignages_screen.dart';
import 'offrir_abonnement_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'carte_eglises_screen.dart';
import 'ma_cellule_transfert_screen.dart';
import 'mon_eglise_screen.dart';
import 'carte_fidele_screen.dart';
import 'quiz_biblique_screen.dart';
import 'enseignements_audio_screen.dart';
import 'notes_predication_screen.dart';
import 'personnel_paie_screen.dart';
import 'culte_unique_screen.dart';
import 'reunions_conseil_screen.dart';
import '../maquette/bouton_flottant_maquette.dart';

/// Une entrée du catalogue Écrans et actions, selon le rôle.
class _EcranCherchable {
  final String icone;
  final String titre;
  final String sousTitre;
  final Widget Function() ecran;

  /// Porte du Menu fidèle correspondante, si l'écran en est
  /// une des 8 : l'ouverture depuis la recherche l'inscrit
  /// dans les Récents du Menu (maquette §5).
  final String? porteMenuFidele;

  /// Anciens noms et synonymes cherchables, jamais affichés.
  final String motsCles;

  const _EcranCherchable(
    this.icone,
    this.titre,
    this.sousTitre,
    this.ecran, {
    this.porteMenuFidele,
    this.motsCles = '',
  });
}

/// Recherche globale restaurée, lot 5. Une place par rôle,
/// depuis la recherche d'en-tête. Admin mère et
/// annexe : Membres, Départements, Cultes, Finances, Écrans et
/// actions, Assistant, sur les données réelles de sa propre
/// église seulement. L'annexe ne voit ni ses sœurs ni
/// l'intérieur de la mère. Fidèle : Bible, Activités, Annonces,
/// Écrans et actions, Assistant, limité à son espace, aucun
/// admin. Pagination honnête sur les membres, aucun résultat
/// inventé.
class RechercheGlobaleScreen extends StatefulWidget {
  const RechercheGlobaleScreen({super.key});

  @override
  State<RechercheGlobaleScreen> createState() => _RechercheGlobaleScreenState();
}

class _RechercheGlobaleScreenState extends State<RechercheGlobaleScreen> {
  static const _limiteMembres = 20;
  static const _limiteAffichage = 20;

  final _controller = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  String _requete = '';
  bool _chargement = false;
  bool _chargePlus = false;

  // Admin.
  List<Member> _membres = [];
  int _membresTotal = 0;
  List<Departement> _departements = [];
  List<Culte> _cultes = [];
  List<Contribution> _finances = [];

  // Fidèle.
  List<Announcement> _annonces = [];
  List<Activite> _activites = [];
  List<ResultatRechercheBible> _versets = [];

  bool get _membre => context.read<AppState>().isMembre;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _surSaisie(String valeur) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _chercher(valeur.trim());
    });
    setState(() => _requete = valeur.trim());
  }

  Future<void> _chercher(String requete) async {
    final generation = ++_generation;
    if (requete.isEmpty) {
      setState(() {
        _chargement = false;
        _membres = [];
        _membresTotal = 0;
        _departements = [];
        _cultes = [];
        _finances = [];
        _annonces = [];
        _activites = [];
        _versets = [];
      });
      return;
    }
    setState(() => _chargement = true);
    final api = context.read<AppState>().api;
    bool correspond(String texte) {
      final mots = normaliserRecherche(
        requete,
      ).split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
      final normalise = normaliserRecherche(texte);
      return mots.every(normalise.contains);
    }

    if (_membre) {
      var annonces = <Announcement>[];
      var activites = <Activite>[];
      var versets = <ResultatRechercheBible>[];
      try {
        annonces =
            (await api.getMesAnnonces())
                .where((a) => correspond('${a.title} ${a.body}'))
                .toList();
      } catch (_) {}
      try {
        activites =
            (await api.getMesActivites())
                .where(
                  (a) => correspond(
                    '${a.titre} ${a.description ?? ''} ${a.lieu ?? ''}',
                  ),
                )
                .toList();
      } catch (_) {}
      try {
        versets = await api.rechercherBible(requete);
      } catch (_) {}
      if (!mounted || generation != _generation) return;
      setState(() {
        _annonces = annonces;
        _activites = activites;
        _versets = versets;
        _chargement = false;
      });
      return;
    }

    var membres = <Member>[];
    var membresTotal = 0;
    var departements = <Departement>[];
    var cultes = <Culte>[];
    var finances = <Contribution>[];
    try {
      final page = await api.getMembers(q: requete, limit: _limiteMembres);
      membres = page.membres;
      membresTotal = page.total;
    } catch (_) {}
    try {
      departements =
          (await api.getDepartements())
              .where((d) => correspond('${d.nom} ${d.description ?? ''}'))
              .toList();
    } catch (_) {}
    try {
      cultes =
          (await api.getCultes())
              .where(
                (c) => correspond(
                  '${c.titre} ${c.lieu ?? ''} ${c.orateur ?? ''} '
                  '${c.theme ?? ''}',
                ),
              )
              .toList();
    } catch (_) {}
    try {
      final page = await api.getContributions();
      finances =
          page.contributions
              .where(
                (c) => correspond(
                  '${c.typeLabel} ${c.membreNom ?? ''} '
                  '${c.membreMatricule ?? ''} ${c.note ?? ''} '
                  '${c.recuNumero ?? ''}',
                ),
              )
              .toList();
    } catch (_) {}
    if (!mounted || generation != _generation) return;
    setState(() {
      _membres = membres;
      _membresTotal = membresTotal;
      _departements = departements;
      _cultes = cultes;
      _finances = finances;
      _chargement = false;
    });
  }

  Future<void> _voirPlusMembres() async {
    if (_chargePlus || _membres.length >= _membresTotal) return;
    setState(() => _chargePlus = true);
    try {
      final page = await context.read<AppState>().api.getMembers(
        q: _requete,
        limit: _limiteMembres,
        offset: _membres.length,
      );
      if (!mounted) return;
      setState(() {
        _membres = [..._membres, ...page.membres];
        _membresTotal = page.total;
      });
    } catch (_) {
      // La page déjà affichée reste, rien d'inventé.
    } finally {
      if (mounted) setState(() => _chargePlus = false);
    }
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  List<_EcranCherchable> _catalogue() {
    final state = context.read<AppState>();
    final organisation = state.church?.organisation;
    if (state.isMembre) {
      // Index fidèle maquette §5.4 : titre de la porte, origine en
      // sous-ligne, chaque écran une seule fois.
      return [
        _EcranCherchable(
          'book-open',
          'Bible',
          'Accueil',
          () => const BibleFideleScreen(),
        ),
        _EcranCherchable(
          'note',
          'Notes',
          'Accueil',
          () => const NotesPredicationScreen(),
        ),
        _EcranCherchable(
          'book',
          'Journal',
          'Accueil',
          () => const JournalScreen(),
        ),
        _EcranCherchable(
          'headphones',
          'Enseignements',
          'Accueil',
          () => const EnseignementsAudioScreen(),
        ),
        _EcranCherchable(
          'wallet',
          'Cotisation',
          'Accueil',
          () => const CotisationsScreen(),
        ),
        _EcranCherchable(
          'clock',
          'Rendez-vous',
          'Accueil',
          () => const RendezVousScreen(),
        ),
        _EcranCherchable(
          'message-circle-question',
          'Quiz biblique',
          'Accueil',
          () => const QuizBibliqueScreen(),
        ),
        _EcranCherchable(
          'id-card',
          'Membre',
          'Accueil',
          () => const CarteFideleScreen(),
        ),
        _EcranCherchable(
          'building-2',
          organisation?.libellePossessif ?? 'Mon église',
          'Menu',
          () => const MonEgliseScreen(),
          porteMenuFidele: PortesMenuFidele.monEglise,
        ),
        _EcranCherchable(
          'map-pin',
          organisation?.libellePresDeMoi ?? 'Églises près de moi',
          'Accueil',
          () => const CarteEglisesScreen(),
        ),
        if (organisation?.estEglise ?? true)
          _EcranCherchable(
            'users-round',
            'Ma cellule',
            'Menu',
            () => const MaCelluleScreen(),
            porteMenuFidele: PortesMenuFidele.maCellule,
          ),
        _EcranCherchable(
          'flame',
          'Prière',
          'Menu',
          () => const PrieresScreen(),
          porteMenuFidele: PortesMenuFidele.priere,
        ),
        _EcranCherchable(
          'flame',
          'Chaîne de prière',
          'Menu',
          () => const ChainePriereScreen(),
        ),
        _EcranCherchable(
          'message-square-heart',
          'Témoignages',
          'Menu',
          () => const TemoignagesScreen(),
          porteMenuFidele: PortesMenuFidele.temoignages,
        ),
        _EcranCherchable(
          'calendar-days',
          'Calendrier',
          'Menu',
          () => const CalendrierAnnuelScreen(),
          porteMenuFidele: PortesMenuFidele.calendrier,
        ),
        _EcranCherchable(
          'graduation-cap',
          'École biblique',
          'Bible',
          () => const EcoleBibliqueScreen(),
        ),
        _EcranCherchable(
          'tent',
          'Mes camps',
          'Menu',
          () => const CampsFideleScreen(),
        ),
        _EcranCherchable(
          'award',
          'Mes attestations',
          'Menu',
          () => const MesAttestationsScreen(),
        ),
        if (!surMobileSansAchat)
          _EcranCherchable(
            'heart',
            'Offrir l’abonnement',
            'Menu',
            () => const OffrirAbonnementScreen(),
            porteMenuFidele: PortesMenuFidele.offrir,
          ),
        _EcranCherchable(
          'sparkles',
          'Assistant',
          'Menu',
          () => const AssistantFideleScreen(),
          porteMenuFidele: PortesMenuFidele.assistant,
        ),
        _EcranCherchable(
          'settings',
          'Paramètres',
          'Menu',
          () => const ParametresFideleScreen(),
          porteMenuFidele: PortesMenuFidele.parametres,
        ),
      ];
    }
    return [
      _EcranCherchable(
        'church',
        organisation?.libellePossessif ?? 'Mon église',
        organisation?.estEglise ?? true
            ? 'Présentation et identité de mon église'
            : 'Présentation et identité de mon organisation',
        () => const MonEgliseIdentiteScreen(),
      ),
      _EcranCherchable(
        'map-pin',
        organisation?.libellePresDeMoi ?? 'Églises près de moi',
        organisation?.estEglise ?? true
            ? 'Carte, liste et visite des églises consenties'
            : 'Carte, liste et visite des organisations consenties',
        () => const CarteEglisesScreen(),
      ),
      if (state.church?.peutAvoirAnnexes ?? false)
        _EcranCherchable(
          'network',
          organisation?.libelleSatellites ?? 'Mes annexes',
          'Réseau, transferts et rattachements',
          () => const AnnexesScreen(),
        ),
      _EcranCherchable(
        'id-card',
        'Membres',
        'Cartes, codes QR et impression des membres',
        () => const CartesMembresScreen(),
      ),
      _EcranCherchable(
        'scale',
        'Gouvernance',
        'Mandats, nominations et procès-verbaux',
        () => const GouvernanceScreen(),
      ),
      _EcranCherchable(
        'building-2',
        'Patrimoine',
        'Biens, salles, réservations et maintenance',
        () => const PatrimoineScreen(),
      ),
      _EcranCherchable(
        'award',
        'Actes et certificats',
        'Baptêmes, mariages et attestations',
        () => const AttestationsScreen(),
      ),
      _EcranCherchable(
        'credit-card',
        'Comptes',
        'Comptes bancaires et marchands',
        () => const ComptesScreen(),
      ),
      _EcranCherchable(
        'bell',
        'Notifications',
        'Envois et file des notifications',
        () => const NotificationsScreen(),
      ),
      _EcranCherchable(
        'book-open',
        'Bible',
        'Lire la Bible',
        () => const _BibleRechercheScreen(),
      ),
      _EcranCherchable(
        'graduation-cap',
        'École biblique',
        'Cours et parcours de formation',
        () => const EcoleBibliqueScreen(),
      ),
      _EcranCherchable(
        'users',
        'Présences',
        'Pointage et liste des présences',
        () => const CultesScreen(segmentInitial: 1, afficheRetour: true),
      ),
      _EcranCherchable(
        'video',
        'Cultes en direct',
        'Conducteur chronométré et portes',
        () => const CultesDirectScreen(),
      ),
      _EcranCherchable(
        'calendar-days',
        'Activités',
        'Sorties, réunions et formations',
        () => const ActivitesScreen(),
      ),
      if (const {
        'admin_eglise',
        'responsable_culte',
        'accueil_culte',
        'regie_culte',
      }.contains(state.role))
        _EcranCherchable(
          'video',
          'Culte',
          'Menu',
          () => const CulteUniqueScreen(),
          motsCles: 'Projection Centre Accueil Régie',
        ),
      _EcranCherchable(
        'users-round',
        'Conseil',
        'Menu',
        () => const ReunionsConseilScreen(),
      ),
      if (state.role == 'admin_eglise' || state.role == 'tresorier')
        _EcranCherchable(
          'wallet',
          'Personnel et paie',
          'Menu',
          () => const PersonnelPaieScreen(),
        ),
      _EcranCherchable(
        'calendar-days',
        'Calendrier',
        'Menu',
        () => const CalendrierAnnuelScreen(),
      ),
      _EcranCherchable(
        'headphones',
        'Enseignements',
        'Menu',
        () => const EnseignementsAudioScreen(),
      ),
      _EcranCherchable(
        'flame',
        'Prière',
        'Demandes, messages internes et chaîne',
        () => const PrieresScreen(),
      ),
      _EcranCherchable(
        'message-square-heart',
        'Témoignages',
        organisation?.estEglise ?? true
            ? 'Témoignages modérés par l’église'
            : 'Témoignages modérés par l’organisation',
        () => const TemoignagesScreen(),
      ),
      _EcranCherchable(
        'clock',
        'Rendez-vous',
        'Demandes et créneaux pastoraux',
        () => const RendezVousAdminScreen(),
      ),
      _EcranCherchable(
        'scan-line',
        'Radar pastoral',
        'Parcours, visites et accompagnement',
        () => const PastoralScreen(),
      ),
      _EcranCherchable(
        'user-check',
        'Nouveau membre',
        'Créer une fiche membre',
        () => const MemberFormScreen(),
      ),
      _EcranCherchable(
        'settings',
        'Paramètres',
        'Sécurité, clés, rôles et responsables',
        () => const SettingsScreen(),
      ),
      _EcranCherchable(
        'file-text',
        'Rapport financier',
        'Rapport financier annuel',
        () => const RapportFinancierScreen(),
      ),
      _EcranCherchable(
        'heart',
        'Promesses de don',
        'Promesses et échéances',
        () => const PromessesDonScreen(),
      ),
      _EcranCherchable(
        'heart-handshake',
        'Dons en nature',
        'Dons en nature reçus',
        () => const DonsNatureScreen(),
      ),
      if (state.church?.peutAvoirAnnexes ?? false)
        _EcranCherchable(
          'bell',
          'Alertes du réseau',
          organisation?.libelleAlertesSatellites ?? 'Alertes des annexes',
          () => const AlertesMereScreen(),
        ),
      _EcranCherchable(
        'users',
        'Serviteurs',
        'Serviteurs et planning',
        () => const ServiteursScreen(),
      ),
      _EcranCherchable(
        'folder',
        'Documents',
        'Documents classés de la gouvernance',
        () => const DocumentsScreen(),
      ),
      _EcranCherchable(
        'bell',
        'Messages admin',
        'Envois et file des notifications',
        () => const NotificationsScreen(),
      ),
      _EcranCherchable(
        'credit-card',
        'Abonnement',
        'État et renouvellement de l’abonnement',
        () => const AbonnementScreen(),
      ),
      if (!surMobileSansAchat && !(state.church?.isMere ?? true))
        _EcranCherchable(
          'heart',
          'Offrir l’abonnement',
          organisation?.libelleOffrirRacine ?? 'Offrir à l’église mère racine',
          () => const OffrirAbonnementScreen(),
        ),
    ];
  }

  List<_EcranCherchable> get _ecransTrouves {
    if (_requete.isEmpty) {
      return _membre ? _catalogue() : const [];
    }
    final mots = normaliserRecherche(
      _requete,
    ).split(RegExp(r'\s+')).where((m) => m.isNotEmpty);
    return _catalogue()
        .where((e) {
          final texte = normaliserRecherche(
            '${e.titre} ${e.sousTitre} ${e.motsCles}',
          );
          return mots.every(texte.contains);
        })
        .take(8)
        .toList();
  }

  bool get _assistantVisible {
    if (_requete.isEmpty) return !_membre;
    final q = normaliserRecherche(_requete);
    return q.contains('assistant') ||
        q.contains('aide') ||
        q.contains('question');
  }

  bool get _aucunResultat =>
      _membres.isEmpty &&
      _departements.isEmpty &&
      _cultes.isEmpty &&
      _finances.isEmpty &&
      _annonces.isEmpty &&
      _activites.isEmpty &&
      _versets.isEmpty &&
      _ecransTrouves.isEmpty &&
      !_assistantVisible;

  void _voirAnnonce(Announcement annonce) {
    showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(annonce.title),
            content: Text(
              [
                if (annonce.createdAt != null) formatDate(annonce.createdAt),
                annonce.body,
              ].join('\n\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  void _voirActivite(Activite activite) {
    showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(activite.titre),
            content: Text(
              [
                afficherDateTimeSansDecalage(activite.dateHeure),
                if (activite.lieu != null) activite.lieu!,
                if (activite.responsable != null)
                  'Avec ${activite.responsable!}',
                if (activite.description != null) activite.description!,
              ].join('\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
    );
  }

  EntreeMenuEsc _entree(
    String icone,
    String titre,
    String? sousTitre,
    VoidCallback onTap,
  ) {
    return EntreeMenuEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      onTap: onTap,
    );
  }

  Widget _groupeAssistant() {
    return GroupeMenuEsc(
      titre: 'Assistant',
      entrees: [
        _entree('message-circle-question', 'Assistant', null, () {
          context.read<PreferencesLocales?>()?.enregistrerRecentMenuFidele(
            PortesMenuFidele.assistant,
          );
          _ouvrir(const AssistantFideleScreen());
        }),
      ],
    );
  }

  Widget _resultats() {
    final state = context.read<AppState>();
    final ecrans = _ecransTrouves;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (_membres.isNotEmpty) ...[
          GroupeMenuEsc(
            titre: 'Membres',
            entrees: [
              for (final membre in _membres)
                _entree(
                  'user',
                  membre.fullName,
                  [
                    membre.matricule,
                    if ((membre.department ?? '').isNotEmpty)
                      membre.department!,
                  ].join(' · '),
                  () => _ouvrir(MemberDetailScreen(member: membre)),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '${_membres.length} sur $_membresTotal membres affichés.',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          if (_membres.length < _membresTotal)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _chargePlus ? null : _voirPlusMembres,
                  child: Text(
                    _chargePlus ? 'Chargement…' : 'Voir plus de membres',
                  ),
                ),
              ),
            ),
        ],
        if (_departements.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Départements',
            entrees: [
              for (final departement in _departements.take(_limiteAffichage))
                _entree(
                  'users-round',
                  departement.nom,
                  departement.description,
                  () => _ouvrir(const DepartementsScreen()),
                ),
            ],
          ),
        if (_cultes.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Cultes',
            entrees: [
              for (final culte in _cultes.take(_limiteAffichage))
                _entree(
                  'church',
                  culte.titre,
                  [
                    afficherDateTimeSansDecalage(culte.dateHeure),
                    if ((culte.lieu ?? '').isNotEmpty) culte.lieu!,
                  ].join(' · '),
                  () => _ouvrir(const CultesScreen(afficheRetour: true)),
                ),
            ],
          ),
        if (_finances.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Finances',
            entrees: [
              for (final contribution in _finances.take(_limiteAffichage))
                _entree(
                  'wallet',
                  '${contribution.typeLabel} · '
                      '${formatMontant(contribution.amountFcfa, state.devise)}',
                  [
                    if ((contribution.membreNom ?? '').isNotEmpty)
                      contribution.membreNom!,
                    contribution.statusLabel,
                    if ((contribution.recuNumero ?? '').isNotEmpty)
                      contribution.recuNumero!,
                  ].join(' · '),
                  () => _ouvrir(ReceiptScreen(contributionId: contribution.id)),
                ),
            ],
          ),
        if (_versets.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Bible',
            entrees: [
              for (final verset in _versets.take(_limiteAffichage))
                _entree(
                  'book-open',
                  verset.reference,
                  verset.texte,
                  () => _ouvrir(
                    _BibleRechercheScreen(
                      code: verset.code,
                      chapitre: verset.chapitre,
                      verset: verset.verset,
                    ),
                  ),
                ),
            ],
          ),
        if (_activites.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Activités',
            entrees: [
              for (final activite in _activites.take(_limiteAffichage))
                _entree(
                  'calendar-days',
                  activite.titre,
                  [
                    afficherDateTimeSansDecalage(activite.dateHeure),
                    if (activite.lieu != null) activite.lieu!,
                  ].join(' · '),
                  () => _voirActivite(activite),
                ),
            ],
          ),
        if (_annonces.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Annonces',
            entrees: [
              for (final annonce in _annonces.take(_limiteAffichage))
                _entree(
                  'megaphone',
                  annonce.title,
                  annonce.body,
                  () => _voirAnnonce(annonce),
                ),
            ],
          ),
        if (ecrans.isNotEmpty)
          GroupeMenuEsc(
            titre: 'Écrans et actions',
            entrees: [
              for (final ecran in ecrans)
                _entree(ecran.icone, ecran.titre, null, () {
                  final porte = ecran.porteMenuFidele;
                  if (porte != null) {
                    context
                        .read<PreferencesLocales?>()
                        ?.enregistrerRecentMenuFidele(porte);
                  }
                  _ouvrir(ecran.ecran());
                }),
            ],
          ),
        if (_assistantVisible) _groupeAssistant(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      appBar: const AppBarMaquette(title: Text('Recherche')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: TextField(
              controller: _controller,
              autofocus: true,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(
                hintText: 'Rechercher',
                prefixIconConstraints: BoxConstraints(
                  minWidth: 44,
                  minHeight: 44,
                ),
                prefixIcon: SizedBox(
                  width: 44,
                  child: Center(
                    child: IconeLucide(
                      nom: 'search',
                      taille: 20,
                      couleur: PaletteEsc.texteSecondaire,
                    ),
                  ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                  borderSide: BorderSide(color: PaletteEsc.bleu, width: 1.5),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _surSaisie,
              onSubmitted: (valeur) {
                _debounce?.cancel();
                _chercher(valeur.trim());
              },
            ),
          ),
          Expanded(
            child:
                _chargement
                    ? const AppLoading()
                    : _requete.isEmpty && !_membre
                    ? ListView(
                      padding: const EdgeInsets.only(bottom: 32),
                      children: [_groupeAssistant()],
                    )
                    : _aucunResultat
                    ? const EmptyState(
                      icon: Icons.search_off_outlined,
                      message: 'Rien trouvé',
                    )
                    : _resultats(),
          ),
        ],
      ),
    );
  }
}

/// Bible depuis la recherche. Écran Bible existant, retour visible.
class _BibleRechercheScreen extends StatelessWidget {
  const _BibleRechercheScreen({this.code, this.chapitre, this.verset});

  final String? code;
  final int? chapitre;
  final int? verset;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarMaquette(title: Text('Bible')),
      body: BibleFideleScreen(
        codeInitial: code,
        chapitreInitial: chapitre,
        versetInitial: verset,
      ),
    );
  }
}
