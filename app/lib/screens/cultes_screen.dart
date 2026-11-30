import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cultes.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/common_widgets.dart';
import '../widgets/liste_avec_fab.dart';
import '../widgets/dialog_helpers.dart';
import 'medias_screen.dart';
import 'rapports_culte_activite_screen.dart';

/// Module 2 — Cultes et programmes : types de culte, cultes (avec ordre
/// du culte en détail) et événements spéciaux.
/// Nom du jour de la semaine (0 = dimanche … 6 = samedi).
String _nomJour(int jour) {
  const noms = [
    'Dimanche',
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
  ];
  return (jour >= 0 && jour < noms.length) ? noms[jour] : 'Jour $jour';
}

class CultesScreen extends StatefulWidget {
  const CultesScreen({super.key});

  @override
  State<CultesScreen> createState() => _CultesScreenState();
}

class _CultesScreenState extends State<CultesScreen> {
  int _tab = 0;
  // Un bool par onglet : le FAB se masque quand l'onglet courant est vide.
  final List<bool> _ongletVide = [false, false, false];
  final _searchController = TextEditingController();
  String _query = '';

  late Future<List<Culte>> _cultesFuture;
  late Future<List<CulteType>> _typesFuture;
  late Future<List<EvenementSpecial>> _evenementsFuture;

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    final api = context.read<AppState>().api;
    setState(() {
      _cultesFuture = api.getCultes();
      _typesFuture = api.getCulteTypes();
      _evenementsFuture = api.getEvenementsSpeciaux();
    });
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      if (_tab == 0) _cultesFuture = api.getCultes();
      if (_tab == 1) _typesFuture = api.getCulteTypes();
      if (_tab == 2) _evenementsFuture = api.getEvenementsSpeciaux();
    });
  }

  Future<void> _deleteCulte(Culte culte) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement le culte « ${culte.titre} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteCulte(culte.id);
      if (mounted) showSuccess(context, 'Culte supprimé.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  bool _matches(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _createType() async {
    final nomController = TextEditingController();
    final jourController = TextEditingController();
    final heureController = TextEditingController();
    final dureeController = TextEditingController();
    final lieuController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Nouveau type de culte',
      saveLabel: 'Créer',
      fields: [
        dialogTextField(controller: nomController, label: 'Nom'),
        dialogTextField(
          controller: jourController,
          label: 'Jour de la semaine',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: heureController, label: 'Heure de début'),
        dialogTextField(
          controller: dureeController,
          label: 'Durée en minutes',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(controller: lieuController, label: 'Lieu'),
      ],
      isValid: () => nomController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createCulteType(
                nom: nomController.text.trim(),
                jourSemaine: int.tryParse(jourController.text.trim()),
                heureDebut: _opt(heureController),
                dureeMinutes: int.tryParse(dureeController.text.trim()),
                lieu: _opt(lieuController),
              );
          if (mounted) showSuccess(context, 'Type de culte créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createCulte() async {
    await ouvrirNouveauCulte(context, onCree: _refresh);
  }
  Future<void> _createEvenement() async {
    final api = context.read<AppState>().api;
    final titreController = TextEditingController();
    final debutController = TextEditingController();
    final finController = TextEditingController();
    final descriptionController = TextEditingController();
    final lieuController = TextEditingController();
    String? responsableNom;
    String type = 'autre';
    // Membres de la base, pour « choisir ou créer » le responsable.
    List<Member> membres = [];
    try {
      membres = (await api.getMembers(limit: 100)).membres;
    } catch (_) {
      // La liste est facultative : le nom libre suffit.
    }
    if (!mounted) return;
    Future<Member> creerMembre({
      required String fullName,
      String? phone,
      String? email,
    }) =>
        api.createMember(fullName: fullName, phone: phone, email: email);
    await showCreateDialog(
      context: context,
      title: 'Nouvel événement spécial',
      saveLabel: 'Créer',
      fields: [
        mentionChampsObligatoires,
        dialogDropdown<String>(
          value: type,
          label: 'Type',
          options: const {
            'mariage': 'Mariage',
            'bapteme_eau': 'Baptême d’eau',
            'dedicace_enfant': 'Dédicace d’enfant',
            'funerailles': 'Funérailles',
            'conference': 'Conférence',
            'campagne': 'Campagne',
            'jeune': 'Jeûne',
            'autre': 'Autre',
          },
          onChanged: (v) => type = v ?? 'autre',
        ),
        dialogTextField(
          controller: titreController,
          label: 'Titre *',
          aide: 'Ex. Mariage de Koné et Yao',
        ),
        dialogDateField(
            context: context, controller: debutController, label: 'Date de début *'),
        dialogDateField(
            context: context, controller: finController, label: 'Date de fin'),
        dialogTextField(
          controller: descriptionController,
          label: 'Description',
          aide: 'Ce que les membres doivent savoir.',
        ),
        dialogTextField(
          controller: lieuController,
          label: 'Lieu',
          aide: 'Ex. Temple principal',
        ),
        ChampResponsableNomLibre(
          membres: membres,
          valeurInitiale: null,
          onChanged: (v) => responsableNom = v,
          onCreerMembre: creerMembre,
          onMembreCree: (m) => membres.add(m),
          label: 'Responsable',
          aide: 'Choisissez un membre de la base, créez-le s’il n’y est '
              'pas, ou tapez un nom.',
        ),
      ],
      isValid: () =>
          titreController.text.trim().length >= 2 &&
          debutController.text.trim().isNotEmpty,
      messageInvalide:
          'Entrez un titre (2 lettres au minimum) et une date de début.',
      onSave: () async {
        try {
          await context.read<AppState>().api.createEvenementSpecial(
                type: type,
                titre: titreController.text.trim(),
                dateDebut: debutController.text.trim(),
                dateFin: finController.text.trim().isEmpty
                    ? null
                    : finController.text.trim(),
                description: _opt(descriptionController),
                lieu: _opt(lieuController),
                responsable: responsableNom,
              );
          if (mounted) showSuccess(context, 'Événement créé.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  /// Export PDF de la liste des cultes avec présences : même mécanisme
  /// de partage que les attestations (SharePlus). Tous les rôles de
  /// l'église peuvent l'utiliser, comme la lecture des cultes.
  Future<void> _exporterCultesPdf() async {
    try {
      final bytes =
          await context.read<AppState>().api.exporterCultesPdf();
      final fileName =
          'cultes-${DateTime.now().toIso8601String().substring(0, 10)}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: fileName, mimeType: 'application/pdf'),
          ],
          subject: 'Cultes et présences',
        ),
      );
      if (mounted) showSuccess(context, 'Export PDF partagé.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _cultesTab() {
    return Column(
      children: [
        searchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          label: 'Rechercher un culte',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _exporterCultesPdf,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exporter en PDF', style: TextStyle(fontSize: 13.5)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.library_books_outlined),
              title: const Text('Médias & bibliothèque', style: TextStyle(fontSize: 13.5)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MediasScreen(),
                  ),
                );
              },
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Culte>>(
            future: _cultesFuture,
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
              final items = snapshot.data!
                  .where((c) => _matches(c.titre))
                  .toList();
              if (items.isEmpty != _ongletVide[0]) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _ongletVide[0] != items.isEmpty) {
                    setState(() => _ongletVide[0] = items.isEmpty);
                  }
                });
              }
              if (items.isEmpty) {
                return EmptyState(
                  icon: Icons.event_outlined,
                  message: snapshot.data!.isEmpty
                      ? 'Aucun culte planifié.'
                      : 'Aucun culte ne correspond à la recherche.',
                  actionLabel: 'Planifier un culte',
                  onAction: () async {
                    if (mounted) await _createCulte();
                  },
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final culte = items[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.event_outlined),
                        ),
                        title: Text(culte.titre, style: const TextStyle(fontSize: 13.5)),
                        subtitle: Text(
                          '${afficherDateTimeSansDecalage(culte.dateHeure)}'
                          '${culte.lieu != null ? ' · ${culte.lieu}' : ''}'
                          '${culte.orateur != null ? ' · ${culte.orateur}' : ''}'
                          '${culte.theme != null ? ' · ${culte.theme}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Supprimer',
                              onPressed: () => _deleteCulte(culte),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CulteDetailScreen(culte: culte),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _typesTab() {
    return Column(
      children: [
        searchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          label: 'Rechercher un type de culte',
        ),
        Expanded(
          child: FutureBuilder<List<CulteType>>(
            future: _typesFuture,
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
              final items = snapshot.data!
                  .where((t) => _matches(t.nom))
                  .toList();
              if (items.isEmpty != _ongletVide[1]) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _ongletVide[1] != items.isEmpty) {
                    setState(() => _ongletVide[1] = items.isEmpty);
                  }
                });
              }
              if (items.isEmpty) {
                return EmptyState(
                  icon: Icons.category_outlined,
                  message: snapshot.data!.isEmpty
                      ? 'Aucun type de culte.'
                      : 'Aucun type ne correspond à la recherche.',
                  actionLabel: 'Créer un type de culte',
                  onAction: _createType,
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final t = items[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.category_outlined),
                        ),
                        title: Text(t.nom, style: const TextStyle(fontSize: 13.5)),
                        subtitle: Text(
                          '${t.jourSemaine != null ? _nomJour(t.jourSemaine!) : '—'}'
                          '${t.heureDebut != null ? ' · ${t.heureDebut}' : ''}'
                          '${t.dureeMinutes != null ? ' · ${t.dureeMinutes} min' : ''}'
                          '${t.lieu != null ? ' · ${t.lieu}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _evenementsTab() {
    return Column(
      children: [
        searchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          label: 'Rechercher un événement',
        ),
        Expanded(
          child: FutureBuilder<List<EvenementSpecial>>(
            future: _evenementsFuture,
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
              final items = snapshot.data!
                  .where((e) => _matches(e.titre))
                  .toList();
              if (items.isEmpty != _ongletVide[2]) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _ongletVide[2] != items.isEmpty) {
                    setState(() => _ongletVide[2] = items.isEmpty);
                  }
                });
              }
              if (items.isEmpty) {
                return EmptyState(
                  icon: Icons.celebration_outlined,
                  message: snapshot.data!.isEmpty
                      ? 'Aucun événement spécial.'
                      : 'Aucun événement ne correspond à la recherche.',
                  actionLabel: 'Créer un événement',
                  onAction: _createEvenement,
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final e = items[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.celebration_outlined),
                        ),
                        title: Text(e.titre, style: const TextStyle(fontSize: 13.5)),
                        subtitle: Text(
                          '${e.typeLabel} · ${afficherDate(e.dateDebut)}'
                          '${e.lieu != null ? ' · ${e.lieu}' : ''}'
                          '${e.responsable != null ? ' · ${e.responsable}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cultes'),
          bottom: TabBar(
            labelStyle: const TextStyle(fontSize: 13.5),
            unselectedLabelStyle: const TextStyle(fontSize: 13.5),
            isScrollable: true,
            onTap: (i) => setState(() {
              _tab = i;
              _query = '';
              _searchController.clear();
            }),
            tabs: const [
              Tab(text: 'Cultes'),
              Tab(text: 'Types'),
              Tab(text: 'Événements'),
            ],
          ),
        ),
        body: TabBarView(
          children: [_cultesTab(), _typesTab(), _evenementsTab()],
        ),
        floatingActionButton: _ongletVide[_tab]
            ? null
            : FloatingActionButton.extended(
                onPressed: () async {
                  if (_tab == 0) {
                    await _createCulte();
                  } else if (_tab == 1) {
                    await _createType();
                  } else {
                    await _createEvenement();
                  }
                },
                icon: const Icon(Icons.add),
                label: Text(
                  _tab == 0
                      ? 'Nouveau culte'
                      : _tab == 1
                          ? 'Nouveau type'
                          : 'Nouvel événement',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
      ),
    );
  }
}

/// Formulaire « Nouveau culte » (maquette, écran 26) : Date et Heure
/// séparées, Lieu, Conducteur choisi dans la liste des membres
/// (obligatoire, son nom est stocké dans le champ `orateur` existant :
/// le Conducteur EST l'orateur, aucun second champ Orateur),
/// Thème facultatif (texte libre, champ `theme` existant),
/// Modérateur facultatif choisi dans la liste des membres
/// (migration 045, champ `moderateur`),
/// bouton « Créer le culte ». Pas de champ Titre dans la maquette :
/// le titre est dérivé du jour (« Culte du dimanche »), le serveur
/// l'exige. Pas de champ Programme : ni le modèle de culte ni le
/// serveur n'ont de champ pour le porter, il n'est pas inventé.
/// Ouvert directement par l'action rapide « Nouveau culte » comme par
/// le FAB de l'écran liste : il ne passe jamais par l'écran liste.
Future<void> ouvrirNouveauCulte(BuildContext context,
    {VoidCallback? onCree}) async {
  final api = context.read<AppState>().api;
  List<Member> membres;
  try {
    membres = (await api.getMembers(limit: 100)).membres;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return;
  }
  // Plus de blocage quand la base est vide (Tranche Formulaires P0) :
  // le conducteur se crée sur place, dans le dialogue.
  if (!context.mounted) return;
  final dateController = TextEditingController();
  final heureController = TextEditingController();
  final lieuController = TextEditingController();
  final themeController = TextEditingController();
  String? conducteurId;
  String? moderateurId;
  Future<Member> creerMembre({
    required String fullName,
    String? phone,
    String? email,
  }) =>
      api.createMember(fullName: fullName, phone: phone, email: email);
  await showCreateDialog(
    context: context,
    title: 'Nouveau culte',
    saveLabel: 'Créer le culte',
    fields: [
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Programmer un culte : date, heure, lieu, conducteur, thème et '
          'modérateur.',
          style: TextStyle(fontSize: 12.5),
        ),
      ),
      mentionChampsObligatoires,
      dialogDateField(
          context: context, controller: dateController, label: 'Date *'),
      dialogTimeField(controller: heureController, label: 'Heure *'),
      dialogTextField(
          controller: lieuController,
          label: 'Lieu *',
          hintText: 'Lieu du culte',
          aide: 'Ex. Temple principal'),
      dialogTextField(
        controller: themeController,
        label: 'Thème',
        hintText: 'Thème du culte',
        aide: 'Ex. La foi qui déplace les montagnes',
      ),
      ChampMembreChoisirCreer(
        membres: membres,
        valeur: conducteurId,
        onChanged: (v) => conducteurId = v,
        onCreerMembre: creerMembre,
        onMembreCree: (m) => membres.add(m),
        label: 'Conducteur',
        obligatoire: true,
        aide: 'Qui conduit ce culte ? Choisissez un membre de la base, '
            'ou créez-le sur place s’il n’y est pas encore.',
      ),
      ChampMembreChoisirCreer(
        membres: membres,
        valeur: moderateurId,
        onChanged: (v) => moderateurId = v,
        onCreerMembre: creerMembre,
        onMembreCree: (m) => membres.add(m),
        label: 'Modérateur',
        aide: 'Qui modère ce culte ? Facultatif, choisissez un membre '
            'de la base, ou créez-le sur place s’il n’y est pas encore.',
      ),
    ],
    isValid: () =>
        dateController.text.trim().isNotEmpty &&
        heureController.text.trim().isNotEmpty &&
        lieuController.text.trim().isNotEmpty &&
        conducteurId != null,
    messageInvalide:
        'Choisissez une date, une heure, un lieu et un conducteur.',
    onSave: () async {
      try {
        final date = parseDate(dateController.text.trim())!;
        final conducteur =
            membres.firstWhere((m) => m.id == conducteurId);
        final moderateur = moderateurId == null
            ? null
            : membres.firstWhere((m) => m.id == moderateurId);
        await api.createCulte(
          titre: 'Culte du ${_nomJour(date.weekday % 7)}',
          dateHeure:
              '${dateController.text.trim()} ${heureController.text.trim()}',
          lieu: lieuController.text.trim(),
          orateur: conducteur.fullName,
          theme: themeController.text.trim().isEmpty
              ? null
              : themeController.text.trim(),
          moderateur: moderateur?.fullName,
        );
        if (context.mounted) showSuccess(context, 'Culte créé.');
        onCree?.call();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    },
  );
}

/// Détail d'un culte : ordre du culte avec ajout d'item.
class CulteDetailScreen extends StatefulWidget {
  final Culte culte;

  const CulteDetailScreen({super.key, required this.culte});

  @override
  State<CulteDetailScreen> createState() => _CulteDetailScreenState();
}

class _CulteDetailScreenState extends State<CulteDetailScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  late Future<List<OrdreCulteItem>> _future;

  // La liste est-elle vide ? Sert à masquer le FAB quand l'état vide
  // affiche déjà le bouton de création (un seul bouton, pas deux).
  bool _listeVide = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<OrdreCulteItem>> _load() {
    return context.read<AppState>().api.getOrdreCulte(widget.culte.id);
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  Future<void> _addItem() async {
    final titreController = TextEditingController();
    final ordreController = TextEditingController();
    final descriptionController = TextEditingController();
    final intervenantController = TextEditingController();
    final dureeController = TextEditingController();
    await showCreateDialog(
      context: context,
      title: 'Ajouter un élément à l’ordre du culte',
      saveLabel: 'Ajouter',
      fields: [
        dialogTextField(controller: titreController, label: 'Titre'),
        dialogTextField(
          controller: ordreController,
          label: 'Ordre',
          keyboardType: TextInputType.number,
        ),
        dialogTextField(
            controller: descriptionController, label: 'Description'),
        dialogTextField(
            controller: intervenantController, label: 'Intervenant'),
        dialogTextField(
          controller: dureeController,
          label: 'Durée en minutes',
          keyboardType: TextInputType.number,
        ),
      ],
      isValid: () => titreController.text.trim().isNotEmpty,
      onSave: () async {
        try {
          await context.read<AppState>().api.createOrdreCulteItem(
                culteId: widget.culte.id,
                titre: titreController.text.trim(),
                ordre: int.tryParse(ordreController.text.trim()) ?? 0,
                description: descriptionController.text.trim().isEmpty
                    ? null
                    : descriptionController.text.trim(),
                intervenant: intervenantController.text.trim().isEmpty
                    ? null
                    : intervenantController.text.trim(),
                dureeMinutes: int.tryParse(dureeController.text.trim()),
              );
          if (mounted) showSuccess(context, 'Élément ajouté à l’ordre du culte.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final culte = widget.culte;
    return Scaffold(
      appBar: AppBar(title: Text(culte.titre)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${afficherDateTimeSansDecalage(culte.dateHeure)}'
                  '${culte.lieu != null ? ' · ${culte.lieu}' : ''}',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                if (culte.orateur != null) Text('Orateur : ${culte.orateur}'),
                if (culte.theme != null) Text('Thème : ${culte.theme}'),
                if (culte.moderateur != null)
                  Text('Modérateur : ${culte.moderateur}'),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => NouveauRapportCulteActiviteScreen(
                          cultePreselectionne: culte,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.assignment_outlined, size: 18),
                    label: const Text('Rédiger le rapport'),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          const SectionTitle(title: 'Ordre du culte'),
          searchField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v.trim()),
            label: 'Rechercher un élément',
          ),
          Expanded(
            child: FutureBuilder<List<OrdreCulteItem>>(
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
                final items = snapshot.data!
                    .where((i) =>
                        _query.isEmpty ||
                        i.titre.toLowerCase().contains(_query.toLowerCase()))
                    .toList();
                if (items.isEmpty != _listeVide) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _listeVide != items.isEmpty) {
                      setState(() => _listeVide = items.isEmpty);
                    }
                  });
                }
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.list_outlined,
                    message: snapshot.data!.isEmpty
                        ? 'Aucun élément dans l’ordre du culte.'
                        : 'Aucun élément ne correspond à la recherche.',
                    actionLabel: 'Ajouter un élément',
                    onAction: _addItem,
                  );
                }
                return ListeAvecFab(
                  child: RefreshIndicator(
                    onRefresh: () async => _refresh(),
                    child: ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          leading: CircleAvatar(
                            child: Text('${item.ordre}'),
                          ),
                          title: Text(item.titre, style: const TextStyle(fontSize: 13.5)),
                          subtitle: Text(
                            '${item.intervenant ?? '—'}'
                            '${item.dureeMinutes != null ? ' · ${item.dureeMinutes} min' : ''}'
                            '${item.description != null ? ' · ${item.description}' : ''}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _listeVide
          ? null
          : FloatingActionButton.extended(
              onPressed: _addItem,
              icon: const Icon(Icons.add),
              label: const Text('Élément', style: TextStyle(fontSize: 13.5)),
            ),
    );
  }
}
