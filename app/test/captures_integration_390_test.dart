import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/maquette/maquette.dart';
import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/models/quiz_biblique.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/screens/annexe_detail_screen.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/quiz_biblique_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Captures d'intégration maquette exacte, 390 par 844.
/// Accueil, annexe, membre, menu, membres, finances, bible,
/// entrée plateforme, messagerie, fiche. Données maquette seulement.
class _Etat extends AppState {
  _Etat(this._api, {required this.admin});

  final ApiService _api;
  final bool admin;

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
  String nom,
) async {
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
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/integration_$nom.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

/// Bible en mémoire pour capture et test, aucun asset chargé.
/// Canon court, Genèse 1:1 réel Louis Segond.
class ApiBibleMemoire extends FauxApiService {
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
    final livre = _canon.firstWhere((l) => l.code == code);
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
  setUpAll(_chargerPolices);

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
}
