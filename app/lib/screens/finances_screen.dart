import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../models/contribution.dart';
import '../models/finances.dart';
import '../models/member.dart';
import '../services/api_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import 'attestations_annuelles_screen.dart';
import 'campagnes_screen.dart';
import 'dons_nature_screen.dart';
import 'etat_comptes_marchands_screen.dart';
import 'finances_completes_screen.dart';
import 'finances_mere_screen.dart';
import 'nouvelle_depense_screen.dart';
import 'promesses_screen.dart';
import 'receipt_screen.dart';
import 'transparence_screen.dart';

/// Finances de mon église, onglets de la maquette interactive du
/// 29/11/2026 : Contributions / Comptabilité & clôture.
/// Le rôle « membre » simple n'a pas accès à cet écran.
///
/// Formules des 4 compteurs — celles du JS de la maquette
/// (`updateFinanceKPIs`), pas celles de l'ancien écran :
/// « Cotisations du mois » = somme des dîmes non annulées, SANS filtre
/// de date (le libellé dit « du mois » mais la maquette additionne
/// toutes les dîmes, octobre + novembre dans ses données fictives) ;
/// Entrées = total des contributions non annulées, hors dépenses ;
/// Sorties = total RÉEL des dépenses (contributions de type dépense
/// non annulées + dépenses du module Budget & caisse, hors refusées) ;
/// Caisse = Entrées − Sorties. Les totaux du serveur ne servent pas
/// ici : `GET /contributions` ne totalise que les confirmées.
///
/// Création (« + Ajouter », modale 4 champs de la maquette) :
/// Membre, Type (Dîme / Offrande / Don), Statut, Montant. Deux
/// adaptations imposées par le serveur, documentées dans la modale :
/// le serveur EXIGE `payment_method` à la création — la modale
/// envoie `payment_method = "wave"`, la valeur que le JS de la
/// maquette fige pour les nouvelles contributions ; le statut ne se
/// choisit pas à la création (toujours `en_attente`), il est appliqué
/// ensuite par `PATCH /contributions/:id/statut` (confirmer / annuler),
/// et seul le pasteur peut confirmer. Le reçu affiché est le vrai
/// `REC-AAAA-NNNN` renvoyé par le serveur, jamais renuméroté.
class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

/// Contributions chargées + dépenses du module Budget & caisse
/// (pour les Sorties réelles des compteurs).
class _DonneesContributions {
  final ContributionPage page;
  final List<Depense> depenses;

  const _DonneesContributions({required this.page, required this.depenses});
}

/// Une ligne de l'accordéon « Outils & suivis annexes ».
class _OutilFinances {
  final IconData icone;
  final String titre;
  final String? sousTitre;
  final VoidCallback onTap;

  const _OutilFinances({
    required this.icone,
    required this.titre,
    this.sousTitre,
    required this.onTap,
  });
}

class _FinancesScreenState extends State<FinancesScreen> {
  String? _typeFilter;
  String? _statusFilter;
  String _recherche = '';
  final _rechercheController = TextEditingController();

  /// Sous-onglet (maquette) : 0 Contributions,
  /// 1 Comptabilité & clôture.
  int _sousOnglet = 0;

  /// Nombre de lignes d'historique affichées (« Afficher 5 de plus »).
  int _limiteVisible = 5;

  /// Accordéon « Outils & suivis annexes » ouvert ou fermé.
  bool _outilsOuverts = false;

