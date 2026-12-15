import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_theme.dart';
import '../models/contribution.dart';
import '../models/corrections.dart';
import '../models/finances.dart';
import '../models/member.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/periodes.dart';
import '../utils/plan_comptable_excel.dart';
import '../maquette/bouton_flottant_maquette.dart';
import '../maquette/finances_maquette.dart';
import '../maquette/filtre_deroulant_maquette.dart';
import '../maquette/rapport_verrouille_maquette.dart';
import '../widgets/common_widgets.dart';
import '../widgets/correction_erreur.dart';
import '../widgets/dialog_helpers.dart';
import '../widgets/lot4_esc.dart';
import '../widgets/membres_esc.dart';
import '../widgets/vitrine_esc.dart';
import 'cloture_caisse_screen.dart';
import 'comptes_screen.dart';
import 'finances_screen.dart';
import 'nouvelle_depense_screen.dart';
import 'rapprochement_screen.dart';
import 'recus_screen.dart';
import 'transparence_screen.dart';

/// Noms des mois en français, pour le suivi mensuel.
const nomsMoisFinances = [
  'Janvier',
  'Février',
  'Mars',
  'Avril',
  'Mai',
  'Juin',
  'Juillet',
  'Août',
  'Septembre',
  'Octobre',
  'Novembre',
  'Décembre',
];

/// Ancien écran Budget et caisse, lot 4. Débranché, il redirige
/// vers la section correspondante des finances unifiées.
/// 0 Budget, 1 Dépenses et 4 Suivi mensuel vers Dépenses,
/// 2 Caisse vers Caisse, 3 Rapport vers le rapport financier.
class FinancesComplementScreen extends StatelessWidget {
  final int initialTab;

  const FinancesComplementScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    if (initialTab == 3) return const RapportFinancierScreen();
    return FinancesScreen(
      sectionInitiale: initialTab == 2 ? 1 : 2,
      afficheRetour: true,
    );
  }
}

Future<void> _ouvrirEcran(BuildContext context, Widget ecran) async {
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder:
          (context) =>
              Theme(data: AppTheme.themeAdmin(Theme.of(context)), child: ecran),
    ),
  );
}

class _DonneesCaisse {
  final CaisseSolde solde;
  final List<CaisseMouvement> mouvements;
  final List<CompteBancaire> comptes;
  final Rapprochement rapprochement;
  final List<ClotureCaisse> clotures;
  final int nombreRecus;
  final Map<String, ContributionTotals> totaux;
  final List<Departement> departements;
  final List<Member> membres;

  const _DonneesCaisse({
    required this.solde,
    required this.mouvements,
    required this.comptes,
    required this.rapprochement,
    required this.clotures,
    required this.nombreRecus,
    required this.totaux,
    required this.departements,
    required this.membres,
  });
}

/// Section Caisse des finances unifiées, lot 4. Solde réel,
/// entrées, sorties, mouvements avec recherche et pagination
/// par pages de 100, comptes bancaires, rapprochement, clôture
/// et reçus numérotés, chaque fonction une seule fois. Le plus
/// du haut crée un mouvement, par le signal d'action.
class SectionCaisseFinances extends StatefulWidget {
  final ValueNotifier<int>? signalAction;
  final ValueNotifier<int>? signalRafraichir;

  const SectionCaisseFinances({
    super.key,
    this.signalAction,
    this.signalRafraichir,
  });

  @override
  State<SectionCaisseFinances> createState() => _SectionCaisseFinancesState();
}

class _SectionCaisseFinancesState extends State<SectionCaisseFinances> {
  static const int _page = 100;

