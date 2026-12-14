import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/checkin_enfant.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/presences.dart';
import 'package:esystem_church/models/rsvp.dart';
import 'package:esystem_church/models/sycebnl.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 4. Cultes en trois segments, présences,
/// check-in enfants, finances unifiées en cinq sections, à
/// 390 px, mère et annexe. Données EXEMPLE uniquement.
class _ApiLot4 extends FauxApiService {
  final List<Member> membres = const [
    Member(
      id: 'm1',
      matricule: 'EX-001',
      fullName: 'Awa Exemple',
      status: 'actif',
    ),
    Member(
      id: 'm2',
      matricule: 'EX-002',
      fullName: 'Koffi Exemple',
      status: 'actif',
    ),
    Member(
      id: 'm3',
      matricule: 'EX-003',
      fullName: 'Enfant Exemple',
      status: 'actif',
    ),
  ];

  final List<Presence> presences = [
    for (var i = 0; i < 105; i++)
      Presence(
        id: 'p$i',
        culteId: 'culte-1',
        memberId: 'm${i % 3 + 1}',
        statut: 'present',
        mode: 'manuel',
        membreNom: 'Participant Exemple $i',
      ),
  ];

  int pointages = 0;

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
  Future<List<Culte>> getCultes() async => const [
    Culte(
      id: 'culte-1',
      titre: 'Culte du dimanche',
      dateHeure: '2026-12-13T09:00',
      lieu: 'Temple Exemple',
      orateur: 'Awa Exemple',
      moderateur: 'Koffi Exemple',
      theme: 'Thème Exemple',
    ),
  ];

  @override
  Future<List<CulteType>> getCulteTypes() async => const [
    CulteType(
      id: 'type-1',
      nom: 'Culte dominical',
      jourSemaine: 0,
      heureDebut: '09:00',
      dureeMinutes: 120,
      lieu: 'Temple Exemple',
    ),
  ];

  @override
  Future<List<EvenementSpecial>> getEvenementsSpeciaux({String? type}) async =>
      const [
        EvenementSpecial(
          id: 'evt-1',
          type: 'conference',
          titre: 'Conférence Exemple',
          dateDebut: '2026-12-20',
          lieu: 'Temple Exemple',
          responsable: 'Awa Exemple',
        ),
      ];

  @override
  Future<List<OrdreCulteItem>> getOrdreCulte(String culteId) async => const [
    OrdreCulteItem(
      id: 'ordre-1',
      culteId: 'culte-1',
      ordre: 1,
      titre: 'Louange Exemple',
      intervenant: 'Awa Exemple',
      dureeMinutes: 30,
    ),
  ];

  @override
  Future<PresenceStats> getPresenceStats({String? from, String? to}) async =>
      const PresenceStats(
        total: 105,
        presents: 100,
        absents: 5,
        excuses: 0,
        parCulte: [],
        parMembre: [],
      );

  @override
  Future<List<Presence>> getPresences({
    String? culteId,
    String? eventId,
    String? memberId,
  }) async => presences;

  @override
  Future<RsvpListe> getRsvpCulte(String culteId) async => const RsvpListe(
    total: 1,
    confirmes: [
      RsvpConfirmation(
        memberId: 'm1',
        membreNom: 'Awa Exemple',
        membreMatricule: 'EX-001',
      ),
    ],
  );

  @override
  Future<Presence> pointerPresence({
    String? matricule,
    String? memberId,
    String? culteId,
    String? eventId,
    String statut = 'present',
    String mode = 'scan_qr',
  }) async {
    pointages++;
    return Presence(
      id: 'p-nouveau',
      culteId: culteId,
      memberId: memberId ?? 'm1',
      statut: statut,
      mode: mode,
      membreNom: 'Awa Exemple',
    );
  }

  @override
  Future<List<CheckinEnfant>> getCheckinsEnfantsJour({String? salle}) async =>
      const [
        CheckinEnfant(
          id: 'check-1',
          enfantMemberId: 'm3',
          parentMemberId: 'm1',
          salle: 'Salle Exemple',
          codeEnfant: 'KIDS-AB12',
          statut: 'IN_CLASS',
          dateCheckin: '2026-12-13',
          enfantNom: 'Enfant Exemple',
          parentNom: 'Awa Exemple',
        ),
      ];

