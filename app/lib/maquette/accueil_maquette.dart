import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/activites.dart';
import '../models/cultes.dart';
import '../models/stats.dart';
import '../screens/activites_screen.dart';
import '../screens/attestations_screen.dart';
import '../screens/cartes_membres_screen.dart';
import '../screens/cultes_direct_screen.dart';
import '../screens/cultes_screen.dart';
import '../screens/diffuser_annonce_dialog.dart';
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
  });

  final List<Culte> cultes;
  final List<Activite> activites;
  final StatsGlobales? stats;

  /// Annexes pour une mère. Départements pour une annexe.
  final int? compteReseau;
  final int? cellules;
  final int rendezVous;
  final int radar;
}

/// Accueil mère et annexe, maquette exacte, composants neufs.
/// Bonjour, tous les accès rapides fixes au même endroit.
/// Radar, Actes, Membres, puis Nouveau membre, Publier, Rendez-vous.
/// Le dimanche, Scanner, Présences, Écodim, Offrande en plus.
/// Carte culte bleue, chiffres, activités horizontales dessous.
/// Données réelles de l'API seulement. Radar porte son badge.
/// Le dimanche, scan, présences, Écodim et offrande passent devant.
class MaquetteAccueil extends StatefulWidget {
  const MaquetteAccueil({
    super.key,
    required this.onAller,
    required this.onAllerCultes,
    this.maintenant,
  });

  /// Changement d'onglet de la coquille.
  final ValueChanged<int> onAller;

