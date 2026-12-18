import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/login_screen.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/screens/visiteur_public_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api, {super.bureau});

  final ApiService _api;

  @override
  ApiService get api => _api;
}

class _ApiCompteur extends FauxApiService {
  int appelsAbonnement = 0;

  @override
  Future<Abonnement> getMonAbonnement() {
    appelsAbonnement++;
    return super.getMonAbonnement();
  }
}

void _mockStockageSecurise() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => null,
      );
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          null,
        ),
  );
}

Future<void> _pomperRacine(WidgetTester tester, AppState etat) async {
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
        home: Consumer<AppState>(
          builder: (context, state, child) {
            return state.isPlateforme
                ? const PlateformeScreen()
                : const LoginScreen();
          },
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _ouvrirConnexionPlateforme(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Plateforme'));
  await tester.pump();
  await tester.tap(find.text('Plateforme'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.byType(LoginPlateformeScreen), findsOneWidget);
}

Future<void> _soumettre(
  WidgetTester tester, {
  required String motDePasse,
}) async {
  await tester.enterText(
    find.byType(TextField).first,
    DemoAccounts.plateformeEmail,
  );
  await tester.enterText(find.byType(TextFormField).first, motDePasse);
  await tester.ensureVisible(find.text('Se connecter'));
  await tester.pump();
  await tester.tap(find.text('Se connecter'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('succès Plateforme révèle la racine et ferme la connexion', (
    tester,
  ) async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api);
    await _pomperRacine(tester, etat);
    await _ouvrirConnexionPlateforme(tester);
    await _soumettre(tester, motDePasse: DemoAccounts.password);

    expect(etat.isSuperAdmin, isTrue);
    expect(find.byType(PlateformeScreen), findsOneWidget);
    expect(find.byType(LoginPlateformeScreen), findsNothing);
    expect(api.appelsAbonnement, 0);
    expect(find.text('Bonjour Plateforme'), findsOneWidget);
    expect(find.text('Bonjour Plateforme e-System Church'), findsNothing);
    expect(find.text('Retour'), findsNothing);
    expect(find.text('Églises clientes'), findsOneWidget);
    expect(find.text('Essais en cours'), findsOneWidget);
    expect(find.text('Abonnements actifs'), findsOneWidget);
    expect(find.text('Revenus, 12 mois'), findsOneWidget);
    expect(find.text('Membres et contributions'), findsNothing);
    expect(find.text('Expirations'), findsNothing);
    expect(find.text('Accès Plateforme'), findsNothing);
    expect(find.text('Ajouter une personne pour aider'), findsNothing);
    final tailleLogo = tester.getSize(find.byType(LogoAccueilMaquette));
    expect(tailleLogo.width, greaterThanOrEqualTo(44));
    expect(tailleLogo.height, greaterThanOrEqualTo(44));

    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Rechercher'), findsWidgets);
    await tester.tap(find.byType(LogoAccueilMaquette));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bonjour Plateforme'), findsOneWidget);
    expect(etat.isSuperAdmin, isTrue);

    await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistance-nommer')), findsOneWidget);
    await tester.tap(find.byType(LogoAccueilMaquette));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bonjour Plateforme'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Accès Plateforme'), findsNothing);
    await tester.tap(find.text('Paramètres'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Sécurité'), findsOneWidget);
    expect(find.text('Rôles et responsables'), findsOneWidget);
    await tester.tap(find.text('Rôles et responsables'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Nommer une personne'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logo en-tête partagé ramène à l’accueil', (tester) async {
    var accueil = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MaquetteEntete(
            nom: 'Église EXEMPLE',
            sousTitre: 'EXEMPLE',
            actions: const [],
            onRecherche: () {},
            onLogo: () => accueil++,
          ),
        ),
      ),
    );
    final tailleLogo = tester.getSize(find.byType(LogoAccueilMaquette));
    expect(tailleLogo.width, greaterThanOrEqualTo(44));
    expect(tailleLogo.height, greaterThanOrEqualTo(44));
    await tester.tap(find.byType(LogoAccueilMaquette));
    expect(accueil, 1);
  });

  testWidgets('Retour visiteur nettoie la pile vers l’accueil', (tester) async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: etat),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const VisiteurPublicScreen(),
                            ),
                          ),
                      child: const Text('Ouvrir visiteur'),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir visiteur'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(VisiteurPublicScreen), findsOneWidget);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(find.byType(VisiteurPublicScreen), findsNothing);
    expect(find.text('Ouvrir visiteur'), findsOneWidget);
  });

  testWidgets('échec Plateforme reste sur la connexion avec le message', (
    tester,
  ) async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api);
    await _pomperRacine(tester, etat);
    await _ouvrirConnexionPlateforme(tester);
    await _soumettre(tester, motDePasse: 'mauvais-mot-de-passe');

    expect(etat.isLoggedIn, isFalse);
    expect(find.byType(LoginPlateformeScreen), findsOneWidget);
    expect(find.byType(PlateformeScreen), findsNothing);
    expect(
      find.textContaining('Identifiant ou mot de passe incorrect'),
      findsOneWidget,
    );
    expect(api.appelsAbonnement, 0);
    expect(tester.takeException(), isNull);
  });

  test('AppState ne charge aucun abonnement pour Plateforme', () async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api);

    await etat.login(
      identifiant: DemoAccounts.plateformeEmail,
      password: DemoAccounts.password,
      plateforme: true,
    );

    expect(etat.isSuperAdmin, isTrue);
    expect(api.appelsAbonnement, 0);
    expect(etat.abonnement, isNull);
  });

  test('AppState bureau charge l’abonnement pour super admin', () async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api, bureau: true);

    await etat.login(
      identifiant: DemoAccounts.plateformeEmail,
      password: DemoAccounts.password,
      bureau: true,
    );

    expect(etat.isSuperAdmin, isTrue);
    expect(api.appelsAbonnement, 1);
    expect(etat.abonnement, isNotNull);
  });

  test('AppState charge encore l’abonnement pour admin église', () async {
    _mockStockageSecurise();
    final api = _ApiCompteur();
    final etat = _EtatFaux(api);

    await etat.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    );

    expect(etat.isAdmin, isTrue);
    expect(api.appelsAbonnement, 1);
    expect(etat.abonnement, isNotNull);
  });
}