  @override
  Future<SuiviCotisations> getCotisationsSuivi({String? periode}) async =>
      const SuiviCotisations(
        config: CotisationConfig(
          montantFcfa: 1000,
          periodicite: 'mensuelle',
          actif: true,
        ),
        configAbsente: false,
        periode: '2026-12',
        membres: [
          LigneCotisation(
            memberId: 'm1',
            membreNom: 'Awa Exemple',
            membreMatricule: 'EX-001',
            montantDuFcfa: 1000,
            montantPayeFcfa: 1000,
            resteFcfa: 0,
            surplusFcfa: 0,
            statut: 'payee',
          ),
          LigneCotisation(
            memberId: 'm2',
            membreNom: 'Koffi Exemple',
            membreMatricule: 'EX-002',
            montantDuFcfa: 1000,
            montantPayeFcfa: 0,
            resteFcfa: 1000,
            surplusFcfa: 0,
            statut: 'impayee',
          ),
        ],
        totaux: TotauxCotisations(
          totalDuFcfa: 2000,
          totalPayeFcfa: 1000,
          totalResteFcfa: 1000,
          membresPayes: 1,
          membresTotal: 2,
        ),
      );

  @override
  Future<CaisseSolde> getCaisseSolde() async => const CaisseSolde(
    entrees: 50000,
    sorties: 20000,
    solde: 30000,
    mouvements: 2,
  );

  @override
  Future<List<CaisseMouvement>> getCaisseMouvements({String? type}) async {
    final maintenant = DateTime.now();
    return [
      CaisseMouvement(
        id: 'mvt-1',
        type: 'entree',
        montantFcfa: 5000,
        motif: 'Entrée Exemple',
        createdAt: maintenant,
      ),
      CaisseMouvement(
        id: 'mvt-2',
        type: 'sortie',
        montantFcfa: 2000,
        motif: 'Sortie Exemple',
        createdAt: maintenant,
      ),
    ];
  }

