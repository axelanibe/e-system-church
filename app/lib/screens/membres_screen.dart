import 'dart:async';
import '../config/app_theme.dart';
import '../config/icones_lucide.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/anniversaire.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/common_widgets.dart';
import '../widgets/liste_avec_fab.dart';
import '../widgets/dialog_helpers.dart';
import 'cartes_membres_screen.dart';
import 'checkin_enfants_screen.dart';
import 'familles_screen.dart';
import 'member_detail_screen.dart';
import 'member_form_screen.dart';
import 'import_membres_screen.dart';
import 'visiteurs_screen.dart';

/// Demande d’onglet pour MembresScreen : onglet cible et numéro de
/// série, qui change à chaque demande pour que deux demandes du même
/// onglet soient vues toutes les deux. Le tableau de bord l’utilise :
/// Présences → Check-in Enfants (5), Membres et Visiteurs → Liste (0).
typedef DemandeOngletMembres = ({int onglet, int serie});

/// Membres de mon église, en 6 onglets (maquette Charismatic,
/// mise en service, 6 déc. 2026) : Liste, Fiche, Familles,
/// Cellules, Anniversaires, Check-in Enfants. L'onglet Fréquentation a été
/// retiré (décision d'Axel) : les présences restent suivies depuis
/// l'écran Présences (pointage de culte) et la fiche de chaque
/// membre garde sa carte Fréquentation.
/// Le trésorier ne peut pas créer de membre.
class MembresScreen extends StatefulWidget {
  /// Demande d’onglet venue de l’extérieur (tableau de bord) : quand
  /// elle change, l’écran bascule sur l’onglet demandé.
  final ValueNotifier<DemandeOngletMembres?>? demandeOnglet;

  const MembresScreen({super.key, this.demandeOnglet});

  @override
  State<MembresScreen> createState() => _MembresScreenState();
}

