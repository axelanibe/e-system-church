import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../config/icones_lucide.dart';
import '../models/membres_complement.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import 'departement_detail_screen.dart';
import 'enfants_screen.dart';
import 'familles_screen.dart';

/// Départements de l'église, en 4 onglets (maquette Charismatic,
/// mise en service, 6 déc. 2026) : Liste (les 16 départements du
/// catalogue validé, cliquables, avec le nombre de membres, qui
/// ouvrent la fiche du département), Familles, Cellules,
/// Enfants & jeunesse. Les onglets Familles et Cellules réutilisent
/// FamillesScreen, avec les boutons de création affichés ici.
/// L'onglet Enfants & jeunesse reste tel quel.
///
/// Les 16 départements sont un catalogue validé et fixe : l'interface
/// de gestion (créer, renommer, supprimer) a été retirée de cet écran.
/// L'onglet Budgets est retiré aussi : la création de budget relève
/// de l'écran 28, un seul accès aux budgets. Le titre
/// « Départements », le logo ESC et le bouton de menu sont déjà dans
/// l'en-tête clair de la coque (HomeScreen), on ne les duplique pas
/// ici : pas d'AppBar propre.
class DepartementsScreen extends StatefulWidget {
  const DepartementsScreen({super.key});

  @override
  State<DepartementsScreen> createState() => _DepartementsScreenState();
}

class _DepartementsScreenState extends State<DepartementsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_tabIndex != _tabController.index) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Poussé : une route poussée n’hérite pas du thème local de
    // la coquille, l’écran s’enveloppe lui-même dans le thème
    // admin (correction écarts web20).
    return Theme(
      data: AppTheme.themeAdmin(Theme.of(context)),
      child: Scaffold(
      body: Column(
        children: [
          // Bandeau (même style que MembresScreen) : 4 onglets,
          // indicateur du thème, défilant sur téléphone étroit.
          // Le retour est ici : l'écran n'a pas d'AppBar propre,
          // il est poussé depuis la grille Services.
          Container(
            color: PaletteAdmin.surfaceDouce,
            child: Row(
              children: [
                const BackButton(color: PaletteAdmin.violet),
                Expanded(
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13.5,
                    ),
                    tabs: const [
                      Tab(text: 'Liste'),
                      Tab(text: 'Familles'),
                      Tab(text: 'Cellules'),
                      Tab(text: 'Enfants & jeunesse'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Maquette, écran 4 : sous-titre 12,5 px.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _tabIndex == 0
                    ? 'Organisation interne sans troncature.'
                    : 'Familles, cellules, enfants et jeunesse de l’église.',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                // 1er onglet : les 16 départements, cliquables.
                _ListeDepartements(),
                // 2e onglet : Familles, avec le bouton « + Famille ».
                FamillesScreen(ongletUnique: 0),
                // 3e onglet : Cellules, avec le bouton « + Cellule ».
                FamillesScreen(ongletUnique: 1),
                // 4e onglet : « Enfants & jeunesse », déplacé de
                // Familles (maquette).
                EnfantsScreen(sansAppBar: true),
              ],
            ),
          ),
        ],
      ),
      // Pas de FAB propre : FamillesScreen apporte le sien sur les
      // onglets Familles et Cellules, EnfantsScreen sur le sien.
    ));
  }
}

/// Liste des 16 départements du catalogue validé : chaque ligne
/// est un bouton avec le nombre de membres, qui ouvre la fiche
/// du département. Les compteurs viennent d’un seul appel
/// (100 membres au maximum, plafond de l’API) : au-delà de
/// 100 membres dans l’église, ils sont tronqués.
class _ListeDepartements extends StatefulWidget {
  const _ListeDepartements();

  @override
  State<_ListeDepartements> createState() => _ListeDepartementsState();
}

class _ListeDepartementsState extends State<_ListeDepartements> {
  late final Future<Map<String, int>> _future;

  @override
  void initState() {
    super.initState();
    _future = _charger();
  }

  Future<Map<String, int>> _charger() async {
    final page = await context.read<AppState>().api.getMembers(limit: 100);
    final compteurs = <String, int>{
      for (final d in departementsParDefaut) d: 0,
    };
    for (final m in page.membres) {
      final d = m.department;
      if (d != null && compteurs.containsKey(d)) {
        compteurs[d] = compteurs[d]! + 1;
      }
    }
    return compteurs;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, int>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                snapshot.error.toString(),
                style: const TextStyle(color: PaletteAdmin.rouge),
              ),
            ),
          );
        }
        final compteurs = snapshot.data!;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: departementsParDefaut.length,
          itemBuilder: (context, index) {
            final nom = departementsParDefaut[index];
            final code =
                'D-${(index + 1).toString().padLeft(2, '0')}';
            final nombre = compteurs[nom] ?? 0;
            return Card(
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: PaletteAdmin.surfaceDouce,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    code,
                    style: AppTheme.styleCode.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: PaletteAdmin.ambre,
                    ),
                  ),
                ),
                title: Text(
                  nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pluriel(nombre, 'membre'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PaletteAdmin.texteAttenue,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const IconeLucide(
                      nom: 'chevron-right',
                      couleur: PaletteAdmin.texteAttenue,
                    ),
                  ],
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder:
                          (_) => DepartementDetailScreen(
                            departement: nom,
                            code: code,
                          ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}
