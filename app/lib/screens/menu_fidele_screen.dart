import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../maquette/composants.dart';
import '../maquette/tokens.dart';
import '../models/fidele.dart';
import '../services/preferences_locales.dart';
import '../state/app_state.dart';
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

/// Menu fidèle, maquette refonte exacte. Huit portes seulement,
/// deux groupes, Vie de l'église et Mon espace. Favoris à
/// l'étoile et trois récents en tête, portes déplacées, jamais
/// doublées. Aucun sous-titre, aucune écriture explicative.
/// Les portes déjà présentes à l'accueil ou dans la pilule
/// (Notes, Enseignements, Cotisation, Rendez-vous, Quiz, carte)
/// ne reparaissent pas ici. Audit intérieurs PR218 gardé :
/// doublons et portes mortes retirés, une seule porte Prière
/// avec badge des heures libres, École biblique, Mes camps,
/// Journal et Mes attestations restent par la recherche
/// globale. Se déconnecter vit en bas de Paramètres, bouton
/// smart danger, jamais doublé ici.
class MenuFideleScreen extends StatefulWidget {
  const MenuFideleScreen({super.key});

  @override
  State<MenuFideleScreen> createState() => _MenuFideleScreenState();
}

class _Porte {
  const _Porte(
    this.id,
    this.icone,
    this.titre,
    this.groupe,
    this.ecran, {
    this.badge = 0,
  });

  final String id;
  final String icone;
  final String titre;
  final String groupe;
  final Widget ecran;
  final int badge;
}

