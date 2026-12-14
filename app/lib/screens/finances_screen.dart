import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/contribution.dart';
import '../models/finances.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/finances_periode_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'contribution_form_screen.dart';
import 'cotisations_admin_screen.dart';
import 'dons_nature_screen.dart';
import 'finances_complement_screen.dart';
import 'nouvelle_depense_screen.dart';
import 'promesses_screen.dart';
import 'receipt_screen.dart';
import 'sycebnl_screen.dart';

/// Finances unifiées, lot 4. Un seul onglet, cinq sections,
/// Vue d'ensemble, Cotisations, Caisse, Dépenses, Comptabilité
/// SYCEBNL. Les quatre anciens écrans finances sont fusionnés,
/// chaque fonction une seule fois, doublons retirés. Plus gris
/// en haut à droite selon la section, trois points pour les
/// actions secondaires. Annexe, ses finances propres. Mère,
/// les siennes, le détail des annexes reste à son lot.
/// Lecture seule, aucune écriture. Le rôle membre simple n'a
/// pas accès à cet écran.
class FinancesScreen extends StatefulWidget {
  final int sectionInitiale;
  final bool afficheRetour;

  const FinancesScreen({
    super.key,
    this.sectionInitiale = 0,
    this.afficheRetour = false,
  });

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  late int _section;

  final ValueNotifier<int> _signalCaisse = ValueNotifier(0);
  final ValueNotifier<int> _signalDepenses = ValueNotifier(0);
  final ValueNotifier<int> _signalRafraichir = ValueNotifier(0);
  int _serieSignal = 0;

  @override
  void initState() {
    super.initState();
    _section = widget.sectionInitiale.clamp(0, 4);
  }

  @override
  void dispose() {
    _signalCaisse.dispose();
    _signalDepenses.dispose();
    _signalRafraichir.dispose();
    super.dispose();
  }

  void _rafraichirSections() {
    _signalRafraichir.value = ++_serieSignal;
  }

  Future<void> _ouvrirContribution(String type) async {
    final cree = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ContributionFormScreen(initialType: type),
      ),
    );
    if (cree != null && mounted) {
      showSuccess(
        context,
        cree == 'depense'
            ? 'Dépense enregistrée (en attente).'
            : type == 'cotisation'
            ? 'Cotisation enregistrée (en attente).'
            : 'Contribution enregistrée (en attente).',
      );
      _rafraichirSections();
    }
  }

  Future<void> _ouvrirNouvelleDepense() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NouvelleDepenseScreen()));
    if (mounted) _rafraichirSections();
  }

  void _plus() {
    switch (_section) {
      case 0:
        _ouvrirContribution('cotisation');
      case 1:
        _ouvrirContribution('cotisation');
      case 2:
        _signalCaisse.value = 0;
        _signalCaisse.value = 1;
      case 3:
        _ouvrirNouvelleDepense();
    }
  }

  String get _tooltipPlus {
    return switch (_section) {
      1 => 'Nouvelle cotisation',
      2 => 'Nouveau mouvement',
      3 => 'Nouvelle dépense',
      _ => 'Ajouter',
    };
  }

  Future<void> _ouvrirPoints() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Dépenses et budget',
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LignePlateEsc(
              icone: 'plus',
              titre: 'Nouveau poste budgétaire',
              onTap: () => Navigator.of(sheetContext).pop('poste'),
            ),
            LignePlateEsc(
              icone: 'calendar-days',
              titre: 'Nouveau budget annuel',
              onTap: () => Navigator.of(sheetContext).pop('budget'),
            ),
            LignePlateEsc(
              icone: 'calendar-clock',
              titre: 'Budget mensuel',
              onTap: () => Navigator.of(sheetContext).pop('mensuel'),
            ),
            LignePlateEsc(
              icone: 'users',
              titre: 'Budget mensuel de département',
              separateur: false,
              onTap: () => Navigator.of(sheetContext).pop('departement'),
            ),
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    final action = switch (choix) {
      'poste' => 1,
      'budget' => 2,
      'mensuel' => 3,
      _ => 4,
    };
    _signalDepenses.value = 0;
    _signalDepenses.value = action;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.canReadFinances) {
      return Scaffold(
        backgroundColor: PaletteEsc.blanc,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TitreEcranLot4(
                titre: 'Finances',
                afficheRetour: widget.afficheRetour,
              ),
              const SizedBox(height: 24),
              const EtatVideEsc(
                message:
                    'Votre rôle ne donne pas accès aux finances de l’église.',
              ),
            ],
          ),
        ),
      );
    }
    final gestion = state.canManageFinances;
    return Scaffold(
      backgroundColor: PaletteEsc.blanc,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TitreEcranLot4(
                  titre: 'Finances',
                  afficheRetour: widget.afficheRetour,
                  tooltipPlus: _tooltipPlus,
                  onPlus: gestion && _section < 4 ? _plus : null,
                  onPoints: gestion && _section == 3 ? _ouvrirPoints : null,
                ),
                const SizedBox(height: 16),
                SegmentsEsc(
                  libelles: const [
                    'Vue',
                    'Cotisations',
                    'Caisse',
                    'Dépenses',
                    'SYCEBNL',
                  ],
                  index: _section,
                  onChanged: (i) => setState(() => _section = i),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_section) {
              1 => ContenuCotisations(signalRafraichir: _signalRafraichir),
              2 => SectionCaisseFinances(
                signalAction: _signalCaisse,
                signalRafraichir: _signalRafraichir,
              ),
              3 => SectionDepensesFinances(
                signalAction: _signalDepenses,
                signalRafraichir: _signalRafraichir,
              ),
              4 => const ContenuSycebnl(),
              _ => _VueEnsembleFinances(signalRafraichir: _signalRafraichir),
            },
          ),
        ],
      ),
    );
  }
}

