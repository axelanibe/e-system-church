import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/annexe_detail_screen.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot plateforme annexe, données EXEMPLE seulement.
/// Accueil chiffres réels seulement. Expirations dans Églises,
/// support dans son onglet. Détail église
/// codes, factures, support, réglages. Annexe création, code de
/// tutelle copiable partageable, détail trois colonnes. Captures 390.
class _Etat extends AppState {
  _Etat(this._api, {this.superAdmin = false, this.aide = false});

  final ApiService _api;
  final bool superAdmin;
  final bool aide;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Ministère Grâce Divine EXEMPLE',
    nomTemple: 'Temple Shalom EXEMPLE',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné EXEMPLE',
    email: 'awa@exemple.ci',
  );

  @override
  bool get isAdmin => !superAdmin && !aide;

  @override
  bool get isSuperAdmin => superAdmin;

  @override
  bool get isPlateforme => superAdmin || aide;

  @override
  String? get role =>
      superAdmin
          ? 'super_admin'
          : aide
          ? 'aide_plateforme'
          : 'admin_eglise';
}

class _ApiLot extends FauxApiService {
  _ApiLot() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-exemple',
        'nom': 'Temple Shalom EXEMPLE',
        'nom_temple': 'Temple Shalom EXEMPLE',
        'ville': 'Cocody',
        'commune': 'Cocody',
        'pays': 'CI',
        'telephone': '07 07 07 07 07',
        'email': 'contact@exemple.ci',
        'code': 'ESC-0001',
        'code_fidele': 'ESC-F-0001',
        'statut': 'active',
        'annexes': 4,
        'membres_actifs': 320,
        'abonnement_statut': 'actif',
        'date_expiration': '2026-12-26',
        'jours_restants': 12,
      },
      {
        'id': 'eglise-autre',
        'nom': 'Église Autre EXEMPLE',
        'ville': 'Yopougon',
        'commune': 'Yopougon',
        'pays': 'CI',
        'code': 'ESC-0002',
        'code_fidele': 'ESC-F-0002',
        'statut': 'active',
        'annexes': 1,
        'membres_actifs': 80,
        'abonnement_statut': 'actif',
        'date_expiration': '2027-07-16',
        'jours_restants': 214,
      },
    ];
    supportPlateformeTest = [
      {
        'id': 'support-exemple',
        'church_id': 'eglise-exemple',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'eglise_code': 'ESC-0001',
        'demandeur_nom': 'Awa Koné EXEMPLE',
        'sujet': 'Abonnement EXEMPLE',
        'message': 'Question EXEMPLE',
        'statut': 'ouverte',
        'created_at': '2026-12-14T10:00:00Z',
      },
      {
        'id': 'support-autre',
        'church_id': 'eglise-autre',
        'eglise_nom': 'Église Autre EXEMPLE',
        'eglise_code': 'ESC-0002',
        'sujet': 'Autre sujet EXEMPLE',
        'message': 'Autre question EXEMPLE',
        'statut': 'ouverte',
        'created_at': '2026-12-14T09:00:00Z',
      },
    ];
    facturesPlateforme = [
      {
        'id': 'facture-exemple',
        'numero': 'FAC-EXEMPLE-1',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'eglise_code': 'ESC-0001',
        'duree_annees': 1,
        'statut': 'payee',
        'montant_fcfa': 200000,
      },
      {
        'id': 'facture-autre',
        'numero': 'FAC-EXEMPLE-2',
        'eglise_nom': 'Église Autre EXEMPLE',
        'eglise_code': 'ESC-0002',
        'duree_annees': 1,
        'statut': 'payee',
        'montant_fcfa': 200000,
      },
    ];
  }

  @override
  Future<List<Annexe>> getAnnexes({String? q}) async => const [
    Annexe(
      egliseId: 'annexe-nord',
      egliseNom: 'Annexe Nord EXEMPLE',
      egliseCode: 'ESC-3M8R',
      egliseVille: 'Abobo',
      egliseStatut: 'active',
      membresActifs: 118,
      nombreContributions: 19,
      totalFcfa: 412000,
    ),
  ];

  @override
  Future<AnnexeDetail> getAnnexeDetail(String id) async => const AnnexeDetail(
    id: 'annexe-nord',
    code: 'ESC-3M8R',
    name: 'Annexe Nord EXEMPLE',
    city: 'Abobo',
    status: 'active',
    membresActifs: 118,
    nombreContributions: 19,
    totalFcfa: 336000,
    depensesFcfa: 12000,
    cultes: 8,
    presences: 640,
    annonces: 2,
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
    entreesCaisseFcfa: 424000,
    sortiesCaisseFcfa: 12000,
    nombreMouvementsCaisse: 21,
    totalContributionsConfirmeesFcfa: 336000,
    nombreContributionsConfirmees: 19,
    depensesPayeesFcfa: 12000,
    nombreDepensesPayees: 2,
    depensesContributionsConfirmeesFcfa: 0,
    totalDepensesFcfa: 12000,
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
  }) async => const AnnexeMembresPage(
    membres: [
      AnnexeMembre(
        id: 'membre-exemple',
        fullName: 'KOFFI JEAN EXEMPLE',
        matricule: 'M-0001',
        fonction: 'Chantre',
      ),
    ],
    total: 118,
  );
}