class _MenuFideleScreenState extends State<MenuFideleScreen> {
  late Future<FideleProfil> _profilFuture;
  late Future<MaCarte?> _carteFuture;
  int _heuresLibres = 0;

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    _profilFuture = api.getMoi();
    _carteFuture = api
        .getMaCarte()
        .then<MaCarte?>((carte) => carte)
        .catchError((_) => null);
    api
        .getChainePriere()
        .then((jour) {
          if (!mounted) return;
          final total = jour.totalCreneaux;
          final libres =
              total > jour.heuresCouvertes ? total - jour.heuresCouvertes : 0;
          setState(() => _heuresLibres = libres);
        })
        .catchError((_) {});
  }

  Future<void> _ouvrir(_Porte porte) async {
    // Récents en arrière-plan, navigation jamais bloquée stockage.
    context
        .read<PreferencesLocales>()
        .toucherMenuFidele(porte.id)
        .catchError((_) {});
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder:
            (_) => Theme(
              data: AppTheme.themeMembre(Theme.of(context)),
              child: porte.ecran,
            ),
      ),
    );
  }

  Future<void> _ouvrirEcran(Widget ecran) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder:
            (_) => Theme(
              data: AppTheme.themeMembre(Theme.of(context)),
              child: ecran,
            ),
      ),
    );
  }

  List<_Porte> get _portes => [
    const _Porte('monEglise', 'building-2', 'Mon église', 'vie', MonEgliseScreen()),
    const _Porte(
      'cellule',
      'users-round',
      'Ma cellule',
      'vie',
      MaCelluleScreen(),
    ),
    _Porte(
      'priere',
      'flame',
      'Prière',
      'vie',
      const ChainePriereScreen(),
      badge: _heuresLibres,
    ),
    const _Porte(
      'temoignages',
      'message-square-heart',
      'Témoignages',
      'vie',
      TemoignagesScreen(),
    ),
    const _Porte(
      'calendrier',
      'calendar-days',
      'Calendrier',
      'vie',
      CalendrierAnnuelScreen(),
    ),
    const _Porte(
      'offrir',
      'heart',
      'Offrir l’abonnement',
      'espace',
      OffrirAbonnementScreen(),
    ),
    const _Porte(
      'assistant',
      'sparkles',
      'Assistant',
      'espace',
      AssistantFideleScreen(),
    ),
    const _Porte(
      'reglages',
      'settings',
      'Paramètres',
      'espace',
      ParametresFideleScreen(),
    ),
  ];

  Widget _ligne(_Porte porte, bool favori) {
    return Material(
      color: MaquetteTokens.blanc,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _ouvrir(porte),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: MaquetteTokens.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: IconeLucide(
                          nom: porte.icone,
                          taille: 20,
                          couleur: MaquetteTokens.bleu,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        porte.titre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: MaquetteTokens.texte(
                          taille: 15.5,
                          poids: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (porte.badge > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: MaquetteTokens.bleu,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          maquetteBadge(porte.badge),
                          style: MaquetteTokens.texte(
                            taille: 12,
                            poids: FontWeight.w700,
                            couleur: MaquetteTokens.blanc,
                            hauteur: 1,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label:
                favori
                    ? 'Retirer des favoris, ${porte.titre}'
                    : 'Ajouter aux favoris, ${porte.titre}',
            child: InkWell(
              onTap:
                  () => context
                      .read<PreferencesLocales>()
                      .basculerMenuFideleFavori(porte.id),
              child: SizedBox(
                width: 48,
                height: 52,
                child: Center(
                  child: IconeLucide(
                    nom: 'star',
                    taille: 20,
                    couleur: favori ? MaquetteTokens.bleu : MaquetteTokens.gris,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(
    String titre,
    String icone,
    List<_Porte> portes,
    Set<String> favoris,
  ) {
    if (portes.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                IconeLucide(
                  nom: icone,
                  taille: 20,
                  couleur: MaquetteTokens.bleu,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titre,
                    style: MaquetteTokens.texte(
                      taille: 15,
                      poids: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${portes.length}',
                  style: MaquetteTokens.texte(
                    taille: 13,
                    poids: FontWeight.w700,
                    couleur: MaquetteTokens.gris,
                  ),
                ),
              ],
            ),
          ),
          for (final porte in portes) ...[
            const Divider(height: 1, thickness: 1, color: MaquetteTokens.ligne),
            _ligne(porte, favoris.contains(porte.id)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final prefs = context.watch<PreferencesLocales>();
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

        final portes = _portes;
        final parId = {for (final p in portes) p.id: p};
        final favoris =
            prefs.menuFideleFavoris
                .where(parId.containsKey)
                .map((id) => parId[id]!)
                .toList();
        final favIds = favoris.map((p) => p.id).toSet();
        final recents =
            prefs.menuFideleRecents
                .where((id) => parId.containsKey(id) && !favIds.contains(id))
                .take(3)
                .map((id) => parId[id]!)
                .toList();
        final places = {...favIds, ...recents.map((p) => p.id)};
        List<_Porte> reste(String groupe) =>
            portes
                .where((p) => p.groupe == groupe && !places.contains(p.id))
                .toList();

        return FutureBuilder<MaCarte?>(
          future: _carteFuture,
          builder: (context, carteSnapshot) {
            final matricule =
                carteSnapshot.data?.member.matricule ?? profil?.matricule;
            final codeFidele =
                profil?.church.codeFidele ?? state.church?.codeFidele;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 102),
          children: [
            const MaquetteTitreEcran(titre: 'Menu'),
            // Bandeau identité de l'église, toucher ouvre Mon église.
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: MaquetteTokens.bleu,
                borderRadius: BorderRadius.circular(MaquetteTokens.rayon),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _ouvrirEcran(const MonEgliseScreen()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        MaquetteAvatar(
                          nom:
                              nomEglise.isEmpty ? 'e-System Church' : nomEglise,
                          taille: 44,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MaquetteNomUneLigne(
                                texte:
                                    nomEglise.isEmpty
                                        ? 'e-System Church'
                                        : nomEglise,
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
            ),
            // Ligne du membre, toucher le nom modifie le profil.
            Container(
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
                      profil == null
                          ? null
                          : () async {
                            await _ouvrirEcran(
                              ModifierProfilScreen(user: profil.user),
                            );
                            if (!mounted) return;
                            setState(() {
                              _profilFuture =
                                  context.read<AppState>().api.getMoi();
                            });
                          },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        MaquetteAvatar(
                          nom: nom,
                          photoUrl:
                              profil?.user.photoUrl ?? state.user?.photoUrl,
                          taille: 44,
                        ),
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
                        if (profil != null)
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
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MaquetteRecherche(
                onTap: () => _ouvrirEcran(const RechercheGlobaleScreen()),
              ),
            ),
            _section('Favoris', 'star', favoris, favIds),
            _section('Récents', 'clock', recents, favIds),
            _section('Vie de l’église', 'church', reste('vie'), favIds),
            _section('Mon espace', 'users-round', reste('espace'), favIds),
              ],
            );
          },
        );
      },
    );
  }
}
