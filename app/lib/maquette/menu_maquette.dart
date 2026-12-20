import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/icones_lucide.dart';
import '../models/church.dart';
import '../models/rapport_annexe.dart';
import '../screens/abonnement_screen.dart';
import '../screens/activites_screen.dart';
import '../screens/annexes_screen.dart';
import '../screens/assistant_fidele_screen.dart';
import '../screens/calendrier_annuel_screen.dart';
import '../screens/compte_lot7_screens.dart';
import '../screens/enseignements_audio_screen.dart';
import '../screens/mon_eglise_identite_screen.dart';
import '../screens/offrir_abonnement_screen.dart';
import '../screens/patrimoine_screen.dart';
import '../screens/personnel_paie_screen.dart';
import '../screens/prieres_screen.dart';
import '../screens/rattachements_screen.dart';
import '../screens/recherche_globale_screen.dart';
import '../screens/reunions_conseil_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/projection_tablette_screen.dart';
import '../screens/temoignages_screen.dart';
import '../state/app_state.dart';
import '../utils/plateforme.dart';
import '../widgets/menu_esc.dart';
import 'composants.dart';
import 'tokens.dart';

/// Menu église, maquette exacte. Mère et tutelle identiques.
/// Titre Menu 24, carte code bleue, ligne nom, recherche
/// blanche, trois groupes ouverts, aucune ligne hors maquette.
/// Garde racine, tutelle sans Mes annexes ni Passer sous tutelle.
/// Mon église mère reste en lecture seule.
class MaquetteMenu extends StatefulWidget {
  const MaquetteMenu({
    super.key,
    this.ecranInitial,
    this.onOuvrirEcran,
    this.onFermerEcran,
  });

  /// Écran Menu restauré après actualisation web.
  final String? ecranInitial;

  /// Nom stable écrit dans le fragment par la coquille.
  final ValueChanged<String>? onOuvrirEcran;
  final VoidCallback? onFermerEcran;

  @override
  State<MaquetteMenu> createState() => MaquetteMenuState();
}

class MaquetteMenuState extends State<MaquetteMenu> {
  String? _ecranOuvert;
  bool _ouvertureInitialeFaite = false;
  bool _tutelleEnAttente = false;
  int? _heuresLibres;
  int? _demandesTemoignages;
  bool _accesPersonnel = false;

