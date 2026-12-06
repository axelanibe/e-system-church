import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/membres_complement.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/champ_membre_choisir_creer.dart';
import '../widgets/liste_avec_fab.dart';
import '../widgets/dialog_helpers.dart';

/// Module 1 — Familles et cellules de l'église.
/// La fiche complète d'un membre (statuts, baptême, liens) s'ouvre depuis
/// l'onglet Fiche de l'écran Membres. Les départements se gèrent dans
/// l'onglet Départements ; les fonctions et les postes sont des options
/// dans les formulaires où on les attribue.
///
/// [masquerCreation] : intégré dans l'onglet Familles de l'écran
/// Membres (maquette écran 1), sans boutons de création : la création
/// se fait dans l'écran Départements (maquette écran 4).
/// [ongletUnique] : intégré comme un seul onglet de l'écran
/// Départements (maquette écran 4), 0 Familles ou 1 Cellules, sans
/// sa propre barre d'onglets ni défilement entre les deux.
///
/// Mise en page (maquette d'Axel, 14 novembre 2026) : bandeau violet
/// avec les onglets Familles / Cellules (indicateur or) et la recherche
/// blanche arrondie, état vide élégant, bouton flottant étendu. Le
/// titre « Départements », le logo ESC et le bouton de menu sont déjà
/// dans l'en-tête clair de la coque (HomeScreen), on ne les duplique
/// pas ici : pas d'AppBar propre, pas de pastille logo, pas de barre
/// de navigation du bas (la coque les fournit déjà). Intégré dans
/// l'écran Membres (masquerCreation), pas de bande violette propre :
/// l'écran Membres a déjà ses onglets Familles et Cellules en haut,
/// la recherche reste en champ blanc seul (point 10).
class FamillesScreen extends StatefulWidget {
  final bool masquerCreation;
  final int? ongletUnique;

  const FamillesScreen({
    super.key,
    this.masquerCreation = false,
    this.ongletUnique,
  });

  @override
  State<FamillesScreen> createState() => _FamillesScreenState();
}

class _FamillesScreenState extends State<FamillesScreen> {
  int _tab = 0;
  final _searchController = TextEditingController();
  String _query = '';

  // Liste brute vide (avant recherche) par onglet : masque la
  // recherche de l'onglet quand sa liste est vide (maquette écran 4 :
  // pas de recherche sur une liste vide).
  bool _famillesVides = false;
  bool _cellulesVides = false;

  late Future<List<Famille>> _famillesFuture;
  late Future<List<Cellule>> _cellulesFuture;
  late Future<MemberPage> _membresFuture;

