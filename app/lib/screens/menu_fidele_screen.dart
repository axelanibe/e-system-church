import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../services/badge_menu_fidele.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
import '../utils/plateforme.dart';
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import 'assistant_fidele_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'carte_eglises_screen.dart';
import 'chaine_priere_screen.dart';
import 'compte_lot7_screens.dart';
import 'ma_cellule_transfert_screen.dart';
import 'mon_eglise_screen.dart';
import 'offrir_abonnement_screen.dart';
import 'parametres_fidele_screen.dart';
import 'recherche_globale_screen.dart';
import 'temoignages_screen.dart';

/// Menu fidèle organisé. Titre Menu, carte identité compacte,
/// recherche, puis Vie de l'église et Mon espace. Neuf portes
/// seulement, chacune une seule fois, ordre figé. Aucune étoile,
/// aucun Favoris, aucun Récents, aucun doublon visible. Titres
/// courts seuls. Aucun badge de groupe, aucun compteur de
/// groupe. Le badge vit sur sa ligne, Prière ou Témoignages,
/// et en total réel sur l'avatar de la pilule fixe.
/// Codes église, matricule et fidèle en une ligne compacte,
/// jamais répétés. Se déconnecter vit dans Paramètres.
class MenuFideleScreen extends StatefulWidget {
  const MenuFideleScreen({
    super.key,
    this.ecranInitial,
    this.onOuvrirEcran,
    this.onFermerEcran,
  });

  final String? ecranInitial;
  final ValueChanged<String>? onOuvrirEcran;
  final VoidCallback? onFermerEcran;

  @override
  State<MenuFideleScreen> createState() => MenuFideleScreenState();
}

class MenuFideleScreenState extends State<MenuFideleScreen> {
  String? _ecranOuvert;
  bool _ouvertureInitialeFaite = false;
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte> _carteFuture;
  late Future<BadgeMenuFidele> _badgeFuture;

