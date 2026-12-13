import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/serviteurs.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/screens/menu_admin_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/membres_esc.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 3. Membres en quatre segments, filtres
/// réels, départements par pôles, familles, cellules et fiche, à
/// 390 px, mère et annexe. Données EXEMPLE uniquement.
class _ApiLot3 extends FauxApiService {
  _ApiLot3() {
    final mois = DateTime.now().month.toString().padLeft(2, '0');
    final autreMois = (DateTime.now().month % 12 + 1).toString().padLeft(
      2,
      '0',
    );
    membres = [
      Member(
        id: 'm1',
        matricule: 'EX-001',
        fullName: 'Awa Exemple',
        birthDate: '1990-$mois-10',
        department: 'Musical et choral',
        fonction: 'Chantre',
        status: 'actif',
      ),
      Member(
        id: 'm2',
        matricule: 'EX-002',
        fullName: 'Koffi Exemple',
        birthDate: '1988-$autreMois-10',
        fonction: 'Chantre',
        status: 'actif',
      ),
      const Member(
        id: 'm3',
        matricule: 'EX-003',
        fullName: 'Mariam Exemple',
        department: 'Prière et intercession',
        fonction: 'Diacre',
        status: 'nouveau_converti',
      ),
      const Member(
        id: 'm4',
        matricule: 'EX-004',
        fullName: 'Jean Exemple',
        status: 'inactif',
        statutRiche: 'ancien',
      ),
      Member(
        id: 'm5',
        matricule: 'EX-005',
        fullName: 'Fatou Exemple',
        birthDate: '1995-$mois-20',
        fonction: 'Diacre',
        status: 'actif',
      ),
    ];
  }

  late List<Member> membres;
  final List<int> limites = [];
  final List<MembreDepartement> affectationsDepartements = [
    const MembreDepartement(
      id: 'md1',
      memberId: 'm2',
      departementId: 'dep-louange',
    ),
  ];
  final List<MembreCellule> affectationsCellules = [
    const MembreCellule(id: 'mc1', memberId: 'm2', celluleId: 'cel-1'),
  ];
  final List<Departement> departementsReels = [
    const Departement(
      id: 'dep-louange',
      nom: 'Musical et choral',
      description: 'Pôle : Vie de l’église',
      responsableMemberId: 'm1',
    ),
  ];

