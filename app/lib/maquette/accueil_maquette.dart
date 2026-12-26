import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/icones_lucide.dart';
import '../models/cultes.dart';
import '../models/stats.dart';
import '../screens/attestations_screen.dart';
import '../screens/cultes_direct_screen.dart';
import '../screens/cultes_screen.dart';
import '../screens/diffuser_annonce_dialog.dart';
import '../screens/member_form_screen.dart';
import '../screens/pastoral_screen.dart';
import '../screens/rendez_vous_admin_screen.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/mode_dimanche.dart';
import 'composants.dart';
import 'interieurs_a_maquette.dart';
import 'tokens.dart';

class _DonneesAccueil {
  const _DonneesAccueil({
    required this.cultes,
    required this.stats,
    required this.compteReseau,
    required this.cellules,
    required this.rendezVous,
    required this.radar,
    required this.actes,
    this.erreur = false,
  });

  final List<Culte> cultes;
  final StatsGlobales? stats;

  /// Annexes pour une mère. Départements pour une annexe.
  final int? compteReseau;
  final int? cellules;
  final int rendezVous;
  final int radar;

  /// Actes d'événement émis de l'année, badge Actes.
  final int actes;
  final bool erreur;
}

/// Accueil mère et annexe, maquette exacte.
/// Fond surface. Carte culte bleue, cartes chiffres compactes.
/// Tuiles verticales, trois colonnes, ordre maquette.
/// Activités dans Menu seulement, aucun doublon accueil.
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
    final role = state.role;
    bool peutLire(Set<String> roles) => role == null || roles.contains(role);
    final peutLireBase = peutLire({
      'admin_eglise',
      'super_admin',
      'tresorier',
      'responsable_culte',
      'membre',
    });
    final peutLireStats = peutLire({
      'admin_eglise',
      'super_admin',
      'tresorier',
      'responsable_culte',
    });
    final peutLireAnnexes =
        peutLire({'admin_eglise', 'super_admin'}) &&
        state.church?.peutAvoirAnnexes != false;
    final peutLirePastoral = peutLire({
      'admin_eglise',
      'super_admin',
      'responsable_culte',
    });
    final peutLireActes = peutLire({
      'admin_eglise',
      'super_admin',
      'tresorier',
    });

    var erreur = false;
    var cultes = <Culte>[];
    if (peutLireBase) {
      try {
        cultes = await api.getCultes();
      } catch (_) {
        erreur = true;
        cultes = <Culte>[];
      }
    }
    StatsGlobales? stats;
    if (peutLireStats) {
      try {
        stats = await api.getStatsGlobales();
      } catch (_) {
        erreur = true;
        stats = null;
      }
    }
    int? compteReseau;
    if (peutLireAnnexes) {
      try {
        compteReseau = (await api.getAnnexes()).length;
      } catch (_) {
        erreur = true;
        compteReseau = stats?.reseau.length;
      }
    }
    int? cellules;
    if (peutLireBase) {
      try {
        cellules = (await api.getCellules()).length;
      } catch (_) {
        erreur = true;
        cellules = null;
      }
    }
    var rendezVous = 0;
    if (peutLirePastoral) {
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
        erreur = true;
        rendezVous = 0;
      }
    }
    var radar = 0;
    if (peutLirePastoral) {
      try {
        radar = (await api.getRadarAbsences()).length;
      } catch (_) {
        erreur = true;
        radar = 0;
      }
    }
    var actes = 0;
    if (peutLireActes) {
      try {
        actes =
            (await api.getAttestations(annee: _maintenant.year))
                .where(
                  (a) =>
                      a.estEmise &&
                      const {
                        'bapteme',
                        'naissance',
                        'mariage',
                      }.contains(a.type),
                )
                .length;
      } catch (_) {
        erreur = true;
        actes = 0;
      }
    }
    return _DonneesAccueil(
      cultes: cultes,
      stats: stats,
      compteReseau: compteReseau,
      cellules: cellules,
      rendezVous: rendezVous,
      radar: radar,
      actes: actes,
      erreur: erreur,
    );
  }

  Culte? _culteAffiche(List<Culte> cultes) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    final tries =
        cultes.where((c) => c.date != null && estVraiCulte(c)).toList()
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
    final details = <String>[
      if (_dimanche && (culte?.theme ?? '').trim().isNotEmpty)
        culte!.theme!.trim(),
      if (_dimanche && (culte?.orateur ?? '').trim().isNotEmpty)
        culte!.orateur!.trim(),
      if (_dimanche && (culte?.moderateur ?? '').trim().isNotEmpty)
        culte!.moderateur!.trim(),
    ];
    final pastilles = <Widget>[
      if (culte != null && _heure(culte).isNotEmpty)
        _pastilleCulte('clock', _heure(culte)),
      if (culte?.date != null)
        _pastilleCulte('calendar', formatDateSeule(culte!.date)),
      if ((culte?.lieu ?? '').trim().isNotEmpty)
        _pastilleCulte('map-pin', culte!.lieu!.trim()),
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
              const MaquetteLogo(taille: 32, surBleu: true),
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

  Widget _cartesChiffres(_DonneesAccueil donnees, {bool dense = false}) {
    final stats = donnees.stats;
    if (stats == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: CartesChiffresCompactes(
        chiffres: [
          ChiffreCompact(
            valeur: '${stats.membresActifs}',
            libelle: 'Membres',
            icone: 'users',
            onTap: () => widget.onAller(1),
          ),
          ChiffreCompact(
            valeur: '${stats.presencesMois}',
            libelle: 'Présences',
            icone: 'check',
            onTap: () => widget.onAllerCultes(1),
          ),
          if (donnees.compteReseau != null)
            ChiffreCompact(
              valeur: '${donnees.compteReseau}',
              libelle: 'Annexes',
              icone: 'church',
            ),
          if (donnees.cellules != null)
            ChiffreCompact(
              valeur: '${donnees.cellules}',
              libelle: 'Cellules',
              icone: 'home',
            ),
          if (dense) ...[
            ChiffreCompact(
              valeur: '${stats.cultesMois}',
              libelle: 'Cultes mois',
              icone: 'calendar',
              onTap: () => widget.onAller(2),
            ),
            ChiffreCompact(
              valeur: '${stats.nouveauxConvertis}',
              libelle: 'Nouveaux',
              icone: 'user-plus',
              onTap: () => widget.onAller(1),
            ),
            ChiffreCompact(
              valeur: '${stats.baptemes}',
              libelle: 'Baptêmes',
              icone: 'droplets',
            ),
            ChiffreCompact(
              valeur: formatFcfa(stats.recettesMoisFcfa),
              libelle: 'Recettes mois',
              icone: 'wallet',
              onTap: () => widget.onAller(3),
            ),
            ChiffreCompact(
              valeur: formatFcfa(stats.depensesMoisFcfa),
              libelle: 'Dépenses mois',
              icone: 'receipt',
              onTap: () => widget.onAller(3),
            ),
          ],
        ],
      ),
    );
  }

  List<Culte> _prochains(_DonneesAccueil donnees) {
    final jour = DateTime(_maintenant.year, _maintenant.month, _maintenant.day);
    return donnees.cultes
        .where(
          (c) =>
              c.date != null &&
              estVraiCulte(c) &&
              !DateTime(
                c.date!.year,
                c.date!.month,
                c.date!.day,
              ).isBefore(jour),
        )
        .toList()
      ..sort((a, b) => a.date!.compareTo(b.date!));
  }

  Widget _listeProchains(_DonneesAccueil donnees) {
    final prochains = _prochains(donnees).take(6).toList();
    return Container(
      key: const Key('accueil-prochains-dense'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Prochains cultes',
            style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (prochains.isEmpty)
            Text(
              'Aucun culte programmé',
              style: MaquetteTokens.texte(
                taille: 13,
                couleur: MaquetteTokens.gris,
              ),
            ),
          for (var i = 0; i < prochains.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: MaquetteTokens.ligne),
            InkWell(
              onTap: () => widget.onAller(2),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const IconeLucide(
                      nom: 'calendar',
                      taille: 20,
                      couleur: MaquetteTokens.bleu,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            prochains[i].titre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 14,
                              poids: FontWeight.w700,
                            ),
                          ),
                          Text(
                            [
                              formatDateSeule(prochains[i].date),
                              _heure(prochains[i]),
                              if ((prochains[i].lieu ?? '').trim().isNotEmpty)
                                prochains[i].lieu!.trim(),
                            ].where((e) => e.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MaquetteTokens.texte(
                              taille: 12.5,
                              couleur: MaquetteTokens.gris,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _aTraiter(_DonneesAccueil donnees) {
    final lignes = <(String, String, int, VoidCallback)>[
      (
        'radar',
        'Radar absences',
        donnees.radar,
        () => _ouvrir(const PastoralScreen()),
      ),
      (
        'clock',
        'Rendez-vous du jour',
        donnees.rendezVous,
        () => _ouvrir(const RendezVousAdminScreen()),
      ),
      (
        'file',
        'Actes émis',
        donnees.actes,
        () => _ouvrir(const AttestationsScreen()),
      ),
    ];
    return Container(
      key: const Key('accueil-a-traiter-dense'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MaquetteTokens.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'À traiter',
            style: MaquetteTokens.texte(taille: 16, poids: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < lignes.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: MaquetteTokens.ligne),
            InkWell(
              onTap: lignes[i].$4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    IconeLucide(
                      nom: lignes[i].$1,
                      taille: 20,
                      couleur: MaquetteTokens.bleu,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(lignes[i].$2)),
                    Text(
                      '${lignes[i].$3}',
                      style: MaquetteTokens.texte(
                        taille: 16,
                        poids: FontWeight.w800,
                        couleur: MaquetteTokens.bleu,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _reseauFinances(_DonneesAccueil donnees) {
    final stats = donnees.stats;
    if (stats == null) return const SizedBox.shrink();
    final solde = stats.recettesMoisFcfa - stats.depensesMoisFcfa;
    return Row(
      key: const Key('accueil-reseau-finances-dense'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Réseau',
                  style: MaquetteTokens.texte(
                    taille: 16,
                    poids: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (stats.reseau.isEmpty)
                  Text(
                    'Aucune annexe rattachée',
                    style: MaquetteTokens.texte(
                      taille: 13,
                      couleur: MaquetteTokens.gris,
                    ),
                  ),
                for (final branche in stats.reseau.take(6))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            branche.egliseNom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text('${branche.membresActifs} membres'),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MaquetteTokens.blanc,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Finances du mois',
                  style: MaquetteTokens.texte(
                    taille: 16,
                    poids: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                for (final ligne in [
                  ('Recettes', formatFcfa(stats.recettesMoisFcfa)),
                  ('Dépenses', formatFcfa(stats.depensesMoisFcfa)),
                  ('Solde', formatFcfa(solde)),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(child: Text(ligne.$1)),
                        Text(
                          ligne.$2,
                          style: MaquetteTokens.texte(
                            poids: FontWeight.w800,
                            couleur: MaquetteTokens.bleu,
                          ),
                        ),
                      ],
                    ),
                  ),
                TextButton(
                  onPressed: () => widget.onAller(3),
                  child: const Text('Ouvrir Finances'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return RefreshIndicator(
      color: MaquetteTokens.bleu,
      onRefresh: () async {
        setState(() {
          _future = _charger();
        });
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
                stats: null,
                compteReseau: null,
                cellules: null,
                rendezVous: 0,
                radar: 0,
                actes: 0,
              );
          final bas = MediaQuery.of(context).padding.bottom;
          final largeur = MediaQuery.of(context).size.width;
          final ordinateur = largeur >= 1024;
          final tablette = largeur >= 700 && largeur < 1024;
          final actions = _GrilleActionsAccueil(
            colonnes: ordinateur ? 6 : 3,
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
                icone: 'users',
                libelle: 'Membres',
                onTap: () => widget.onAller(1),
              ),
            ],
          );
          return ColoredBox(
            color: MaquetteTokens.surface,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                ordinateur || tablette ? 18 : 14,
                14,
                ordinateur || tablette ? 18 : 14,
                ordinateur || tablette ? 18 : 104 + bas,
              ),
              children: [
                if (donnees.erreur)
                  Card(
                    key: const Key('accueil-erreur-donnees'),
                    child: ListTile(
                      leading: const IconeLucide(
                        nom: 'circle-alert',
                        taille: 22,
                        couleur: Color(0xFFB3261E),
                      ),
                      title: const Text('Données indisponibles'),
                      subtitle: const Text(
                        'Certains chiffres peuvent être incomplets.',
                      ),
                      trailing: TextButton(
                        key: const Key('accueil-reessayer-donnees'),
                        onPressed:
                            () => setState(() {
                              _future = _charger();
                            }),
                        child: const Text('Réessayer'),
                      ),
                    ),
                  ),
                if (ordinateur) ...[
                  Row(
                    key: const Key('accueil-ordinateur-deux-colonnes'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _carteCulte(donnees, state),
                            _cartesChiffres(donnees, dense: true),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _listeProchains(donnees),
                            const SizedBox(height: 14),
                            _aTraiter(donnees),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  actions,
                  const SizedBox(height: 14),
                  _reseauFinances(donnees),
                ] else if (tablette) ...[
                  _carteCulte(donnees, state),
                  _cartesChiffres(donnees, dense: true),
                  const SizedBox(height: 14),
                  Row(
                    key: const Key('accueil-tablette-deux-colonnes'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _listeProchains(donnees)),
                      const SizedBox(width: 12),
                      Expanded(child: _aTraiter(donnees)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  actions,
                  const SizedBox(height: 14),
                  _reseauFinances(donnees),
                ] else ...[
                  _carteCulte(donnees, state),
                  _cartesChiffres(donnees),
                  const SizedBox(height: 14),
                  actions,
                ],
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
