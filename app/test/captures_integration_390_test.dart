import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/sycebnl.dart';
import 'package:esystem_church/maquette/maquette.dart';
import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/models/quiz_biblique.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/annexe_detail_screen.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/contribution_form_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/nouvelle_depense_screen.dart';
import 'package:esystem_church/screens/receipt_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/mon_eglise_identite_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/enfants_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/screens/visiteur_public_screen.dart';
import 'package:esystem_church/screens/quiz_biblique_screen.dart';
import 'package:esystem_church/screens/rattachements_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Captures d'intégration maquette exacte, 390 par 844.
/// Accueil, annexe, membre, menu, membres, finances, bible,
/// entrée plateforme, messagerie, fiche. Données maquette seulement.
class _Etat extends AppState {
  _Etat(this._api, {required this.admin, this.superAdmin = false});

  final ApiService _api;
  final bool admin;
  final bool superAdmin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné',
    email: 'awa@test.ci',
  );

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => admin;

  @override
  bool get canManageMembers => admin;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  bool get isPlateforme => superAdmin;

  @override
  String? get role =>
      superAdmin ? 'super_admin' : (admin ? 'admin_eglise' : 'membre');
}

Future<FauxApiService> _api(WidgetTester tester, String email) async {
  final api = ApiBibleMemoire();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _capture(
  WidgetTester tester,
  Widget ecran,
  _Etat etat,
  String nom, {
  String? toucher,
  String? toucherCle,
  bool golden = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  if (toucherCle != null) {
    await tester.tap(find.byKey(ValueKey(toucherCle)));
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1200)),
    );
    await tester.pump(const Duration(seconds: 2));
  }
  if (toucher != null) {
    await tester.tap(find.text(toucher).first);
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1200)),
    );
    await tester.pump(const Duration(seconds: 2));
  }
  expect(tester.takeException(), isNull, reason: nom);
  if (golden) {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_$nom.png'),
    );
  } else {
    // Fond blanc pur, golden binaire non poussable connecteur.
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor,
      const Color(0xFFFFFFFF),
    );
  }
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