  String _date(int jours) {
    final d = DateTime.now().add(Duration(days: jours));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  }) async {
    if (limit != null) limites.add(limit);
    final debut = (offset ?? 0).clamp(0, membres.length);
    final fin =
        limit == null
            ? membres.length
            : (debut + limit).clamp(0, membres.length);
    return MemberPage(
      total: membres.length,
      membres: membres.sublist(debut, fin),
    );
  }

  @override
  Future<List<Fonction>> getFonctions() async => const [
    Fonction(id: 'f1', nom: 'Chantre'),
    Fonction(id: 'f2', nom: 'Diacre'),
    Fonction(id: 'f3', nom: 'Aucun'),
  ];

  @override
  Future<List<Departement>> getDepartements() async => departementsReels;

  @override
  Future<Departement> createDepartement({
    required String nom,
    String? description,
    String? responsableMemberId,
  }) async {
    final cree = Departement(
      id: 'dep-${departementsReels.length + 1}',
      nom: nom,
      description: description,
      responsableMemberId: responsableMemberId,
    );
    departementsReels.add(cree);
    return cree;
  }

  @override
  Future<List<Famille>> getFamilles() async => const [
    Famille(id: 'fam-1', nom: 'Famille Exemple', chefFamilleId: 'm1'),
  ];

  @override
  Future<List<Cellule>> getCellules() async => const [
    Cellule(
      id: 'cel-1',
      nom: 'Cellule Exemple',
      quartier: 'Cocody',
      responsableMemberId: 'm3',
      jourReunion: 'Mercredi',
      heureReunion: '18:00',
    ),
  ];

  @override
  Future<List<MembreDepartement>> getMembreDepartements({
    String? memberId,
    String? departementId,
  }) async => affectationsDepartements;

  @override
  Future<MembreDepartement> ajouterMembreDepartement({
    required String memberId,
    required String departementId,
  }) async {
    final affectation = MembreDepartement(
      id: 'md-${affectationsDepartements.length + 1}',
      memberId: memberId,
      departementId: departementId,
    );
    affectationsDepartements.add(affectation);
    return affectation;
  }

  @override
  Future<List<MembreCellule>> getMembreCellules({
    String? memberId,
    String? celluleId,
  }) async => affectationsCellules;

  @override
  Future<MembreCellule> ajouterMembreCellule({
    required String memberId,
    required String celluleId,
  }) async {
    final affectation = MembreCellule(
      id: 'mc-${affectationsCellules.length + 1}',
      memberId: memberId,
      celluleId: celluleId,
    );
    affectationsCellules.add(affectation);
    return affectation;
  }

  @override
  Future<List<Serviteur>> getServiteurs({String? departementId}) async =>
      const [
        Serviteur(
          id: 'serv-1',
          memberId: 'm1',
          departementId: 'dep-louange',
          role: 'responsable',
        ),
      ];

  @override
  Future<List<PlanningServiteur>> getPlanningServiteurs() async => [
    PlanningServiteur(
      id: 'plan-1',
      serviteurId: 'serv-1',
      dateService: _date(7),
      roleService: 'Louange',
      statut: 'prevu',
    ),
    PlanningServiteur(
      id: 'plan-2',
      serviteurId: 'serv-1',
      dateService: _date(-7),
      roleService: 'Louange',
      statut: 'confirme',
    ),
    PlanningServiteur(
      id: 'plan-3',
      serviteurId: 'serv-1',
      dateService: _date(-14),
      roleService: 'Louange',
      statut: 'absent',
    ),
  ];

  @override
  Future<List<LienParentEnfant>> getLiensParentEnfant({
    String? enfantMemberId,
    String? parentMemberId,
  }) async => const [
    LienParentEnfant(
      id: 'lien-1',
      parentMemberId: 'm1',
      enfantMemberId: 'm2',
      lien: 'mere',
      statut: 'valide',
    ),
  ];

  @override
  Future<Map<String, dynamic>> getMembreComplet(String memberId) async {
    final ids =
        affectationsDepartements
            .where((a) => a.memberId == memberId)
            .map((a) => a.departementId)
            .toSet();
    return {
      'historique_statuts': const [],
      'bapteme': null,
      'departements': [
        for (final d in departementsReels)
          if (ids.contains(d.id))
            {
              'id': d.id,
              'nom': d.nom,
              'description': d.description,
              'responsable_member_id': d.responsableMemberId,
            },
      ],
      'cellules': const [],
      'enfants': const [],
      'parents': const [],
    };
  }
}

class _EtatFaux extends AppState {
  _EtatFaux(this._api, {required this.eglise});

  final ApiService _api;
  final Church eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  String get roleLabel => 'Admin d’église';

  @override
  bool get isAdmin => true;

  @override
  bool get canManageMembers => true;
}

const _mere = Church(
  id: 'mere-exemple',
  code: 'ESC-0001',
  name: 'Église Exemple Mère',
  city: 'Abidjan',
  status: 'active',
);

const _annexe = Church(
  id: 'annexe-exemple',
  code: 'ESC-0002',
  name: 'Annexe Exemple',
  parentChurchId: 'mere-exemple',
  city: 'Abidjan',
  status: 'active',
);

