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
import '../widgets/bouton_smart_fidele.dart';
import '../widgets/common_widgets.dart';
import 'assistant_fidele_screen.dart';
import 'calendrier_annuel_screen.dart';
import 'chaine_priere_screen.dart';
import 'compte_lot7_screens.dart';
import 'ma_cellule_transfert_screen.dart';
import 'mon_eglise_screen.dart';
import 'offrir_abonnement_screen.dart';
import 'parametres_fidele_screen.dart';
import 'recherche_globale_screen.dart';
import 'temoignages_screen.dart';

/// Menu fidèle, maquette exacte. Titre Menu, bandeau identité
/// de l'église, ligne du membre, recherche, Favoris et Récents
/// en tête si présents, puis les deux groupes, Vie de l'église
/// et Mon espace. Huit portes seulement, chacune une seule
/// fois : une porte en Favoris ou en Récents est déplacée,
/// jamais doublée, un groupe vide est masqué. Étoile à droite
/// de chaque porte. Lignes titre seul, aucun sous-titre,
/// aucune écriture explicative. Les portes déjà présentes à
/// l'accueil ou dans la pilule (Notes, Enseignements,
/// Cotisation, Rendez-vous, Quiz, carte) ne reparaissent pas
/// ici. Une seule porte Prière, vers la chaîne de prière,
/// badge des heures libres, badge Témoignages des demandes en
/// attente. École biblique, Mes camps, Journal et Mes
/// attestations restent par la recherche globale. Se
/// déconnecter vit en bas de Paramètres, bouton smart danger,
/// jamais doublé ici.
class MenuFideleScreen extends StatefulWidget {
  const MenuFideleScreen({super.key});

  @override
  State<MenuFideleScreen> createState() => _MenuFideleScreenState();
}