  @override
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
  }) async => ContributionPage(
    contributions: [
      Contribution(
        id: 'contrib-1',
        type: 'cotisation',
        amountFcfa: 1000,
        paymentMethod: 'especes',
        status: 'confirme',
        membreNom: 'Awa Exemple',
        createdAt: DateTime.now(),
      ),
    ],
    totaux: const {
      'cotisation': ContributionTotals(totalFcfa: 1000, nombre: 1),
    },
  );

  @override
  Future<List<CompteBancaire>> getComptesBancaires() async => const [
    CompteBancaire(
      id: 'compte-1',
      banque: 'Banque Exemple',
      type: 'banque',
      devise: 'FCFA',
      actif: true,
    ),
  ];

  @override
  Future<Rapprochement> getRapprochement({int? annee, int? mois}) async =>
      const Rapprochement(
        annee: 2026,
        mois: 12,
        periode: '2026-12',
        canaux: [],
        nonVentile: LigneRapprochement(
          canal: 'especes',
          entreesConfirmeesFcfa: 0,
          sortiesPayeesFcfa: 0,
          attenduFcfa: 0,
          caisseEntreesFcfa: 0,
          caisseSortiesFcfa: 0,
          caisseNetFcfa: 0,
          ecartFcfa: 0,
          alerte: false,
        ),
        totaux: TotauxRapprochement(
          entreesConfirmeesFcfa: 0,
          sortiesPayeesFcfa: 0,
          attenduFcfa: 0,
          caisseNetFcfa: 0,
          ecartFcfa: 0,
        ),
      );

  @override
  Future<List<ClotureCaisse>> getCloturesCaisse() async => const [];

  @override
  Future<List<Depense>> getDepenses({String? statut}) async => const [
    Depense(
      id: 'dep-1',
      montantFcfa: 3000,
      motif: 'Dépense Exemple',
      statut: 'soumise',
      dateDepense: '2026-12-01',
      reference: 'DEP-2026-0001',
    ),
  ];

  @override
  Future<List<PosteBudgetaire>> getPostesBudgetaires({
    String? categorie,
  }) async => const [
    PosteBudgetaire(id: 'poste-1', nom: 'Poste Exemple', categorie: 'depense'),
  ];

  @override
  Future<List<Budget>> getBudgets({int? annee}) async => const [
    Budget(
      id: 'budget-1',
      posteId: 'poste-1',
      annee: 2026,
      montantPrevu: 100000,
    ),
  ];

  @override
  Future<List<CategorieDepense>> getCategoriesDepenses() async => const [];

  @override
  Future<List<Departement>> getDepartements() async => const [
    Departement(id: 'dept-1', nom: 'Département Exemple'),
  ];

  @override
  Future<SuiviMensuel> getSuiviMensuel({
    required int annee,
    required int mois,
  }) async => SuiviMensuel(
    annee: annee,
    mois: mois,
    parCategories: const [],
    parPostes: const [
      SuiviMensuelLigne(
        posteId: 'poste-1',
        poste: 'Poste Exemple',
        prevuFcfa: 10000,
        reelFcfa: 3000,
        budgetDefini: true,
      ),
    ],
    totalPrevuFcfa: 10000,
    totalReelFcfa: 3000,
  );

  @override
  Future<List<BudgetMensuel>> getBudgetsMensuels({
    int? annee,
    int? mois,
    String? posteId,
  }) async => [
    BudgetMensuel(
      id: 'bm-1',
      posteId: 'poste-1',
      annee: annee ?? 2026,
      mois: mois ?? 12,
      montantPrevu: 10000,
    ),
  ];

  @override
  Future<List<BudgetDepartement>> getBudgetsDepartements({
    int? annee,
    int? mois,
    String? departementId,
  }) async => [
    BudgetDepartement(
      id: 'bd-1',
      departementId: 'dept-1',
      departementNom: 'Département Exemple',
      annee: annee ?? 2026,
      mois: mois ?? 12,
      montantPrevu: 8000,
    ),
  ];

  @override
  Future<SuiviDepartements> getSuiviDepartements({
    required int annee,
    required int mois,
  }) async => SuiviDepartements(
    annee: annee,
    mois: mois,
    parDepartements: const [
      LigneSuiviDepartement(
        departementId: 'dept-1',
        departement: 'Département Exemple',
        prevuFcfa: 8000,
        reelFcfa: 3000,
        ecartFcfa: 5000,
        depasse: false,
        budgetDefini: true,
      ),
    ],
    sansDepartement: const TotalSansDepartement(
      prevuFcfa: 0,
      reelFcfa: 0,
      ecartFcfa: 0,
    ),
    totalPrevuFcfa: 8000,
    totalReelFcfa: 3000,
  );

  @override
  Future<EtatsSycebnl> getDonneesSycebnl({required int annee}) async =>
      EtatsSycebnl(
        annee: annee,
        produitsExploitation: 50000,
        chargesExploitation: 20000,
        produitsFinanciers: 0,
        chargesFinancieres: 0,
        actifImmobilise: 0,
        actifCirculant: 0,
        tresorerieActif: 30000,
        fondsPropres: 30000,
        dettes: 0,
        tresoreriePassif: 0,
        notesRedigees: 0,
        montantsRattaches: 0,
      );
}

class _EtatFaux extends AppState {
  _EtatFaux(this._api, {required this.eglise, this.lectureSeuleFausse = false});

  final ApiService _api;
  final Church eglise;
  final bool lectureSeuleFausse;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  String get roleLabel => 'Admin d’église';

  @override
  bool get isAdmin => true;

  @override
  bool get lectureSeule => lectureSeuleFausse;

