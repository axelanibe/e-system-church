import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/login_screen.dart';
import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 2. Accueils vitrine mère, annexe et
/// fidèle, connexion et inscriptions, à 390 px. Un seul bouton
/// bleu par écran touché, zéro hamburger, zéro flottant, aucun
/// débordement. Données EXEMPLE uniquement, jamais réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise, this.utilisateur});

  final ApiService _api;
  final Church? eglise;
  final AppUser? utilisateur;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  AppUser? get user => utilisateur;

  @override
  String get roleLabel => 'Admin d’église';

  @override
  bool get isAdmin => true;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get canManageMembers => true;
}

const _mere = Church(
  id: 'mere-exemple',
  code: 'ESC-0001',
  name: 'Église Exemple Mère Au Nom Très Long',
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

Future<FauxApiService> _connecter(WidgetTester tester, String email) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran, AppState etat) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  // Le faux service répond en 120 ms par appel, le tableau de
  // bord en enchaîne une vingtaine.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  await tester.pump();
}

/// Un seul bouton bleu, le bouton du bas. Zéro hamburger, zéro
/// flottant, aucun débordement signalé.
void _controleEcran(
  WidgetTester tester, {
  int boutonsBleus = 1,
  int? remplisBleusAttendus,
}) {
  expect(find.byType(BoutonPrincipalBas), findsNWidgets(boutonsBleus));
  final remplisBleus =
      tester
          .widgetList<FilledButton>(find.byType(FilledButton))
          .where(
            (b) =>
                b.style?.backgroundColor?.resolve(<WidgetState>{}) !=
                PaletteEsc.blanc,
          )
          .length;
  expect(remplisBleus, remplisBleusAttendus ?? boutonsBleus);
  expect(find.byType(Drawer), findsNothing);
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(
    find.byWidgetPredicate((w) => w is IconeLucide && w.nom == 'menu'),
    findsNothing,
  );
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  testWidgets('accueil mère 390 px, vitrine complète', (tester) async {
    final api = await _connecter(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      HomeScreen(maintenant: DateTime(2026, 12, 14)),
      _EtatFaux(api, eglise: _mere),
    );

    expect(find.text(_mere.name), findsOneWidget);
    // Recherche globale au Menu seulement, entête accueil sans recherche.
    expect(find.text('Rechercher'), findsNothing);
    expect(find.text('PROCHAIN CULTE'), findsOneWidget);
    expect(find.text('Chiffres de mon église'), findsNothing);
    expect(find.byType(ChiffresEsc), findsNothing);
    expect(find.text('Actions'), findsNothing);
    for (final action in ['Nouveau membre', 'Publier', 'Radar', 'Actes']) {
      expect(find.text(action), findsOneWidget, reason: action);
    }
    expect(find.text('Mes annexes'), findsNothing);
    expect(find.text('Scanner les présences'), findsNothing);
    expect(find.text('EXEMPLE'), findsNothing);
    expect(find.text('Accueil administrateur'), findsNothing);
    _controleEcran(tester, boutonsBleus: 0);
    await _demonter(tester);
  });

  testWidgets('accueil annexe 390 px, isolation visible', (tester) async {
    final api = await _connecter(tester, DemoAccounts.adminEmail);
    await _pomper(
      tester,
      HomeScreen(maintenant: DateTime(2026, 12, 14)),
      _EtatFaux(api, eglise: _annexe),
    );

    expect(find.text('Annexe Exemple'), findsOneWidget);
    expect(find.text('Mon église mère'), findsNothing);
    expect(find.text('PROCHAIN CULTE'), findsOneWidget);
    expect(find.text('Rapports'), findsNothing);
    expect(find.text('Mes annexes'), findsNothing);
    expect(find.text('Scanner les présences'), findsNothing);
    _controleEcran(tester, boutonsBleus: 0);
    await _demonter(tester);
  });

  testWidgets('accueil fidèle 390 px, sans doublon', (tester) async {
    final api = await _connecter(tester, DemoAccounts.membreEmail);
    await _pomper(
      tester,
      FideleShell(maintenant: DateTime(2026, 12, 14)),
      _EtatFaux(
        api,
        eglise: _mere,
        utilisateur: const AppUser(
          id: 'fidele-exemple',
          fullName: 'Awa Koné Exemple',
          email: 'awa@example.ci',
        ),
      ),
    );

    expect(find.textContaining('Bonjour'), findsOneWidget);
    expect(find.text('Tu es un don de Dieu'), findsOneWidget);
    expect(find.text('Prochain culte'), findsOneWidget);
    expect(find.text('Verset du jour'), findsOneWidget);
    for (final action in ['Cotisation']) {
      await tester.scrollUntilVisible(
        find.text(action).first,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(action), findsWidgets, reason: action);
    }
    expect(find.text('Mon journal'), findsNothing);
    expect(find.text('Témoignages'), findsNothing);
    // Doublons retirés de l'accueil, Bible et Carte dans les
    // onglets, messagerie dans Clavardage.
    expect(find.text('Ma Bible'), findsNothing);
    expect(find.text('Messagerie'), findsNothing);
    expect(find.text('Mon parcours'), findsNothing);
    expect(find.text('Mon église'), findsNothing);
    expect(find.text('Annonces'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Activités'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Activités'), findsOneWidget);
    expect(find.text('Chaîne de prière'), findsWidgets);
    // Deux remplis bleus, action accueil et Localise-moi carte.
    _controleEcran(tester, boutonsBleus: 0, remplisBleusAttendus: 2);
    await _demonter(tester);
  });

  testWidgets('connexion 390 px, trois entrées puis formulaire', (
    tester,
  ) async {
    final api = await _connecter(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const LoginScreen(), _EtatFaux(api));

    expect(find.text('ESC'), findsNothing);
    expect(find.text('e-System Church'), findsOneWidget);
    expect(find.text('L’église sans frontière'), findsOneWidget);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Créer une organisation'), findsOneWidget);
    expect(find.text('Rejoindre avec un code'), findsOneWidget);
    expect(find.text('Mot de passe oublié'), findsNothing);
    _controleEcran(tester, boutonsBleus: 0);

    await tester.tap(find.text('Connexion'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Courriel ou téléphone'), findsOneWidget);
    expect(find.text('Mot de passe'), findsNWidgets(2));
    expect(find.text('Mot de passe oublié'), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
    final champ = tester.widget<TextField>(find.byType(TextField).last);
    expect(champ.obscureText, isTrue);
    _controleEcran(tester, boutonsBleus: 0, remplisBleusAttendus: 1);
    await _demonter(tester);
  });

  testWidgets('inscription église 390 px, essai 30 jours', (tester) async {
    final api = await _connecter(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const RegisterScreen(), _EtatFaux(api));

    expect(find.text('ESC'), findsNothing);
    expect(find.text('Essai gratuit, 30 jours, sans carte'), findsOneWidget);
    expect(find.text('Église autonome, essai 30 jours'), findsNothing);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.text('Code ou ministère'), findsWidgets);
    expect(find.text('Code de tutelle, facultatif'), findsNothing);
    expect(
      find.textContaining('Sans code, ton église reste seule.'),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('Créer mon église'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Créer mon église'), findsOneWidget);
    _controleEcran(tester, boutonsBleus: 0, remplisBleusAttendus: 1);
    await _demonter(tester);
  });

  testWidgets('inscription fidèle 390 px, nom ou code', (tester) async {
    final api = await _connecter(tester, DemoAccounts.adminEmail);
    await _pomper(tester, const RegisterFideleScreen(), _EtatFaux(api));

    expect(find.text('ESC'), findsNothing);
    expect(find.text('Rejoindre'), findsOneWidget);
    expect(find.text('Nom ou code'), findsWidgets);
    expect(find.text('Code reçu'), findsNothing);
    final code = tester.widget<TextField>(find.byType(TextField).first);
    expect(code.style?.fontSize, 16);
    expect(find.text('Scanner le code'), findsOneWidget);
    expect(find.text('Ton nom'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'ESC-F-0001');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau').last);
    await tester.pumpAndSettle();
    expect(find.text('Inscription membre'), findsOneWidget);
    expect(find.text('Ton nom'), findsOneWidget);
    expect(find.text('Courriel ou téléphone'), findsOneWidget);
    expect(find.text('Mot de passe'), findsOneWidget);
    expect(find.text('Rejoindre'), findsOneWidget);
    _controleEcran(tester, boutonsBleus: 0, remplisBleusAttendus: 1);
    await _demonter(tester);
  });
}