  @override
  void initState() {
    super.initState();
    _charger();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _ouvertureInitialeFaite) return;
      _ouvertureInitialeFaite = true;
      final ecran = widget.ecranInitial;
      if (ecran != null) ouvrirRoute(ecran, notifier: false);
    });
  }

  bool ouvrirRoute(String route, {bool notifier = true}) {
    if (_ecranOuvert == route) return true;
    final state = context.read<AppState>();
    final ecran = switch (route) {
      'profil' =>
        state.user == null ? null : ModifierProfilScreen(user: state.user!),
      'recherche' => const RechercheGlobaleScreen(),
      'mon-eglise' => const MonEgliseScreen(),
      'eglises-pres-de-moi' => const CarteEglisesScreen(),
      'ma-cellule' => const MaCelluleScreen(),
      'priere' => const ChainePriereScreen(),
      'temoignages' => const TemoignagesScreen(),
      'calendrier' => const CalendrierAnnuelScreen(),
      'offrir' => const OffrirAbonnementScreen(),
      'assistant' => const AssistantFideleScreen(),
      'parametres' => const ParametresFideleScreen(),
      _ => null,
    };
    if (ecran == null) return false;
    _ouvrir(ecran, route: route, notifier: notifier);
    return true;
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api.getMaCarte();
    _badgeFuture = chargerBadgeMenuFidele(api);
  }

  void _recharger() => setState(_charger);

  Future<void> _ouvrir(Widget ecran, {String? route, bool notifier = true}) {
    if (route != null) {
      _ecranOuvert = route;
      if (notifier) widget.onOuvrirEcran?.call(route);
    }
    return Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: route == null ? null : '/fidele/menu/$route',
            ),
            builder:
                (_) => Theme(
                  data: AppTheme.themeMembre(Theme.of(context)),
                  child: ecran,
                ),
          ),
        )
        .then((_) {
          if (!mounted || route == null || _ecranOuvert != route) return;
          _ecranOuvert = null;
          widget.onFermerEcran?.call();
        });
  }

  String _routePorte(String id) => switch (id) {
    PortesMenuFidele.monEglise => 'mon-eglise',
    PortesMenuFidele.eglisesPresDeMoi => 'eglises-pres-de-moi',
    PortesMenuFidele.maCellule => 'ma-cellule',
    PortesMenuFidele.priere => 'priere',
    PortesMenuFidele.temoignages => 'temoignages',
    PortesMenuFidele.calendrier => 'calendrier',
    PortesMenuFidele.offrir => 'offrir',
    PortesMenuFidele.assistant => 'assistant',
    PortesMenuFidele.parametres => 'parametres',
    _ => id,
  };

  /// Les 7 portes du Menu fidèle, dans l'ordre maquette.
  static const _portes = <_PorteMenu>[
    _PorteMenu(
      PortesMenuFidele.monEglise,
      'building-2',
      'Mon église',
      _GroupeMenu.vieEglise,
      MonEgliseScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.maCellule,
      'users-round',
      'Ma cellule',
      _GroupeMenu.vieEglise,
      MaCelluleScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.priere,
      'flame',
      'Prière',
      _GroupeMenu.vieEglise,
      ChainePriereScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.temoignages,
      'message-square-heart',
      'Témoignages',
      _GroupeMenu.vieEglise,
      TemoignagesScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.calendrier,
      'calendar-days',
      'Calendrier',
      _GroupeMenu.vieEglise,
      CalendrierAnnuelScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.offrir,
      'heart',
      'Offrir l’abonnement',
      _GroupeMenu.monEspace,
      OffrirAbonnementScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.assistant,
      'sparkles',
      'Assistant',
      _GroupeMenu.monEspace,
      AssistantFideleScreen.new,
    ),
    _PorteMenu(
      PortesMenuFidele.parametres,
      'settings',
      'Paramètres',
      _GroupeMenu.monEspace,
      ParametresFideleScreen.new,
    ),
  ];

  /// Badge réel d'une porte : Prière = heures libres de la
  /// chaîne du jour, Témoignages = demandes en attente.
  /// Aucune autre porte n'a de compteur dans la maquette.
  int _badgePorte(_PorteMenu porte, BadgeMenuFidele? badge) {
    if (badge == null) return 0;
    return switch (porte.id) {
      PortesMenuFidele.priere => badge.heuresLibres,
      PortesMenuFidele.temoignages => badge.temoignagesEnAttente,
      _ => 0,
    };
  }

  MaquetteLigneMenu _ligne(_PorteMenu porte, BadgeMenuFidele? badge) {
    final badgePorte = _badgePorte(porte, badge);
    final organisation = context.read<AppState>().church?.organisation;
    final titre = switch (porte.id) {
      PortesMenuFidele.monEglise =>
        organisation?.libellePossessif ?? porte.titre,
      _ => porte.titre,
    };
    return MaquetteLigneMenu(
      icone: porte.icone,
      titre: titre,
      badgeTexte: badgePorte > 0 ? maquetteBadge(badgePorte) : null,
      onTap: () => _ouvrir(porte.ecran(), route: _routePorte(porte.id)),
    );
  }

  /// Deux groupes fixes, une entrée une place.
  /// Aucune étoile, aucun Favoris, aucun Récents.
  List<Widget> _sections(BadgeMenuFidele? badge) {
    final organisation = context.read<AppState>().church?.organisation;
    List<MaquetteLigneMenu> lignes(_GroupeMenu groupe) => [
      for (final porte in _portes.where(
        (p) =>
            p.groupe == groupe &&
            !(surMobileSansAchat && p.id == PortesMenuFidele.offrir) &&
            !((organisation?.estEglise ?? true) == false &&
                p.id == PortesMenuFidele.maCellule),
      ))
        _ligne(porte, badge),
    ];
    return [
      MaquetteGroupeMenu(
        icone: 'church',
        titre: organisation?.libelleVie ?? 'Vie de l’église',
        lignes: lignes(_GroupeMenu.vieEglise),
        fixe: true,
      ),
      MaquetteGroupeMenu(
        icone: 'user',
        titre: 'Mon espace',
        lignes: lignes(_GroupeMenu.monEspace),
        fixe: true,
      ),
    ];
  }

  /// Erreur simple, jamais avalée : message court + Réessayer.
  Widget _erreurSimple(String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            message,
            style: MaquetteTokens.texte(
              taille: 14,
              couleur: MaquetteTokens.gris,
            ),
          ),
          const SizedBox(height: 8),
          BoutonSmartFidele(
            icone: 'refresh-cw',
            label: 'Réessayer',
            style: BoutonSmartStyle.secondaire,
            onPressed: _recharger,
          ),
        ],
      ),
    );
  }

  /// Carte identité compacte, une seule carte, deux zones.
  /// Haut bleu, église, toucher ouvre Mon église.
  /// Bas blanc, membre, toucher le nom modifie le profil.
  /// Codes en une ligne, dédupliqués, sans libellés lourds.
  Widget _carteIdentite({
    required String nomEglise,
    required String? logoUrl,
    required String? logoBaseUrl,
    required String? commune,
    required String nom,
    required String? photoUrl,
    required String? codeEglise,
    required String? matricule,
    required String? codeFidele,
    required VoidCallback? onNom,
  }) {
    final codes = <String>[];
    for (final code in [codeEglise, matricule, codeFidele]) {
      final valeur = (code ?? '').trim();
      if (valeur.isNotEmpty && !codes.contains(valeur)) codes.add(valeur);
    }
    final eglise = nomEglise.isEmpty ? 'e-System Church' : nomEglise;
    final lieu = (commune ?? '').trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: MaquetteTokens.bleu,
            child: InkWell(
              onTap:
                  () => _ouvrir(const MonEgliseScreen(), route: 'mon-eglise'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    MaquetteLogoEglise(
                      logoUrl: logoUrl,
                      baseUrl: logoBaseUrl,
                      taille: 42,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MaquetteNomUneLigne(
                            texte: eglise,
                            style: MaquetteTokens.texte(
                              taille: 15,
                              poids: FontWeight.w700,
                              couleur: MaquetteTokens.blanc,
                              hauteur: 1.2,
                            ),
                          ),
                          if (lieu.isNotEmpty)
                            Text(
                              lieu,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MaquetteTokens.texte(
                                taille: 12.5,
                                couleur: MaquetteTokens.blanc.withValues(
                                  alpha: 0.85,
                                ),
                                hauteur: 1.25,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Material(
            color: MaquetteTokens.blanc,
            child: InkWell(
              onTap: onNom,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    MaquetteAvatar(nom: nom, photoUrl: photoUrl, taille: 40),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MaquetteNomUneLigne(
                            texte: nom,
                            style: MaquetteTokens.texte(
                              taille: 15.5,
                              poids: FontWeight.w700,
                              hauteur: 1.2,
                            ),
                          ),
                          if (codes.isNotEmpty)
                            Text(
                              codes.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MaquetteTokens.texte(
                                taille: 12,
                                poids: FontWeight.w600,
                                couleur: MaquetteTokens.gris,
                                hauteur: 1.3,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onNom != null)
                      const IconeLucide(
                        nom: 'pencil',
                        taille: 18,
                        couleur: MaquetteTokens.bleu,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<FideleProfil>(
      future: _profilFuture,
      builder: (context, snapshot) {
        final profil = snapshot.data;
        final nom = profil?.user.fullName ?? state.user?.fullName ?? 'Membre';
        final nomEglise = profil?.church.name ?? state.church?.name ?? '';
        final commune = profil?.church.commune ?? state.church?.commune;
        final code = profil?.church.code ?? state.church?.code;
        return FutureBuilder<MaCarte>(
          future: _carteFuture,
          builder: (context, carteSnapshot) {
            final matricule =
                carteSnapshot.data?.member.matricule ?? profil?.matricule;
            return FutureBuilder<BadgeMenuFidele>(
              future: _badgeFuture,
              builder: (context, badgeSnapshot) {
                final badge = badgeSnapshot.data;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 102),
                  children: [
                    const MaquetteTitreEcran(titre: 'Menu'),
                    if (snapshot.hasError)
                      _erreurSimple(messageErreurSimple(snapshot.error!)),
                    if (carteSnapshot.hasError)
                      _erreurSimple('Carte indisponible.'),
                    if (badgeSnapshot.hasError)
                      _erreurSimple('Compteurs indisponibles.'),
                    _carteIdentite(
                      nomEglise: nomEglise,
                      logoUrl: profil?.church.logoUrl ?? state.church?.logoUrl,
                      logoBaseUrl: state.apiBaseUrl,
                      commune: commune,
                      nom: nom,
                      photoUrl: profil?.user.photoUrl ?? state.user?.photoUrl,
                      codeEglise: code,
                      matricule: matricule,
                      codeFidele:
                          profil?.church.codeFidele ?? state.church?.codeFidele,
                      onNom:
                          profil == null
                              ? null
                              : () async {
                                await _ouvrir(
                                  ModifierProfilScreen(user: profil.user),
                                  route: 'profil',
                                );
                                if (!mounted) return;
                                setState(() {
                                  _profilFuture =
                                      context.read<AppState>().api.getMoi();
                                });
                              },
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: MaquetteRecherche(
                        onTap:
                            () => _ouvrir(
                              const RechercheGlobaleScreen(),
                              route: 'recherche',
                            ),
                      ),
                    ),
                    ..._sections(badge),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

enum _GroupeMenu { vieEglise, monEspace }

class _PorteMenu {
  const _PorteMenu(this.id, this.icone, this.titre, this.groupe, this.ecran);

  final String id;
  final String icone;
  final String titre;
  final _GroupeMenu groupe;
  final Widget Function() ecran;
}