  @override
  void initState() {
    super.initState();
    _tab = widget.ongletUnique ?? 0;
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
      _famillesFuture = api.getFamilles();
      _cellulesFuture = api.getCellules();
      _membresFuture = api.getMembers();
    });
  }

  void _refresh() {
    final api = context.read<AppState>().api;
    setState(() {
      if (_tab == 0) _famillesFuture = api.getFamilles();
      if (_tab == 1) _cellulesFuture = api.getCellules();
    });
  }

  bool _matches(String text) =>
      _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  Future<void> _createFamille(List<Member> membres) async {
    final api = context.read<AppState>().api;
    final nomController = TextEditingController();
    final adresseController = TextEditingController();
    final telephoneController = TextEditingController();
    String? chefId;
    // Création sur place (Tranche Formulaires P0) : même appel API que
    // le formulaire membre, pas de nouvelle route serveur.
    await showCreateDialog(
      context: context,
      title: 'Nouvelle famille',
      saveLabel: 'Créer la famille',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: nomController,
          label: 'Nom de la famille *',
          aide: 'Ex. Famille Koné',
        ),
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: chefId,
          onChanged: (v) => chefId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Responsable',
          aide: 'Chef de famille : choisissez un membre de la base, '
              'ou créez-le sur place s’il n’y est pas encore.',
        ),
        dialogTextField(
          controller: adresseController,
          label: 'Adresse',
          aide: 'Ex. Cocody, rue des Jardins',
        ),
        dialogTextField(
          controller: telephoneController,
          label: 'Téléphone',
          keyboardType: TextInputType.phone,
          aide: '10 chiffres, ex. 07 07 07 07 07',
        ),
      ],
      isValid: () => nomController.text.trim().length >= 2,
      messageInvalide: 'Entrez un nom de famille (2 lettres au minimum).',
      onSave: () async {
        try {
          await context.read<AppState>().api.createFamille(
                nom: nomController.text.trim(),
                chefFamilleId: chefId,
                adresse: adresseController.text.trim().isEmpty
                    ? null
                    : adresseController.text.trim(),
                telephone: telephoneController.text.trim().isEmpty
                    ? null
                    : telephoneController.text.trim(),
              );
          if (mounted) showSuccess(context, 'Famille créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _createCellule(List<Member> membres) async {
    final api = context.read<AppState>().api;
    final nomController = TextEditingController();
    final quartierController = TextEditingController();
    final jourController = TextEditingController();
    final heureController = TextEditingController();
    String? responsableId;
    await showCreateDialog(
      context: context,
      title: 'Nouvelle cellule',
      saveLabel: 'Créer la cellule',
      fields: [
        mentionChampsObligatoires,
        dialogTextField(
          controller: nomController,
          label: 'Nom de la cellule *',
          aide: 'Ex. Cellule de Yopougon',
        ),
        dialogTextField(
          controller: quartierController,
          label: 'Quartier',
          aide: 'Ex. Yopougon Selmer',
        ),
        ChampMembreChoisirCreer(
          membres: membres,
          valeur: responsableId,
          onChanged: (v) => responsableId = v,
          onCreerMembre: creerMembreSurPlace(api),
          onMembreCree: (m) => membres.add(m),
          label: 'Responsable',
          aide: 'Qui anime cette cellule ? Choisissez un membre de la '
              'base, ou créez-le sur place s’il n’y est pas encore.',
        ),
        dialogTextField(
          controller: jourController,
          label: 'Jour de réunion',
          aide: 'Ex. Mercredi',
        ),
        dialogTextField(
          controller: heureController,
          label: 'Heure de réunion',
          aide: 'Ex. 18:30',
        ),
      ],
      isValid: () => nomController.text.trim().length >= 2,
      messageInvalide: 'Entrez un nom de cellule (2 lettres au minimum).',
      onSave: () async {
        try {
          await context.read<AppState>().api.createCellule(
                nom: nomController.text.trim(),
                quartier: quartierController.text.trim().isEmpty
                    ? null
                    : quartierController.text.trim(),
                responsableMemberId: responsableId,
                jourReunion: jourController.text.trim().isEmpty
                    ? null
                    : jourController.text.trim(),
                heureReunion: heureController.text.trim().isEmpty
                    ? null
                    : heureController.text.trim(),
              );
          if (mounted) showSuccess(context, 'Cellule créée.');
          _refresh();
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      },
    );
  }

  Future<void> _deleteFamille(Famille famille) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer la famille « ${famille.nom} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteFamille(famille.id);
      if (mounted) showSuccess(context, 'Famille supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _deleteCellule(Cellule cellule) async {
    final confirmed = await confirmDelete(
      context,
      'Supprimer définitivement la cellule « ${cellule.nom} » ?',
    );
    if (!confirmed) return;
    if (!mounted) return;
    try {
      await context.read<AppState>().api.deleteCellule(cellule.id);
      if (mounted) showSuccess(context, 'Cellule supprimée.');
      _refresh();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// État vide élégant (maquette d'Axel) : cercle teinté, icône,
  /// titre et piste vers le bouton + du bas. La création se fait par
  /// le bouton flottant, toujours visible. Il est défilant : sur un
  /// petit écran, les textes ne se chevauchent pas.
  ///
  /// [icone] est un widget (SVG [IconeAdmin] de la maquette ESC,
  /// T2 icônes), pas un [IconData], pour rendre le SVG avec sa
  /// couleur et sa taille.
  Widget _etatVide({
    required Widget icone,
    required String message,
    String? hint,
    // Maquette écran 4 : titre 14 px (familles), 13 px pour la ligne
    // vide des cellules (classe .emptyline).
    double titleSize = 14,
  }) {
    // Défilant : sur un petit écran, les textes ne se chevauchent pas.
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40.0, horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: PaletteAdmin.violet.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                child: icone,
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: titleSize,
                  fontWeight: FontWeight.bold,
                  color: PaletteAdmin.violet,
                ),
              ),
              if (hint != null) ...[
                const SizedBox(height: 4),
                Text(
                  hint,
                  style: TextStyle(
                    fontSize: 12,
                    color: PaletteAdmin.violet.withValues(alpha: 0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _famillesTab(List<Member> membres) {
    final noms = {for (final m in membres) m.id: m.fullName};
    return Column(
      children: [
        Expanded(
          child: FutureBuilder<List<Famille>>(
            future: _famillesFuture,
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
              final familles = snapshot.data!
                  .where((f) => _matches(f.nom))
                  .toList();
              // Vide brut (avant recherche) : une recherche sans
              // résultat ne masque pas la recherche.
              final famillesVides = snapshot.data!.isEmpty;
              if (famillesVides != _famillesVides) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _famillesVides != famillesVides) {
                    setState(() => _famillesVides = famillesVides);
                  }
                });
              }
              if (familles.isEmpty) {
                return _etatVide(
                  // Maquette ESC (T2 icônes) : SVG utilisateurs pour
                  // l'état vide « Aucune famille ».
                  icone: const IconeLucide(
                    nom: 'users',
                    couleur: PaletteAdmin.violet,
                    taille: 40,
                  ),
                  message: snapshot.data!.isEmpty
                      ? 'Aucune famille.'
                      : 'Aucune famille ne correspond à la recherche.',
                  // Maquette écran 4 : la piste vers le bouton
                  // + Famille, seulement quand il est affiché.
                  hint: snapshot.data!.isEmpty && !widget.masquerCreation
                      ? 'Créez votre première famille avec le bouton + Famille'
                      : null,
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: familles.length,
                    itemBuilder: (context, index) {
                      final famille = familles[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.family_restroom_outlined),
                        ),
                        title: Text(famille.nom),
                        subtitle: Text(
                          '${famille.chefFamilleId != null ? 'Chef : ${noms[famille.chefFamilleId] ?? '—'}' : 'Sans chef désigné'}'
                          '${famille.telephone != null ? ' · ${famille.telephone}' : ''}'
                          '${famille.adresse != null ? ' · ${famille.adresse}' : ''}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Supprimer',
                          onPressed: () => _deleteFamille(famille),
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

  Widget _cellulesTab(List<Member> membres) {
    final noms = {for (final m in membres) m.id: m.fullName};
    return Column(
      children: [
        Expanded(
          child: FutureBuilder<List<Cellule>>(
            future: _cellulesFuture,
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
                  .where((c) => _matches(c.nom))
                  .toList();
              // Vide brut (avant recherche) : une recherche sans
              // résultat ne masque pas la recherche.
              final cellulesVides = snapshot.data!.isEmpty;
              if (cellulesVides != _cellulesVides) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _cellulesVides != cellulesVides) {
                    setState(() => _cellulesVides = cellulesVides);
                  }
                });
              }
              if (items.isEmpty) {
                return _etatVide(
                  // Maquette ESC (T2 icônes) : SVG accueil pour
                  // l'état vide « Aucune cellule. ».
                  icone: const IconeLucide(
                    nom: 'home',
                    couleur: PaletteAdmin.violet,
                    taille: 40,
                  ),
                  message: snapshot.data!.isEmpty
                      ? 'Aucune cellule.'
                      : 'Aucune cellule ne correspond à la recherche.',
                  titleSize: 13,
                );
              }
              return ListeAvecFab(
                child: RefreshIndicator(
                  onRefresh: () async => _refresh(),
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final c = items[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.groups_outlined),
                        ),
                        title: Text(c.nom),
                        subtitle: Text(
                          '${c.quartier ?? '—'}'
                          '${c.responsableMemberId != null ? ' · ${noms[c.responsableMemberId] ?? '—'}' : ''}'
                          '${c.jourReunion != null ? ' · ${c.jourReunion}' : ''}'
                          '${c.heureReunion != null ? ' à ${c.heureReunion}' : ''}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'Supprimer',
                          onPressed: () => _deleteCellule(c),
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

  /// Champ de recherche Familles / Cellules. Dans la bande violette
  /// (écran Départements), fond blanc sans bordure, ombre douce ;
  /// intégré dans Membres, champ blanc seul avec bordure (point 10).
  Widget _champRecherche() {
    final integreMembres = widget.masquerCreation;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border:
            integreMembres
                ? Border.all(color: PaletteAdmin.bordure)
                : null,
        borderRadius: BorderRadius.circular(12),
        boxShadow:
            integreMembres
                ? null
                : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _query = v.trim()),
        style: const TextStyle(color: PaletteAdmin.violet),
        decoration: InputDecoration(
          hintText:
              _tab == 0
                  ? 'Rechercher une famille...'
                  : 'Rechercher une cellule...',
          hintStyle: TextStyle(
            color: PaletteAdmin.violet.withValues(alpha: 0.7),
            fontSize: 16,
          ),
          // Maquette ESC (T2 icônes) : SVG recherche.
          prefixIcon: IconeLucide(
            nom: 'search',
            couleur: PaletteAdmin.violet.withValues(alpha: 0.7),
            taille: 20,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 14,
            horizontal: 16,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Onglet unique (écran Départements) : pas de barre d'onglets
    // propre ni de défilement entre Familles et Cellules.
    final unique = widget.ongletUnique;
    // Intégré dans Membres (masquerCreation) : pas de bande violette
    // propre, l'écran Membres a déjà ses onglets Familles et Cellules
    // en haut (point 10). Sans barre d'onglets, pas de défilement
    // entre Familles et Cellules non plus.
    final integreMembres = widget.masquerCreation;
    // Recherche masquée quand l'onglet courant est vide.
    final rechercheVisible =
        !(_tab == 0 ? _famillesVides : _cellulesVides);
    return DefaultTabController(
      length: 2,
      initialIndex: unique ?? 0,
      child: Scaffold(
        body: Column(
          children: [
            // Recherche seule, sans bande violette ni TabBar, quand
            // l'écran est intégré dans Membres.
            if (integreMembres && rechercheVisible)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: _champRecherche(),
              ),
            // Bandeau violet (maquette d'Axel) : onglets Familles /
            // Cellules avec indicateur or, puis recherche blanche
            // arrondie. Le titre, le logo et le menu sont déjà dans
            // l'en-tête clair de la coque.
            if (!integreMembres)
              Container(
                color: PaletteAdmin.violet,
                child: Column(
                  children: [
                    if (unique == null)
                      TabBar(
                        onTap: (i) => setState(() {
                          _tab = i;
                          _query = '';
                          _searchController.clear();
                        }),
                        indicatorColor: PaletteAdmin.or,
                        indicatorWeight: 3,
                        labelColor: Colors.white,
                        unselectedLabelColor: Colors.white60,
                        labelStyle: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontWeight: FontWeight.w500,
                          fontSize: 13.5,
                        ),
                        tabs: const [
                          Tab(text: 'Familles'),
                          Tab(text: 'Cellules'),
                        ],
                      ),
                    if (rechercheVisible)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: _champRecherche(),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: FutureBuilder<MemberPage>(
                future: _membresFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const AppLoading();
                  }
                  if (snapshot.hasError) {
                    return AppError(
                      message: snapshot.error.toString(),
                      onRetry: _refreshAll,
                    );
                  }
                  final membres = snapshot.data!.membres;
                  return TabBarView(
                    physics:
                        (unique == null && !integreMembres)
                            ? null
                            : const NeverScrollableScrollPhysics(),
                    children: [
                      _famillesTab(membres),
                      _cellulesTab(membres),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        // Bouton de création masqué dans l'écran Membres (maquette
        // écran 1) : la création se fait dans l'écran Départements.
        floatingActionButton: widget.masquerCreation
            ? null
            : FloatingActionButton.extended(
                onPressed: () async {
                  try {
                    final membres = (await _membresFuture).membres;
                    if (!mounted) return;
                    if (_tab == 0) {
                      await _createFamille(membres);
                    } else {
                      await _createCellule(membres);
                    }
                  } catch (e) {
                    if (context.mounted) showApiError(context, e);
                  }
                },
                // Maquette ESC (T2 icônes) : SVG plus pour le bouton
                // de création Famille / Cellule.
                icon: const IconeLucide(nom: 'plus'),
                label: Text(
                  _tab == 0 ? 'Famille' : 'Cellule',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
      ),
    );
  }
}
