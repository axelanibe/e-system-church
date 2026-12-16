import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/icones_lucide.dart';
import '../models/activites.dart';
import '../models/cultes.dart';
import '../models/stats.dart';
import '../screens/activites_screen.dart';
import '../screens/attestations_screen.dart';
import '../screens/cartes_membres_screen.dart';
import '../screens/cultes_direct_screen.dart';
import '../screens/cultes_screen.dart';
import '../screens/diffuser_annonce_dialog.dart';
import '../screens/contribution_form_screen.dart';
import '../screens/enfants_screen.dart';
import '../screens/member_form_screen.dart';
import '../screens/pastoral_screen.dart';
import '../screens/rendez_vous_admin_screen.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/mode_dimanche.dart';
import 'composants.dart';
import 'tokens.dart';

class _DonneesAccueil {
  const _DonneesAccueil({
    required this.cultes,
    required this.activites,
    required this.stats,
    required this.compteReseau,
    required this.cellules,
    required this.rendezVous,
    required this.radar,
    required this.scanner,
    required this.presencesCulte,
    required this.ecodim,
    required this.actes,
  });

  final List<Culte> cultes;
  final List<Activite> activites;
  final StatsGlobales? stats;

  /// Annexes pour une mère. Départements pour une annexe.
  final int? compteReseau;
  final int? cellules;
  final int rendezVous;
  final int radar;

  /// Pointages en attente de synchronisation, badge Scanner.
  final int scanner;

  /// Présents au culte affiché, badge Présences du dimanche.
  final int presencesCulte;

  /// Enfants présents à l'Écodim, badge Écodim du dimanche.
  final int ecodim;

  /// Actes d'événement émis de l'année, badge Actes.
  final int actes;
}

/// Accueil mère et annexe, maquette exacte.
/// Fond surface. Bonjour, carte culte bleue, ligne de chiffres.
/// Dimanche, quatre actions du culte en deux colonnes.
/// Actions en tuiles verticales, trois colonnes, ordre maquette.
/// Activités horizontales dessous. Données réelles de l'API.
class MaquetteAccueil extends StatefulWidget {
  const MaquetteAccueil({
    super.key,
    required this.onAller,
    required this.onAllerCultes,
    this.onScanner,
    this.maintenant,
  });

  /// Changement d'onglet de la coquille.
  final ValueChanged<int> onAller;

  /// Ouverture de l'onglet Cultes sur un segment donné.
  final ValueChanged<int> onAllerCultes;

  /// Scanner dimanche, culte du jour puis caméra.
  final VoidCallback? onScanner;

  /// Jour de référence, réel par défaut, injecté en test.
  final DateTime? maintenant;

  @override
  State<MaquetteAccueil> createState() => _MaquetteAccueilState();
}

class _MaquetteAccueilState extends State<MaquetteAccueil> {
  late Future<_DonneesAccueil> _future;