class _MembresScreenState extends State<MembresScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _tabIndex = 0;

  final _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';

  /// Recherche tapée, appliquée tout de suite sur la page déjà chargée :
  /// l'API pagine à 50, le filtre local ne remplace donc pas l'appel
  /// serveur, il donne seulement un retour immédiat en attendant.
  String _filtreLocal = '';

  /// Pastille active : 'tous', 'anciens' ou 'nouveaux' (maquette,
  /// écran 1). Seule « Nouveaux » a un filtre serveur
  /// ('nouveau_converti') ; « Anciens » filtre côté client, sur la
  /// page déjà chargée, avec la même réserve de pagination à 50 que
  /// la recherche locale.
  String _pastille = 'tous';

  /// Liste paginée (50 par page, maquette) : membres chargés,
  /// total serveur, chargement de la suite (« Afficher plus »).
  static const int _limitePage = 50;
  List<Member> _membres = [];
  int _total = 0;
  bool _chargementListe = true;
  bool _chargementSuite = false;
  String? _erreurListe;

  /// Membre choisi dans l'onglet Fiche, pour « Voir la carte ».
  Member? _membreFiche;

  late Future<List<Anniversaire>> _anniversairesFuture;
  late Future<MemberPage> _membresFicheFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _tabController.addListener(() {
      final i = _tabController.index;
      if (i != _tabIndex) setState(() => _tabIndex = i);
    });
    // Demande d’onglet (tableau de bord) : appliquée dès la création
    // — la demande part avant la bascule d’onglet — puis à chaque
    // changement tant que l’écran est monté.
    widget.demandeOnglet?.addListener(_appliquerDemandeOnglet);
    _appliquerDemandeOnglet();
    final api = context.read<AppState>().api;
    _chargerListe();
    _anniversairesFuture = api.getAnniversaires(jours: 30);
    _membresFicheFuture = api.getMembers();
  }

  @override
  void dispose() {
    widget.demandeOnglet?.removeListener(_appliquerDemandeOnglet);
    _tabController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  /// Bascule sur l’onglet demandé, s’il diffère de l’onglet courant.
  void _appliquerDemandeOnglet() {
    final demande = widget.demandeOnglet?.value;
    if (demande == null) return;
    final onglet = demande.onglet.clamp(0, 5);
    if (onglet != _tabController.index) _tabController.animateTo(onglet);
  }

  /// Charge la liste paginée (50 par page) : première page ou
  /// suite (« Afficher plus »), avec la recherche et la pastille
  /// courantes.
  Future<void> _chargerListe({bool suite = false}) async {
    if (suite) {
      setState(() => _chargementSuite = true);
    } else {
      setState(() {
        _chargementListe = true;
        _erreurListe = null;
      });
    }
    try {
      final page = await context.read<AppState>().api.getMembers(
        q: _query.isEmpty ? null : _query,
        status: _pastille == 'nouveaux' ? 'nouveau_converti' : null,
        limit: _limitePage,
        offset: suite ? _membres.length : 0,
      );
      if (!mounted) return;
      setState(() {
        _total = page.total;
        _membres =
            suite ? [..._membres, ...page.membres] : page.membres;
        _chargementListe = false;
        _chargementSuite = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreurListe = e.toString();
        _chargementListe = false;
        _chargementSuite = false;
      });
    }
  }

  void _refresh() {
    _chargerListe();
  }

  void _refreshAnniversaires() {
    setState(
      () =>
          _anniversairesFuture = context.read<AppState>().api.getAnniversaires(
            jours: 30,
          ),
    );
  }

  Future<void> _deleteMember(Member member) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement le membre « ${member.fullName} » (${member.matricule}) ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteMember(member.id);
      if (mounted) showSuccess(context, 'Membre supprimé.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _onSearchChanged(String value) {
    // Retour immédiat : on filtre d'abord la page déjà chargée, puis
    // l'appel serveur (temporisé) apporte les résultats complets.
    setState(() => _filtreLocal = value.trim());
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _query = value.trim());
      _chargerListe();
    });
  }

  bool _correspondRecherche(Member m) {
    final q = _filtreLocal.toLowerCase();
    if (q.isEmpty) return true;
    return m.fullName.toLowerCase().contains(q) ||
        m.matricule.toLowerCase().contains(q);
  }

  bool _correspondPastille(Member m) {
    switch (_pastille) {
      case 'anciens':
        // « Anciens » (maquette, écran 1) : membres établis, ni
        // nouveaux convertis ni sympathisants.
        return m.status != 'nouveau_converti' &&
            m.statutRiche != 'sympathisant';
      default:
        return true;
    }
  }

  Future<void> _openForm() async {
    final created = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const MemberFormScreen()));
    if (created == true && mounted) {
      showSuccess(context, 'Membre ajouté.');
      _refresh();
    }
  }

  Future<void> _openImport() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ImportMembresScreen()),
    );
    if (changed == true && mounted) {
      showSuccess(context, 'Import terminé.');
      _refresh();
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'actif':
        return PaletteAdmin.vert;
      case 'nouveau_converti':
        return PaletteAdmin.or;
      case 'inactif':
        return Colors.grey;
      case 'ancien':
        return PaletteAdmin.or;
      default:
        return Colors.grey;
    }
  }

  /// Initiales du membre (2 lettres, maquette) : première lettre du
  /// prénom et du nom, ou 2 premières lettres si un seul mot.
  String _initiales(String nomComplet) {
    final parties =
        nomComplet
            .trim()
            .split(RegExp(r'\s+'))
            .where((e) => e.isNotEmpty)
            .toList();
    if (parties.isEmpty) return '?';
    if (parties.length == 1) {
      final mot = parties.first;
      return mot.length >= 2
          ? mot.substring(0, 2).toUpperCase()
          : mot.toUpperCase();
    }
    return (parties.first[0] + parties.last[0]).toUpperCase();
  }

  /// Fonction à afficher dans la ligne, seulement si le membre en a
  /// une (« Aucun » veut dire sans fonction précise).
  String? _fonctionTexte(Member member) {
    final f = member.fonction?.trim() ?? '';
    if (f.isEmpty || f == 'Aucun') return null;
    return f;
  }

  /// État vide de l'onglet Liste (maquette écran 1) : quand aucun
  /// membre n'est enregistré du tout, titre, sous-texte et bouton
  /// « + Enregistrer un membre » (même formulaire que « + Nouveau »). Avec un
  /// filtre ou une recherche actifs, simple message d'absence de
  /// résultat.
  Widget _etatVideListe({required AppState state, required bool vraimentVide}) {
    if (!vraimentVide) {
      return EmptyState(
        icone: const IconeLucide(nom: 'users'),
        message:
            _filtreLocal.isNotEmpty || _query.isNotEmpty
                ? 'Aucun membre ne correspond à « ${_filtreLocal.isNotEmpty ? _filtreLocal : _query} ».'
                : 'Aucun membre enregistré',
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconeLucide(
                nom: 'users',
                taille: 26,
                couleur: PaletteAdmin.violet,
              ),
              const SizedBox(height: 8),
              const Text(
                'Aucun membre enregistré',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: PaletteAdmin.violet,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'La liste se remplira dès la première inscription.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: PaletteAdmin.violet.withValues(alpha: 0.7),
                ),
              ),
              if (state.canManageMembers) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _openForm,
                    style: FilledButton.styleFrom(
                      backgroundColor: PaletteAdmin.violet,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      '+ Enregistrer un membre',
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Onglet Liste : recherche, boutons, pastilles, compteur,
  /// liste paginée (« Afficher plus »). La carte
  /// anniversaires a déménagé dans l'onglet Anniversaires.
  Widget _listeTab(AppState state) {
    final membres =
        _membres
            .where(_correspondRecherche)
            .where(_correspondPastille)
            .toList();
    // Pastilles et compteur masqués tant que la liste est vide
    // (maquette) : aucun membre enregistré, aucune recherche,
    // aucune pastille active. Dès qu'un filtre ou une recherche
    // est actif, ils restent visibles pour revenir en arrière.
    final montrerPastilles =
        _total > 0 ||
        _query.isNotEmpty ||
        _filtreLocal.isNotEmpty ||
        _pastille != 'tous';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          // Recherche + « + Nouveau » + menu « ⋯ » (maquette) :
          // Importer, Cartes et Visiteurs sont groupés dans le menu,
          // un seul bouton icône à côté du champ. Le bouton ESC est
          // déjà dans l'en-tête clair de la coque.
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: const InputDecoration(
                    labelText: 'Rechercher…',
                    // Conteneur fixe 48 px (correction web27) : le
                    // préfixe impose 48 px minimum à son enfant, ce
                    // qui gonflait la loupe à 48 px. Le conteneur
                    // recentre le SVG à 16 px.
                    prefixIcon: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: IconeLucide(nom: 'search', taille: 16),
                      ),
                    ),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              if (state.canManageMembers) ...[
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _openForm,
                  style: FilledButton.styleFrom(
                    backgroundColor: PaletteAdmin.violet,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    '+ Nouveau',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
              if (state.isAdmin || state.canManageMembers) ...[
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Plus',
                  onSelected: (choix) {
                    if (choix == 'importer') {
                      _openImport();
                    } else if (choix == 'cartes') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const CartesMembresScreen(),
                        ),
                      );
                    } else if (choix == 'visiteurs') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const VisiteursScreen(),
                        ),
                      );
                    }
                  },
                  itemBuilder:
                      (context) => [
                        if (state.isAdmin) ...[
                          const PopupMenuItem(
                            value: 'importer',
                            child: Text('Importer'),
                          ),
                          const PopupMenuItem(
                            value: 'cartes',
                            child: Text('Cartes'),
                          ),
                        ],
                        if (state.canManageMembers)
                          const PopupMenuItem(
                            value: 'visiteurs',
                            child: Text('Visiteurs'),
                          ),
                      ],
                ),
              ],
            ],
          ),
        ),
        if (_chargementListe)
          const Expanded(child: AppLoading())
        else if (_erreurListe != null)
          Expanded(
            child: AppError(message: _erreurListe!, onRetry: _refresh),
          )
        else
          Expanded(
            child: Column(
              children: [
                if (montrerPastilles)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pluriel(_total, 'membre'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: PaletteAdmin.violet,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Pastilles en défilement horizontal (maquette
                        // de refonte) : fini l'empilement de boutons,
                        // les pastilles défilent.
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final entry
                                  in <String, String>{
                                    'Tous': 'tous',
                                    'Anciens': 'anciens',
                                    'Récents': 'nouveaux',
                                  }.entries) ...[
                                ChoiceChip(
                                  label: Text(
                                    entry.key,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  selected: _pastille == entry.value,
                                  onSelected: (_) {
                                    setState(
                                      () => _pastille = entry.value,
                                    );
                                    _chargerListe();
                                  },
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child:
                      membres.isEmpty
                          ? _etatVideListe(
                            state: state,
                            vraimentVide:
                                _total == 0 &&
                                _query.isEmpty &&
                                _filtreLocal.isEmpty &&
                                _pastille == 'tous',
                          )
                          : ListeAvecFab(
                            child: RefreshIndicator(
                              onRefresh: () async => _refresh(),
                              child: ListView.builder(
                                itemCount: membres.length,
                                itemBuilder: (context, index) {
                                  final member = membres[index];
                                  final fonction = _fonctionTexte(member);
                                  return ListTile(
                                    leading: CircleAvatar(
                                      child: Text(
                                        _initiales(member.fullName),
                                      ),
                                    ),
                                    title: Text(member.fullName),
                                    subtitle: Text(
                                      '${member.matricule}'
                                      '${fonction != null ? ' · $fonction' : ''}'
                                      ' · ${member.department ?? '—'}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        StatusChip(
                                          label: member.statutAffiche,
                                          color: _statusColor(
                                            member.estAncien
                                                ? 'ancien'
                                                : member.status,
                                          ),
                                        ),
                                        if (state.canManageMembers)
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                            tooltip: 'Supprimer',
                                            onPressed:
                                                () => _deleteMember(member),
                                          ),
                                      ],
                                    ),
                                    onTap: () async {
                                      final changed = await Navigator.of(
                                        context,
                                      ).push<bool>(
                                        MaterialPageRoute(
                                          builder:
                                              (_) => MemberDetailScreen(
                                                member: member,
                                              ),
                                        ),
                                      );
                                      if (changed == true && mounted) {
                                        _refresh();
                                      }
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                ),
                // Pagination (maquette) : « Affichage N sur N » et
                // « Afficher plus », tant que tout n'est pas chargé.
                if (_membres.length < _total)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      children: [
                        Text(
                          'Affichage ${_membres.length} sur $_total',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PaletteAdmin.texteAttenue,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed:
                                _chargementSuite
                                    ? null
                                    : () => _chargerListe(suite: true),
                            child:
                                _chargementSuite
                                    ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                    : const Text(
                                      'Afficher plus',
                                      style: TextStyle(fontSize: 13.5),
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Onglet Fiche : choisir un membre, puis « Voir la carte »
  /// ouvre sa carte seule (MemberDetailScreen, carteSeule).
  Widget _ficheTab() {
    return FutureBuilder<MemberPage>(
      future: _membresFicheFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry:
                () => setState(
                  () =>
                      _membresFicheFuture =
                          context.read<AppState>().api.getMembers(),
                ),
          );
        }
        final membres = snapshot.data!.membres;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(title: 'Fiche d’un membre'),
              DropdownButtonFormField<Member>(
                isExpanded: true,
                initialValue: _membreFiche,
                decoration: const InputDecoration(
                  labelText: 'Choisir un membre',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items:
                    membres
                        .map(
                          (m) => DropdownMenuItem<Member>(
                            value: m,
                            child: Text(
                              '${m.fullName} (${m.matricule})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (m) => setState(() => _membreFiche = m),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed:
                      _membreFiche == null
                          ? null
                          : () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder:
                                    (_) => MemberDetailScreen(
                                      member: _membreFiche!,
                                      carteSeule: true,
                                    ),
                              ),
                            );
                          },
                  child: const Text(
                    'Voir la carte',
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Onglet Cellules (maquette, écran 1) : il n’existe aucune
  /// notion de cellule dans le code — ni table, ni route, ni modèle.
  /// La seule occurrence du mot est l’étape pastorale
  /// « intégration en cellule » (parcours pastoral), qui n’est pas
  /// une cellule listable. Les départements existent, mais ce sont
  /// des ministères, pas des cellules de maison : on ne les liste
  /// pas ici sous un faux nom. État vide honnête de la maquette.
  Widget _cellulesTab() {
    return const SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Maquette ESC (T2 icônes) : SVG accueil pour l'état
            // vide « Aucune cellule. ».
            IconeLucide(
              nom: 'home',
              taille: 26,
              couleur: PaletteAdmin.violet,
            ),
            SizedBox(height: 8),
            Text(
              'Aucune cellule.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: PaletteAdmin.violet,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Les cellules de maison et groupes de proximité apparaîtront ici.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: PaletteAdmin.violet),
            ),
          ],
        ),
      ),
    );
  }

  /// Onglet Anniversaires : la liste des anniversaires 30 jours
  /// (même Future, mêmes items que l'ancienne carte au-dessus de la
  /// liste), en plein onglet.
  Widget _anniversairesTab() {
    return FutureBuilder<List<Anniversaire>>(
      future: _anniversairesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoading();
        }
        if (snapshot.hasError) {
          return AppError(
            message: snapshot.error.toString(),
            onRetry: _refreshAnniversaires,
          );
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          // Maquette ESC (T2 icônes) : icône Lucide « cake » pour
          // l'état vide « Aucun anniversaire proche ».
          return const EmptyState(
            icone: IconeLucide(nom: 'cake', taille: 26),
            message: 'Aucun anniversaire proche',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  const IconeLucide(nom: 'cake'),
                  const SizedBox(width: 8),
                  Text(
                    'Anniversaires proches (30 jours)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => _refreshAnniversaires(),
                child: ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final a = items[index];
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          a.fullName.isNotEmpty
                              ? a.fullName[0].toUpperCase()
                              : '?',
                        ),
                      ),
                      title: Text(a.fullName),
                      subtitle: Text('${a.matricule} · ${a.ageAtteint} ans'),
                      trailing: Text(
                        a.joursRestants == 0
                            ? "Aujourd'hui"
                            : 'dans ${a.joursRestants} j',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: () async {
                        try {
                          final membre = await context
                              .read<AppState>()
                              .api
                              .getMember(a.id);
                          if (!context.mounted) return;
                          final changed = await Navigator.of(
                            context,
                          ).push<bool>(
                            MaterialPageRoute(
                              builder:
                                  (_) => MemberDetailScreen(member: membre),
                            ),
                          );
                          if (changed == true && mounted) _refresh();
                        } catch (e) {
                          if (context.mounted) showApiError(context, e);
                        }
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      body: Column(
        children: [
          // Titre dans le contenu (point 1) : l'en-tête clair ne
          // montre plus de titre. Sous-titre pleine largeur, jamais
          // coupé (ni maxLines ni points de suspension).
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Membres et familles',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: PaletteAdmin.violet,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Registre des membres et des familles.',
                  style: TextStyle(
                    fontSize: 12,
                    color: PaletteAdmin.texteAttenue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Onglets style maquette : fond #F3EEFA, onglet
          // sélectionné fond blanc avec texte violet et ombre,
          // défilant sur téléphone étroit. Alignement à gauche
          // explicite (correction web27) : l'alignement par défaut
          // (startOffset) décalait la rangée à droite. Le premier
          // onglet s'aligne sur le bord du contenu (16 px).
          Container(
            color: PaletteAdmin.surfaceDouce,
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorSize: TabBarIndicatorSize.tab,
              indicator: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              dividerColor: Colors.transparent,
              labelColor: PaletteAdmin.violet,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              unselectedLabelColor: PaletteAdmin.violet.withValues(
                alpha: 0.6,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 12.5,
              ),
              tabs: const [
                Tab(text: 'Liste'),
                Tab(text: 'Fiche'),
                Tab(text: 'Familles'),
                Tab(text: 'Cellules'),
                Tab(text: 'Anniversaires'),
                Tab(text: 'Check-in Enfants'),
              ],
            ),
          ),
          // Retour vers Liste (maquette, 6 déc. 2026) : visible dès
          // qu'on quitte l'onglet Liste, il y revient.
          if (_tabIndex != 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: LigneRetour(
                onPressed: () => _tabController.animateTo(0),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _listeTab(state),
                _ficheTab(),
                // Familles sans boutons de création (maquette écran
                // 1) : la création se fait dans l'écran Départements.
                const FamillesScreen(masquerCreation: true),
                _cellulesTab(),
                _anniversairesTab(),
                const CheckinEnfantsScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