class _MenuFideleScreenState extends State<MenuFideleScreen> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte> _carteFuture;
  late Future<BadgeMenuFidele> _badgeFuture;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api.getMaCarte();
    _badgeFuture = chargerBadgeMenuFidele(api);
  }

  void _recharger() => setState(_charger);

  Future<void> _ouvrir(Widget ecran) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            Theme(data: AppTheme.themeMembre(Theme.of(context)), child: ecran),
      ),
    );
  }

  /// Les 8 portes du Menu fidèle, dans l'ordre maquette.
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

  MaquetteLigneMenu _ligne(
    _PorteMenu porte,
    PreferencesLocales? preferences,
    BadgeMenuFidele? badge,
  ) {
    final badgePorte = _badgePorte(porte, badge);
    return MaquetteLigneMenu(
      icone: porte.icone,
      titre: porte.titre,
      badgeTexte: badgePorte > 0 ? maquetteBadge(badgePorte) : null,
      favori: preferences?.estFavoriMenuFidele(porte.id) ?? false,
      onFavori: () => preferences?.basculerFavoriMenuFidele(porte.id),
      onTap: () {
        preferences?.enregistrerRecentMenuFidele(porte.id);
        _ouvrir(porte.ecran());
      },
    );
  }

  /// Sections Favoris, Récents et groupes, zéro doublon :
  /// chaque porte paraît une seule fois, dans la première
  /// section qui la prend, avec son badge. Récents : 3
  /// dernières portes ouvertes hors favoris. L'en-tête de
  /// chaque section porte la somme des badges de ses portes
  /// (visible fermée, 99+) : le total du Menu reste entier,
  /// sans double compte, même si Prière ou Témoignages est
  /// en Favoris ou en Récents.
  List<Widget> _sections(
    PreferencesLocales? preferences,
    BadgeMenuFidele? badge,
  ) {
    final parId = {for (final porte in _portes) porte.id: porte};
    final favoris = <_PorteMenu>[
      for (final id in preferences?.menuFavorisFidele ?? const <String>[])
        if (parId[id] != null) parId[id]!,
    ];
    final idsFavoris = favoris.map((p) => p.id).toSet();
    final recents = <_PorteMenu>[
      for (final id in preferences?.menuRecentsFidele ?? const <String>[])
        if (parId[id] != null && !idsFavoris.contains(id)) parId[id]!,
    ].take(3).toList();
    final prises = {...idsFavoris, ...recents.map((p) => p.id)};
    List<MaquetteLigneMenu> lignes(List<_PorteMenu> portes) => [
      for (final porte in portes) _ligne(porte, preferences, badge),
    ];
    int badgeSection(List<_PorteMenu> portes) =>
        portes.fold(0, (total, p) => total + _badgePorte(p, badge));
    final vieEglise = _portes
        .where(
          (p) => p.groupe == _GroupeMenu.vieEglise && !prises.contains(p.id),
        )
        .toList();
    final monEspace = _portes
        .where(
          (p) => p.groupe == _GroupeMenu.monEspace && !prises.contains(p.id),
        )
        .toList();
    return [
      if (favoris.isNotEmpty)
        MaquetteGroupeMenu(
          icone: 'star',
          titre: 'Favoris (${favoris.length})',
          badge: badgeSection(favoris),
          lignes: lignes(favoris),
        ),
      if (recents.isNotEmpty)
        MaquetteGroupeMenu(
          icone: 'clock',
          titre: 'Récents (${recents.length})',
          badge: badgeSection(recents),
          lignes: lignes(recents),
        ),
      if (vieEglise.isNotEmpty)
        MaquetteGroupeMenu(
          icone: 'church',
          titre: 'Vie de l’église',
          compteur: vieEglise.length,
          badge: badgeSection(vieEglise),
          lignes: lignes(vieEglise),
        ),
      if (monEspace.isNotEmpty)
        MaquetteGroupeMenu(
          icone: 'user',
          titre: 'Mon espace',
          compteur: monEspace.length,
          badge: badgeSection(monEspace),
          lignes: lignes(monEspace),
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

  /// Bandeau identité de l'église, toucher ouvre Mon église.
  Widget _bandeauEglise({
    required String nomEglise,
    required String sousTitre,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: MaquetteTokens.bleu,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _ouvrir(const MonEgliseScreen()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                MaquetteAvatar(
                  nom: nomEglise.isEmpty ? 'e-System Church' : nomEglise,
                  taille: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: nomEglise.isEmpty ? 'e-System Church' : nomEglise,
                        style: MaquetteTokens.texte(
                          taille: 15,
                          poids: FontWeight.w700,
                          couleur: MaquetteTokens.blanc,
                        ),
                      ),
                      if (sousTitre.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sousTitre,
                          style: MaquetteTokens.texte(
                            taille: 12.5,
                            couleur: MaquetteTokens.blanc.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ],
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

  /// Ligne du membre, toucher le nom modifie le profil.
  Widget _ligneMembre({
    required String nom,
    required String? photoUrl,
    required String? matricule,
    required String? codeFidele,
    required VoidCallback? onNom,
  }) {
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
          onTap: onNom,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                MaquetteAvatar(nom: nom, photoUrl: photoUrl, taille: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MaquetteNomUneLigne(
                        texte: nom,
                        style: MaquetteTokens.texte(
                          taille: 15.5,
                          poids: FontWeight.w700,
                        ),
                      ),
                      if ((matricule ?? '').isNotEmpty ||
                          (codeFidele ?? '').isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 14,
                          children: [
                            if ((matricule ?? '').isNotEmpty)
                              Text(
                                'Matricule $matricule',
                                style: MaquetteTokens.texte(
                                  taille: 12.5,
                                  poids: FontWeight.w700,
                                  couleur: MaquetteTokens.gris,
                                ),
                              ),
                            if ((codeFidele ?? '').isNotEmpty)
                              Text(
                                'Code fidèle $codeFidele',
                                style: MaquetteTokens.texte(
                                  taille: 12.5,
                                  poids: FontWeight.w700,
                                  couleur: MaquetteTokens.gris,
                                ),
                              ),
                          ],
                        ),
                      ],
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final preferences = context.watch<PreferencesLocales?>();
    return FutureBuilder<FideleProfil>(
      future: _profilFuture,
      builder: (context, snapshot) {
        final profil = snapshot.data;
        final nom = profil?.user.fullName ?? state.user?.fullName ?? 'Membre';
        final nomEglise = profil?.church.name ?? state.church?.name ?? '';
        final commune = profil?.church.commune ?? state.church?.commune;
        final code = profil?.church.code ?? state.church?.code;
        final sousTitre = [
          if (commune != null && commune.isNotEmpty) commune,
          if (code != null && code.isNotEmpty) code,
        ].join(' · ');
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
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
                  children: [
                    const MaquetteTitreEcran(titre: 'Menu'),
                    if (snapshot.hasError)
                      _erreurSimple(messageErreurSimple(snapshot.error!)),
                    if (carteSnapshot.hasError)
                      _erreurSimple('Carte indisponible.'),
                    if (badgeSnapshot.hasError)
                      _erreurSimple('Compteurs indisponibles.'),
                    _bandeauEglise(nomEglise: nomEglise, sousTitre: sousTitre),
                    _ligneMembre(
                      nom: nom,
                      photoUrl: profil?.user.photoUrl ?? state.user?.photoUrl,
                      matricule: matricule,
                      codeFidele:
                          profil?.church.codeFidele ?? state.church?.codeFidele,
                      onNom: profil == null
                          ? null
                          : () async {
                              await _ouvrir(
                                ModifierProfilScreen(user: profil.user),
                              );
                              if (!mounted) return;
                              setState(() {
                                _profilFuture = context
                                    .read<AppState>()
                                    .api
                                    .getMoi();
                              });
                            },
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: MaquetteRecherche(
                        onTap: () => _ouvrir(const RechercheGlobaleScreen()),
                      ),
                    ),
                    ..._sections(preferences, badge),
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