  final _rechercheController = TextEditingController();
  String _requete = '';
  int _affichees = _page;
  late Future<_DonneesCaisse> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
    widget.signalAction?.addListener(_surAction);
    widget.signalRafraichir?.addListener(_surRafraichir);
  }

  @override
  void dispose() {
    widget.signalAction?.removeListener(_surAction);
    widget.signalRafraichir?.removeListener(_surRafraichir);
    _rechercheController.dispose();
    super.dispose();
  }

  void _surAction() {
    if (widget.signalAction?.value == 1 && mounted) {
      _createMouvement();
    }
  }

  void _surRafraichir() {
    if (mounted) _refresh();
  }

  Future<_DonneesCaisse> _charger() async {
    final api = context.read<AppState>().api;
    final results = await Future.wait([
      api.getCaisseSolde(),
      api.getCaisseMouvements(),
      api.getComptesBancaires(),
      api.getRapprochement(),
      api.getCloturesCaisse(),
      api.getContributions(status: 'confirme'),
      api.getDepartements(),
      api.getMembers(),
    ]);
    final page = results[5] as ContributionPage;
    var nombreRecus = 0;
    for (final type in ['dime', 'offrande', 'don', 'cotisation']) {
      nombreRecus += page.totaux[type]?.nombre ?? 0;
    }
    return _DonneesCaisse(
      solde: results[0] as CaisseSolde,
      mouvements: results[1] as List<CaisseMouvement>,
      comptes: results[2] as List<CompteBancaire>,
      rapprochement: results[3] as Rapprochement,
      clotures: results[4] as List<ClotureCaisse>,
      nombreRecus: nombreRecus,
      totaux: page.totaux,
      departements: results[6] as List<Departement>,
      membres: (results[7] as MemberPage).membres,
    );
  }

  void _refresh() => setState(() => _future = _charger());

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _createMouvement() async {
    if (!context.read<AppState>().canManageFinances) return;
    final montantController = TextEditingController();
    final motifController = TextEditingController();
    final referenceController = TextEditingController();
    String type = 'entree';
    await showCreateDialog(
      context: context,
      title: 'Nouveau mouvement de caisse',
      saveLabel: 'Créer',
      fields: [
        dialogDropdown<String>(
          value: type,
          label: 'Type',
          options: const {'entree': 'Entrée', 'sortie': 'Sortie'},
          onChanged: (v) => type = v ?? 'entree',
        ),
        dialogTextField(
          controller: montantController,
          label: 'Montant',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: motifController, label: 'Motif'),
        dialogTextField(controller: referenceController, label: 'Référence'),
      ],
      isValid: () => montantController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createCaisseMouvement(
            type: type,
            montantFcfa: int.tryParse(montantController.text.trim()) ?? 0,
            motif: motifController.text.trim(),
            reference: _opt(referenceController),
          );
          if (mounted) showSuccess(context, 'Mouvement enregistré.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<_DonneesCaisse>(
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
        final mouvements =
            d.mouvements
                .where(
                  (m) =>
                      _requete.isEmpty ||
                      m.motif.toLowerCase().contains(_requete) ||
                      (m.reference ?? '').toLowerCase().contains(_requete),
                )
                .toList();
        final affichees = mouvements.take(_affichees).toList();
        final aCloturer = dernierMoisTermine();
        final cloturee = d.clotures.any((c) => c.periode == aCloturer);
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
            children: [
              CarteValeursFinancesMaquette(
                titre: 'Caisse',
                lignes: [
                  (
                    'Dîmes',
                    formatMontant(
                      d.totaux['dime']?.totalFcfa ?? 0,
                      state.devise,
                    ),
                  ),
                  (
                    'Offrandes',
                    formatMontant(
                      d.totaux['offrande']?.totalFcfa ?? 0,
                      state.devise,
                    ),
                  ),
                  (
                    'Dons et appels de fonds',
                    formatMontant(
                      (d.totaux['don']?.totalFcfa ?? 0) +
                          (d.totaux['appel_fonds']?.totalFcfa ?? 0),
                      state.devise,
                    ),
                  ),
                  (
                    'Cotisations',
                    formatMontant(
                      d.totaux['cotisation']?.totalFcfa ?? 0,
                      state.devise,
                    ),
                  ),
                  (
                    'Charges et social',
                    formatMontant(d.solde.sorties, state.devise),
                  ),
                  ('Solde', formatMontant(d.solde.solde, state.devise)),
                ],
              ),
              ListeMaquette(
                enfants: [
                  LigneMaquette(
                    icone: 'wallet',
                    titre: 'Comptes',
                    separateur: false,
                    onTap: () async {
                      await _ouvrirEcran(context, const ComptesScreen());
                      if (mounted) _refresh();
                    },
                  ),
                ],
              ),
              QuiGereFinancesMaquette(
                departementsInitiaux: d.departements,
                membresInitiaux: d.membres,
              ),
              const SizedBox(height: 16),
              ListeMaquette(
                enfants: [
                  LigneMaquette(
                    icone: 'refresh-cw',
                    titre: 'Rapprochement',
                    valeur: formatMontant(
                      d.rapprochement.totaux.ecartFcfa,
                      state.devise,
                    ),
                    onTap: () async {
                      await _ouvrirEcran(context, const RapprochementScreen());
                      if (mounted) _refresh();
                    },
                  ),
                  LigneMaquette(
                    icone: 'lock',
                    titre: 'Clôture de période',
                    sousTitre: libellePeriodeMois(aCloturer),
                    valeur: cloturee ? 'Clôturé' : 'Ouvert',
                    onTap: () async {
                      await _ouvrirEcran(context, const ClotureCaisseScreen());
                      if (mounted) _refresh();
                    },
                  ),
                  LigneMaquette(
                    icone: 'receipt',
                    titre: 'Reçus numérotés',
                    sousTitre: pluriel(d.nombreRecus, 'reçu'),
                    separateur: false,
                    onTap: () async {
                      await _ouvrirEcran(context, const RecusScreen());
                      if (mounted) _refresh();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              RechercheMaquette(
                controller: _rechercheController,
                libelleAccessible: 'Rechercher un mouvement',
                onChanged:
                    (v) => setState(() {
                      _requete = v.trim().toLowerCase();
                      _affichees = _page;
                    }),
              ),
              if (mouvements.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: EtatVideMaquette(
                    message:
                        d.mouvements.isEmpty
                            ? 'Aucun mouvement de caisse.'
                            : 'Aucun mouvement ne correspond à la recherche.',
                  ),
                )
              else ...[
                TitreSectionMaquette(
                  titre: 'Mouvements',
                  etiquette: pluriel(mouvements.length, 'mouvement'),
                  haut: 8,
                ),
                ListeMaquette(
                  enfants: [
                    for (var i = 0; i < affichees.length; i++)
                      LigneMaquette(
                        icone:
                            affichees[i].type == 'entree'
                                ? 'trending-up'
                                : 'trending-down',
                        titre:
                            affichees[i].motif.isEmpty
                                ? 'Mouvement'
                                : affichees[i].motif,
                        sousTitre: [
                          affichees[i].type == 'entree' ? 'Entrée' : 'Sortie',
                          if ((affichees[i].reference ?? '').isNotEmpty)
                            affichees[i].reference!,
                          affichees[i].sourceLabel,
                          if (affichees[i].canal != null)
                            affichees[i].canalLabel,
                          afficherDateTime(affichees[i].createdAt),
                        ].join(', '),
                        valeur: formatMontant(
                          affichees[i].montantFcfa,
                          state.devise,
                        ),
                        separateur: i < affichees.length - 1,
                      ),
                  ],
                ),
                PaginationEsc(
                  affichees: affichees.length,
                  total: mouvements.length,
                  onPlus: () => setState(() => _affichees += _page),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DonneesDepenses {
  final List<Depense> depenses;
  final List<PosteBudgetaire> postes;
  final List<Budget> budgets;
  final List<CategorieDepense> categories;
  final List<Departement> departements;
  final SuiviMensuel suivi;
  final List<BudgetMensuel> budgetsMensuels;
  final List<BudgetDepartement> budgetsDepartements;
  final SuiviDepartements suiviDepartements;

  const _DonneesDepenses({
    required this.depenses,
    required this.postes,
    required this.budgets,
    required this.categories,
    required this.departements,
    required this.suivi,
    required this.budgetsMensuels,
    required this.budgetsDepartements,
    required this.suiviDepartements,
  });
}

/// Dépenses, maquette. Catégories, Nouvelle dépense compacte,
/// recherche, filtre blanc, lignes réelles, budget dessous.
class SectionDepensesFinances extends StatefulWidget {
  final ValueNotifier<int>? signalAction;
  final ValueNotifier<int>? signalRafraichir;

  const SectionDepensesFinances({
    super.key,
    this.signalAction,
    this.signalRafraichir,
  });

  @override
  State<SectionDepensesFinances> createState() =>
      _SectionDepensesFinancesState();
}

class _SectionDepensesFinancesState extends State<SectionDepensesFinances> {
  static const int _page = 100;

  final _rechercheController = TextEditingController();
  final _anneeSuiviController = TextEditingController(
    text: '${DateTime.now().year}',
  );
  String _requete = '';
  String? _statutFilter;
  int _affichees = _page;
  int _anneeSuivi = DateTime.now().year;
  int _moisSuivi = DateTime.now().month;
  late Future<_DonneesDepenses> _future;
  _DonneesDepenses? _dernieres;

  @override
  void initState() {
    super.initState();
    _future = _charger();
    widget.signalAction?.addListener(_surAction);
    widget.signalRafraichir?.addListener(_surRafraichir);
  }

  @override
  void dispose() {
    widget.signalAction?.removeListener(_surAction);
    widget.signalRafraichir?.removeListener(_surRafraichir);
    _rechercheController.dispose();
    _anneeSuiviController.dispose();
    super.dispose();
  }

  void _surRafraichir() {
    if (mounted) _refresh();
  }

  void _surAction() {
    if (!mounted) return;
    final action = widget.signalAction?.value ?? 0;
    final donnees = _dernieres;
    switch (action) {
      case 1:
        _createPoste();
      case 2:
        if (donnees != null) _createBudget(donnees.postes);
      case 3:
        if (donnees != null) _createBudgetMensuel(donnees.postes);
      case 4:
        if (donnees != null) _createBudgetDepartement(donnees.departements);
    }
  }

  Future<void> _nouvelleDepense() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NouvelleDepenseScreen()));
    if (mounted) _refresh();
  }

  Future<void> _actionsBudget() async {
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: 'Dépenses et budget',
      builder:
          (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LigneMaquette(
                icone: 'plus',
                titre: 'Nouveau poste budgétaire',
                onTap: () => Navigator.of(sheetContext).pop('poste'),
              ),
              LigneMaquette(
                icone: 'calendar-days',
                titre: 'Nouveau budget annuel',
                onTap: () => Navigator.of(sheetContext).pop('budget'),
              ),
              LigneMaquette(
                icone: 'calendar-clock',
                titre: 'Budget mensuel',
                onTap: () => Navigator.of(sheetContext).pop('mensuel'),
              ),
              LigneMaquette(
                icone: 'users',
                titre: 'Budget mensuel de département',
                separateur: false,
                onTap: () => Navigator.of(sheetContext).pop('departement'),
              ),
            ],
          ),
    );
    if (!mounted || choix == null) return;
    final donnees = _dernieres;
    switch (choix) {
      case 'poste':
        await _createPoste();
      case 'budget':
        if (donnees != null) await _createBudget(donnees.postes);
      case 'mensuel':
        if (donnees != null) await _createBudgetMensuel(donnees.postes);
      case 'departement':
        if (donnees != null) {
          await _createBudgetDepartement(donnees.departements);
        }
    }
  }

  Future<List<T>> _ouVide<T>(Future<List<T>> appel) async {
    try {
      return await appel;
    } catch (_) {
      return const [];
    }
  }

  Future<_DonneesDepenses> _charger() async {
    final api = context.read<AppState>().api;
    final results = await Future.wait<dynamic>([
      api.getDepenses(statut: _statutFilter),
      api.getPostesBudgetaires(),
      api.getBudgets(),
      _ouVide(api.getCategoriesDepenses()),
      _ouVide(api.getDepartements()),
      api.getSuiviMensuel(annee: _anneeSuivi, mois: _moisSuivi),
      api.getBudgetsMensuels(annee: _anneeSuivi, mois: _moisSuivi),
      api.getBudgetsDepartements(annee: _anneeSuivi, mois: _moisSuivi),
      api.getSuiviDepartements(annee: _anneeSuivi, mois: _moisSuivi),
    ]);
    final donnees = _DonneesDepenses(
      depenses: results[0] as List<Depense>,
      postes: results[1] as List<PosteBudgetaire>,
      budgets: results[2] as List<Budget>,
      categories: results[3] as List<CategorieDepense>,
      departements: results[4] as List<Departement>,
      suivi: results[5] as SuiviMensuel,
      budgetsMensuels: results[6] as List<BudgetMensuel>,
      budgetsDepartements: results[7] as List<BudgetDepartement>,
      suiviDepartements: results[8] as SuiviDepartements,
    );
    _dernieres = donnees;
    return donnees;
  }

  void _refresh() => setState(() => _future = _charger());

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  bool get _gestion => context.read<AppState>().canManageFinances;

  Future<void> _createPoste() async {
    if (!_gestion) return;
    final categories = _dernieres?.categories ?? const <CategorieDepense>[];
    final nomController = TextEditingController();
    final descriptionController = TextEditingController();
    String categorie = 'depense';
    String? categorieId;
    bool estRecurrente = false;
    await showCreateDialog(
      context: context,
      title: 'Nouveau poste budgétaire',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom du poste'),
        dialogDropdown<String>(
          value: categorie,
          label: 'Catégorie',
          options: const {'recette': 'Recette', 'depense': 'Dépense'},
          onChanged: (v) => categorie = v ?? 'depense',
        ),
        dialogDropdown<String?>(
          value: categorieId,
          label: 'Catégorie comptable (dépenses)',
          options: {
            null: 'Sans catégorie',
            for (final c in categories) c.id: c.libelle,
          },
          onChanged: (v) => categorieId = v,
        ),
        StatefulBuilder(
          builder:
              (context, setDialogState) => SwitchListTile(
                title: const Text('Dépense récurrente'),
                value: estRecurrente,
                onChanged: (v) => setDialogState(() => estRecurrente = v),
              ),
        ),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
        ),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.creerPostePlanComptable(
            nom: nomController.text.trim(),
            categorie: categorie,
            description: _opt(descriptionController),
            categorieId: categorie == 'depense' ? categorieId : null,
            estRecurrente: categorie == 'depense' && estRecurrente,
          );
          if (mounted) showSuccess(context, 'Poste budgétaire créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _modifierPoste(PosteBudgetaire poste) async {
    final categories = _dernieres?.categories ?? const <CategorieDepense>[];
    String? categorieId = poste.categorieId;
    bool estRecurrente = poste.estRecurrente;
    await showCreateDialog(
      context: context,
      title: 'Modifier le poste « ${poste.nom} »',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDropdown<String?>(
          value: categorieId,
          label: 'Catégorie comptable',
          options: {
            null: 'Sans catégorie',
            for (final c in categories) c.id: c.libelle,
          },
          onChanged: (v) => categorieId = v,
        ),
        StatefulBuilder(
          builder:
              (context, setDialogState) => SwitchListTile(
                title: const Text('Dépense récurrente'),
                value: estRecurrente,
                onChanged: (v) => setDialogState(() => estRecurrente = v),
              ),
        ),
      ],
      isValid: () => true,
      onSave: () async {
        try {
          await context.read<AppState>().api.modifierPostePlanComptable(
            id: poste.id,
            categorieId: categorieId,
            estRecurrente: estRecurrente,
          );
          if (mounted) showSuccess(context, 'Poste budgétaire modifié.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createBudget(List<PosteBudgetaire> postes) async {
    if (!_gestion) return;
    if (postes.isEmpty) {
      showApiError(context, 'Aucun poste budgétaire pour l’instant.');
      return;
    }
    final anneeController = TextEditingController(
      text: '${DateTime.now().year}',
    );
    final montantController = TextEditingController();
    String? posteId = postes.first.id;
    await showCreateDialog(
      context: context,
      title: 'Nouveau budget',
      saveLabel: 'Créer',
      fields: [
        dialogDropdown<String?>(
          value: posteId,
          label: 'Poste budgétaire',
          options: {for (final p in postes) p.id: p.nom},
          onChanged: (v) => posteId = v,
        ),
        dialogTextField(
          controller: anneeController,
          label: 'Année',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: montantController,
          label: 'Montant prévu',
          keyboardType: TextInputType.number,
        ),
      ],
      isValid:
          () => posteId != null && montantController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createBudget(
            posteId: posteId!,
            annee:
                int.tryParse(anneeController.text.trim()) ??
                DateTime.now().year,
            montantPrevu: int.tryParse(montantController.text.trim()) ?? 0,
          );
          if (mounted) showSuccess(context, 'Budget créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createBudgetMensuel(List<PosteBudgetaire> postes) async {
    if (!_gestion) return;
    final depenses = postes.where((p) => p.categorie == 'depense').toList();
    if (depenses.isEmpty) {
      showApiError(context, 'Aucun poste de dépense pour l’instant.');
      return;
    }
    final montantController = TextEditingController();
    final anneeController = TextEditingController(text: '$_anneeSuivi');
    String? posteId = depenses.first.id;
    int mois = _moisSuivi;
    await showCreateDialog(
      context: context,
      title: 'Budget mensuel',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDropdown<String?>(
          value: posteId,
          label: 'Poste budgétaire',
          options: {for (final p in depenses) p.id: p.nom},
          onChanged: (v) => posteId = v,
        ),
        dialogDropdown<int>(
          value: mois,
          label: 'Mois',
          options: {for (var m = 1; m <= 12; m++) m: nomsMoisFinances[m - 1]},
          onChanged: (v) => mois = v ?? _moisSuivi,
        ),
        dialogTextField(
          controller: anneeController,
          label: 'Année',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: montantController,
          label: 'Montant prévu',
          keyboardType: TextInputType.number,
        ),
      ],
      isValid:
          () => posteId != null && montantController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.creerBudgetMensuel(
            posteId: posteId!,
            annee:
                int.tryParse(anneeController.text.trim()) ??
                DateTime.now().year,
            mois: mois,
            montantPrevu: int.tryParse(montantController.text.trim()) ?? 0,
          );
          if (mounted) showSuccess(context, 'Budget mensuel enregistré.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createBudgetDepartement(List<Departement> departements) async {
    if (!_gestion) return;
    if (departements.isEmpty) {
      showApiError(context, 'Aucun département pour l’instant.');
      return;
    }
    final montantController = TextEditingController();
    final anneeController = TextEditingController(text: '$_anneeSuivi');
    String? departementId = departements.first.id;
    int mois = _moisSuivi;
    await showCreateDialog(
      context: context,
      title: 'Budget mensuel de département',
      saveLabel: 'Enregistrer',
      fields: [
        dialogDropdown<String?>(
          value: departementId,
          label: 'Département',
          options: {for (final d in departements) d.id: d.nom},
          onChanged: (v) => departementId = v,
        ),
        dialogDropdown<int>(
          value: mois,
          label: 'Mois',
          options: {for (var m = 1; m <= 12; m++) m: nomsMoisFinances[m - 1]},
          onChanged: (v) => mois = v ?? _moisSuivi,
        ),
        dialogTextField(
          controller: anneeController,
          label: 'Année',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
          controller: montantController,
          label: 'Enveloppe mensuelle',
          keyboardType: TextInputType.number,
        ),
      ],
      isValid:
          () =>
              departementId != null && montantController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.creerBudgetDepartement(
            departementId: departementId!,
            annee:
                int.tryParse(anneeController.text.trim()) ??
                DateTime.now().year,
            mois: mois,
            montantPrevu: int.tryParse(montantController.text.trim()) ?? 0,
          );
          if (mounted) showSuccess(context, 'Budget créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _exporterRapportDepenses({
    required bool mensuel,
    required bool excel,
  }) async {
    final annee = _anneeSuivi;
    final mois = mensuel ? _moisSuivi : null;
    try {
      final nom =
          mensuel
              ? 'rapport-depenses-$annee-${mois.toString().padLeft(2, '0')}'
              : 'rapport-depenses-$annee';
      if (excel) {
        final rapport = await context
            .read<AppState>()
            .api
            .getRapportPlanComptable(annee: annee, mois: mois);
        final bytes = construireClasseurPlanComptable(rapport);
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: '$nom.xlsx',
                mimeType:
                    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              ),
            ],
            subject: 'Rapport des dépenses $nom',
          ),
        );
      } else {
        final bytes = await context
            .read<AppState>()
            .api
            .exporterRapportPlanComptablePdf(annee: annee, mois: mois);
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                name: '$nom.pdf',
                mimeType: 'application/pdf',
              ),
            ],
            subject: 'Rapport des dépenses $nom',
          ),
        );
      }
      if (mounted) showSuccess(context, 'Export partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _setDepenseStatut(Depense depense, String statut) async {
    try {
      await context.read<AppState>().api.setDepenseStatut(depense.id, statut);
      if (mounted) showSuccess(context, 'Dépense mise à jour.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _supprimer(
    String message,
    Future<void> Function() action,
  ) async {
    final confirmed = await confirmDelete(context, message);
    if (!confirmed || !mounted) return;
    try {
      await action();
      if (mounted) showSuccess(context, 'Suppression enregistrée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Lot 8 : corriger une erreur de dépense, motif obligatoire.
  /// Payée, la caisse suit dans la même transaction côté serveur.
  Future<void> _corrigerDepense(Depense d) async {
    final fait = await ouvrirCorrectionErreur(
      context,
      entite: EntiteCorrection.depense,
      id: d.id,
      titre: 'Corriger la dépense',
      champs: [
        ChampCorrection(
          cle: 'montant_fcfa',
          label: 'Montant',
          valeur: '${d.montantFcfa}',
          nombre: true,
        ),
        ChampCorrection(
          cle: 'motif',
          label: 'Motif de la dépense',
          valeur: d.motif,
        ),
        ChampCorrection(
          cle: 'date_depense',
          label: 'Date, AAAA-MM-JJ',
          valeur: d.dateDepense ?? '',
        ),
        ChampCorrection(
          cle: 'justificatif_ref',
          label: 'Justificatif',
          valeur: d.justificatifRef ?? '',
        ),
        ChampCorrection(
          cle: 'fournisseur_beneficiaire',
          label: 'Fournisseur',
          valeur: d.fournisseurBeneficiaire ?? '',
        ),
      ],
    );
    if (fait && mounted) _refresh();
  }

  Future<void> _supprimerDepense(Depense d) async {
    final fait = await ouvrirSuppressionCorrection(
      context,
      entite: EntiteCorrection.depense,
      id: d.id,
      titre: 'Supprimer la dépense',
      message:
          'Supprimer définitivement la dépense « ${d.motif} » ? '
          '${d.statut == 'payee' ? 'La caisse est corrigée. ' : ''}'
          'L’historique reste visible par l’admin.',
    );
    if (fait && mounted) _refresh();
  }

  String _depenseLabel(String statut) {
    return switch (statut) {
      'soumise' => 'Soumise',
      'validee_tresorier' => 'Validée (trésorier)',
      'validee_pasteur' => 'Validée (pasteur)',
      'payee' => 'Payée',
      'refusee' => 'Refusée',
      _ => statut,
    };
  }

  Future<void> _ouvrirDepense(Depense d, _DonneesDepenses donnees) async {
    final state = context.read<AppState>();
    final departementNom =
        donnees.departements
            .where((dep) => dep.id == d.departementId)
            .firstOrNull
            ?.nom;
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: d.motif,
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                'Statut : ${_depenseLabel(d.statut)}',
                if (d.reference != null) 'Référence : ${d.reference}',
                'Montant : ${formatMontant(d.montantFcfa, state.devise)}',
                if (departementNom != null) 'Département : $departementNom',
                'Paiement : ${d.modePaiementLabel}',
                if (d.fournisseurBeneficiaire != null)
                  'Fournisseur : ${d.fournisseurBeneficiaire}',
                if (d.responsableDepense != null)
                  'Effectuée par : ${d.responsableDepense}',
                if (d.responsableAutorisation != null)
                  'Autorisée par : ${d.responsableAutorisation}',
                if (d.devise != null) 'Devise : ${d.devise}',
              ].join('\n'),
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
            if (_gestion) ...[
              const SizedBox(height: 16),
              if (d.statut == 'soumise') ...[
                LignePlateEsc(
                  icone: 'check',
                  titre: 'Valider (trésorier)',
                  onTap:
                      () => Navigator.of(sheetContext).pop('validee_tresorier'),
                ),
                LignePlateEsc(
                  icone: 'x',
                  titre: 'Refuser',
                  onTap: () => Navigator.of(sheetContext).pop('refusee'),
                ),
              ],
              if (d.statut == 'validee_tresorier') ...[
                LignePlateEsc(
                  icone: 'check',
                  titre: 'Valider (pasteur)',
                  onTap:
                      () => Navigator.of(sheetContext).pop('validee_pasteur'),
                ),
                LignePlateEsc(
                  icone: 'x',
                  titre: 'Refuser',
                  onTap: () => Navigator.of(sheetContext).pop('refusee'),
                ),
              ],
              if (d.statut == 'validee_pasteur')
                LignePlateEsc(
                  icone: 'check',
                  titre: 'Marquer payée',
                  onTap: () => Navigator.of(sheetContext).pop('payee'),
                ),
              LignePlateEsc(
                icone: 'pencil',
                titre: 'Corriger',
                onTap:
                    () => Navigator.of(sheetContext).pop(choixCorrigerErreur),
              ),
              if (state.isAdmin)
                LignePlateEsc(
                  icone: 'clock',
                  titre: 'Historique',
                  onTap:
                      () => Navigator.of(
                        sheetContext,
                      ).pop(choixHistoriqueCorrection),
                ),
              LignePlateEsc(
                icone: 'x',
                titre: 'Supprimer',
                separateur: false,
                onTap:
                    () => Navigator.of(sheetContext).pop(choixSupprimerErreur),
              ),
            ],
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    if (choix == choixCorrigerErreur) {
      await _corrigerDepense(d);
    } else if (choix == choixHistoriqueCorrection) {
      await ouvrirHistoriqueCorrection(
        context,
        entite: EntiteCorrection.depense,
        id: d.id,
        titre: 'Historique de la dépense',
      );
    } else if (choix == choixSupprimerErreur) {
      await _supprimerDepense(d);
    } else {
      await _setDepenseStatut(d, choix);
    }
  }

  Future<void> _ouvrirPoste(PosteBudgetaire p) async {
    if (!_gestion) return;
    final choix = await montrerFeuilleEsc<String>(
      context: context,
      titre: p.nom,
      builder: (sheetContext) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (p.categorie == 'depense')
              LignePlateEsc(
                icone: 'pencil',
                titre: 'Modifier le poste',
                onTap: () => Navigator.of(sheetContext).pop('modifier'),
              ),
            LignePlateEsc(
              icone: 'x',
              titre: 'Supprimer le poste',
              separateur: false,
              onTap: () => Navigator.of(sheetContext).pop('supprimer'),
            ),
          ],
        );
      },
    );
    if (!mounted || choix == null) return;
    if (choix == 'modifier') {
      await _modifierPoste(p);
    } else {
      await _supprimer(
        'Supprimer définitivement le poste budgétaire « ${p.nom} » ?',
        () => context.read<AppState>().api.deletePosteBudgetaire(p.id),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final gestion = state.canManageFinances;
    return FutureBuilder<_DonneesDepenses>(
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
        final depenses =
            d.depenses
                .where(
                  (dep) =>
                      _requete.isEmpty ||
                      dep.motif.toLowerCase().contains(_requete) ||
                      (dep.reference ?? '').toLowerCase().contains(_requete),
                )
                .toList();
        final affichees = depenses.take(_affichees).toList();
        final depassements = <String>[
          for (final ligne in d.suivi.parPostes)
            if (ligne.budgetDefini && ligne.reelFcfa > ligne.prevuFcfa)
              '${ligne.libelle} : '
                  '${formatMontant(ligne.reelFcfa, state.devise)} dépensés '
                  'sur ${formatMontant(ligne.prevuFcfa, state.devise)} prévus',
          for (final ligne in d.suiviDepartements.parDepartements)
            if (ligne.depasse)
              '${ligne.departement} : '
                  '${formatMontant(ligne.reelFcfa, state.devise)} dépensés '
                  'sur ${formatMontant(ligne.prevuFcfa, state.devise)} prévus',
        ];
        String? nomPoste(String id) =>
            d.postes.where((p) => p.id == id).firstOrNull?.nom;
        String? nomCategorie(String? id) =>
            d.categories.where((c) => c.id == id).firstOrNull?.libelle;
        return RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
            children: [
              CarteValeursFinancesMaquette(
                titre: 'Dépenses',
                action:
                    gestion
                        ? IconButton(
                          tooltip: 'Plus d’actions',
                          onPressed: _actionsBudget,
                          icon: const Icon(Icons.more_horiz, size: 22),
                        )
                        : null,
                lignes: [
                  for (final groupe in groupesDepensesMaquette(
                    d.suivi.parCategories.map(
                      (ligne) => (
                        code: ligne.categorieCode,
                        montant: ligne.reelFcfa,
                      ),
                    ),
                  ))
                    (groupe.$1, formatMontant(groupe.$2, state.devise)),
                ],
              ),
              if (gestion) ...[
                BoutonNouvelleDepenseMaquette(onPressed: _nouvelleDepense),
                const SizedBox(height: 16),
              ],
              RechercheMaquette(
                controller: _rechercheController,
                libelleAccessible: 'Rechercher une dépense',
                onChanged:
                    (v) => setState(() {
                      _requete = v.trim().toLowerCase();
                      _affichees = _page;
                    }),
              ),
              const SizedBox(height: 12),
              FiltreDeroulantMaquette<String?>(
                fondBlanc: true,
                descripteur: DescripteurFiltreMaquette<String?>(
                  libelle: 'Statut',
                  hintRecherche: 'Rechercher un statut',
                  valeur: _statutFilter,
                  valeurParDefaut: null,
                  options: const [
                    OptionFiltreMaquette<String?>(
                      valeur: null,
                      libelle: 'Tous',
                    ),
                    OptionFiltreMaquette<String?>(
                      valeur: 'soumise',
                      libelle: 'Soumises',
                    ),
                    OptionFiltreMaquette<String?>(
                      valeur: 'validee_tresorier',
                      libelle: 'Validées trésorier',
                    ),
                    OptionFiltreMaquette<String?>(
                      valeur: 'validee_pasteur',
                      libelle: 'Validées pasteur',
                    ),
                    OptionFiltreMaquette<String?>(
                      valeur: 'payee',
                      libelle: 'Payées',
                    ),
                    OptionFiltreMaquette<String?>(
                      valeur: 'refusee',
                      libelle: 'Refusées',
                    ),
                  ],
                  onChanged:
                      (v) => setState(() {
                        _statutFilter = v;
                        _affichees = _page;
                        _future = _charger();
                      }),
                ),
              ),
              if (depenses.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: EtatVideMaquette(
                    message:
                        d.depenses.isEmpty
                            ? 'Aucune dépense'
                            : 'Aucune dépense trouvée',
                  ),
                )
              else ...[
                TitreSectionMaquette(
                  titre: 'Dépenses',
                  etiquette: pluriel(depenses.length, 'dépense'),
                  haut: 8,
                ),
                ListeMaquette(
                  enfants: [
                    for (var i = 0; i < affichees.length; i++)
                      LigneMaquette(
                        icone: 'receipt',
                        titre: affichees[i].motif,
                        sousTitre: [
                          affichees[i].reference ?? 'Sans référence',
                          afficherDate(affichees[i].dateDepense),
                          _depenseLabel(affichees[i].statut),
                          if (affichees[i].justificatifRef != null)
                            'Justificatif ${affichees[i].justificatifRef}',
                        ].join(', '),
                        valeur: formatMontant(
                          affichees[i].montantFcfa,
                          state.devise,
                        ),
                        separateur: i < affichees.length - 1,
                        onTap: () => _ouvrirDepense(affichees[i], d),
                        fin:
                            gestion
                                ? PopupMenuButton<String>(
                                  tooltip: 'Plus d’actions',
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  icon: const Icon(Icons.more_vert, size: 22),
                                  onSelected: (choix) async {
                                    final dep = affichees[i];
                                    if (choix == choixCorrigerErreur) {
                                      await _corrigerDepense(dep);
                                    } else if (choix ==
                                        choixHistoriqueCorrection) {
                                      await ouvrirHistoriqueCorrection(
                                        context,
                                        entite: EntiteCorrection.depense,
                                        id: dep.id,
                                        titre: 'Historique de la dépense',
                                      );
                                    } else if (choix == choixSupprimerErreur) {
                                      await _supprimerDepense(dep);
                                    }
                                  },
                                  itemBuilder:
                                      (_) => itemsCorrectionMenu(
                                        admin: state.isAdmin,
                                      ),
                                )
                                : null,
                      ),
                  ],
                ),
                PaginationEsc(
                  affichees: affichees.length,
                  total: depenses.length,
                  onPlus: () => setState(() => _affichees += _page),
                ),
              ],
              const TitreSectionMaquette(titre: 'Budget', haut: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: dialogDropdown<int>(
                      value: _moisSuivi,
                      label: 'Mois',
                      options: {
                        for (var m = 1; m <= 12; m++)
                          m: nomsMoisFinances[m - 1],
                      },
                      onChanged:
                          (v) => setState(
                            () => _moisSuivi = v ?? DateTime.now().month,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 96,
                    child: TextField(
                      controller: _anneeSuiviController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 16),
                      decoration: const InputDecoration(labelText: 'Année'),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  child: const Text('Afficher le suivi'),
                  onPressed: () {
                    setState(() {
                      _anneeSuivi =
                          int.tryParse(_anneeSuiviController.text.trim()) ??
                          DateTime.now().year;
                    });
                    _refresh();
                  },
                ),
              ),
              const SizedBox(height: 12),
              BlocGrisEsc(
                enfant: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${nomsMoisFinances[d.suivi.mois - 1]} ${d.suivi.annee}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: PaletteEsc.texte,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Prévu : ${formatMontant(d.suivi.totalPrevuFcfa, state.devise)}'
                      ' · Réel : ${formatMontant(d.suivi.totalReelFcfa, state.devise)}',
                      style: const TextStyle(
                        fontSize: 15,
                        color: PaletteEsc.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              if (depassements.isNotEmpty) ...[
                const TitreSectionMaquette(
                  titre: 'Alerte, enveloppe dépassée',
                  haut: 8,
                ),
                for (final depassement in depassements)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      depassement,
                      style: const TextStyle(
                        fontSize: 15,
                        color: PaletteEsc.rouge,
                      ),
                    ),
                  ),
              ],
              if (d.suivi.parCategories.isNotEmpty)
                const TitreSectionMaquette(
                  titre: 'Suivi par catégorie',
                  haut: 8,
                ),
              if (d.suivi.parCategories.isNotEmpty)
                for (final ligne in d.suivi.parCategories)
                  LigneValeurEsc(
                    titre: ligne.libelle,
                    sousTitre:
                        'Prévu : ${formatMontant(ligne.prevuFcfa, state.devise)}'
                        '${ligne.budgetDefini ? '' : ' · Sans budget mensuel'}',
                    valeur: formatMontant(ligne.reelFcfa, state.devise),
                    statut: ligne.depassement ? 'Dépassement' : null,
                    statutAlerte: ligne.depassement,
                  ),
              if (d.suivi.parPostes.isNotEmpty)
                const TitreSectionMaquette(titre: 'Suivi par poste', haut: 8),
              if (d.suivi.parPostes.isNotEmpty)
                for (final ligne in d.suivi.parPostes)
                  LigneValeurEsc(
                    titre: ligne.libelle,
                    sousTitre:
                        'Prévu : ${formatMontant(ligne.prevuFcfa, state.devise)}'
                        '${ligne.recurrente != null ? ' · ${ligne.recurrente! ? 'Récurrente' : 'Ponctuelle'}' : ''}'
                        '${ligne.budgetDefini ? '' : ' · Sans budget mensuel'}',
                    valeur: formatMontant(ligne.reelFcfa, state.devise),
                    statut: ligne.depassement ? 'Dépassement' : null,
                    statutAlerte: ligne.depassement,
                  ),
              if (d.suiviDepartements.parDepartements.isNotEmpty)
                const TitreSectionMaquette(
                  titre: 'Suivi par département',
                  haut: 8,
                ),
              if (d.suiviDepartements.parDepartements.isNotEmpty)
                for (final ligne in d.suiviDepartements.parDepartements)
                  LigneValeurEsc(
                    titre: ligne.departement,
                    sousTitre:
                        'Prévu : ${formatMontant(ligne.prevuFcfa, state.devise)}'
                        '${ligne.budgetDefini ? '' : ' · Sans budget mensuel'}',
                    valeur: formatMontant(ligne.reelFcfa, state.devise),
                    statut: ligne.depasse ? 'Dépassement' : null,
                    statutAlerte: ligne.depasse,
                  ),
              if (d.postes.isNotEmpty)
                const TitreSectionMaquette(
                  titre: 'Postes budgétaires',
                  haut: 8,
                ),
              if (d.postes.isNotEmpty)
                for (final p in d.postes)
                  LigneValeurEsc(
                    icone:
                        p.categorie == 'recette'
                            ? 'trending-up'
                            : 'trending-down',
                    titre: p.nom,
                    sousTitre: [
                      p.categorie == 'recette' ? 'Recette' : 'Dépense',
                      if (nomCategorie(p.categorieId) != null)
                        nomCategorie(p.categorieId)!,
                      if (p.categorie == 'depense')
                        p.estRecurrente ? 'Récurrente' : 'Ponctuelle',
                      if ((p.description ?? '').isNotEmpty) p.description!,
                    ].join(' · '),
                    onTap: gestion ? () => _ouvrirPoste(p) : null,
                  ),
              if (d.budgets.isNotEmpty)
                const TitreSectionMaquette(titre: 'Budgets annuels', haut: 8),
              if (d.budgets.isNotEmpty)
                for (final b in d.budgets)
                  LigneValeurEsc(
                    titre: nomPoste(b.posteId) ?? 'Poste inconnu',
                    sousTitre: 'Année ${b.annee}',
                    valeur: formatMontant(b.montantPrevu, state.devise),
                    onTap:
                        gestion
                            ? () => _supprimer(
                              'Supprimer définitivement le budget '
                              '${nomPoste(b.posteId) ?? 'Poste non renseigné'} '
                              '(année ${b.annee}) ?',
                              () => context.read<AppState>().api.deleteBudget(
                                b.id,
                              ),
                            )
                            : null,
                  ),
              if (d.budgetsMensuels.isNotEmpty)
                const TitreSectionMaquette(titre: 'Budgets mensuels', haut: 8),
              if (d.budgetsMensuels.isNotEmpty)
                for (final b in d.budgetsMensuels)
                  LigneValeurEsc(
                    titre: nomPoste(b.posteId) ?? 'Poste inconnu',
                    sousTitre: '${nomsMoisFinances[b.mois - 1]} ${b.annee}',
                    valeur: formatMontant(b.montantPrevu, state.devise),
                    onTap:
                        gestion
                            ? () => _supprimer(
                              'Supprimer définitivement le budget mensuel '
                              '${nomPoste(b.posteId) ?? 'Poste non renseigné'} '
                              '(${nomsMoisFinances[b.mois - 1]} ${b.annee}) ?',
                              () => context
                                  .read<AppState>()
                                  .api
                                  .supprimerBudgetMensuel(b.id),
                            )
                            : null,
                  ),
              if (d.budgetsDepartements.isNotEmpty)
                const TitreSectionMaquette(
                  titre: 'Budgets des départements',
                  haut: 8,
                ),
              if (d.budgetsDepartements.isNotEmpty)
                for (final b in d.budgetsDepartements)
                  LigneValeurEsc(
                    titre: b.departementNom ?? 'Département inconnu',
                    sousTitre:
                        'Enveloppe mensuelle, '
                        '${nomsMoisFinances[b.mois - 1]} ${b.annee}',
                    valeur: formatMontant(b.montantPrevu, state.devise),
                    onTap:
                        gestion
                            ? () => _supprimer(
                              'Supprimer définitivement le budget mensuel '
                              'du département ${b.departementNom ?? 'non renseigné'} ?',
                              () => context
                                  .read<AppState>()
                                  .api
                                  .supprimerBudgetDepartement(b.id),
                            )
                            : null,
                  ),
              if (gestion) ...[
                const TitreSectionMaquette(titre: 'Exports', haut: 8),
                LigneValeurEsc(
                  icone: 'download',
                  titre: 'Rapport mensuel, PDF',
                  onTap:
                      () =>
                          _exporterRapportDepenses(mensuel: true, excel: false),
                ),
                LigneValeurEsc(
                  icone: 'download',
                  titre: 'Rapport mensuel, Excel',
                  onTap:
                      () =>
                          _exporterRapportDepenses(mensuel: true, excel: true),
                ),
                LigneValeurEsc(
                  icone: 'download',
                  titre: 'Rapport annuel, PDF',
                  onTap:
                      () => _exporterRapportDepenses(
                        mensuel: false,
                        excel: false,
                      ),
                ),
                LigneValeurEsc(
                  icone: 'download',
                  titre: 'Rapport annuel, Excel',
                  separateur: false,
                  onTap:
                      () =>
                          _exporterRapportDepenses(mensuel: false, excel: true),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Rapport financier annuel, lot 4. Par mois, par poste, par
/// branche, chiffres réels du serveur, exports PDF détail et
/// résumé. Retour visible, aucun bouton flottant.
class RapportFinancierScreen extends StatefulWidget {
  const RapportFinancierScreen({super.key});

  @override
  State<RapportFinancierScreen> createState() => _RapportFinancierScreenState();
}

class _RapportFinancierScreenState extends State<RapportFinancierScreen> {
  final _anneeController = TextEditingController(
    text: '${DateTime.now().year}',
  );
  Future<RapportFinancier>? _rapportFuture;

  @override
  void dispose() {
    _anneeController.dispose();
    super.dispose();
  }

  int get _annee =>
      int.tryParse(_anneeController.text.trim()) ?? DateTime.now().year;

  void _afficher() {
    setState(() {
      _rapportFuture = context.read<AppState>().api.getRapportFinancier(
        annee: _annee,
      );
    });
  }

  Future<void> _exporterPdf({required bool detail}) async {
    final annee = _annee;
    try {
      final bytes =
          detail
              ? await context.read<AppState>().api.exporterFinancesDetailPdf(
                from: '$annee-01-01',
                to: '$annee-12-31',
              )
              : await context.read<AppState>().api.exporterFinancesResumePdf(
                annee: annee,
              );
      final nom =
          detail ? 'finances-detail-$annee.pdf' : 'finances-resume-$annee.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: nom, mimeType: 'application/pdf'),
          ],
          subject:
              detail
                  ? 'Détail des finances $annee'
                  : 'Résumé des finances $annee',
        ),
      );
      if (mounted) showSuccess(context, 'Export PDF partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: const AppBarMaquette(
        automaticallyImplyLeading: false,
        leadingWidth: 84,
        leading: RetourMotMaquette(),
        title: Text('Rapport financier'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 104),
        children: [
          RapportVerrouilleMaquette(paysIso: state.church?.paysIso),
          const SizedBox(height: 16),
          TextField(
            controller: _anneeController,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 16),
            decoration: const InputDecoration(labelText: 'Année'),
          ),
          const SizedBox(height: 12),
          BoutonSecondaireEsc(label: 'Afficher', onPressed: _afficher),
          LigneValeurEsc(
            icone: 'eye',
            titre: 'Transparence financière',
            separateur: false,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TransparenceScreen(),
                ),
              );
            },
          ),
          if (state.canManageFinances) ...[
            const SizedBox(height: 12),
            LigneValeurEsc(
              icone: 'download',
              titre: 'Détail des finances, PDF',
              onTap: () => _exporterPdf(detail: true),
            ),
            LigneValeurEsc(
              icone: 'download',
              titre: 'Résumé des finances, PDF',
              onTap: () => _exporterPdf(detail: false),
            ),
          ],
          if (_rapportFuture == null)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: EtatVideMaquette(message: 'Aucun rapport affiché.'),
            )
          else
            FutureBuilder<RapportFinancier>(
              future: _rapportFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: AppLoading(),
                  );
                }
                if (snapshot.hasError) {
                  return AppError(
                    message: snapshot.error.toString(),
                    onRetry: _afficher,
                  );
                }
                final rapport = snapshot.data!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (rapport.parMois.isNotEmpty)
                      const TitreSectionMaquette(titre: 'Par mois', haut: 8),
                    if (rapport.parMois.isNotEmpty)
                      for (final l in rapport.parMois)
                        LigneValeurEsc(
                          icone: 'calendar-days',
                          titre:
                              '${l['mois'] ?? 'Mois non renseigné'} · ${l['type'] ?? ''}',
                          sousTitre: pluriel(
                            (l['nombre'] as num?)?.toInt() ?? 0,
                            'contribution',
                          ),
                          valeur: formatMontant(
                            (l['total_fcfa'] as num?)?.toInt() ?? 0,
                            state.devise,
                          ),
                        ),
                    if (rapport.parPoste.isNotEmpty)
                      const TitreSectionMaquette(titre: 'Par poste', haut: 8),
                    if (rapport.parPoste.isNotEmpty)
                      for (final l in rapport.parPoste)
                        LigneValeurEsc(
                          titre: '${l['poste'] ?? 'Poste non renseigné'}',
                          sousTitre:
                              'Budget : ${formatMontant((l['budget_fcfa'] as num?)?.toInt() ?? 0, state.devise)}',
                          valeur:
                              'Réalisé : ${formatMontant((l['realise_fcfa'] as num?)?.toInt() ?? 0, state.devise)}',
                        ),
                    if (rapport.parBranche.isNotEmpty)
                      const TitreSectionMaquette(titre: 'Par branche', haut: 8),
                    if (rapport.parBranche.isNotEmpty)
                      for (final b in rapport.parBranche)
                        LigneValeurEsc(
                          icone: 'network',
                          titre:
                              '${b['eglise_nom'] ?? 'Église non renseignée'}',
                          sousTitre:
                              '${pluriel((b['membres_actifs'] as num?)?.toInt() ?? 0, 'membre actif', 'membres actifs')}'
                              ' · ${pluriel((b['nombre_contributions'] as num?)?.toInt() ?? 0, 'contribution')}',
                          valeur: formatMontant(
                            (b['total_fcfa'] as num?)?.toInt() ?? 0,
                            state.devise,
                          ),
                        ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
