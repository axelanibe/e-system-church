import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/carte_fidele_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/messagerie_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot fidèle, correction production. Captures 390 et contrôles
/// ciblés, Bible, carte, clavardage, inscription, Menu.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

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
    country: 'Côte d’Ivoire',
    phone: '+225 07 00 00 00 00',
    email: 'contact@exemple.ci',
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
  bool get isAdmin => false;

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

Future<FauxApiService> _apiMembre(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.membreEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

Future<void> _monter(WidgetTester tester, Widget ecran, ApiService api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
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
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/lot_fidele_$nom.png'),
  );
}

void main() {
  testWidgets('bible sélecteurs huit outils audio flottant 390', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    await _monter(
      tester,
      const Scaffold(
        body: BibleFideleScreen(codeInitial: 'GEN', chapitreInitial: 1),
      ),
      api,
    );
    expect(find.byKey(const Key('selecteur-livre')), findsOneWidget);
    expect(find.byKey(const Key('selecteur-chapitre')), findsOneWidget);
    for (final cle in [
      'recherche',
      'favoris',
      'plan',
      'strong',
      'dico',
      'ecole',
      'quiz',
      'notes',
    ]) {
      expect(find.byKey(Key('outil-bible-$cle')), findsOneWidget, reason: cle);
    }
    expect(find.byKey(const Key('outil-bible-ecouter')), findsNothing);
    expect(find.byKey(const Key('audio-flottant-bible')), findsOneWidget);
    expect(find.byKey(const Key('bouton-audio-bible')), findsOneWidget);
    await _capture(tester, 'bible_390');
    await tester.tap(find.byKey(const Key('selecteur-livre')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Ancien'), findsOneWidget);
    expect(find.text('Nouveau'), findsOneWidget);
    await _capture(tester, 'bible_selecteur_livre_390');
  });

  testWidgets('carte recto bleu profond et verso coordonnées 390', (
    tester,
  ) async {
    final api = await _apiMembre(tester);
    await _monter(tester, const Scaffold(body: CarteFideleScreen()), api);
    expect(find.byKey(const Key('carte-retournement')), findsWidgets);
    expect(find.byKey(const Key('carte-recto-bleu-profond')), findsWidgets);
    expect(find.text('Retourner'), findsOneWidget);
    expect(find.text('Partager'), findsOneWidget);
    expect(find.text('Imprimer'), findsOneWidget);
    expect(find.text('Scanner'), findsOneWidget);
    await _capture(tester, 'carte_recto_390');
    await tester.tap(find.text('Retourner'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('carte-verso-coordonnees')), findsWidgets);
    expect(find.textContaining('Grâce Divine'), findsWidgets);
    await _capture(tester, 'carte_verso_390');
  });

  testWidgets('clavardage liste verre 390', (tester) async {
    final api = await _apiMembre(tester);
    await _monter(
      tester,
      const MessagerieListeScreen(avecFilEglise: true, sansAppBar: true),
      api,
    );
    expect(find.text('Clavardage'), findsOneWidget);
    expect(find.byType(VerreMessagerie), findsWidgets);
    expect(find.byType(BackdropFilter), findsWidgets);
    await _capture(tester, 'clavardage_390');
  });

  testWidgets('inscription code deux étapes 390', (tester) async {
    final api = FauxApiService();
    await _monter(tester, const RegisterFideleScreen(), api);
    expect(find.text('Nom ou code'), findsWidgets);
    expect(find.text('Code reçu'), findsNothing);
    expect(find.text('Ton nom'), findsNothing);
    await _capture(tester, 'inscription_etape1_390');
    await tester.enterText(find.byType(TextField).first, 'ESC-F-0001');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau').last);
    await tester.pumpAndSettle();
    expect(find.text('Inscription membre'), findsOneWidget);
    expect(find.text('Ton nom'), findsOneWidget);
    expect(find.text('Rejoindre'), findsOneWidget);
    await _capture(tester, 'inscription_etape2_390');
  });

  testWidgets('menu fidèle identité recherche portes 390', (tester) async {
    final api = await _apiMembre(tester);
    await _monter(tester, const Scaffold(body: MenuFideleScreen()), api);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Rechercher'), findsOneWidget);
    expect(find.textContaining('Grâce Divine'), findsWidgets);
    expect(find.text('Vie de l’église'), findsOneWidget);
    expect(find.text('Mon église'), findsOneWidget);
    expect(find.text('École biblique'), findsNothing);
    await _capture(tester, 'menu_390');
    // Doublons Accueil et onglets retirés du Menu, groupe D.
    expect(find.text('Quiz biblique'), findsNothing);
    expect(find.text('Ma carte'), findsNothing);
    expect(find.text('Mes cotisations'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Mon espace'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Journal'), findsNothing);
    expect(find.text('Ma carte'), findsNothing);
    expect(find.text('Mes cotisations'), findsNothing);
  });
}