  late Future<_DonneesContributions> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  Future<_DonneesContributions> _load() async {
    final api = context.read<AppState>().api;
    final results = await Future.wait([
      api.getContributions(),
      api.getDepenses(),
    ]);
    return _DonneesContributions(
      page: results[0] as ContributionPage,
      depenses: results[1] as List<Depense>,
    );
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  /// Historique filtré côté client (recherche + pastilles) : la liste
  /// chargée est celle du serveur (50 dernières par défaut), triée
  /// par date décroissante.
  List<Contribution> _filtrer(List<Contribution> toutes) {
    final q = _recherche.trim().toLowerCase();
    return toutes.where((c) {
      if (_typeFilter != null && c.type != _typeFilter) return false;
      if (_statusFilter != null && c.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      return (c.membreNom ?? '').toLowerCase().contains(q) ||
          (c.recuNumero ?? '').toLowerCase().contains(q) ||
          (c.paymentRef ?? '').toLowerCase().contains(q) ||
          c.typeLabel.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openAjoutModal() async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => const _ModaleAjoutContribution(),
    );
    if (message != null && mounted) {
      showSuccess(context, message);
      _refresh();
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'confirme':
        return AppTheme.vertFonce;
      case 'en_attente':
        return Colors.orange;
      case 'annule':
        return AppTheme.rougeErreur;
      default:
        return Colors.grey;
    }
  }

  Future<void> _ouvrirOutil(Widget ecran, {bool refreshApres = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ecran),
    );
    if (refreshApres && mounted) _refresh();
  }

  /// Les 9 outils de la maquette, chacun vers son écran existant.
  /// « Finances des annexes » n'apparaît que pour une église mère.
  List<_OutilFinances> _outils(bool isMere) {
    return [
      _OutilFinances(
        icone: Icons.volunteer_activism_outlined,
        titre: 'Campagnes de collecte',
        sousTitre: 'Objectifs et campagnes actives',
        onTap: () => _ouvrirOutil(
          const CampagnesScreen(initialTab: 0),
          refreshApres: true,
        ),
      ),
      _OutilFinances(
        icone: Icons.handshake_outlined,
        titre: 'Promesses de don',
        sousTitre: 'Suivi des promesses',
        onTap: () =>
            _ouvrirOutil(const PromessesScreen(), refreshApres: true),
      ),
      _OutilFinances(
        icone: Icons.card_giftcard_outlined,
        titre: 'Dons en nature',
        sousTitre: 'Enregistrement et suivi',
        onTap: () =>
            _ouvrirOutil(const DonsNatureScreen(), refreshApres: true),
      ),
      _OutilFinances(
        icone: Icons.visibility_outlined,
        titre: 'Transparence financière',
        sousTitre: 'Ce que les membres voient',
        onTap: () => _ouvrirOutil(const TransparenceScreen()),
      ),
      _OutilFinances(
        icone: Icons.account_balance_outlined,
        titre: 'Budget & caisse',
        sousTitre: 'Dotations et suivi budgétaire',
        onTap: () =>
            _ouvrirOutil(const CampagnesScreen(initialTab: 1)),
      ),
      _OutilFinances(
        icone: Icons.receipt_long_outlined,
        titre: 'Dépenses',
        sousTitre: 'Saisie d’une dépense',
        onTap: () => _ouvrirOutil(
          const NouvelleDepenseScreen(),
          refreshApres: true,
        ),
      ),
      _OutilFinances(
        icone: Icons.store_outlined,
        titre: 'État des comptes marchands',
        sousTitre: 'Wave, Orange Money, MTN',
        onTap: () =>
            _ouvrirOutil(const EtatComptesMarchandsScreen()),
      ),
      if (isMere)
        _OutilFinances(
          icone: Icons.account_tree_outlined,
          titre: 'Finances des annexes',
          sousTitre: 'Totaux par annexe, lecture seule',
          onTap: () => _ouvrirOutil(const FinancesMereScreen()),
        ),
      _OutilFinances(
        icone: Icons.description_outlined,
        titre: 'Attestations annuelles',
        sousTitre: 'Total des cotisations de l’année',
        onTap: () =>
            _ouvrirOutil(const AttestationsAnnuellesScreen()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    if (!state.canReadFinances) {
      return const EmptyState(
        icon: Icons.lock_outline,
        message:
            'Votre rôle ne donne pas accès aux finances de l’église.',
      );
    }

    return Scaffold(
      body: Column(
        children: [
          // Maquette, écrans 2–3 : sous-titre de l'écran Finances. E8.
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Contributions, caisse et clôtures de l’église.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: _SousOnglets(
              index: _sousOnglet,
              onChange: (i) => setState(() {
                _sousOnglet = i;
                if (i == 0) _future = _load();
              }),
            ),
          ),
          Expanded(
            child: _sousOnglet == 1
                ? const ContenuFinancesCompletes()
                : FutureBuilder<_DonneesContributions>(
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
                final donnees = snapshot.data!;
                final page = donnees.page;

                // 4 compteurs, formules EXACTES de la maquette
                // (updateFinanceKPIs) : seules les annulées sont
                // exclues ; aucun filtre de date.
                final nonAnnulees = page.contributions
                    .where((c) => c.status != 'annule');
                int somme(Iterable<Contribution> liste) =>
                    liste.fold<int>(0, (s, c) => s + c.amountFcfa);
                final cotisationsMois = somme(
                  nonAnnulees.where((c) => c.type == 'dime'),
                );
                final entrees = somme(
                  nonAnnulees.where((c) => c.type != 'depense'),
                );
                final sortiesContributions = somme(
                  nonAnnulees.where((c) => c.type == 'depense'),
                );
                final sortiesBudget = donnees.depenses
                    .where((d) => d.statut != 'refusee')
                    .fold<int>(0, (s, d) => s + d.montantFcfa);
                final sorties = sortiesContributions + sortiesBudget;
                final caisse = entrees - sorties;

                final filtrees = _filtrer(page.contributions);
                final visibles =
                    filtrees.take(_limiteVisible).toList();
                // Historique groupé par date, dans l'ordre reçu
                // (date décroissante) : « Aujourd’hui », « Hier »,
                // puis « Dimanche 22 nov. 2026 ».
                final groupes = <String, List<Contribution>>{};
                for (final c in visibles) {
                  final etiquette = _etiquetteGroupe(c.createdAt);
                  groupes.putIfAbsent(etiquette, () => []).add(c);
                }

                final outils = _outils(state.church?.isMere ?? false);

                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    // Marge basse pour le bouton flottant « Ajouter »,
                    // qui recouvrait sinon le contenu en bas d'écran.
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                    children: [
                      _GrilleChiffresMaquette(
                        cotisationsMois: cotisationsMois,
                        caisse: caisse,
                        entrees: entrees,
                        sorties: sorties,
                        devise: state.devise,
                      ),
                      const SizedBox(height: 16),
                      // Pastilles de filtres en tête de liste (comme
                      // l'ancien écran) : dans la carte Historique,
                      // sous l'accordéon, elles naissaient sous le pli
                      // et n'existaient pas au premier affichage. La
                      // légende des formules vient après, pour ne pas
                      // repousser les pastilles sous le bouton flottant.
                      _FiltresDefilants(
                        enfants: [
                          for (final entry in <String, String?>{
                            'Tous types': null,
                            'Dîmes': 'dime',
                            'Offrandes': 'offrande',
                            'Dons': 'don',
                          }.entries)
                            ChoiceChip(
                              label: Text(
                                entry.key,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              selected: _typeFilter == entry.value,
                              onSelected: (_) {
                                setState(() {
                                  _typeFilter = entry.value;
                                  _limiteVisible = 5;
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _FiltresDefilants(
                        enfants: [
                          for (final entry in <String, String?>{
                            'Tous statuts': null,
                            'En attente': 'en_attente',
                            'Confirmées': 'confirme',
                            'Annulées': 'annule',
                          }.entries)
                            ChoiceChip(
                              label: Text(
                                entry.key,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              selected: _statusFilter == entry.value,
                              onSelected: (_) {
                                setState(() {
                                  _statusFilter = entry.value;
                                  _limiteVisible = 5;
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Formules de la maquette : « Cotisations du mois » = somme des dîmes non annulées, toutes dates confondues ; Entrées = contributions non annulées, hors dépenses ; Sorties = dépenses réelles ; Caisse = Entrées − Sorties.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      const SizedBox(height: 16),
                      // Accordéon « Outils & suivis annexes (9) ».
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              title: Text(
                                'Outils & suivis annexes (${outils.length})',
                                style: const TextStyle(fontSize: 13.5),
                              ),
                              subtitle: const Text(
                                'Campagnes, promesses, dons en nature, budgets, dépenses…',
                                style: TextStyle(fontSize: 11.5),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _outilsOuverts ? 'Fermer' : 'Ouvrir',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Icon(
                                    _outilsOuverts
                                        ? Icons.keyboard_arrow_up
                                        : Icons.keyboard_arrow_down,
                                  ),
                                ],
                              ),
                              onTap: () => setState(
                                () => _outilsOuverts = !_outilsOuverts,
                              ),
                            ),
                            if (_outilsOuverts) ...[
                              const Divider(height: 1),
                              for (var i = 0; i < outils.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                ListTile(
                                  leading: Icon(outils[i].icone),
                                  title: Text(
                                    outils[i].titre,
                                    style:
                                        const TextStyle(fontSize: 13.5),
                                  ),
                                  subtitle: outils[i].sousTitre == null
                                      ? null
                                      : Text(
                                          outils[i].sousTitre!,
                                          style: const TextStyle(
                                              fontSize: 11.5),
                                        ),
                                  trailing: const Icon(
                                      Icons.chevron_right),
                                  onTap: outils[i].onTap,
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Historique des contributions : recherche,
                      // groupé par date, pagination
                      // « Afficher 5 de plus ». Les pastilles de
                      // filtres sont en tête de liste, au-dessus.
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Historique des contributions',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              // Recherche (maquette : affichée dès
                              // qu'il y a plusieurs lignes).
                              if (page.contributions.length > 4) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _rechercheController,
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Rechercher un membre ou une réf. (ex. REC-2026-0001)…',
                                    prefixIcon: Icon(Icons.search),
                                    border: OutlineInputBorder(),
                                  ),
                                  onChanged: (v) => setState(() {
                                    _recherche = v;
                                    _limiteVisible = 5;
                                  }),
                                ),
                              ],
                              const SizedBox(height: 12),
                              if (page.contributions.isEmpty)
                                const EmptyState(
                                  icon:
                                      Icons.account_balance_wallet_outlined,
                                  message:
                                      'Aucune contribution pour l’instant. Utilisez « + Ajouter » pour enregistrer une contribution.',
                                )
                              else if (filtrees.isEmpty)
                                const Padding(
                                  padding:
                                      EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: Text(
                                      'Aucune contribution ne correspond à ces filtres.',
                                      style: TextStyle(fontSize: 12.5),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                )
                              else
                                for (final
                                    groupe in groupes.entries) ...[
                                  Container(
                                    decoration: BoxDecoration(
                                      color: AppTheme.fondPapier,
                                      borderRadius:
                                          BorderRadius.circular(8),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    child: Text(
                                      groupe.key,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  for (var i = 0;
                                      i < groupe.value.length;
                                      i++) ...[
                                    if (i > 0)
                                      const Divider(height: 1),
                                    _LigneContribution(
                                      contribution: groupe.value[i],
                                      statusColor: _statusColor,
                                      onTap: () async {
                                        await Navigator.of(context)
                                            .push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                ReceiptScreen(
                                              contributionId:
                                                  groupe.value[i].id,
                                            ),
                                          ),
                                        );
                                        if (mounted) _refresh();
                                      },
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                ],
                              if (filtrees.isNotEmpty) ...[
                                const Divider(),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    // `Expanded` : sous la police de
                                    // test (glyphes très larges), le
                                    // libellé seul dépasserait avec le
                                    // bouton ; il se replie alors sur
                                    // deux lignes au lieu de déborder.
                                    Expanded(
                                      child: Text(
                                        'Affichage ${visibles.length} sur ${filtrees.length}',
                                        style: const TextStyle(
                                            fontSize: 11.5),
                                      ),
                                    ),
                                    if (visibles.length <
                                        filtrees.length)
                                      TextButton(
                                        onPressed: () => setState(
                                          () => _limiteVisible += 5,
                                        ),
                                        child: const Text(
                                          'Afficher 5 de plus',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _sousOnglet == 0 && state.canManageFinances
          ? FloatingActionButton.extended(
              onPressed: _openAjoutModal,
              icon: const Icon(Icons.add),
              label: const Text('Ajouter', style: TextStyle(fontSize: 13.5)),
            )
          : null,
    );
  }
}

/// Étiquette de groupe d'historique : « Aujourd’hui », « Hier »,
/// sinon « Dimanche 22 nov. 2026 » (sans dépendance `intl`).
String _etiquetteGroupe(DateTime? date) {
  if (date == null) return 'Sans date';
  final d = date.toLocal();
  final maintenant = DateTime.now();
  final aujourdHui =
      DateTime(maintenant.year, maintenant.month, maintenant.day);
  final jour = DateTime(d.year, d.month, d.day);
  if (jour == aujourdHui) return 'Aujourd’hui';
  if (jour == aujourdHui.subtract(const Duration(days: 1))) {
    return 'Hier';
  }
  const jours = [
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
    'Dimanche',
  ];
  const mois = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  return '${jours[d.weekday - 1]} ${d.day} ${mois[d.month - 1]} ${d.year}';
}

/// Une ligne d'historique : membre, type · vrai reçu · méthode,
/// montant et statut. Le numéro affiché est le vrai `REC-AAAA-NNNN`
/// émis par le serveur à la confirmation — jamais renuméroté ;
/// sans reçu (en attente), seule la méthode s'affiche.
class _LigneContribution extends StatelessWidget {
  final Contribution contribution;
  final Color Function(String status) statusColor;
  final VoidCallback onTap;

  const _LigneContribution({
    required this.contribution,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = contribution;
    final details = <String>[c.typeLabel];
    if (c.recuNumero != null) details.add(c.recuNumero!);
    details.add(c.paymentLabel);
    // Ligne construite à la main (pas de ListTile) : le `trailing`
    // d'un ListTile est trop étroit pour empiler montant + pastille
    // (débordement de 8 px).
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    c.membreNom ?? 'Contribution sans membre',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details.join(' · '),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatFcfa(c.amountFcfa),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                StatusChip(
                    label: c.statusLabel, color: statusColor(c.status)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Sous-onglets Contributions / Comptabilité & clôture (maquette) :
/// segment actif en carte blanche sur fond gris.
class _SousOnglets extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChange;

  const _SousOnglets({required this.index, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bordure.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (var i = 0; i < 2; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChange(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: index == i ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: index == i
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    i == 0 ? 'Contributions' : 'Comptabilité & clôture',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight:
                          index == i ? FontWeight.bold : FontWeight.normal,
                      color: index == i
                          ? AppTheme.violetProfond
                          : AppTheme.violetProfond.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rangée de pastilles en défilement horizontal (maquette de refonte) :
/// fini l'empilement de boutons, les pastilles défilent.
class _FiltresDefilants extends StatelessWidget {
  final List<Widget> enfants;

  const _FiltresDefilants({required this.enfants});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < enfants.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            enfants[i],
          ],
          // Marge de fin : sans elle la dernière pastille est
          // tronquée en plein mot au bord droit de l'écran.
          const SizedBox(width: 16),
        ],
      ),
    );
  }
}

/// Les 4 chiffres de la maquette, calculés par l'écran à partir des
/// contributions et des dépenses chargées (voir le commentaire en tête
/// de fichier pour les formules exactes).
class _GrilleChiffresMaquette extends StatelessWidget {
  final int cotisationsMois;
  final int caisse;
  final int entrees;
  final int sorties;
  final String devise;

  const _GrilleChiffresMaquette({
    required this.cotisationsMois,
    required this.caisse,
    required this.entrees,
    required this.sorties,
    required this.devise,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 600 ? 4 : 2;
        return GridView.count(
          crossAxisCount: crossAxisCount,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.9,
          children: [
            StatCard(
              label: 'Cotisations du mois',
              value: formatMontant(cotisationsMois, devise),
              icon: Icons.payments_outlined,
              color: AppTheme.violetProfond,
            ),
            StatCard(
              label: 'Caisse',
              value: formatMontant(caisse, devise),
              icon: Icons.account_balance_wallet_outlined,
              color: AppTheme.violetProfond,
            ),
            StatCard(
              label: 'Entrées',
              value: formatMontant(entrees, devise),
              icon: Icons.trending_up,
              color: AppTheme.violetProfond,
            ),
            StatCard(
              label: 'Sorties',
              value: formatMontant(sorties, devise),
              icon: Icons.trending_down,
              color: AppTheme.violetProfond,
            ),
          ],
        );
      },
    );
  }
}

/// Modale « Nouvelle contribution » de la maquette : EXACTEMENT
/// 4 champs visibles — Membre (sélecteur avec recherche, ou création
/// sur place), Type (Dîme / Offrande / Don — PAS de Cotisation :
/// la cotisation se crée depuis les écrans Cotisations), Statut
/// (Confirmée / En attente / Annulée), Montant (FCFA, au moins 100).
///
/// Deux adaptations imposées par le serveur, affichées dans la
/// modale : (1) le serveur EXIGE `payment_method` à la création
/// (`createSchema`, `server/src/routes/contributions.ts`) — la
/// modale envoie `payment_method = "wave"`, la valeur que le JS de
/// la maquette fige pour les nouvelles contributions ; (2) le statut
/// n'est pas accepté à la création (toujours `en_attente`) — il est
/// appliqué ensuite par `PATCH /contributions/:id/statut` : « Confirmée »
/// confirme aussitôt (seul le pasteur peut confirmer — un trésorier
/// qui choisit « Confirmée » voit sa contribution rester en
/// attente, avec un message qui l'explique), « Annulée » annule
/// aussitôt. La date est celle du jour (défaut du serveur).
/// Le reçu affiché après confirmation est le vrai `REC-AAAA-NNNN`
/// renvoyé par le serveur.
class _ModaleAjoutContribution extends StatefulWidget {
  const _ModaleAjoutContribution();

  @override
  State<_ModaleAjoutContribution> createState() =>
      _ModaleAjoutContributionState();
}

class _ModaleAjoutContributionState
    extends State<_ModaleAjoutContribution> {
  final _montantController = TextEditingController();
  String _type = 'dime';
  String _statut = 'confirme';
  String? _memberId;
  List<Member> _members = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final page = await context.read<AppState>().api.getMembers();
      if (mounted) setState(() => _members = page.membres);
    } catch (_) {
      // La liste des membres est optionnelle pour la modale :
      // la création sur place reste possible.
    }
  }

  @override
  void dispose() {
    _montantController.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    if (_memberId == null) {
      setState(() => _error = 'Choisissez le membre qui donne.');
      return;
    }
    final amount = int.tryParse(_montantController.text.trim());
    if (amount == null || amount < 100) {
      setState(
        () => _error = 'Le montant doit être d’au moins 100 FCFA.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<AppState>().api;
    try {
      var contribution = await api.createContribution(
        type: _type,
        amountFcfa: amount,
        // Moyen de paiement figé à « wave » : le serveur l'exige à
        // la création, la maquette ne le demande pas, et son JS fige
        // « Wave » pour les nouvelles contributions.
        paymentMethod: 'wave',
        memberId: _memberId,
      );
      final typeLabel = Contribution.labelForType(_type);
      String message;
      if (_statut == 'confirme') {
        try {
          contribution =
              await api.setContributionStatus(contribution.id, 'confirme');
          final recu = contribution.recuNumero;
          message = recu == null
              ? '$typeLabel enregistrée et confirmée.'
              : '$typeLabel enregistrée — reçu $recu.';
        } on ApiException {
          // Seul le pasteur confirme (403 pour un trésorier) : la
          // contribution reste en attente.
          message =
              '$typeLabel enregistrée en attente : seul le pasteur peut la confirmer.';
        }
      } else if (_statut == 'annule') {
        await api.setContributionStatus(contribution.id, 'annule');
        message = '$typeLabel enregistrée puis annulée.';
      } else {
        message = '$typeLabel enregistrée (en attente).';
      }
      if (mounted) Navigator.of(context).pop(message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return AlertDialog(
      title: const Text('Nouvelle contribution'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ChampMembreChoisirCreer(
                membres: _members,
                valeur: _memberId,
                onChanged: (v) => setState(() => _memberId = v),
                onCreerMembre: ({
                  required String fullName,
                  String? phone,
                  String? email,
                }) =>
                    context.read<AppState>().api.createMember(
                          fullName: fullName,
                          phone: phone,
                          email: email,
                        ),
                onMembreCree: (m) => setState(() => _members.add(m)),
                label: 'Membre',
                obligatoire: true,
                aide: 'Qui donne ? Choisissez un membre de la base, '
                    'ou créez-le sur place s’il n’y est pas encore.',
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _type,
                      decoration: const InputDecoration(
                        labelText: 'Type *',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'dime', child: Text('Dîme')),
                        DropdownMenuItem(
                            value: 'offrande', child: Text('Offrande')),
                        DropdownMenuItem(
                            value: 'don', child: Text('Don')),
                      ],
                      onChanged: (v) =>
                          setState(() => _type = v ?? 'dime'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _statut,
                      decoration: const InputDecoration(
                        labelText: 'Statut *',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'confirme',
                            child: Text('Confirmée')),
                        DropdownMenuItem(
                            value: 'en_attente',
                            child: Text('En attente')),
                        DropdownMenuItem(
                            value: 'annule', child: Text('Annulée')),
                      ],
                      onChanged: (v) =>
                          setState(() => _statut = v ?? 'confirme'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _montantController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Montant (FCFA) *',
                  helperText: 'Montant en FCFA, au moins 100.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Moyen de paiement : Wave — fixé par la maquette (le serveur exige un moyen de paiement) ; la date est celle du jour (défaut du serveur).',
                style: TextStyle(fontSize: 11.5),
              ),
              if (_statut == 'confirme' && !state.isAdmin) ...[
                const SizedBox(height: 8),
                const Text(
                  'Seul le pasteur peut confirmer : la contribution restera en attente.',
                  style: TextStyle(fontSize: 11.5),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed:
              _loading ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _enregistrer,
          child: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Enregistrer', style: TextStyle(fontSize: 13.5)),
        ),
      ],
    );
  }
}