  /// Ouverture de l'onglet Cultes sur un segment donné.
  final ValueChanged<int> onAllerCultes;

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
    final estMere = state.church?.isMere ?? false;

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
      compteReseau =
          estMere
              ? (await api.getAnnexes()).length
              : (await api.getDepartements()).length;
    } catch (_) {
      compteReseau = estMere ? stats?.reseau.length : null;
    }
    int? cellules;
    try {
      cellules = (await api.getCellules()).length;
    } catch (_) {
      cellules = null;
    }
    var rendezVous = 0;
    try {
      rendezVous = (await api.getRendezVousAdmin(statut: 'en_attente')).length;
    } catch (_) {
      rendezVous = 0;
    }
    var radar = 0;
    try {
      radar = (await api.getRadarAbsences()).length;
    } catch (_) {
      radar = 0;
    }
    return _DonneesAccueil(
      cultes: cultes,
      activites: activites,
      stats: stats,
      compteReseau: compteReseau,
      cellules: cellules,
      rendezVous: rendezVous,
      radar: radar,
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
    if (culte == null) {
      return MaquetteCarteCulte(
        nomEglise: nom,
        etiquette: 'Culte du jour',
        titre: 'Aucun culte programmé',
        details: const [],
        pastilles: const [],
        onTap: () {
          if (state.canManageMembers) {
            ouvrirNouveauCulte(context);
          } else {
            widget.onAller(2);
          }
        },
      );
    }
    final details = <String>[
      if ((culte.theme ?? '').trim().isNotEmpty)
        'Thème, ${culte.theme!.trim()}',
      if ((culte.orateur ?? '').trim().isNotEmpty)
        'Orateur, ${culte.orateur!.trim()}',
      if ((culte.moderateur ?? '').trim().isNotEmpty)
        'Dirigeant, ${culte.moderateur!.trim()}',
    ];
    return MaquetteCarteCulte(
      nomEglise: nom,
      etiquette: _estAujourdhui(culte) ? 'Culte du jour' : 'Prochain culte',
      titre: culte.titre,
      details: _dimanche ? details : const [],
      pastilles: [
        if (_heure(culte).isNotEmpty)
          MaquettePastilleCulte(icone: 'clock', texte: _heure(culte)),
        if ((culte.lieu ?? '').trim().isNotEmpty)
          MaquettePastilleCulte(icone: 'map-pin', texte: culte.lieu!.trim()),
        const MaquettePastilleCulte(
          icone: 'users',
          texte: 'Présences ouvertes',
        ),
      ],
      onTap: () => _ouvrir(const CultesDirectScreen()),
    );
  }

  Widget _ligneChiffres(_DonneesAccueil donnees, bool estMere) {
    final stats = donnees.stats;
    if (stats == null) return const SizedBox.shrink();
    final morceaux = <String>[
      '${stats.membresActifs} membres',
      '${stats.presencesMois} présences',
      if (estMere && donnees.compteReseau != null)
        '${donnees.compteReseau} annexes',
      if (donnees.cellules != null) '${donnees.cellules} cellules',
      if (!estMere && donnees.compteReseau != null)
        '${donnees.compteReseau} départements',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
      child: Text(
        morceaux.join(' · '),
        textAlign: TextAlign.center,
        maxLines: 1,
        style: MaquetteTokens.texte(taille: 13, couleur: MaquetteTokens.gris),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final estMere = state.church?.isMere ?? false;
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
              );
          final activites = _activitesAVenir(donnees.activites);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const MaquetteTitreEcran(titre: 'Bonjour'),
                    MaquetteAccesConcrets(
                      acces: [
                        MaquetteAccesConcret(
                          icone: 'scan-line',
                          libelle: 'Radar',
                          badge: donnees.radar,
                          onTap: () => _ouvrir(const PastoralScreen()),
                        ),
                        MaquetteAccesConcret(
                          icone: 'file-text',
                          libelle: 'Actes',
                          onTap: () => _ouvrir(const AttestationsScreen()),
                        ),
                        MaquetteAccesConcret(
                          icone: 'id-card',
                          libelle: 'Membres',
                          onTap: () => _ouvrir(const CartesMembresScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    MaquetteAccesConcrets(
                      acces: [
                        MaquetteAccesConcret(
                          icone: 'user-check',
                          libelle: 'Nouveau membre',
                          onTap: () => _ouvrir(const MemberFormScreen()),
                        ),
                        MaquetteAccesConcret(
                          icone: 'megaphone',
                          libelle: 'Publier',
                          onTap: () => diffuserAnnonce(context),
                        ),
                        MaquetteAccesConcret(
                          icone: 'calendar-clock',
                          libelle: 'Rendez-vous',
                          badge: donnees.rendezVous,
                          onTap: () => _ouvrir(const RendezVousAdminScreen()),
                        ),
                      ],
                    ),
                    if (_dimanche) ...[
                      const SizedBox(height: 10),
                      MaquetteAccesConcrets(
                        acces: [
                          MaquetteAccesConcret(
                            icone: 'scan-line',
                            libelle: 'Scanner',
                            onTap: () => widget.onAllerCultes(1),
                          ),
                          MaquetteAccesConcret(
                            icone: 'users',
                            libelle: 'Présences',
                            badge: donnees.stats?.presencesMois ?? 0,
                            onTap: () => widget.onAllerCultes(1),
                          ),
                          MaquetteAccesConcret(
                            icone: 'baby',
                            libelle: 'Écodim',
                            onTap: () => _ouvrir(const EnfantsScreen()),
                          ),
                          MaquetteAccesConcret(
                            icone: 'hand-coins',
                            libelle: 'Offrande',
                            onTap: () => widget.onAller(3),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 4, bottom: 102),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _carteCulte(donnees, state),
                          _ligneChiffres(donnees, estMere),
                          const MaquetteTitreSection(titre: 'Activités'),
                        ],
                      ),
                    ),
                    MaquetteActivitesHorizontales(
                      activites: [
                        for (final activite in activites)
                          MaquetteActiviteCarte(
                            titre: activite.titre,
                            ligneDate: formatDateTimeSansDecalage(
                              activite.date,
                            ),
                            ligneLieu: (activite.lieu ?? '').trim(),
                            onTap:
                                () => _ouvrir(
                                  ActiviteDetailScreen(activite: activite),
                                ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