  DateTime get _maintenant => widget.maintenant ?? DateTime.now();
  bool get _dimanche => estDimanche(_maintenant);

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<_DonneesAccueil> _charger() async {
    final state = context.read<AppState>();
    final api = state.api;

    var cultes = <Culte>[];
    try {
      cultes = await api.getCultes();
    } catch (_) {
      cultes = <Culte>[];
    }
    var activites = <Activite>[];
    try {
      activites = await api.getActivites();
    } catch (_) {
      activites = <Activite>[];
    }
    StatsGlobales? stats;
    try {
      stats = await api.getStatsGlobales();
    } catch (_) {
      stats = null;
    }
    int? compteReseau;
    try {
      compteReseau = (await api.getAnnexes()).length;
    } catch (_) {
      compteReseau = stats?.reseau.length;
    }
    int? cellules;
    try {
      cellules = (await api.getCellules()).length;
    } catch (_) {
      cellules = null;
    }
    var rendezVous = 0;
    try {
      final jour =
          '${_maintenant.year.toString().padLeft(4, '0')}-'
          '${_maintenant.month.toString().padLeft(2, '0')}-'
          '${_maintenant.day.toString().padLeft(2, '0')}';
      rendezVous =
          (await api.getRendezVousAdmin())
              .where(
                (r) =>
                    r.dateSouhaitee == jour &&
                    (r.statut == 'en_attente' || r.statut == 'confirme'),
              )
              .length;
    } catch (_) {
      rendezVous = 0;
    }
    var radar = 0;
    try {
      radar = (await api.getRadarAbsences()).length;
    } catch (_) {
      radar = 0;
    }
    var actes = 0;
    try {
      actes =
          (await api.getAttestations(annee: _maintenant.year))
              .where(
                (a) =>
                    a.estEmise &&
                    const {'bapteme', 'naissance', 'mariage'}.contains(a.type),
              )
              .length;
    } catch (_) {
      actes = 0;
    }
    var scanner = 0;
    var presencesCulte = 0;
    var ecodim = 0;
    if (_dimanche) {
      final culte = _culteAffiche(cultes);
      try {
        scanner =
            (await api.getActionsHorsLigne(
              statut: 'en_attente',
            )).where((a) => a.typeAction == 'presence.pointer').length;
      } catch (_) {
        scanner = 0;
      }
      if (culte != null) {
        try {
          presencesCulte =
              (await api.getPresences(
                culteId: culte.id,
              )).where((p) => p.statut == 'present').length;
        } catch (_) {
          presencesCulte = 0;
        }
      }
      try {
        ecodim =
            (await api.getEnfantsEcodim())
                .where(
                  (e) =>
                      e.present &&
                      (e.culteId == null || e.culteId == culte?.id),
                )
                .length;
      } catch (_) {
        ecodim = 0;
      }
    }
    return _DonneesAccueil(
      cultes: cultes,
      activites: activites,
      stats: stats,
      compteReseau: compteReseau,
      cellules: cellules,
      rendezVous: rendezVous,
      radar: radar,
      scanner: scanner,
      presencesCulte: presencesCulte,
      ecodim: ecodim,
      actes: actes,
    );
  }

