import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/contribution.dart';
import '../models/finances.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/bouton_flottant_maquette.dart';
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

  Widget _titreFinances(bool gestion) {
    return Row(
      children: [
        if (widget.afficheRetour) ...[
          const RetourMotMaquette(),
          const SizedBox(width: 4),
        ],
        const Expanded(
          child: Text(
            'Finances',
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.48,
              color: PaletteEsc.texte,
            ),
          ),
        ),
        if (gestion && _section == 3) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: 'Plus d’actions',
            child: Semantics(
              button: true,
              label: 'Plus d’actions',
              child: Material(
                color: PaletteEsc.surface,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _ouvrirPoints,
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: IconeLucide(
                        nom: 'more-horizontal',
                        taille: 22,
                        couleur: PaletteEsc.texte,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (gestion && _section < 4) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: _tooltipPlus,
            child: Semantics(
              button: true,
              label: _tooltipPlus,
              child: Material(
                color: PaletteEsc.bleu,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _plus,
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: IconeLucide(
                        nom: 'plus',
                        taille: 24,
                        couleur: PaletteEsc.blanc,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.canReadFinances) {
      return Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 104),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _titreFinances(false),
              const SizedBox(height: 12),
              const EtatVideMaquette(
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
      backgroundColor: PaletteEsc.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _titreFinances(gestion),
                const SizedBox(height: 12),
                SegmentsMaquette(
                  libelles: const [
                    'Vue',
                    'Cotisations',
                    'Caisse',
                    'Dépenses',
                    'SYCEBNL',
                  ],
                  rangees: const [3, 2],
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

  const _DonneesVue({
    required this.chiffres,
    required this.page,
    required this.toutes,
  });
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
    'Engagement': 'engagement',
    'Appel de fonds': 'appel_fonds',
    'Cotisation': 'cotisation',
    'Don en nature': 'don_nature',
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

  String _moisLibelle(DateTime? date) {
    if (date == null) return 'Sans date';
    final d = date.toLocal();
    return '${nomsMoisFr[d.month - 1]} ${d.year}';
  }

  String _dateLongue(DateTime? date) {
    if (date == null) return 'Sans date';
    final d = date.toLocal();
    const jours = [
      'Lundi',
      'Mardi',
      'Mercredi',
      'Jeudi',
      'Vendredi',
      'Samedi',
      'Dimanche',
    ];
    return '${jours[d.weekday - 1]} ${d.day} '
        '${nomsMoisFr[d.month - 1].toLowerCase()}';
  }

  String _iconeType(String type) {
    return switch (type) {
      'dime' => 'hand-coins',
      'offrande' => 'heart-handshake',
      'don' => 'heart',
      'engagement' => 'sparkles',
      'appel_fonds' => 'megaphone',
      'cotisation' => 'wallet',
      'don_nature' => 'heart',
      'depense' => 'trending-down',
      _ => 'wallet',
    };
  }

  Widget _stat(String valeur, String libelle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            valeur,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.38,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            libelle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              height: 1.25,
              color: PaletteEsc.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chiffres(_ChiffresVue chiffres, String devise) {
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _stat(
                  formatMontant(chiffres.cotisationsMoisFcfa, devise),
                  'Cotisations du mois',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  formatMontant(chiffres.solde.solde, devise),
                  'Caisse',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _stat(
                  formatMontant(chiffres.entreesJour, devise),
                  'Entrées du jour',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  formatMontant(chiffres.sortiesJour, devise),
                  'Sorties du jour',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kv(String libelle, String valeur, {bool premier = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: premier
          ? null
          : const BoxDecoration(
              border: Border(
                top: BorderSide(color: PaletteEsc.ligne),
              ),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              libelle,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                color: PaletteEsc.texteSecondaire,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              valeur,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: PaletteEsc.texte,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resume(String titre, int ecritures, String total) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PaletteEsc.blanc,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.16,
              color: PaletteEsc.texte,
            ),
          ),
          const SizedBox(height: 10),
          _kv('Écritures', '$ecritures', premier: true),
          _kv('Total', total),
        ],
      ),
    );
  }

  List<Widget> _groupes(List<Contribution> affichees, String devise) {
    final groupes = <String, List<Contribution>>{};
    for (final c in affichees) {
      groupes.putIfAbsent(_moisLibelle(c.createdAt), () => []).add(c);
    }
    return [
      for (final entree in groupes.entries) ...[
        TitreSectionMaquette(
          titre: entree.key,
          etiquette: '${entree.value.length}',
          haut: 8,
        ),
        ListeMaquette(
          enfants: [
            for (var i = 0; i < entree.value.length; i++)
              _ligneContribution(
                entree.value[i],
                devise,
                separateur: i < entree.value.length - 1,
              ),
          ],
        ),
      ],
    ];
  }

  Widget _ligneContribution(
    Contribution c,
    String devise, {
    required bool separateur,
  }) {
    final membre = (c.membreNom ?? '').trim();
    return LigneMaquette(
      icone: _iconeType(c.type),
      titre: membre.isEmpty ? c.typeLabel : '${c.typeLabel}, $membre',
      sousTitre: [
        _dateLongue(c.createdAt),
        c.paymentLabel,
        if (c.status != 'confirme') c.statusLabel,
      ].join(', '),
      valeur: formatMontant(c.amountFcfa, devise),
      separateur: separateur,
      onTap: () => _ouvrir(ReceiptScreen(contributionId: c.id)),
    );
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
        final requete = normaliserSansAccentsMaquette(_requete.trim());
        final optionsPeriode = optionsPeriodeFinancesMaquette(d.toutes);
        final historique =
            d.page.contributions.where((c) {
                if (!contributionDansPeriodeMaquette(c, _periode)) {
                  return false;
                }
                if (requete.isEmpty) return true;
                return normaliserSansAccentsMaquette(
                  '${c.typeLabel} ${c.membreNom ?? ''} '
                  '${c.membreMatricule ?? ''} ${c.paymentLabel} '
                  '${c.statusLabel} ${c.note ?? ''} '
                  '${_moisLibelle(c.createdAt)}',
                ).contains(requete);
              }).toList()
              ..sort((a, b) {
                final da = a.createdAt;
                final db = b.createdAt;
                if (da == null && db == null) return 0;
                if (da == null) return 1;
                if (db == null) return -1;
                return db.compareTo(da);
              });
        final totalPeriode = totalContributionsMaquette(historique);
        final libelleType =
            _types.entries.firstWhere((e) => e.value == _typeFilter).key;
        final libellePeriode = libellePeriodeFinancesMaquette(
          _periode,
          optionsPeriode,
        );
        final affichees = historique.take(_historiqueAffiche).toList();
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
            children: [
              _chiffres(chiffres, state.devise),
              const SizedBox(height: 12),
              RechercheMaquette(
                controller: _rechercheController,
                libelleAccessible: 'Rechercher dans l’historique',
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
                        valeur: entree.value,
                        libelle: entree.key,
                      ),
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
                        valeur: entree.value,
                        libelle: entree.key,
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    _statusFilter = v;
                    _historiqueAffiche = _limiteHistorique;
                    _future = _charger();
                  }),
                ),
              ),
              const SizedBox(height: 12),
              if (historique.isNotEmpty)
                _resume(
                  _periode == periodeToutesMaquette
                      ? (_typeFilter == null ? 'Contributions' : libelleType)
                      : '${_typeFilter == null ? 'Contributions' : libelleType}, $libellePeriode',
                  historique.length,
                  formatMontant(totalPeriode, state.devise),
                ),
              if (historique.isEmpty)
                EtatVideMaquette(
                  message: _requete.isNotEmpty
                      ? 'Aucune contribution ne correspond à '
                            '« $_requete ».'
                      : switch (_typeFilter) {
                          'dime' => 'Aucune dîme trouvée.',
                          'offrande' => 'Aucune offrande trouvée.',
                          'don' => 'Aucun don trouvé.',
                          _ => 'Aucune contribution pour l’instant.',
                        },
                )
              else ...[
                ..._groupes(affichees, state.devise),
                PaginationEsc(
                  affichees: affichees.length,
                  total: historique.length,
                  onPlus: () => setState(
                    () => _historiqueAffiche += _limiteHistorique,
                  ),
                ),
              ],
              const TitreSectionMaquette(titre: 'Outils et suivis'),
              ListeMaquette(
                enfants: [
                  LigneMaquette(
                    icone: 'sliders-horizontal',
                    titre: _outilsOuverts ? 'Voir moins' : 'Voir les outils',
                    separateur: _outilsOuverts,
                    onTap: () =>
                        setState(() => _outilsOuverts = !_outilsOuverts),
                  ),
                  if (_outilsOuverts) ...[
                    LigneMaquette(
                      icone: 'heart-handshake',
                      titre: 'Promesses de don',
                      onTap: () => _ouvrir(const PromessesScreen()),
                    ),
                    LigneMaquette(
                      icone: 'heart',
                      titre: 'Dons en nature',
                      onTap: () => _ouvrir(const DonsNatureScreen()),
                    ),
                    LigneMaquette(
                      icone: 'file-text',
                      titre: 'Rapport financier',
                      separateur: false,
                      onTap: () => _ouvrir(const RapportFinancierScreen()),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
