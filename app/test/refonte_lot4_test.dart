import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/checkin_enfant.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/maquette/cultes_maquette.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/models/enfants.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/presences.dart';
import 'package:esystem_church/models/rsvp.dart';
import 'package:esystem_church/models/sycebnl.dart';
import 'package:esystem_church/models/us_restantes.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/enfants_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 4, aligné maquette Cultes.
/// Segments Culte Présences Visiteurs, carte prochain culte,
/// programme, interrupteurs, Scanner collé, Écodim et Radar.
/// Finances gardées, 390 px, mère et annexe. EXEMPLE seulement.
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
        statut: i % 3 == 1 ? 'absent' : 'present',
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

  final List<Visiteur> visiteurs = [
    const Visiteur(
      id: 'visiteur-1',
      nom: 'Visiteur Exemple',
      dateVenue: '2026-12-13',
      telephone: '0700000000',
      statut: 'nouveau',
      lieuHabitation: 'Abidjan Exemple',
      culteId: 'culte-1',
    ),
  ];

  @override
  Future<List<Culte>> getCultes() async {
    final jour = DateTime.now().add(const Duration(days: 7));
    String deux(int v) => v.toString().padLeft(2, '0');
    final date = '${jour.year}-${deux(jour.month)}-${deux(jour.day)}';
    return [
      Culte(
        id: 'culte-1',
        titre: 'Culte du dimanche',
        dateHeure: '${date}T09:00',
        dateHeureFin: '${date}T11:00',
        lieu: 'Temple Exemple',
        orateur: 'Awa Exemple',
        dirigeant: 'Koffi Exemple',
        theme: 'Thème Exemple',
      ),
    ];
  }

  @override
  Future<List<Visiteur>> getVisiteurs({
    String? statut,
    int? limit,
    String? culteId,
  }) async =>
      visiteurs.where((v) => culteId == null || v.culteId == culteId).toList();

  @override
  Future<Visiteur> createVisiteur({
    required String nom,
    String? dateVenue,
    String? telephone,
    String? email,
    String? moyenContact,
    String? lieuHabitation,
    bool? salue,
    String? suivi,
    String? responsableMemberId,
    String? culteId,
  }) async {
    final visiteur = Visiteur(
      id: 'visiteur-${visiteurs.length + 1}',
      nom: nom,
      dateVenue: dateVenue ?? '',
      telephone: telephone,
      statut: 'nouveau',
      lieuHabitation: lieuHabitation,
      suivi: suivi ?? 'aucun',
      culteId: culteId,
    );
    visiteurs.add(visiteur);
    return visiteur;
  }

  @override
  Future<List<EnfantEcodim>> getEnfantsEcodim() async => const [
    EnfantEcodim(
      id: 'enfant-1',
      nom: 'Enfant Exemple',
      classe: '4 à 6 ans',
      parentNom: 'Awa Exemple',
      present: true,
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
  Future<List<OrdreCulteItem>> getOrdreCulte(String culteId) async => [
    const OrdreCulteItem(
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
  testWidgets('mère 390 px, cultes maquette, carte programme détail', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(), api);

    expect(find.text('Cultes'), findsOneWidget);
    expect(find.text('Culte'), findsWidgets);
    for (final libelle in ['Présences', 'Visiteurs']) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.text('Enfants'), findsNothing);
    expect(find.byType(CarteProchainCulte), findsOneWidget);
    expect(find.text('PROCHAIN CULTE'), findsOneWidget);
    expect(find.text('DERNIER CULTE'), findsNothing);
    // Carte et liste montrent le même culte, doublon voulu.
    expect(find.text('Culte du dimanche'), findsNWidgets(2));
    expect(find.text('Koffi Exemple'), findsWidgets);
    expect(find.text('Programme'), findsNothing);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Affichés'), findsOneWidget);
    expect(find.byTooltip('Programmer un culte'), findsOneWidget);
    expect(find.byTooltip('Nouveau culte'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Types de cultes'), findsNothing);
    expect(find.text('Événements spéciaux'), findsNothing);
    _controle(tester);

    await tester.tap(find.byType(CarteProchainCulte));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Détail'), findsOneWidget);
    expect(find.text('Culte du dimanche'), findsOneWidget);
    for (final libelle in [
      'Date',
      'Horaire',
      'Début',
      'Fin',
      'Programmation',
      'Lieu',
      'Thème',
      'Orateur',
      'Dirigeant',
    ]) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    expect(find.text('09:00 à 11:00'), findsOneWidget);
    expect(find.text('Daté'), findsOneWidget);
    expect(find.text('Temple Exemple'), findsOneWidget);
    expect(find.text('Thème Exemple'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsWidgets);
    expect(find.text('Koffi Exemple'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('Louange Exemple'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Programme'), findsOneWidget);
    expect(find.textContaining('Louange Exemple'), findsOneWidget);
    // Défilement par pas fixes : le geste de scrollUntilVisible
    // lance un fling qui saute par dessus le titre, la liste des
    // 105 participants étant très haute. Le dernier Scrollable
    // est celui du détail, le premier est l'écran Cultes dessous.
    final position =
        tester.state<ScrollableState>(_scrollVertical.last).position;
    // Le titre n'est construit que dans une fenêtre de
    // défilement étroite, avant la très haute liste des
    // participants. Position fixe dans cette fenêtre.
    position.jumpTo(400);
    await tester.pump();
    expect(find.text('Participants pointés'), findsOneWidget);
    expect(find.text('Participant Exemple 0'), findsOneWidget);
    expect(find.text('Ajouter un élément'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('présences maquette, filtre interrupteurs Scanner collé', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(segmentInitial: 1), api);

    expect(find.text('Présences'), findsWidgets);
    for (final libelle in ['Culte', 'Présences', 'Visiteurs']) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    expect(find.text('Pointages'), findsNothing);
    expect(find.text('EX-001'), findsNothing);
    expect(find.text('EX-002'), findsNothing);
    expect(
      find.byType(PaireFiltresDeroulantsMaquette<String, String?>),
      findsOneWidget,
    );
    expect(find.text('Filtrer'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsOneWidget);
    expect(find.text('Koffi Exemple'), findsOneWidget);
    expect(find.text('Enfant Exemple'), findsOneWidget);
    expect(find.text('Présent'), findsNWidgets(2));
    expect(find.text('Absent'), findsOneWidget);
    expect(find.byType(InterrupteurPresence), findsNWidgets(3));
    expect(find.text('Scanner'), findsOneWidget);
    final basScanner = tester.getBottomLeft(find.text('Scanner')).dy;
    expect(basScanner, greaterThan(650));
    _controle(tester);

    // Filtre Présents, puis Absents, puis Tous.
    await tester.tap(find.text('Filtrer'));
    await tester.pumpAndSettle();
    for (final libelle in ['Présents', 'Absents', 'Restants']) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    await tester.tap(find.text('Présents').last);
    await tester.pumpAndSettle();
    expect(find.text('Koffi Exemple'), findsNothing);
    expect(find.byType(InterrupteurPresence), findsNWidgets(2));

    await tester.tap(find.text('Filtrer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absents').last);
    await tester.pumpAndSettle();
    expect(find.text('Koffi Exemple'), findsOneWidget);
    expect(find.text('Awa Exemple'), findsNothing);
    expect(find.byType(InterrupteurPresence), findsOneWidget);

    // Interrupteur absent, pointage réel par le faux service.
    await tester.tap(find.byType(InterrupteurPresence));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(api.pointages, 1);
    expect(find.text('Aucun membre'), findsOneWidget);

    await tester.tap(find.byTooltip('Retirer le filtre Absents'));
    await tester.pumpAndSettle();
    expect(find.text('Présent'), findsNWidgets(3));
    expect(find.text('Scanner'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('visiteurs maquette, formulaire et liste du culte', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(segmentInitial: 2), api);

    expect(find.text('Visiteurs'), findsWidgets);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('À saluer'), findsWidgets);
    expect(find.text('Visiteur Exemple'), findsOneWidget);
    expect(find.text('Nom du visiteur'), findsNothing);
    _controle(tester);

    await tester.tap(find.byTooltip('Ajouter le visiteur'));
    await tester.pumpAndSettle();
    for (final libelle in ['Nom du visiteur', 'Contact', "Lieu d'habitation"]) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    final champs = find.byType(TextField);
    await tester.enterText(champs.at(1), 'Nouveau Visiteur');
    await tester.enterText(champs.at(2), '0711111111');
    await tester.enterText(champs.at(3), 'Cocody Exemple');
    await tester.ensureVisible(find.text('Ajouter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(api.visiteurs.length, 2);
    expect(api.visiteurs.last.nom, 'Nouveau Visiteur');
    expect(api.visiteurs.last.telephone, '0711111111');
    expect(api.visiteurs.last.lieuHabitation, 'Cocody Exemple');
    expect(api.visiteurs.last.culteId, 'culte-1');
    await tester.scrollUntilVisible(
      find.text('Nouveau Visiteur'),
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('Nouveau Visiteur'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('Écodim maquette, classes, porte Scanner enfant', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const EnfantsScreen(), api);

    expect(find.text('Écodim'), findsWidgets);
    expect(find.text('Enfants & jeunesse'), findsNothing);
    expect(find.byTooltip('Ajouter un enfant'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('4 à 6 ans').first,
      300,
      scrollable: _scrollVertical.first,
    );
    expect(find.text('4 à 6 ans'), findsWidgets);
    expect(find.text('Enfant Exemple'), findsOneWidget);
    _controle(tester);

    // Porte secondaire, menu Plus d'actions, sans ouvrir la caméra.
    // Bouton entête, le plus haut des Plus d'actions.
    final boutons = find.byTooltip('Plus d’actions');
    var indexEntete = 0;
    var haut = double.infinity;
    for (var i = 0; i < boutons.evaluate().length; i++) {
      final dy = tester.getTopLeft(boutons.at(i)).dy;
      if (dy < haut) {
        haut = dy;
        indexEntete = i;
      }
    }
    await tester.ensureVisible(boutons.at(indexEntete));
    await tester.pumpAndSettle();
    await tester.tap(boutons.at(indexEntete));
    await tester.pumpAndSettle();
    expect(find.text('Scanner enfant'), findsOneWidget);
    expect(find.text('Inscrire un membre'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    _controle(tester);
  });

  testWidgets('Radar maquette, segments Parcours Visite Accompagnement', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const PastoralScreen(), api);

    expect(find.text('Radar'), findsWidgets);
    for (final libelle in ['Parcours', 'Visite', 'Accompagnement']) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    await tester.tap(find.text('Parcours').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accompagnement').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visite').first);
    await tester.pumpAndSettle();
    _controle(tester);
  });

  testWidgets('mère 390 px, finances quatre sections', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const FinancesScreen(), api);

    for (final libelle in ['Historique', 'Caisse', 'Dépenses', 'Rapports']) {
      expect(find.text(libelle), findsWidgets);
    }
    expect(find.text('Vue'), findsNothing);
    expect(find.text('Cotisations'), findsWidgets);
    await tester.tap(find.text('Historique'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Contributions'), findsOneWidget);
    expect(find.text('Écritures'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.byTooltip('Enregistrer une contribution'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Outils et suivis'), findsNothing);
    expect(find.text('Voir les outils'), findsNothing);
    // Campagnes débranchées au lot 5.
    expect(find.text('Campagnes de collecte'), findsNothing);
    expect(find.text('Finances des annexes'), findsNothing);
    expect(find.text('Transparence financière'), findsNothing);
    expect(find.text('Attestations annuelles'), findsNothing);
    expect(find.text('Promesses de don'), findsNothing);
    expect(find.text('Dons en nature'), findsNothing);
    expect(find.text('Budget & caisse'), findsNothing);
    _controle(tester);

    await tester.tap(find.text('Caisse').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Solde'), findsOneWidget);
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
    expect(find.text('Dépenses par catégorie'), findsOneWidget);
    expect(find.text('Dépense Exemple'), findsOneWidget);
    expect(find.byTooltip('Nouvelle dépense'), findsNothing);
    expect(find.text('Nouvelle dépense'), findsOneWidget);
    expect(find.byTooltip('Plus d’actions'), findsNWidgets(3));
    expect(find.text('Budget'), findsNothing);
    expect(find.text('Suivi par poste'), findsNothing);
    expect(find.text('Exports'), findsNothing);
    _controle(tester);

    await tester.ensureVisible(find.text('Rapports').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapports').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Modèle de rapport'), findsOneWidget);
    expect(find.textContaining('Exercice'), findsWidgets);
    // Année cliquable, sélection immédiate, mois combiné.
    final anneePassee = '${DateTime.now().year - 1}';
    await tester.ensureVisible(find.text(anneePassee).first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(anneePassee).first);
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsWidgets);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.textContaining('Exercice $anneePassee'), findsWidgets);
    await tester.ensureVisible(find.text('Jan').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Jan').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Cadre de l’export'), findsNothing);
    for (
      var i = 0;
      i < 8 && find.text('Dépôt SYCEBNL').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Dépôt SYCEBNL'), findsOneWidget);
    for (
      var i = 0;
      i < 8 && find.text('Registres SYCEBNL').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Registres SYCEBNL'), findsOneWidget);
    expect(find.text('Générer mes états financiers'), findsNothing);
    expect(find.text('États financiers'), findsNothing);
    expect(find.text('Bilan'), findsNothing);
    expect(find.text('Compte de résultat'), findsNothing);
    expect(find.byTooltip('Envoyer par mail'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('annexe 390 px, finances propres, sans annexes', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const FinancesScreen(), api, eglise: _annexe);
    expect(find.text('Rapports'), findsOneWidget);
    expect(find.text('Outils et suivis'), findsNothing);
    expect(find.text('Finances des annexes'), findsNothing);
    _controle(tester);

    await _pomper(tester, const CultesScreen(), api, eglise: _annexe);
    // Carte et liste, même culte en double voulu.
    expect(find.text('Culte du dimanche'), findsNWidgets(2));
    expect(find.byType(CarteProchainCulte), findsOneWidget);
    expect(find.text('Programme'), findsNothing);
    expect(find.byTooltip('Programmer un culte'), findsOneWidget);
    _controle(tester);
  });

  testWidgets('lecture seule, écritures bloquées cultes et finances', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const CultesScreen(), api, lectureSeule: true);
    expect(find.byTooltip('Programmer un culte'), findsNothing);
    expect(find.byType(CarteProchainCulte), findsOneWidget);
    expect(find.text('Programme'), findsNothing);
    _controle(tester);

    await _pomper(
      tester,
      const CultesScreen(segmentInitial: 1),
      api,
      lectureSeule: true,
    );
    expect(find.text('Filtrer'), findsOneWidget);
    expect(find.text('Pointages'), findsNothing);
    expect(find.text('Scanner'), findsNothing);
    expect(find.text('Scanner'), findsNothing);
    expect(find.byType(InterrupteurPresence), findsNothing);
    expect(find.text('Awa Exemple'), findsOneWidget);
    _controle(tester);

    await _pomper(tester, const FinancesScreen(), api, lectureSeule: true);
    expect(find.byTooltip('Ajouter'), findsNothing);
    await tester.tap(find.text('Dépenses').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byTooltip('Nouvelle dépense'), findsNothing);
    // Imprimer seul rangé en trois points, aucune écriture.
    expect(find.byTooltip('Plus d’actions'), findsOneWidget);
    _controle(tester);
  });
}