Future<_ApiLot> _api(WidgetTester tester) async {
  final api = _ApiLot();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Etat etat) async {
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
}

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/lot_$nom.png'),
  );
}

Future<void> _chargerPolices() async {
  final familles = {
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
    'JetBrainsMono': [
      'JetBrainsMono-Regular.ttf',
      'JetBrainsMono-SemiBold.ttf',
      'JetBrainsMono-Bold.ttf',
    ],
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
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

  testWidgets(
    'accueil plateforme quatre chiffres, cloche, assistance, expirations',
    (tester) async {
      final api = await _api(tester);
      await _pomper(
        tester,
        const PlateformeScreen(),
        _Etat(api, superAdmin: true),
      );
      expect(find.text('Bonjour Awa'), findsOneWidget);
      expect(find.text('Retour'), findsNothing);
      expect(find.text('Églises clientes'), findsOneWidget);
      expect(find.text('Essais en cours'), findsOneWidget);
      expect(find.text('Abonnements actifs'), findsOneWidget);
      expect(find.text('Revenus, 12 mois'), findsOneWidget);
      expect(find.text('Églises mères'), findsNothing);
      expect(find.text('Membres actifs'), findsNothing);
      expect(find.text('Abonnement EXEMPLE'), findsNothing);
      expect(find.text('Églises récentes'), findsOneWidget);
      expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
      expect(find.text('Assistance'), findsNothing);
      expect(find.text('Expirations proches'), findsNothing);
      expect(find.byKey(const ValueKey('cloche-plateforme')), findsOneWidget);
      expect(find.text('3'), findsWidgets);
      expect(find.text('Accès Plateforme'), findsNothing);
      expect(find.text('Ajouter une personne pour aider'), findsNothing);
      await _capture(tester, 'plateforme_accueil_390');

      await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
      expect(find.text('Actif'), findsWidgets);
      expect(find.text('12 j'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Qui gère'), findsOneWidget);
      expect(find.text('Nommer'), findsOneWidget);
      expect(find.text('Abonnement EXEMPLE'), findsOneWidget);
      expect(find.text('Autre sujet EXEMPLE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('détail église, codes, factures, abonnement, aucun message', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const PlateformeScreen(),
      _Etat(api, superAdmin: true),
    );
    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
    await tester.tap(find.text('Temple Shalom EXEMPLE'));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.text('Commune'), findsOneWidget);
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Jours restants'), findsOneWidget);
    expect(find.text('Échéance'), findsOneWidget);
    expect(find.text('Code'), findsOneWidget);
    expect(find.text('ESC-0001'), findsOneWidget);
    expect(find.text('Annexes'), findsOneWidget);
    expect(find.text('Cliente depuis'), findsOneWidget);
    expect(find.text('Prolonger'), findsOneWidget);
    await _capture(tester, 'plateforme_detail_eglise_390');
    await tester.tap(find.byTooltip('Plus'));
    await tester.pumpAndSettle();
    expect(find.text('Codes'), findsOneWidget);
    expect(find.text('Factures'), findsOneWidget);
    expect(find.text('Suppression définitive ordinaire'), findsOneWidget);
    expect(find.text('Suppression urgence fraude'), findsOneWidget);
    await tester.tap(find.text('Codes'));
    await tester.pumpAndSettle();
    expect(find.text('ESC-0001'), findsWidgets);
    expect(find.text('ESC-F-0001'), findsOneWidget);
    expect(find.text('Copier'), findsNWidgets(2));
    expect(find.text('Partager'), findsNWidgets(2));
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Plus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Factures'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FAC-EXEMPLE-1'), findsOneWidget);
    expect(find.textContaining('FAC-EXEMPLE-2'), findsNothing);
    expect(find.text('Abonnement EXEMPLE'), findsNothing);
    expect(find.text('Autre sujet EXEMPLE'), findsNothing);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prolonger'));
    await tester.pumpAndSettle();
    expect(find.text('1 an'), findsOneWidget);
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(find.text('Compte prolongé.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aide plateforme, chiffres seulement, isolation', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const PlateformeScreen(), _Etat(api, aide: true));
    expect(find.text('Églises clientes'), findsOneWidget);
    expect(find.text('Expirations'), findsNothing);
    expect(find.text('Assistance'), findsNothing);
    expect(find.byKey(const ValueKey('cloche-plateforme')), findsNothing);
    expect(find.text('Accès Plateforme'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mes annexes, code de tutelle copiable partageable', (
    tester,
  ) async {
    String? pressePapier;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (appel) async {
        if (appel.method == 'Clipboard.setData') {
          pressePapier = (appel.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final api = await _api(tester);
    await _pomper(tester, const AnnexesScreen(), _Etat(api));
    expect(find.text('Annexe Nord EXEMPLE'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Code de tutelle'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Aucun code actif.'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Générer un code'));
    await tester.pumpAndSettle();
    expect(find.text('ESC-T-DEMO01'), findsOneWidget);
    expect(find.text('Copier'), findsOneWidget);
    expect(find.text('Partager'), findsOneWidget);
    await _capture(tester, 'mes_annexes_code_tutelle_390');
    await tester.tap(find.text('Copier'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(pressePapier, 'ESC-T-DEMO01');
    await tester.tap(find.text('Annuler ce code'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Annuler le code'));
    await tester.pumpAndSettle();
    expect(find.text('ESC-T-DEMO01'), findsNothing);
    expect(find.text('Aucun code actif.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('création annexe maquette, codes après création', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, const AnnexesScreen(), _Etat(api));
    await tester.tap(find.text('Nouvelle annexe'), warnIfMissed: true);
    await tester.pumpAndSettle();
    expect(find.text('Créer une annexe'), findsOneWidget);
    expect(find.text('Retour'), findsOneWidget);
    await _capture(tester, 'creation_annexe_390');
    final champs = find.byType(TextFormField);
    await tester.enterText(champs.at(0), 'Annexe Bouaké EXEMPLE');
    await tester.enterText(champs.at(1), 'Bouaké');
    await tester.enterText(champs.at(2), '07 07 07 07 07');
    await tester.tap(find.byTooltip('Créer l’annexe'));
    await tester.pumpAndSettle();
    expect(find.text('Annexe créée'), findsOneWidget);
    expect(find.text('Code de l’annexe'), findsOneWidget);
    expect(find.text('Copier'), findsOneWidget);
    expect(find.text('Partager'), findsOneWidget);
    await _capture(tester, 'annexe_creee_codes_390');
    await tester.tap(find.text('Fermer'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('détail annexe, trois colonnes, chiffres réels', (tester) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      const AnnexeDetailScreen(annexeId: 'annexe-nord'),
      _Etat(api),
    );
    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('Finances'), findsOneWidget);
    expect(find.text('Membres'), findsWidgets);
    expect(find.text('Lecture seule'), findsWidgets);
    await _capture(tester, 'annexe_detail_390');
    await tester.scrollUntilVisible(
      find.text('Code de l’annexe'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('ESC-3M8R'), findsWidgets);
    expect(find.text('Copier'), findsOneWidget);
    expect(find.text('Partager'), findsOneWidget);
    await tester.tap(find.text('Finances'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Contributions confirmées'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Contributions confirmées'), findsOneWidget);
    expect(find.text('336 000 FCFA'), findsOneWidget);
    expect(find.text('Dépenses'), findsOneWidget);
    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('KOFFI JEAN EXEMPLE'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('KOFFI JEAN EXEMPLE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