/// Bible en mémoire pour capture et test, aucun asset chargé.
/// Canon court, Genèse 1:1 réel Louis Segond.
class ApiBibleMemoire extends FauxApiService {
  ApiBibleMemoire() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-exemple',
        'nom': 'Temple Shalom',
        'nom_complet': 'Ministère Grâce Divine',
        'ville': 'Cocody',
        'commune': 'Cocody',
        'pays': 'CI',
        'code': 'ESC-0001',
        'code_fidele': 'ESC-F-0001',
        'statut': 'active',
        'annexes': 4,
        'membres_actifs': 320,
        'abonnement_statut': 'actif',
        'jours_restants': 214,
      },
    ];
    supportPlateformeTest = [
      {
        'id': 'support-exemple',
        'eglise_nom': 'Temple Shalom',
        'eglise_code': 'ESC-0001',
        'demandeur_nom': 'Awa Koné',
        'sujet': 'Abonnement',
        'message': 'Question EXEMPLE',
        'statut': 'ouverte',
        'created_at': '2026-12-14T10:00:00Z',
      },
    ];
    facturesAbonnement = [
      {
        'numero': 'FAC-EXEMPLE-1',
        'duree_annees': 1,
        'statut': 'payee',
        'montant_fcfa': 200000,
        'created_at': '2026-12-01T00:00:00Z',
      },
    ];
    visiteurPublicTest = {
      'eglise': {
        'nom': 'Temple Shalom',
        'ville': 'Cocody',
        'pays': 'CI',
        'code': 'ESC-0001',
      },
      'activites': [
        {
          'id': 'activite-exemple',
          'titre': 'Culte EXEMPLE',
          'date_heure': '2026-12-20T09:00:00',
          'lieu': 'Temple Shalom',
          'responsable': 'Équipe EXEMPLE',
          'statut': 'publié',
          'visibilite': 'public',
        },
      ],
      'calendrier': [
        {
          'id': 'activite-exemple',
          'titre': 'Culte EXEMPLE',
          'date_heure': '2026-12-20T09:00:00',
          'statut': 'publié',
          'visibilite': 'public',
        },
      ],
      'enseignements': [
        {
          'id': 'enseignement-exemple',
          'titre': 'Enseignement EXEMPLE',
          'orateur': 'Orateur EXEMPLE',
          'date_predication': '2026-12-13',
          'duree_secondes': 2520,
          'statut': 'publie',
          'visibilite': 'public',
          'a_audio': true,
        },
      ],
    };
  }

  static const _canon = <LivreBible>[
    LivreBible(code: 'GEN', nom: 'Genèse', testament: 'ancien', chapitres: 50),
    LivreBible(
      code: 'PSA',
      nom: 'Psaumes',
      testament: 'ancien',
      chapitres: 150,
    ),
    LivreBible(
      code: 'PRO',
      nom: 'Proverbes',
      testament: 'ancien',
      chapitres: 31,
    ),
    LivreBible(
      code: 'MAT',
      nom: 'Matthieu',
      testament: 'nouveau',
      chapitres: 28,
    ),
    LivreBible(code: 'JHN', nom: 'Jean', testament: 'nouveau', chapitres: 21),
  ];

  @override
  Future<List<VersionBible>> getVersionsBible() async => const [
    VersionBible(
      id: 'lsg1910',
      nom: 'Louis Segond 1910',
      langue: 'fr',
      livres: 66,
      versets: 31170,
    ),
    VersionBible(
      id: 'kjv',
      nom: 'King James Version',
      langue: 'en',
      livres: 66,
      versets: 31102,
    ),
  ];

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async =>
      List.unmodifiable(_canon);

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async {
    final livre = _canon.firstWhere((l) => l.code == code,
        orElse: () => _canon.first);
    return ChapitreBible(
      livre: livre.nom,
      code: code,
      chapitre: chapitre,
      chapitres: livre.chapitres,
      versets: const [
        VersetBible(
          numero: 1,
          texte: 'Au commencement, Dieu créa les cieux et la terre.',
        ),
      ],
    );
  }

  @override
  Future<AnnexeDetail> getAnnexeDetail(String id) async => const AnnexeDetail(
    id: 'annexe-nord',
    code: 'ESC-3M8R',
    name: 'Annexe Nord',
    city: 'Abobo',
    status: 'active',
    membresActifs: 118,
    nombreContributions: 42,
    totalFcfa: 336000,
    depensesFcfa: 0,
    cultes: 18,
    presences: 96,
    annonces: 3,
    modules: [],
  );

  @override
  Future<AnnexeFinances> getAnnexeFinances(
    String id, {
    int limit = 20,
    int contributionsOffset = 0,
    int depensesOffset = 0,
  }) async => const AnnexeFinances(
    soldeCaisseFcfa: 412000,
    entreesCaisseFcfa: 336000,
    sortiesCaisseFcfa: 0,
    nombreMouvementsCaisse: 42,
    totalContributionsConfirmeesFcfa: 336000,
    nombreContributionsConfirmees: 42,
    depensesPayeesFcfa: 0,
    nombreDepensesPayees: 0,
    depensesContributionsConfirmeesFcfa: 0,
    totalDepensesFcfa: 0,
    dimesFcfa: 240000,
    offrandesFcfa: 96000,
    contributionsRecentes: [],
    contributionsTotal: 0,
    depensesRecentes: [],
    depensesTotal: 0,
  );

  @override
  Future<AnnexeMembresPage> getAnnexeMembres(
    String id, {
    String? q,
    int limit = 50,
    int offset = 0,
  }) async => const AnnexeMembresPage(membres: [], total: 118);

  @override
  Future<List<Annexe>> getAnnexes({String? q}) async => const [
    Annexe(
      egliseId: 'annexe-nord',
      egliseNom: 'Annexe Nord',
      egliseCode: 'ESC-3M8R',
      egliseVille: 'Abobo',
      egliseStatut: 'active',
      membresActifs: 118,
      nombreContributions: 42,
      totalFcfa: 336000,
    ),
    Annexe(
      egliseId: 'annexe-sud',
      egliseNom: 'Annexe Sud',
      egliseCode: 'ESC-5T1N',
      egliseVille: 'Port-Bouët',
      egliseStatut: 'active',
      membresActifs: 86,
      nombreContributions: 30,
      totalFcfa: 240000,
    ),
    Annexe(
      egliseId: 'annexe-est',
      egliseNom: 'Annexe Est',
      egliseCode: 'ESC-9B4K',
      egliseVille: 'Bingerville',
      egliseStatut: 'active',
      membresActifs: 64,
      nombreContributions: 22,
      totalFcfa: 179000,
    ),
    Annexe(
      egliseId: 'annexe-ouest',
      egliseNom: 'Annexe Ouest',
      egliseCode: 'ESC-2R7D',
      egliseVille: 'Yopougon',
      egliseStatut: 'active',
      membresActifs: 52,
      nombreContributions: 18,
      totalFcfa: 135000,
    ),
  ];

  @override
  Future<RattachementsResult> getRattachements() async =>
      const RattachementsResult(recues: [], emises: []);

  @override
  Future<List<ConversationMessagerie>> getConversationsMessagerie() async => [
    ConversationMessagerie(
      id: 'conversation-awa',
      type: 'directe',
      title: 'Awa Koné',
      lastMessageAt: DateTime(2026, 12, 13, 18, 42),
      dernierMessage: 'Merci, à dimanche.',
      nonLus: 2,
    ),
    ConversationMessagerie(
      id: 'conversation-louange',
      type: 'groupe',
      title: 'Louange',
      lastMessageAt: DateTime(2026, 12, 13, 17, 15),
      dernierMessage: 'Répétition samedi à 16 h.',
    ),
  ];

  @override
  Future<List<MessageMessagerie>> getMessagesConversation(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async => const [];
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
  Future<Contribution> getReceipt(String id) async => Contribution(
    id: id,
    type: 'cotisation',
    amountFcfa: 1000,
    paymentMethod: 'especes',
    status: 'confirme',
    membreNom: 'Awa Exemple',
    membreMatricule: 'EX-001',
    recuNumero: 'REC-2026-0001',
    egliseNom: 'Ministère Grâce Divine',
    egliseCode: 'ESC-0001',
    dateContribution: '2026-12-14',
    lieuCollecte: 'culte',
    createdAt: DateTime(2026, 12, 14, 10),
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
    final maintenant = DateTime(2026, 12, 14, 10);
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
    String? from,
    String? to,
    bool toutesPages = false,
  }) async => ContributionPage(
    contributions: [
      Contribution(
        id: 'contrib-1',
        type: 'cotisation',
        amountFcfa: 1000,
        paymentMethod: 'especes',
        status: 'confirme',
        membreNom: 'Awa Exemple',
        dateContribution: '2026-12-14',
        lieuCollecte: 'culte',
        createdAt: DateTime(2026, 12, 14, 10),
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

Future<void> _chargerPolices() async {
  const familles = {
    'Inter': [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ],
    'PlusJakartaSans': [
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
      'PlusJakartaSans-ExtraBold.ttf',
    ],
    // Georgia et Roboto non embarquées, alias Inter en capture.
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'JetBrainsMono': [
      'JetBrainsMono-Regular.ttf',
      'JetBrainsMono-SemiBold.ttf',
      'JetBrainsMono-Bold.ttf',
    ],
  };
  final fichierIcones = File(
    '${Platform.environment['HOME']}/workspace/tools/flutter-3.47.9/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (await fichierIcones.exists()) {
    final icones = FontLoader('MaterialIcons');
    icones.addFont(fichierIcones.readAsBytes().then(ByteData.sublistView));
    await icones.load();
  }
  for (final entree in familles.entries) {
    final chargeur = FontLoader(entree.key);
    for (final fichier in entree.value) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  setUpAll(() async {
    await _chargerPolices();
    final messager =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messager.setMockMethodCallHandler(
      const MethodChannel('dev.steenbakker.mobile_scanner/scanner/method'),
      (appel) async => switch (appel.method) {
        'state' => 0,
        'request' => true,
        _ => null,
      },
    );
    for (final canal in [
      'dev.steenbakker.mobile_scanner/scanner/event',
      'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
    ]) {
      messager.setMockStreamHandler(
        EventChannel(canal),
        MockStreamHandler.inline(onListen: (arguments, events) {}),
      );
    }
  });

  testWidgets('capture accueil 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const HomeScreen(),
      _Etat(api, admin: true),
      'accueil_390',
    );
  });

  testWidgets('capture annexe 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const AnnexeDetailScreen(annexeId: 'annexe-nord'),
      _Etat(api, admin: true),
      'annexe_390',
    );
  });

  testWidgets('capture mes annexes 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const AnnexesScreen(),
      _Etat(api, admin: true),
      'mes_annexes_390',
    );
  });

  testWidgets('capture membre 390', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _capture(
      tester,
      const FideleShell(),
      _Etat(api, admin: false),
      'membre_390',
    );
  });

  testWidgets('capture menu 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: MaquetteMenu()),
      _Etat(api, admin: true),
      'menu_390',
    );
  });

  testWidgets('capture membres 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: MembresScreen()),
      _Etat(api, admin: true),
      'membres_390',
    );
  });

  testWidgets('capture finances 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: FinancesScreen()),
      _Etat(api, admin: true),
      'finances_390',
    );
  });

  testWidgets('capture abonnement 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const AbonnementScreen(),
      _Etat(api, admin: true),
      'abonnement_390',
    );
  });

  testWidgets('capture abonnement factures 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const AbonnementScreen(),
      _Etat(api, admin: true),
      'abonnement_factures_390',
      toucher: 'Factures',
    );
  });

  testWidgets('capture reglages 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const SettingsScreen(),
      _Etat(api, admin: true),
      'reglages_390',
    );
  });

  testWidgets('capture mon eglise 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const MonEgliseIdentiteScreen(),
      _Etat(api, admin: true),
      'mon_eglise_390',
    );
  });

  testWidgets('capture tutelle 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const RattachementsScreen(),
      _Etat(api, admin: true),
      'tutelle_390',
    );
  });

  for (final segment in ['Historique', 'Caisse', 'Dépenses', 'Rapports']) {
    testWidgets('capture finances $segment 390', (tester) async {
      final api = await _api(tester, DemoAccounts.adminEmail);
      await _capture(
        tester,
        const Scaffold(body: FinancesScreen()),
        _Etat(api, admin: true),
        'finances_${segment == 'Dépenses' ? 'depenses' : segment.toLowerCase()}_390',
        toucher: segment,
        golden: segment != 'Historique',
      );
    });
  }

  testWidgets('capture finances contribution 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      ContributionFormScreen(dateInitiale: DateTime(2026, 12, 14)),
      _Etat(api, admin: true),
      'finances_contribution_390',
    );
  });

  testWidgets('capture finances nouvelle depense 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const NouvelleDepenseScreen(),
      _Etat(api, admin: true),
      'finances_nouvelle_depense_390',
    );
  });

  testWidgets('capture finances recu 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const ReceiptScreen(contributionId: 'contrib-1'),
      _Etat(api, admin: true),
      'finances_recu_390',
    );
  });

  testWidgets('capture bible 390', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _capture(
      tester,
      const Scaffold(
        body: BibleFideleScreen(codeInitial: 'GEN', chapitreInitial: 1),
      ),
      _Etat(api, admin: false),
      'bible_390',
    );
  });

  testWidgets('capture entree plateforme 390', (tester) async {
    final api = FauxApiService();
    await _capture(
      tester,
      const LoginPlateformeScreen(),
      _Etat(api, admin: false),
      'entree_plateforme_390',
    );
  });

  testWidgets('capture messagerie 390', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _capture(
      tester,
      const MessagerieListeScreen(),
      _Etat(api, admin: false),
      'messagerie_390',
    );
  });

  testWidgets('capture fiche membre 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    const membre = Member(
      id: 'demo-m-001',
      matricule: 'GD-001',
      fullName: 'Awa Koné',
      status: 'actif',
    );
    await _capture(
      tester,
      const MemberDetailScreen(member: membre),
      _Etat(api, admin: true),
      'fiche_390',
    );
  });

  testWidgets('capture quiz 390', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _capture(
      tester,
      QuizBibliqueScreen(
        questions: [
          for (var i = 0; i < 5; i++)
            QuestionQuiz(
              reference: const ReferenceQuiz('GEN', 1, 1),
              livre: 'Genèse',
              texteVerset: 'Au commencement, Dieu créa les cieux et la terre.',
              choix: const ['Genèse', 'Exode', 'Lévitique', 'Nombres'],
              indexBonneReponse: 0,
            ),
        ],
      ),
      _Etat(api, admin: false),
      'quiz_390',
    );
  });

  testWidgets('capture menu fidele 390', (tester) async {
    final api = await _api(tester, DemoAccounts.membreEmail);
    await _capture(
      tester,
      const Scaffold(body: MenuFideleScreen()),
      _Etat(api, admin: false),
      'menu_fidele_390',
    );
  });

  testWidgets('capture cultes presences 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: CultesScreen(segmentInitial: 1)),
      _Etat(api, admin: true),
      'cultes_presences_390',
    );
  });

  // Segment 2 maquette Cultes, Visiteurs, plus Enfants.
  testWidgets('capture cultes visiteurs 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: CultesScreen(segmentInitial: 2)),
      _Etat(api, admin: true),
      'cultes_visiteurs_390',
    );
  });

  testWidgets('capture cultes 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const Scaffold(body: CultesScreen()),
      _Etat(api, admin: true),
      'cultes_390',
    );
  });

  testWidgets('capture ecodim 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const EnfantsScreen(),
      _Etat(api, admin: true),
      'ecodim_390',
    );
  });

  testWidgets('capture radar 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const PastoralScreen(),
      _Etat(api, admin: true),
      'radar_390',
    );
  });

  testWidgets('capture recherche 390', (tester) async {
    final api = await _api(tester, DemoAccounts.adminEmail);
    await _capture(
      tester,
      const RechercheGlobaleScreen(),
      _Etat(api, admin: true),
      'recherche_390',
    );
  });

  testWidgets('capture visiteur public 390', (tester) async {
    final api = ApiBibleMemoire();
    await _capture(
      tester,
      const VisiteurPublicScreen(codeInitial: 'ESC-0001'),
      _Etat(api, admin: false),
      'visiteur_public_390',
    );
  });

  for (final entree in <(String, String?)>[
    ('plateforme_accueil_390', null),
    ('plateforme_eglises_390', 'onglet-Églises'),
    ('plateforme_codes_promo_390', 'onglet-Codes promo'),
    ('plateforme_factures_390', 'onglet-Factures'),
    ('plateforme_assistance_390', 'onglet-Assistance'),
    ('plateforme_menu_390', 'onglet-Menu'),
  ]) {
    testWidgets('capture ${entree.$1}', (tester) async {
      final api = await _api(tester, DemoAccounts.adminEmail);
      await _capture(
        tester,
        const PlateformeScreen(),
        _Etat(api, admin: true, superAdmin: true),
        entree.$1,
        toucherCle: entree.$2,
      );
    });
  }
}