  @override
  bool get canManageMembers => !lectureSeuleFausse;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => !lectureSeuleFausse;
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

Future<_ApiLot4> _connecter(WidgetTester tester) async {
  final api = _ApiLot4();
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
  _ApiLot4 api, {
  Church eglise = _mere,
  bool lectureSeule = false,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(
            api,
            eglise: eglise,
            lectureSeuleFausse: lectureSeule,
          ),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.theme,
        home: KeyedSubtree(key: UniqueKey(), child: ecran),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder get _scrollVertical => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

void _controle(WidgetTester tester) {
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('mère 390 px, cultes segments, liste et détail', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(), api);

    for (final libelle in ['Cultes', 'Présences', 'Enfants']) {
      expect(find.text(libelle), findsWidgets);
    }
    expect(find.text('1 culte'), findsOneWidget);
    expect(find.text('Culte du dimanche'), findsOneWidget);
    expect(find.textContaining('Modérateur : Koffi Exemple'), findsOneWidget);
    expect(find.byTooltip('Nouveau culte'), findsOneWidget);
    expect(find.byType(BoutonPointsSecondaire), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    _controle(tester);

    await tester.scrollUntilVisible(
      find.text('Types de cultes'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Culte dominical'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Événements spéciaux'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Conférence Exemple'), findsOneWidget);
    _controle(tester);

    await tester.scrollUntilVisible(
      find.text('Culte du dimanche'),
      -300,
      scrollable: _scrollVertical.first,
    );
    await tester.tap(find.text('Culte du dimanche'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Programme'), findsOneWidget);
    expect(find.textContaining('Louange Exemple'), findsOneWidget);
    expect(find.text('Modérateur : Koffi Exemple'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Participants pointés'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('105 participants'), findsOneWidget);
    expect(find.byTooltip('Ajouter un élément'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('présences, recherche membre, compte et pagination 100', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(segmentInitial: 1), api);

    expect(find.text('Pointages'), findsOneWidget);
    expect(find.text('105'), findsOneWidget);
    expect(find.byTooltip('Scanner une carte'), findsOneWidget);
    expect(find.byType(BoutonPrincipalBas), findsOneWidget);
    expect(find.text('Pointer'), findsOneWidget);
    _controle(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Rechercher un membre'),
      'Awa',
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('1 membre'),
      200,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('1 membre'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsWidgets);
    _controle(tester);

    await tester.scrollUntilVisible(
      find.byType(FiltreDeroulantMaquette<String?>).first,
      -300,
      scrollable: _scrollVertical.first,
    );
    await tester.tap(find.byType(FiltreDeroulantMaquette<String?>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Culte du dimanche').last);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.scrollUntilVisible(
      find.text('Confirmations « Je serai présent »'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Confirmations « Je serai présent »'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Présences du culte'),
      300,
      scrollable: _scrollVertical.first,
    );
    await tester.pump();
    expect(find.text('105 présences'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Affichage 100 sur 105'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Afficher plus'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('enfants, check-in dans Cultes segment Enfants', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(segmentInitial: 2), api);

    expect(find.text('1. QR parent'), findsOneWidget);
    expect(find.text('2. QR enfant'), findsOneWidget);
    expect(find.text('Choisir le parent'), findsOneWidget);
    expect(find.text('Choisir l’enfant'), findsOneWidget);
    expect(find.byType(BoutonPrincipalBas), findsOneWidget);
    expect(find.text('Enregistrer l’arrivée'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Présents du jour'),
      300,
      scrollable: _scrollVertical.first,
    );
    await tester.pump();
    expect(find.textContaining('Enfant Exemple'), findsOneWidget);
    expect(find.textContaining('1 enfant enregistré'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('mère 390 px, finances cinq sections', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const FinancesScreen(), api);

    for (final libelle in ['Vue', 'SYCEBNL']) {
      expect(find.text(libelle), findsOneWidget);
    }
    for (final libelle in ['Cotisations', 'Caisse', 'Dépenses']) {
      expect(find.text(libelle), findsWidgets);
    }
    expect(find.text('Cotisations du mois'), findsOneWidget);
    expect(find.text('Contributions'), findsOneWidget);
    expect(find.text('Écritures'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.byTooltip('Ajouter'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Outils et suivis'),
      300,
      scrollable: _scrollVertical.first,
    );
    // Campagnes débranchées au lot 5.
    expect(find.text('Campagnes de collecte'), findsNothing);
    await tester.tap(find.text('Voir les outils'));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Rapport financier').first,
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Finances des annexes'), findsNothing);
    expect(find.text('Transparence financière'), findsNothing);
    expect(find.text('Attestations annuelles'), findsNothing);
    expect(find.text('Promesses de don'), findsOneWidget);
    expect(find.text('Dons en nature'), findsOneWidget);
    expect(find.text('Budget & caisse'), findsNothing);
    _controle(tester);

    await tester.scrollUntilVisible(
      find.text('Cotisations').first,
      -300,
      scrollable: _scrollVertical.first,
    );
    await tester.tap(find.text('Cotisations').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Montant fixé par l’église'), findsOneWidget);
    expect(find.text('Par membre'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsOneWidget);
    expect(find.byTooltip('Nouvelle cotisation'), findsOneWidget);
    _controle(tester);

    await tester.tap(find.text('Caisse').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Solde de caisse'), findsOneWidget);
    expect(find.text('Comptes'), findsOneWidget);
    expect(find.text('Rapprochement'), findsOneWidget);
    expect(find.text('Clôture de période'), findsOneWidget);
    expect(find.text('Reçus numérotés'), findsOneWidget);
    expect(find.byTooltip('Nouveau mouvement'), findsOneWidget);
    _controle(tester);

    await tester.ensureVisible(find.text('Dépenses').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dépenses').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Dépense Exemple'), findsOneWidget);
    expect(find.byTooltip('Nouvelle dépense'), findsOneWidget);
    expect(find.byTooltip('Plus d’actions'), findsNWidgets(2));
    await tester.scrollUntilVisible(
      find.text('Suivi mensuel du budget'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Suivi par poste'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Budgets des départements'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Département Exemple'), findsWidgets);
    _controle(tester);

    await tester.tap(find.text('SYCEBNL'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.scrollUntilVisible(
      find.text('Cadre de l’export'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Cadre de l’export'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Dépôt SYCEBNL'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Dépôt SYCEBNL'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Registres SYCEBNL'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Registres SYCEBNL'), findsOneWidget);
    expect(find.byType(BoutonPrincipalBas), findsOneWidget);
    await tester.tap(find.text('Générer mes états financiers'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.scrollUntilVisible(
      find.text('Bilan'),
      300,
      scrollable: _scrollVertical.first,
    );
    await tester.scrollUntilVisible(
      find.text('Compte de résultat'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Compte de résultat'), findsWidgets);
    _controle(tester);
  });

  testWidgets('annexe 390 px, finances propres, sans annexes', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const FinancesScreen(), api, eglise: _annexe);
    expect(find.text('Vue'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Outils et suivis'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Finances des annexes'), findsNothing);
    _controle(tester);

    await _pomper(tester, const CultesScreen(), api, eglise: _annexe);
    expect(find.text('Culte du dimanche'), findsOneWidget);
    expect(find.byTooltip('Nouveau culte'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('lecture seule, écritures bloquées cultes et finances', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(), api, lectureSeule: true);
    expect(find.byTooltip('Nouveau culte'), findsNothing);
    _controle(tester);

    await _pomper(
      tester,
      const CultesScreen(segmentInitial: 1),
      api,
      lectureSeule: true,
    );
    await tester.scrollUntilVisible(
      find.textContaining('Lecture seule'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    expect(find.byType(BoutonPrincipalBas), findsNothing);
    expect(find.byTooltip('Scanner une carte'), findsNothing);
    _controle(tester);

    await _pomper(tester, const FinancesScreen(), api, lectureSeule: true);
    expect(find.byTooltip('Ajouter'), findsNothing);
    await tester.tap(find.text('Dépenses').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byTooltip('Nouvelle dépense'), findsNothing);
    expect(find.byTooltip('Plus d’actions'), findsNothing);
    _controle(tester);
  });
}