class _ChiffresVue {
  final int cotisationsMoisFcfa;
  final CaisseSolde solde;
  final int entreesJour;
  final int sortiesJour;

  const _ChiffresVue({
    required this.cotisationsMoisFcfa,
    required this.solde,
    required this.entreesJour,
    required this.sortiesJour,
  });
}

class _DonneesVue {
  final _ChiffresVue chiffres;
  final ContributionPage page;
  final List<Contribution> toutes;

  const _DonneesVue(
      {required this.chiffres, required this.page, required this.toutes});
}

/// Vue d'ensemble, lot 4. Quatre chiffres réels, cotisations du
/// mois, caisse, entrées et sorties du jour, historique des
/// contributions avec filtres et recherche, outils et suivis en
/// lignes plates, chaque fonction une seule fois.
class _VueEnsembleFinances extends StatefulWidget {
  final ValueNotifier<int> signalRafraichir;

  const _VueEnsembleFinances({required this.signalRafraichir});

  @override
  State<_VueEnsembleFinances> createState() => _VueEnsembleFinancesState();
}

class _VueEnsembleFinancesState extends State<_VueEnsembleFinances> {
  static const int _limiteHistorique = 20;

  String? _typeFilter;
  String? _statusFilter;
  String _periode = periodeToutesMaquette;
  final _rechercheController = TextEditingController();
  String _requete = '';
  int _historiqueAffiche = _limiteHistorique;
  bool _outilsOuverts = false;
  late Future<_DonneesVue> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
    widget.signalRafraichir.addListener(_surRafraichir);
  }

  @override
  void dispose() {
    widget.signalRafraichir.removeListener(_surRafraichir);
    _rechercheController.dispose();
    super.dispose();
  }

  void _surRafraichir() {
    if (mounted) _refresh();
  }

  Future<_DonneesVue> _charger() async {
    final api = context.read<AppState>().api;
    final maintenant = DateTime.now();
    // Cotisations du mois calculées depuis les contributions
    // confirmées du mois, sans dépendre du suivi des cotisations.
    // Si ce suivi échoue, la vue d’ensemble reste utilisable.
    final results = await Future.wait<dynamic>([
      api.getContributions(),
      api.getCaisseSolde(),
      api.getCaisseMouvements(),
      api.getContributions(type: _typeFilter, status: _statusFilter),
    ]);
    final toutes = (results[0] as ContributionPage).contributions;
    var cotisationsMois = 0;
    for (final contribution in toutes) {
      final date = contribution.createdAt?.toLocal();
      if (contribution.type == 'cotisation' &&
          contribution.status == 'confirme' &&
          date != null &&
          date.year == maintenant.year &&
          date.month == maintenant.month) {
        cotisationsMois += contribution.amountFcfa;
      }
    }
    final mouvements = results[2] as List<CaisseMouvement>;
    var entreesJour = 0;
    var sortiesJour = 0;
    for (final m in mouvements) {
      final date = m.createdAt?.toLocal();
      if (date == null) continue;
      if (date.year == maintenant.year &&
          date.month == maintenant.month &&
          date.day == maintenant.day) {
        if (m.type == 'entree') {
          entreesJour += m.montantFcfa;
        } else {
          sortiesJour += m.montantFcfa;
        }
      }
    }
    return _DonneesVue(
      chiffres: _ChiffresVue(
        cotisationsMoisFcfa: cotisationsMois,
        solde: results[1] as CaisseSolde,
        entreesJour: entreesJour,
        sortiesJour: sortiesJour,
      ),
      page: results[3] as ContributionPage,
      toutes: toutes,
    );
  }

  static const _types = <String, String?>{
    'Tous': null,
    'Dîme': 'dime',
    'Offrande': 'offrande',
    'Don': 'don',
    'Dépense': 'depense',
    'Cotisation': 'cotisation',
  };
  static const _statuts = <String, String?>{
    'Tous': null,
    'En attente': 'en_attente',
    'Confirmées': 'confirme',
    'Annulées': 'annule',
  };

  void _refresh() => setState(() => _future = _charger());

  Future<void> _ouvrir(Widget ecran) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (context) => Theme(
              data: AppTheme.themeAdmin(Theme.of(context)),
              child: ecran,
            ),
      ),
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<_DonneesVue>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        final d = snapshot.data!;
        final chiffres = d.chiffres;
        final requete = _requete.toLowerCase();
        final optionsPeriode = optionsPeriodeFinancesMaquette(d.toutes);
        final historique = d.page.contributions.where((c) {
          if (!contributionDansPeriodeMaquette(c, _periode)) return false;
          if (requete.isEmpty) return true;
          return c.typeLabel.toLowerCase().contains(requete) ||
              (c.membreNom ?? '').toLowerCase().contains(requete) ||
              c.paymentLabel.toLowerCase().contains(requete);
        }).toList();
        final totalPeriode = totalContributionsMaquette(historique);
        final libelleType =
            _types.entries.firstWhere((e) => e.value == _typeFilter).key;
        final libellePeriode =
            libellePeriodeFinancesMaquette(_periode, optionsPeriode);
        final affichees = historique.take(_historiqueAffiche).toList();
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
            children: [
              ChiffresEsc(
                chiffres: [
                  (
                    valeur: formatMontant(
                      chiffres.cotisationsMoisFcfa,
                      state.devise,
                    ),
                    libelle: 'Cotisations du mois',
                    onTap: null,
                  ),
                  (
                    valeur: formatMontant(chiffres.solde.solde, state.devise),
                    libelle: 'Caisse',
                    onTap: null,
                  ),
                  (
                    valeur: formatMontant(chiffres.entreesJour, state.devise),
                    libelle: 'Entrées du jour',
                    onTap: null,
                  ),
                  (
                    valeur: formatMontant(chiffres.sortiesJour, state.devise),
                    libelle: 'Sorties du jour',
                    onTap: null,
                  ),
                ],
              ),
              const TitreSectionEsc(titre: 'Contributions'),
              RecherchePiluleEsc(
                controller: _rechercheController,
                hint: 'Rechercher dans l’historique',
                onChanged: (v) => setState(() {
                  _requete = v.trim();
                  _historiqueAffiche = _limiteHistorique;
                }),
              ),
              const SizedBox(height: 12),
              PaireFiltresDeroulantsMaquette<String?, String>(
                premier: DescripteurFiltreMaquette<String?>(
                  libelle: 'Type',
                  hintRecherche: 'Rechercher un type',
                  valeur: _typeFilter,
                  valeurParDefaut: null,
                  options: [
                    for (final entree in _types.entries)
                      OptionFiltreMaquette<String?>(
                          valeur: entree.value, libelle: entree.key),
                  ],
                  onChanged: (v) => setState(() {
                    _typeFilter = v;
                    _historiqueAffiche = _limiteHistorique;
                    _future = _charger();
                  }),
                ),
                second: DescripteurFiltreMaquette<String>(
                  libelle: 'Mois / Année',
                  hintRecherche: 'Rechercher un mois ou une année',
                  valeur: _periode,
                  valeurParDefaut: periodeToutesMaquette,
                  options: optionsPeriode,
                  onChanged: (v) => setState(() {
                    _periode = v;
                    _historiqueAffiche = _limiteHistorique;
                  }),
                ),
              ),
              const SizedBox(height: 8),
              FiltreDeroulantMaquette<String?>(
                descripteur: DescripteurFiltreMaquette<String?>(
                  libelle: 'Statut',
                  hintRecherche: 'Rechercher un statut',
                  valeur: _statusFilter,
                  valeurParDefaut: null,
                  options: [
                    for (final entree in _statuts.entries)
                      OptionFiltreMaquette<String?>(
                          valeur: entree.value, libelle: entree.key),
                  ],
                  onChanged: (v) => setState(() {
                    _statusFilter = v;
                    _historiqueAffiche = _limiteHistorique;
                    _future = _charger();
                  }),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: PaletteEsc.blanc,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _typeFilter == null
                          ? 'Contributions, $libellePeriode'
                          : '$libelleType, $libellePeriode',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      const Expanded(
                        child: Text('Écritures',
                            style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14.5,
                                color: PaletteEsc.texteSecondaire)),
                      ),
                      Text('${historique.length}',
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte)),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      const Expanded(
                        child: Text('Total',
                            style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14.5,
                                color: PaletteEsc.texteSecondaire)),
                      ),
                      Text(formatMontant(totalPeriode, state.devise),
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: PaletteEsc.texte)),
                    ]),
                  ],
                ),
              ),
              if (historique.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: EtatVideEsc(
                    message:
                        _requete.isNotEmpty
                            ? 'Aucune contribution ne correspond à '
                                '« $_requete ».'
                            : switch (_typeFilter) {
                              'depense' => 'Aucune dépense trouvée.',
                              'dime' => 'Aucune dîme trouvée.',
                              'offrande' => 'Aucune offrande trouvée.',
                              'don' => 'Aucun don trouvé.',
                              _ => 'Aucune contribution pour l’instant.',
                            },
                  ),
                )
              else ...[
                CompteLignesEsc(
                  texte: pluriel(historique.length, 'contribution'),
                ),
                for (final c in affichees)
                  LigneValeurEsc(
                    icone:
                        c.type == 'depense' ? 'trending-down' : 'trending-up',
                    titre: c.typeLabel,
                    sousTitre: [
                      c.paymentLabel,
                      if ((c.membreNom ?? '').isNotEmpty) c.membreNom!,
                      formatDate(c.createdAt),
                    ].join(' · '),
                    valeur: formatMontant(c.amountFcfa, state.devise),
                    statut: c.statusLabel,
                    statutAlerte: c.status == 'annule',
                    onTap: () => _ouvrir(ReceiptScreen(contributionId: c.id)),
                  ),
                PaginationEsc(
                  affichees: affichees.length,
                  total: historique.length,
                  onPlus:
                      () => setState(
                        () => _historiqueAffiche += _limiteHistorique,
                      ),
                ),
              ],
              const TitreSectionEsc(titre: 'Outils et suivis'),
              LigneValeurEsc(
                icone: 'sliders-horizontal',
                titre: _outilsOuverts ? 'Voir moins' : 'Voir les outils',
                separateur: false,
                onTap: () => setState(() => _outilsOuverts = !_outilsOuverts),
              ),
              if (_outilsOuverts) ...[
                LigneValeurEsc(
                  icone: 'heart-handshake',
                  titre: 'Promesses de don',
                  onTap: () => _ouvrir(const PromessesScreen()),
                ),
                LigneValeurEsc(
                  icone: 'heart',
                  titre: 'Dons en nature',
                  onTap: () => _ouvrir(const DonsNatureScreen()),
                ),
                LigneValeurEsc(
                  icone: 'file-text',
                  titre: 'Rapport financier',
                  separateur: false,
                  onTap: () => _ouvrir(const RapportFinancierScreen()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