Future<_ApiLot3> _connecter(WidgetTester tester) async {
  final api = _ApiLot3();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  _ApiLot3 api, {
  Church eglise = _mere,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, eglise: eglise),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void _controle(WidgetTester tester) {
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(tester.takeException(), isNull);
}

void _controleFlottant(WidgetTester tester, String tooltip) {
  final bouton = find.byType(BoutonFlottantCreation);
  expect(bouton, findsOneWidget);
  expect(find.byTooltip(tooltip), findsOneWidget);
  expect(tester.getSize(bouton), const Size(48, 48));
  final rect = tester.getRect(bouton);
  expect(rect.right, closeTo(370, 0.1));
  expect(rect.bottom, lessThanOrEqualTo(844 - 90));
  expect(find.byType(BoutonCreationPlus), findsNothing);
}

void main() {
  test('pagination membres, pages de 100 au maximum', () async {
    final api = _ApiLot3();
    api.membres = [
      for (var i = 0; i < 205; i++)
        Member(
          id: 'x$i',
          matricule: 'EX-$i',
          fullName: 'Membre Exemple $i',
          status: 'actif',
        ),
    ];
    final tous = await chargerTousMembres(api);
    expect(tous.length, 205);
    expect(api.limites, [100, 100, 100]);
  });

  test('filtres, fonction, statut ancien, anniversaire du mois', () {
    const membre = Member(
      id: 'm',
      matricule: 'EX-1',
      fullName: 'Exemple',
      birthDate: '1990-12-05',
      status: 'inactif',
      statutRiche: 'ancien',
    );
    final decembre = DateTime(2026, 12, 12);
    expect(
      const FiltresMembres(
        statut: 'ancien',
        anniversaireDuMois: true,
      ).correspond(membre, maintenant: decembre),
      isTrue,
    );
    expect(
      const FiltresMembres(fonction: 'Sans fonction').correspond(membre),
      isTrue,
    );
    expect(const FiltresMembres(statut: 'inactif').correspond(membre), isFalse);
  });

  testWidgets('mère 390 px, quatre segments, Tous exact', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const MembresScreen(), api);

    for (final libelle in ['Tous', 'Départements', 'Familles', 'Cellules']) {
      expect(find.text(libelle), findsOneWidget);
    }
    for (final absent in [
      'Liste',
      'Fiche',
      'Anniversaires',
      'Check-in Enfants',
      'Cartes',
    ]) {
      expect(find.text(absent), findsNothing);
    }
    expect(find.text('5 membres'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsOneWidget);
    expect(find.text('Chantre · Musical et choral'), findsOneWidget);
    expect(find.byTooltip('Créer ou importer'), findsOneWidget);
    expect(find.byTooltip('Filtres'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    _controle(tester);

    await tester.enterText(find.byType(TextField).first, 'Fatou');
    await tester.pump();
    expect(find.text('1 membre'), findsOneWidget);
    expect(find.text('Fatou Exemple'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('feuille filtres, appliquer, retirer, effacer, compte exact', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const MembresScreen(), api);

    await tester.tap(find.byTooltip('Filtres'));
    await tester.pumpAndSettle();
    for (final section in ['Fonction', 'Statut', 'Anniversaire du mois']) {
      expect(find.text(section), findsOneWidget);
    }
    expect(find.text('Effacer tout'), findsOneWidget);
    expect(find.byType(BoutonPrincipalBas), findsOneWidget);
    expect(find.text('Appliquer'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(PastilleEsc),
        matching: find.text('Chantre'),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Anniversaires du mois'));
    await tester.pump();
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();

    expect(find.text('1 membre'), findsOneWidget);

    await tester.tap(find.byTooltip('Retirer le filtre Anniversaires du mois'));
    await tester.pump();
    expect(find.text('2 membres'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effacer tout'));
    await tester.pump();
    await tester.tap(find.text('Appliquer'));
    await tester.pumpAndSettle();
    expect(find.text('5 membres'), findsOneWidget);
    expect(find.byType(PastilleEsc), findsNothing);
    _controle(tester);
  });

  testWidgets('départements par pôles, détail, programme, ajout', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const MembresScreen(), api);

    await tester.tap(find.text('Départements'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Vie de l’église'), findsOneWidget);
    expect(find.text('Musical et choral'), findsOneWidget);
    expect(find.textContaining('Responsable : Awa Exemple'), findsOneWidget);
    expect(find.textContaining('Prochain service le'), findsOneWidget);
    expect(find.textContaining('Sans responsable désigné'), findsWidgets);
    _controleFlottant(tester, 'Créer un département');
    for (final pole in [
      'Gouvernance',
      'Service',
    ]) {
      await tester.scrollUntilVisible(
        find.text(pole),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text(pole), findsOneWidget);
    }
    _controle(tester);

    await tester.scrollUntilVisible(
      find.text('Musical et choral'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(
      find.ancestor(
        of: find.text('Musical et choral'),
        matching: find.byType(LignePlateEsc),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Responsable'), findsOneWidget);
    expect(find.text('Membres (2)'), findsOneWidget);
    expect(find.text('Programme'), findsOneWidget);
    expect(find.text('Présences de service'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('1 confirmé · 1 absence'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('1 confirmé · 1 absence'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    _controle(tester);

    await tester.tap(find.byTooltip('Ajouter un membre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jean Exemple'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Membres (3)'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('familles et cellules, détails et membres dedans', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const MembresScreen(), api);

    await tester.tap(find.text('Familles'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Famille Exemple'), findsOneWidget);
    expect(find.textContaining('Chef : Awa Exemple'), findsOneWidget);
    _controleFlottant(tester, 'Créer une famille ou une tribu');
    await tester.tap(find.byTooltip('Créer une famille ou une tribu'));
    await tester.pumpAndSettle();
    expect(find.text('Famille'), findsOneWidget);
    expect(find.text('Tribu'), findsOneWidget);
    await tester.tap(find.text('Famille'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle famille'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('Famille Exemple'),
        matching: find.byType(LignePlateEsc),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Membres (2)'), findsOneWidget);
    expect(find.text('Chef de famille'), findsOneWidget);
    expect(find.text('Enfant'), findsOneWidget);
    _controle(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cellules'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cellule Exemple'), findsOneWidget);
    _controleFlottant(tester, 'Créer une cellule');
    await tester.tap(
      find.ancestor(
        of: find.text('Cellule Exemple'),
        matching: find.byType(LignePlateEsc),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Responsable'), findsOneWidget);
    expect(find.text('Mariam Exemple'), findsOneWidget);
    expect(find.text('Membres (1)'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter un membre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fatou Exemple'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Membres (2)'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('fiche, pastilles, ajout département, carte, un bleu', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, MemberDetailScreen(member: api.membres.first), api);

    expect(find.text('Carte du membre'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Départements'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Départements'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Musical et choral'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.byType(PastilleEsc), findsWidgets);
    expect(find.byType(BoutonPrincipalBas), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.text('Modifier'), findsOneWidget);
    _controle(tester);

    await tester.tap(find.text('Ajouter à un département'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prière et intercession'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Prière et intercession'), findsOneWidget);
    _controle(tester);

    await tester.scrollUntilVisible(
      find.text('Carte du membre'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Carte du membre'));
    await tester.pump();
    await tester.tap(
      find.ancestor(
        of: find.text('Carte du membre'),
        matching: find.byType(LignePlateEsc),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Carte du membre'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    _controle(tester);
  });

  testWidgets('annexe 390 px, même structure, Menu sans Départements', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const MembresScreen(), api, eglise: _annexe);
    for (final libelle in ['Tous', 'Départements', 'Familles', 'Cellules']) {
      expect(find.text(libelle), findsOneWidget);
    }
    expect(find.text('5 membres'), findsOneWidget);
    _controle(tester);

    await _pomper(
      tester,
      const Scaffold(body: MenuAdminScreen()),
      api,
      eglise: _annexe,
    );
    await tester.scrollUntilVisible(
      find.text('Cartes des membres'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Cartes des membres'), findsOneWidget);
    expect(find.text('Départements'), findsNothing);
    _controle(tester);
  });
}
