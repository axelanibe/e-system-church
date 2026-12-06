import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import 'package:provider/provider.dart';

import '../models/contribution.dart';
import '../models/finances.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import 'campagnes_screen.dart';
import 'contribution_form_screen.dart';
import 'attestations_annuelles_screen.dart';
import 'dons_nature_screen.dart';
import 'finances_completes_screen.dart';
import 'finances_mere_screen.dart';
import 'nouvelle_depense_screen.dart';
import 'promesses_screen.dart';
import 'receipt_screen.dart';
import 'transparence_screen.dart';

/// Finances de mon église : totaux par type, liste avec filtres, ajout
/// d'une contribution, reçu avec confirmation / annulation.
/// Le rôle « membre » simple n'a pas accès à cet écran.
class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  String? _typeFilter;
  String? _statusFilter;

  /// Historique : recherche locale et pagination côté client
  /// (l'API ne pagine pas les contributions), 20 lignes affichées.
  static const int _limiteHistorique = 20;
  final _rechercheHistoriqueController = TextEditingController();
  String _rechercheHistorique = '';
  int _historiqueAffiche = _limiteHistorique;
  /// Sous-onglet (maquette Charismatic, mise en service) :
  /// 0 Contributions, 1 Comptabilité et clôture (Mobile Money,
  /// SYCEBNL et clôture vivent en sections dans ce 2e onglet).
  int _sousOnglet = 0;
  late Future<ContributionPage> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _rechercheHistoriqueController.dispose();
    super.dispose();
  }

  Future<ContributionPage> _load() {
    return context.read<AppState>().api.getContributions(
          type: _typeFilter,
          status: _statusFilter,
        );
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  Future<void> _openForm() async {
    final created = await Navigator.of(context).push<String>(
      MaterialPageRoute(
          builder: (_) =>
              const ContributionFormScreen(initialType: 'cotisation')),
    );
    if (created != null && mounted) {
      showSuccess(
        context,
        created == 'depense'
            ? 'Dépense enregistrée (en attente).'
            : 'Contribution enregistrée (en attente).',
      );
      _refresh();
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'confirme':
        return PaletteAdmin.violet;
      case 'en_attente':
        return Colors.orange;
      case 'annule':
        return PaletteAdmin.rouge;
      default:
        return Colors.grey;
    }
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
          // Titre dans le contenu (maquette, point 1) : l'en-tête
          // ne montre plus de titre, le sous-titre est ici en
          // 12 px, pleine largeur, jamais coupé.
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    'Finances',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: PaletteAdmin.violet,
                    ),
                  ),
                ),
                SizedBox(height: 2),
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    'Contributions, caisse et clôtures de l’église.',
                    style: TextStyle(
                      fontSize: 12,
                      color: PaletteAdmin.texteAttenue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _SousOnglets(
              index: _sousOnglet,
              onChange: (i) => setState(() {
                _sousOnglet = i;
                if (i == 0) _future = _load();
              }),
            ),
          ),
          // Retour vers Contributions (maquette, 6 déc. 2026) :
          // visible dès qu'on quitte l'onglet Contributions.
          if (_sousOnglet != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: LigneRetour(
                onPressed: () => setState(() {
                  _sousOnglet = 0;
                  _future = _load();
                }),
              ),
            ),
          Expanded(
            child: _sousOnglet == 1
                ? const ContenuFinancesCompletes()
                : FutureBuilder<ContributionPage>(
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
                final page = snapshot.data!;
                // Historique filtré par la recherche locale (libellé,
                // membre, moyen de paiement), puis paginé côté client.
                final requete = _rechercheHistorique.toLowerCase();
                final historique =
                    page.contributions.where((c) {
                      if (requete.isEmpty) return true;
                      return c.typeLabel.toLowerCase().contains(requete) ||
                          (c.membreNom ?? '')
                              .toLowerCase()
                              .contains(requete) ||
                          c.paymentLabel.toLowerCase().contains(requete);
                    }).toList();
                final historiqueAffiche =
                    historique.take(_historiqueAffiche).toList();
                return RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView(
                    // Marge basse pour le bouton flottant « Ajouter »,
                    // qui recouvrait sinon le contenu en bas d'écran.
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                    children: [
                      // Les 4 chiffres de la projection (Cotisations du
                      // mois, Caisse, Entrées et Sorties du jour) en
                      // tête du premier sous-onglet ; Finances complètes
                      // garde le détail. E-F0.
                      const _GrilleChiffres(),
                      const SizedBox(height: 16),
                      // Filtres en tête de liste : sous les cartes, ils
                      // défilaient dans la bande du bouton flottant, qui
                      // recouvrait une pastille à chaque arrêt. En tête,
                      // ils ne descendent jamais dans cette bande.
                      _FiltresDefilants(
                        enfants: [
                          for (final entry in <String, String?>{
                            'Tous types': null,
                            'Dîmes': 'dime',
                            'Offrandes': 'offrande',
                            'Dons': 'don',
                            'Dépenses': 'depense',
                            'Cotisations': 'cotisation',
                          }.entries)
                            ChoiceChip(
                              label: Text(entry.key, style: const TextStyle(fontSize: 12.5)),
                              selected: _typeFilter == entry.value,
                              onSelected: (_) {
                                setState(() {
                                  _typeFilter = entry.value;
                                  _historiqueAffiche = _limiteHistorique;
                                  _future = _load();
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
                              label: Text(entry.key, style: const TextStyle(fontSize: 12.5)),
                              selected: _statusFilter == entry.value,
                              onSelected: (_) {
                                setState(() {
                                  _statusFilter = entry.value;
                                  _historiqueAffiche = _limiteHistorique;
                                  _future = _load();
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Une seule grille de chiffres : celle du haut
                      // (_GrilleChiffres, maquette écrans 2–3). La
                      // seconde grille (totaux par type : dîmes,
                      // offrandes, dons, dépenses), absente de la
                      // maquette, est supprimée. E8.
                      const SectionTitle(title: 'Historique'),
                      TextField(
                        controller: _rechercheHistoriqueController,
                        onChanged: (v) => setState(() {
                          _rechercheHistorique = v.trim();
                          _historiqueAffiche = _limiteHistorique;
                        }),
                        decoration: const InputDecoration(
                          labelText: 'Rechercher dans l’historique…',
                          // Conteneur fixe 48 px (correction web27) :
                          // le préfixe impose 48 px minimum à son
                          // enfant, ce qui gonflait la loupe à 48 px.
                          prefixIcon: SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: IconeLucide(
                                  nom: 'search', taille: 16),
                            ),
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (historique.isEmpty)
                        EmptyState(
                          icone: const IconeLucide(nom: 'wallet', taille: 22),
                          message:
                              _rechercheHistorique.isNotEmpty
                                  ? 'Aucune contribution ne correspond à « $_rechercheHistorique ».'
                                  : switch (_typeFilter) {
                                    'depense' => 'Aucune dépense trouvée.',
                                    'dime' => 'Aucune dîme trouvée.',
                                    'offrande' => 'Aucune offrande trouvée.',
                                    'don' => 'Aucun don trouvé.',
                                    _ => 'Aucune contribution pour l’instant.',
                                  },
                        )
                      else ...[
                        ...historiqueAffiche.map(
                          (c) => Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Icon(
                                  c.type == 'depense'
                                      ? Icons.remove
                                      : Icons.add,
                                ),
                              ),
                              title: Text(
                                  '${c.typeLabel} — ${formatFcfa(c.amountFcfa)}',
                                  style: const TextStyle(fontSize: 13.5)),
                              subtitle: Text(
                                  '${c.paymentLabel}${c.membreNom != null ? ' · ${c.membreNom}' : ''} · ${formatDate(c.createdAt)}',
                                  style: const TextStyle(fontSize: 11.5)),
                              trailing: StatusChip(
                                label: c.statusLabel,
                                color: _statusColor(c.status),
                              ),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ReceiptScreen(contributionId: c.id),
                                  ),
                                );
                                _refresh();
                              },
                            ),
                          ),
                        ),
                        if (historiqueAffiche.length < historique.length)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              children: [
                                Text(
                                  'Affichage ${historiqueAffiche.length} sur ${historique.length}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PaletteAdmin.texteAttenue,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    onPressed: () => setState(
                                      () => _historiqueAffiche +=
                                          _limiteHistorique,
                                    ),
                                    child: const Text(
                                      'Afficher plus',
                                      style: TextStyle(fontSize: 13.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 16),
                      // Outils & suivis annexes (maquette, vue 3) :
                      // accordéon sous l'historique (correction
                      // web27, point 4) : il coupait le flux entre
                      // les filtres et l'historique. Les 8 lignes
                      // ouvrent leurs écrans existants, rien
                      // de nouveau à créer. « Finances des annexes »
                      // ne s'affiche que pour une église mère : une
                      // annexe voit donc 7 lignes. « État des comptes
                      // marchands » est supprimé (mise en service,
                      // 6 déc. 2026) : il double Réglages, onglet
                      // Clés API.
                      ExpansionTile(
                        title: Text(
                          'Outils & suivis annexes (${(state.church?.isMere ?? false) ? 8 : 7})',
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'Campagnes, promesses, dons en nature, budgets, dépenses…',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        children: [
                      Card(
                        child: ListTile(
                          leading: const IconeLucide(nom: 'megaphone'),
                          title: const Text('Campagnes de collecte', style: TextStyle(fontSize: 13.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const CampagnesScreen(
                                    initialTab: 0),
                              ),
                            );
                            _refresh();
                          },
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading: const IconeLucide(nom: 'heart-handshake'),
                          title: const Text('Promesses de don', style: TextStyle(fontSize: 13.5)),
                          subtitle:
                              const Text('Suivi des promesses',
                                  style: TextStyle(fontSize: 11.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const PromessesScreen(),
                              ),
                            );
                            _refresh();
                          },
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading:
                              const IconeLucide(nom: 'heart'),
                          title: const Text('Dons en nature', style: TextStyle(fontSize: 13.5)),
                          subtitle:
                              const Text('Enregistrement et suivi',
                                  style: TextStyle(fontSize: 11.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const DonsNatureScreen(),
                              ),
                            );
                            _refresh();
                          },
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading: const IconeLucide(nom: 'info'),
                          title: const Text('Transparence financière', style: TextStyle(fontSize: 13.5)),
                          subtitle:
                              const Text('Ce que les membres voient',
                                  style: TextStyle(fontSize: 11.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const TransparenceScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading:
                              const IconeLucide(nom: 'wallet'),
                          title: const Text('Budget & caisse', style: TextStyle(fontSize: 13.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const CampagnesScreen(
                                    initialTab: 1),
                              ),
                            );
                          },
                        ),
                      ),
                      Card(
                        child: ListTile(
                          leading:
                              const IconeLucide(nom: 'file-text'),
                          title: const Text('Dépenses', style: TextStyle(fontSize: 13.5)),
                          subtitle:
                              const Text('Saisie d’une dépense',
                                  style: TextStyle(fontSize: 11.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    const NouvelleDepenseScreen(),
                              ),
                            );
                            _refresh();
                          },
                        ),
                      ),
                      if (state.church?.isMere ?? false)
                        Card(
                          child: ListTile(
                            leading:
                                const IconeLucide(nom: 'network'),
                            title:
                                const Text('Finances des annexes',
                                    style: TextStyle(fontSize: 13.5)),
                            subtitle: const Text(
                                'Totaux par annexe, lecture seule · Gestion des annexes : Mes annexes',
                                style: TextStyle(fontSize: 11.5)),
                            trailing: const IconeLucide(nom: 'chevron-right'),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const FinancesMereScreen(),
                                ),
                              );
                            },
                          ),
                        ),
                      // Maquette, écrans 2–3 : « Attestations annuelles »
                      // est une carte de la liste, comme les autres
                      // fonctions, avec son sous-titre, pas un bouton
                      // à part. E8.
                      Card(
                        child: ListTile(
                          leading:
                              const IconeLucide(nom: 'award'),
                          title: const Text('Attestations annuelles',
                              style: TextStyle(fontSize: 13.5)),
                          subtitle: const Text(
                              'Total des cotisations de l’année',
                              style: TextStyle(fontSize: 11.5)),
                          trailing: const IconeLucide(nom: 'chevron-right'),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    const AttestationsAnnuellesScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                        ],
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
              onPressed: _openForm,
              // Maquette Charismatic : bouton principal violet
              // fond, texte blanc (et non or du thème).
              backgroundColor: PaletteAdmin.violet,
              foregroundColor: Colors.white,
              // Maquette ESC (T2 icônes) : SVG plus pour « Ajouter ».
              icon: const IconeLucide(nom: 'plus'),
              label: const Text('Ajouter', style: TextStyle(fontSize: 13.5)),
            )
          : null,
    );
  }
}

/// Sous-onglets Contributions / Comptabilité et clôture
/// (maquette Charismatic) : segment actif en carte blanche sur
/// fond #F3EEFA.
class _SousOnglets extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChange;

  const _SousOnglets({required this.index, required this.onChange});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PaletteAdmin.surfaceDouce,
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
                    i == 0 ? 'Contributions' : 'Comptabilité et clôture',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight:
                          index == i ? FontWeight.bold : FontWeight.normal,
                      color: index == i
                          ? PaletteAdmin.violet
                          : PaletteAdmin.texteAttenue,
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

/// Rose-600 de la maquette (carte Sorties) : PaletteAdmin n'a pas
/// de rose, son rouge est un rouge d'erreur, pas le rose maquette.

/// Carte Caisse en fond violet, valeur or (maquette, point 15) :
/// StatCard n'a pas de variante sombre, la carte est locale à cet
/// écran, même structure que StatCard (libellé en haut, valeur
/// 18 px en dessous, pastille d'icône 24 px à droite).
class _CarteCaisseSombre extends StatelessWidget {
  final String label;
  final String value;

  const _CarteCaisseSombre({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: PaletteAdmin.violet,
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      label.toUpperCase(),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: AppFontSizes.s10,
                        color: Colors.white.withValues(alpha: 0.75),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const IconeLucide(
                    nom: 'wallet',
                    taille: 15,
                    couleur: PaletteAdmin.or,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: PaletteAdmin.or,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Les 4 chiffres de la projection en tête des Contributions (E-F0) :
/// mêmes appels et mêmes cartes que Finances complètes, sans les
/// sections détaillées. La grille apparaît une fois les chiffres
/// reçus ; en cas d'erreur, un message avec réessai, sans bloquer
/// la liste des contributions.
class _GrilleChiffres extends StatefulWidget {
  const _GrilleChiffres();

  @override
  State<_GrilleChiffres> createState() => _GrilleChiffresState();
}

class _Chiffres {
  final SuiviCotisations suivi;
  final CaisseSolde solde;
  final int entreesJour;
  final int sortiesJour;

  const _Chiffres({
    required this.suivi,
    required this.solde,
    required this.entreesJour,
    required this.sortiesJour,
  });
}

class _GrilleChiffresState extends State<_GrilleChiffres> {
  late Future<_Chiffres> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<_Chiffres> _charger() async {
    final api = context.read<AppState>().api;
    final maintenant = DateTime.now();
    final results = await Future.wait([
      api.getCotisationsSuivi(),
      api.getCaisseSolde(),
      api.getCaisseMouvements(),
    ]);
    final mouvements = results[2] as List<CaisseMouvement>;
    final aujourdHui =
        DateTime(maintenant.year, maintenant.month, maintenant.day);
    var entreesJour = 0;
    var sortiesJour = 0;
    for (final m in mouvements) {
      final date = m.createdAt?.toLocal();
      if (date == null) continue;
      if (date.year == aujourdHui.year &&
          date.month == aujourdHui.month &&
          date.day == aujourdHui.day) {
        if (m.type == 'entree') {
          entreesJour += m.montantFcfa;
        } else {
          sortiesJour += m.montantFcfa;
        }
      }
    }
    return _Chiffres(
      suivi: results[0] as SuiviCotisations,
      solde: results[1] as CaisseSolde,
      entreesJour: entreesJour,
      sortiesJour: sortiesJour,
    );
  }

  void _refresh() => setState(() => _future = _charger());

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return FutureBuilder<_Chiffres>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        if (snapshot.hasError) {
          return Row(
            children: [
              Expanded(
                child: Text(
                  'Chiffres indisponibles : ${snapshot.error}',
                  style: const TextStyle(color: PaletteAdmin.rouge),
                ),
              ),
              TextButton(
                onPressed: _refresh,
                child: const Text('Réessayer'),
              ),
            ],
          );
        }
        final d = snapshot.data!;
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
                  value: formatMontant(
                      d.suivi.totaux.totalPayeFcfa, state.devise),
                  iconeLucide: 'hand-coins',
                  color: PaletteAdmin.violet,
                ),
                _CarteCaisseSombre(
                  label: 'Caisse',
                  value: formatMontant(d.solde.solde, state.devise),
                ),
                StatCard(
                  label: 'Entrées du jour',
                  value: formatMontant(d.entreesJour, state.devise),
                  iconeLucide: 'trending-up',
                  color: PaletteAdmin.vert,
                  couleurValeur: PaletteAdmin.vert,
                ),
                StatCard(
                  label: 'Sorties du jour',
                  value: formatMontant(d.sortiesJour, state.devise),
                  iconeLucide: 'trending-down',
                  color: PaletteAdmin.rose,
                  couleurValeur: PaletteAdmin.rose,
                ),
              ],
            );
          },
        );
      },
    );
  }
}