  Culte? _culteAffiche(List<Culte> cultes) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    final tries =
        cultes.where((c) => c.date != null).toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    for (final culte in tries) {
      final d = culte.date!;
      if (DateTime(d.year, d.month, d.day) == jour) return culte;
    }
    for (final culte in tries) {
      final d = culte.date!;
      if (!DateTime(d.year, d.month, d.day).isBefore(jour)) return culte;
    }
    return null;
  }

  bool _estAujourdhui(Culte? culte) {
    final d = culte?.date;
    if (d == null) return false;
    return d.year == _maintenant.year &&
        d.month == _maintenant.month &&
        d.day == _maintenant.day;
  }

  List<Activite> _activitesAVenir(List<Activite> activites) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    final liste =
        activites.where((a) {
            if (!a.publiee) return false;
            final d = a.date;
            return d == null ||
                !DateTime(d.year, d.month, d.day).isBefore(jour);
          }).toList()
          ..sort((a, b) {
            final da = a.date;
            final db = b.date;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return da.compareTo(db);
          });
    return liste.take(6).toList();
  }

  void _ouvrir(Widget ecran) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (context) => ecran));
  }

  String _heure(Culte culte) {
    final d = culte.date;
    if (d == null) return '';
    final minute = d.minute.toString().padLeft(2, '0');
    return '${d.hour} h $minute';
  }

  Widget _carteCulte(_DonneesAccueil donnees, AppState state) {
    final culte = _culteAffiche(donnees.cultes);
    final nom = state.church?.nomAffiche ?? 'e-System Church';
    final details = <String>[
      if (_dimanche && (culte?.theme ?? '').trim().isNotEmpty)
        'Thème, ${culte!.theme!.trim()}',
      if (_dimanche && (culte?.orateur ?? '').trim().isNotEmpty)
        'Orateur, ${culte!.orateur!.trim()}',
      if (_dimanche && (culte?.moderateur ?? '').trim().isNotEmpty)
        'Dirigeant, ${culte!.moderateur!.trim()}',
    ];
    final pastilles = <Widget>[
      if (culte != null && _heure(culte).isNotEmpty)
        _pastilleCulte('clock', _heure(culte)),
      if (culte?.date != null)
        _pastilleCulte('calendar', formatDateSeule(culte!.date)),
      if ((culte?.lieu ?? '').trim().isNotEmpty)
        _pastilleCulte('map-pin', culte!.lieu!.trim()),
      if (culte != null) _pastilleCulte('users', 'Présences ouvertes'),
    ];
    return Material(
      color: MaquetteTokens.bleu,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (culte == null) {
            if (state.canManageMembers) {
              ouvrirNouveauCulte(context);
            } else {
              widget.onAller(2);
            }
          } else {
            _ouvrir(const CultesDirectScreen());
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const MaquetteLogo(taille: 32, surBleu: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MaquetteNomUneLigne(
                      texte: nom,
                      style: MaquetteTokens.texte(
                        taille: 15,
                        poids: FontWeight.w700,
                        couleur: MaquetteTokens.blanc,
                        hauteur: 1.15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                (_estAujourdhui(culte) ? 'Culte du jour' : 'Prochain culte')
                    .toUpperCase(),
                style: MaquetteTokens.texte(
                  taille: 13,
                  poids: FontWeight.w700,
                  couleur: MaquetteTokens.blanc.withValues(alpha: 0.85),
                  hauteur: 1.2,
                ).copyWith(letterSpacing: 0.78),
              ),
              const SizedBox(height: 6),
              Text(
                culte?.titre ?? 'Aucun culte programmé',
                style: MaquetteTokens.texte(
                  taille: 20,
                  poids: FontWeight.w700,
                  couleur: MaquetteTokens.blanc,
                  hauteur: 1.2,
                ),
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (var i = 0; i < details.length; i++) ...[
                  if (i > 0) const SizedBox(height: 3),
                  Text(
                    details[i],
                    style: MaquetteTokens.texte(
                      taille: 14,
                      couleur: MaquetteTokens.blanc.withValues(alpha: 0.92),
                      hauteur: 1.45,
                    ),
                  ),
                ],
              ],
              if (pastilles.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: pastilles),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _pastilleCulte(String icone, String texte) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconeLucide(nom: icone, taille: 16, couleur: MaquetteTokens.blanc),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 250),
            child: Text(
              texte,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MaquetteTokens.texte(
                taille: 13,
                poids: FontWeight.w600,
                couleur: MaquetteTokens.blanc,
                hauteur: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ligneChiffres(_DonneesAccueil donnees, bool estMere) {
    final stats = donnees.stats;
    if (stats == null) return const SizedBox.shrink();
    final morceaux = <String>[
      '${stats.membresActifs} membres',
      '${stats.presencesMois} présences',
      if (donnees.compteReseau != null) '${donnees.compteReseau} annexes',
      if (donnees.cellules != null) '${donnees.cellules} cellules',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 4),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            morceaux.join(' · '),
            maxLines: 1,
            softWrap: false,
            style: MaquetteTokens.texte(
              taille: 13,
              couleur: MaquetteTokens.gris,
              hauteur: 1.3,
            ),
          ),
        ),
      ),
    );
  }

  Widget _titreSection(String titre) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 9),
      child: Text(
        titre,
        style: MaquetteTokens.texte(
          taille: 16.5,
          poids: FontWeight.w700,
          hauteur: 1.2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return RefreshIndicator(
      color: MaquetteTokens.bleu,
      onRefresh: () async {
        setState(() => _future = _charger());
        await _future;
      },
      child: FutureBuilder<_DonneesAccueil>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: CircularProgressIndicator(color: MaquetteTokens.bleu),
              ),
            );
          }
          final donnees =
              snapshot.data ??
              const _DonneesAccueil(
                cultes: [],
                activites: [],
                stats: null,
                compteReseau: null,
                cellules: null,
                rendezVous: 0,
                radar: 0,
                scanner: 0,
                presencesCulte: 0,
                ecodim: 0,
                actes: 0,
              );
          final activites = _activitesAVenir(donnees.activites);
          final bas = MediaQuery.of(context).padding.bottom;
          return ColoredBox(
            color: MaquetteTokens.surface,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(14, 14, 14, 104 + bas),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
                  child: Text(
                    'Bonjour',
                    style: MaquetteTokens.texte(
                      taille: 24,
                      poids: FontWeight.w700,
                      hauteur: 1.15,
                    ),
                  ),
                ),
                _carteCulte(donnees, state),
                _ligneChiffres(donnees, true),
                if (_dimanche)
                  _GrilleActionsAccueil(
                    colonnes: 2,
                    hauteur: 96,
                    tailleLibelle: 14.5,
                    actions: [
                      _ActionAccueil(
                        icone: 'scan',
                        libelle: 'Scanner',
                        badge: donnees.scanner,
                        onTap:
                            widget.onScanner ?? () => widget.onAllerCultes(1),
                      ),
                      _ActionAccueil(
                        icone: 'users',
                        libelle: 'Présences',
                        badge: donnees.presencesCulte,
                        onTap: () => widget.onAllerCultes(1),
                      ),
                      _ActionAccueil(
                        icone: 'baby',
                        libelle: 'Écodim',
                        badge: donnees.ecodim,
                        onTap: () => _ouvrir(const EnfantsScreen()),
                      ),
                      _ActionAccueil(
                        icone: 'hand',
                        libelle: 'Offrande',
                        onTap:
                            () => _ouvrir(
                              const ContributionFormScreen(
                                initialType: 'offrande',
                              ),
                            ),
                      ),
                    ],
                  ),
                _titreSection('Actions'),
                _GrilleActionsAccueil(
                  colonnes: 3,
                  hauteur: 88.5,
                  tailleLibelle: 13,
                  actions: [
                    _ActionAccueil(
                      icone: 'user-plus',
                      libelle: 'Nouveau membre',
                      onTap: () => _ouvrir(const MemberFormScreen()),
                    ),
                    _ActionAccueil(
                      icone: 'megaphone',
                      libelle: 'Publier',
                      onTap: () => diffuserAnnonce(context),
                    ),
                    _ActionAccueil(
                      icone: 'radar',
                      libelle: 'Radar',
                      badge: donnees.radar,
                      onTap: () => _ouvrir(const PastoralScreen()),
                    ),
                    _ActionAccueil(
                      icone: 'clock',
                      libelle: 'Rendez-vous',
                      badge: donnees.rendezVous,
                      onTap: () => _ouvrir(const RendezVousAdminScreen()),
                    ),
                    _ActionAccueil(
                      icone: 'file',
                      libelle: 'Actes',
                      badge: donnees.actes,
                      onTap: () => _ouvrir(const AttestationsScreen()),
                    ),
                    _ActionAccueil(
                      icone: 'card',
                      libelle: 'Membres',
                      onTap: () => _ouvrir(const CartesMembresScreen()),
                    ),
                  ],
                ),
                _titreSection('Activités'),
                _ActivitesAccueil(
                  activites: activites,
                  onTap:
                      (activite) =>
                          _ouvrir(ActiviteDetailScreen(activite: activite)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Action verticale de l'accueil, proportions maquette.
/// Tuile blanche sur surface, cercle surface 44, icône 24.
/// Libellé entier, deux lignes au plus, badge sur l'icône.
class _ActionAccueil {
  const _ActionAccueil({
    required this.icone,
    required this.libelle,
    required this.onTap,
    this.badge = 0,
  });

  final String icone;
  final String libelle;
  final VoidCallback onTap;
  final int badge;
}

class _GrilleActionsAccueil extends StatelessWidget {
  const _GrilleActionsAccueil({
    required this.actions,
    required this.colonnes,
    required this.hauteur,
    required this.tailleLibelle,
  });

  final List<_ActionAccueil> actions;
  final int colonnes;
  final double hauteur;
  final double tailleLibelle;

  @override
  Widget build(BuildContext context) {
    // Rangées comme la grille maquette. Hauteur minimale, puis le
    // libellé entier décide, jamais coupé ni débordant.
    final rangees = <Widget>[];
    for (var debut = 0; debut < actions.length; debut += colonnes) {
      if (debut > 0) rangees.add(const SizedBox(height: 10));
      final fin = (debut + colonnes).clamp(0, actions.length);
      rangees.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = debut; i < fin; i++) ...[
                if (i > debut) const SizedBox(width: 10),
                Expanded(child: _tuile(actions[i])),
              ],
              for (var i = fin; i < debut + colonnes; i++) ...[
                const SizedBox(width: 10),
                const Expanded(child: SizedBox.shrink()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rangees);
  }

  Widget _tuile(_ActionAccueil action) {
    return Semantics(
      button: true,
      label:
          action.badge > 0
              ? '${action.libelle}, ${maquetteBadge(action.badge)}'
              : action.libelle,
      child: Material(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: action.onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: hauteur),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: MaquetteTokens.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: IconeLucide(
                            nom: action.icone,
                            taille: 24,
                            couleur: MaquetteTokens.bleu,
                          ),
                        ),
                      ),
                      if (action.badge > 0)
                        Positioned(
                          top: -5,
                          right: -9,
                          child: MaquettePastille(valeur: action.badge),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    action.libelle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: MaquetteTokens.texte(
                      taille: tailleLibelle,
                      poids: FontWeight.w600,
                      hauteur: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Activités horizontales, carte 82 pour cent, points dessous.
/// Carte blanche sur surface, texte entier dans la carte.
class _ActivitesAccueil extends StatefulWidget {
  const _ActivitesAccueil({required this.activites, required this.onTap});

  final List<Activite> activites;
  final ValueChanged<Activite> onTap;

  @override
  State<_ActivitesAccueil> createState() => _ActivitesAccueilState();
}

class _ActivitesAccueilState extends State<_ActivitesAccueil> {
  int _page = 0;
  PageController? _controleur;
  double _fraction = 0;

  @override
  void dispose() {
    _controleur?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.activites.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Aucune activité à venir.',
          style: MaquetteTokens.texte(taille: 14, couleur: MaquetteTokens.gris),
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          height:
              156 *
              (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.6),
          child: LayoutBuilder(
            builder: (context, contraintes) {
              final largeur = contraintes.maxWidth;
              final fraction =
                  largeur > 0
                      ? ((largeur * 0.82 + 12) / largeur).clamp(0.5, 1.0)
                      : 0.82;
              if (_controleur == null || (_fraction - fraction).abs() > 0.001) {
                _controleur?.dispose();
                _fraction = fraction;
                _controleur = PageController(
                  viewportFraction: fraction,
                  initialPage: _page,
                );
              }
              return PageView.builder(
                controller: _controleur,
                padEnds: false,
                itemCount: widget.activites.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, index) {
                  final activite = widget.activites[index];
                  final lieu = (activite.lieu ?? '').trim();
                  return Padding(
                    padding: const EdgeInsets.only(right: 12, bottom: 8),
                    child: Material(
                      color: MaquetteTokens.blanc,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => widget.onTap(activite),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(
                                  color: MaquetteTokens.surface,
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: IconeLucide(
                                    nom: 'calendar',
                                    taille: 22,
                                    couleur: MaquetteTokens.bleu,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                activite.titre,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 16.5,
                                  poids: FontWeight.w700,
                                  hauteur: 1.25,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                formatDateTimeSansDecalage(activite.date),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MaquetteTokens.texte(
                                  taille: 13.5,
                                  couleur: MaquetteTokens.gris,
                                  hauteur: 1.4,
                                ),
                              ),
                              if (lieu.isNotEmpty)
                                Text(
                                  lieu,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MaquetteTokens.texte(
                                    taille: 13.5,
                                    couleur: MaquetteTokens.gris,
                                    hauteur: 1.4,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.activites.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color:
                      i == _page ? MaquetteTokens.bleu : MaquetteTokens.ligne,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