  @override
  void initState() {
    super.initState();
    _chargerBadges();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _ouvertureInitialeFaite) return;
      _ouvertureInitialeFaite = true;
      final ecran = widget.ecranInitial;
      if (ecran != null) ouvrirRoute(ecran, notifier: false);
    });
  }

  /// Ouvre une porte Menu par son nom de route stable.
  /// Retour navigateur et actualisation passent ici.
  bool ouvrirRoute(String route, {bool notifier = true}) {
    if (_ecranOuvert == route) return true;
    final state = context.read<AppState>();
    if (route == 'mes-annexes' && state.church?.peutAvoirAnnexes != true) {
      return false;
    }
    final ecran = switch (route) {
      'profil' =>
        state.user == null ? null : ModifierProfilScreen(user: state.user!),
      'recherche' => const RechercheGlobaleScreen(),
      'mon-eglise' => const MonEgliseIdentiteScreen(),
      'conseil' => const ReunionsConseilScreen(),
      'mes-annexes' => const AnnexesScreen(),
      'passer-sous-tutelle' => const RattachementsScreen(),
      'mon-eglise-mere' => const MaquetteEgliseMere(),
      'patrimoine' => const PatrimoineScreen(),
      'personnel-paie' => const PersonnelPaieScreen(),
      'priere' => const PrieresScreen(),
      'temoignages' => const TemoignagesScreen(),
      'activites' => const ActivitesScreen(),
      'projection' => const ProjectionTabletteScreen(),
      'calendrier' => const CalendrierAnnuelScreen(),
      'enseignements' => const EnseignementsAudioScreen(),
      'abonnement' => const AbonnementScreen(),
      'offrir' => const OffrirAbonnementScreen(),
      'assistant' => const AssistantFideleScreen(),
      'parametres' => const SettingsScreen(),
      _ => null,
    };
    if (ecran == null) return false;
    _ouvrir(context, ecran, route: route, notifier: notifier);
    return true;
  }

  Future<void> _chargerBadges() async {
    final api = context.read<AppState>().api;
    try {
      final rattachements = await api.getRattachements();
      if (mounted) {
        setState(() {
          _tutelleEnAttente = rattachements.emises.any(
            (demande) => demande.status == 'en_attente',
          );
        });
      }
    } catch (_) {}
    try {
      final chaine = await api.getChainePriere();
      if (mounted) {
        setState(() {
          _heuresLibres = chaine.creneaux.where((c) => c.estLibre).length;
        });
      }
    } catch (_) {}
    try {
      final acces = await api.accesPersonnel();
      if (mounted) {
        setState(() => _accesPersonnel = acces['mon_niveau'] != null);
      }
    } catch (_) {}
    try {
      final temoignages = await api.getTemoignages();
      if (mounted) {
        setState(() => _demandesTemoignages = temoignages.moderation.length);
      }
    } catch (_) {}
  }

  void _ouvrir(
    BuildContext context,
    Widget ecran, {
    String? route,
    bool notifier = true,
  }) {
    if (route != null) {
      _ecranOuvert = route;
      if (notifier) widget.onOuvrirEcran?.call(route);
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: route == null ? null : '/menu/$route',
            ),
            builder: (context) => ecran,
          ),
        )
        .then((_) {
          if (!mounted || route == null || _ecranOuvert != route) return;
          _ecranOuvert = null;
          widget.onFermerEcran?.call();
        });
  }

  LigneMenuExactEsc _ligne(
    BuildContext context,
    String icone,
    String titre,
    Widget ecran, {
    String? route,
    String? sousTitre,
    String? badgeTexte,
    String? etiquette,
  }) {
    return LigneMenuExactEsc(
      icone: icone,
      titre: titre,
      sousTitre: sousTitre,
      badgeTexte: badgeTexte,
      etiquette: etiquette,
      onTap: () => _ouvrir(context, ecran, route: route),
    );
  }

  Widget _carteCode(BuildContext context, Church? church) {
    final nom = church?.nomTemple ?? church?.nomAffiche ?? '';
    final code = church?.code ?? '';
    final codeFidele = church?.codeFidele ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                MaquetteLogoEglise(logoUrl: church?.logoUrl, taille: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (nom.isNotEmpty)
                        MaquetteNomUneLigne(
                          texte: nom,
                          style: MaquetteTokens.texte(
                            taille: 15,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.blanc,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (code.isNotEmpty)
                            Flexible(
                              child: Text(
                                'Tutelle $code',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 12.5,
                                  poids: FontWeight.w700,
                                  couleur: MaquetteTokens.blanc.withValues(
                                    alpha: 0.92,
                                  ),
                                ),
                              ),
                            ),
                          if (code.isNotEmpty && codeFidele.isNotEmpty)
                            const SizedBox(width: 14),
                          if (codeFidele.isNotEmpty)
                            Flexible(
                              child: Text(
                                'Fidèle $codeFidele',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 12.5,
                                  poids: FontWeight.w700,
                                  couleur: MaquetteTokens.blanc.withValues(
                                    alpha: 0.92,
                                  ),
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

  Widget _ligneNom(BuildContext context, AppState state) {
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: MaquetteTokens.blanc,
        child: InkWell(
          onTap:
              () => _ouvrir(
                context,
                ModifierProfilScreen(user: user),
                route: 'profil',
              ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                MaquetteAvatar(
                  nom: user.fullName,
                  photoUrl: user.photoUrl,
                  taille: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: user.fullName,
                        style: MaquetteTokens.texte(
                          taille: 15.5,
                          poids: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        switch (state.role) {
                          'admin_eglise' => 'Admin d’église',
                          'tresorier' => 'Trésorier',
                          'responsable_culte' => 'Responsable de culte',
                          'membre' => 'Membre',
                          _ => state.roleLabel,
                        },
                        maxLines: 1,
                        style: MaquetteTokens.texte(
                          taille: 13,
                          couleur: MaquetteTokens.gris,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const IconeLucide(
                  nom: 'pencil',
                  taille: 20,
                  couleur: MaquetteTokens.bleu,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recherche(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: MaquetteTokens.blanc,
        child: InkWell(
          onTap:
              () => _ouvrir(
                context,
                const RechercheGlobaleScreen(),
                route: 'recherche',
              ),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(
              children: [
                const IconeLucide(
                  nom: 'search',
                  taille: 22,
                  couleur: MaquetteTokens.gris,
                ),
                const SizedBox(width: 8),
                Text(
                  'Rechercher',
                  style: MaquetteTokens.texte(
                    taille: 15,
                    couleur: MaquetteTokens.gris,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
          child: Text(
            'Menu',
            maxLines: 1,
            style: MaquetteTokens.texte(
              taille: 24,
              poids: FontWeight.w800,
              hauteur: 1.15,
            ),
          ),
        ),
        _carteCode(context, church),
        _ligneNom(context, state),
        _recherche(context),
        GroupeMenuExactEsc(
          icone: 'layout-dashboard',
          titre: 'Gouvernance',
          lignes: [
            _ligne(
              context,
              'church',
              'Mon église',
              const MonEgliseIdentiteScreen(),
              route: 'mon-eglise',
            ),
            _ligne(
              context,
              'users-round',
              'Conseil',
              const ReunionsConseilScreen(),
              route: 'conseil',
            ),
            if (estMere)
              _ligne(
                context,
                'network',
                'Mes annexes',
                const AnnexesScreen(),
                route: 'mes-annexes',
              ),
            if ((church?.peutPasserSousTutelle ?? false) || _tutelleEnAttente)
              _ligne(
                context,
                'git-branch',
                'Passer sous tutelle',
                const RattachementsScreen(),
                route: 'passer-sous-tutelle',
                badgeTexte: _tutelleEnAttente ? 'En attente' : null,
              ),
            if (!estMere)
              _ligne(
                context,
                'church',
                'Mon église mère',
                const MaquetteEgliseMere(),
                route: 'mon-eglise-mere',
                etiquette: 'Lecture seule',
              ),
            _ligne(
              context,
              'building-2',
              'Patrimoine',
              const PatrimoineScreen(),
              route: 'patrimoine',
            ),
            if (state.role == 'admin_eglise' ||
                state.role == 'tresorier' ||
                _accesPersonnel)
              _ligne(
                context,
                'wallet',
                'Personnel et paie',
                const PersonnelPaieScreen(),
                route: 'personnel-paie',
                etiquette: 'Confidentiel',
              ),
          ],
        ),
        GroupeMenuExactEsc(
          icone: 'church',
          titre: 'Vie de l’église',
          lignes: [
            _ligne(
              context,
              'hand',
              'Prière',
              const PrieresScreen(),
              route: 'priere',
              badgeTexte:
                  _heuresLibres == null || _heuresLibres == 0
                      ? null
                      : '$_heuresLibres',
            ),
            _ligne(
              context,
              'star',
              'Témoignages',
              const TemoignagesScreen(),
              route: 'temoignages',
              badgeTexte:
                  _demandesTemoignages == null || _demandesTemoignages == 0
                      ? null
                      : '$_demandesTemoignages',
            ),
            _ligne(
              context,
              'calendar',
              'Activités',
              const ActivitesScreen(),
              route: 'activites',
            ),
            _ligne(
              context,
              'video',
              'Projection',
              const ProjectionTabletteScreen(),
              route: 'projection',
            ),
            _ligne(
              context,
              'calendar-days',
              'Calendrier',
              const CalendrierAnnuelScreen(),
              route: 'calendrier',
            ),
            _ligne(
              context,
              'headphones',
              'Enseignements',
              const EnseignementsAudioScreen(),
              route: 'enseignements',
            ),
          ],
        ),
        GroupeMenuExactEsc(
          icone: 'wallet',
          titre: 'Compte',
          lignes: [
            _ligne(
              context,
              'coins',
              'Mon abonnement',
              const AbonnementScreen(),
              route: 'abonnement',
              badgeTexte: estMere && jours != null ? '$jours j' : null,
            ),
            if (!estMere && !surMobileSansAchat)
              _ligne(
                context,
                'heart',
                'Offrir l’abonnement',
                const OffrirAbonnementScreen(),
                route: 'offrir',
              ),
            _ligne(
              context,
              'sparkles',
              'Assistant',
              const AssistantFideleScreen(),
              route: 'assistant',
            ),
            _ligne(
              context,
              'settings',
              'Paramètres',
              const SettingsScreen(),
              route: 'parametres',
            ),
          ],
        ),
      ],
    );
  }
}

/// Mon église mère, lecture seule pour une annexe.
/// Données réelles de l'API, aucune écriture explicative.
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
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: MaquetteTokens.blanc,
                          borderRadius: BorderRadius.circular(
                            MaquetteTokens.rayon,
                          ),
                        ),
                        child: Text(
                          'Église mère non lisible.',
                          style: MaquetteTokens.texte(
                            taille: 14,
                            couleur: MaquetteTokens.gris,
                          ),
                        ),
                      ),
                    ],
                  );
                }
                final mere = snapshot.data!;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: MaquetteTokens.blanc,
                        borderRadius: BorderRadius.circular(
                          MaquetteTokens.rayon,
                        ),
                      ),
                      child: Row(
                        children: [
                          const MaquetteLogo(taille: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                MaquetteNomUneLigne(
                                  texte: mere.nom,
                                  style: MaquetteTokens.texte(
                                    taille: 16,
                                    poids: FontWeight.w700,
                                  ),
                                ),
                                if ((mere.email ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    mere.email!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: MaquetteTokens.texte(
                                      taille: 13.5,
                                      couleur: MaquetteTokens.gris,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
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
