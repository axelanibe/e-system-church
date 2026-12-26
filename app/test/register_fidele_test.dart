import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Inscription fidèle (lot Code fidèle, 6 déc. 2026) : un seul contact
/// suffit (e-mail OU téléphone), l'écran envoie vraiment l'inscription
/// et applique la session, comme après une connexion. Le code fidèle
/// de l'église démo est ESC-F-0001 (voir `faux_donnees.dart`).
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;
}

Future<AppState> _pomper(
  WidgetTester tester, {
  required FauxApiService api,
  Size taille = const Size(390, 2400),
}) async {
  final etat = _EtatFaux(api);
  // La session est persistée en stockage sécurisé (SessionStore) :
  // sans greffon en test, la lecture et l'écriture répondent null.
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter_secure_storage'),
        (call) async => null,
      );
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_secure_storage'),
          null,
        ),
  );
  // Écran haut : le bouton est sous le formulaire, il faut que la
  // vue le contienne pour que le tap l'atteigne.
  tester.view.physicalSize = taille;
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
      child: MaterialApp(home: RegisterFideleScreen(key: ValueKey(taille))),
    ),
  );
  await tester.pump();
  return etat;
}

Future<void> _remplir(
  WidgetTester tester, {
  required String code,
  required String nom,
  required String prenom,
  required String contact,
  String motDePasse = 'Test1234!',
}) async {
  // Deux étapes, maquette. Étape 1, le code seul. Étape 2, le compte.
  expect(find.text('Nom ou code'), findsWidgets);
  expect(find.text('Ton nom'), findsNothing);
  await tester.enterText(find.byType(TextField).first, code);
  await tester.tap(find.text('Continuer'));
  await tester.pumpAndSettle();
  if (find.text('Grâce Divine — Plateau').evaluate().isNotEmpty) {
    await tester.tap(find.text('Grâce Divine — Plateau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau').last);
    await tester.pumpAndSettle();
  }
  if (find.text('Ton nom').evaluate().isEmpty) return;
  expect(find.text('Ton nom'), findsOneWidget);
  expect(find.text('Courriel ou téléphone'), findsOneWidget);
  expect(find.text('Mot de passe'), findsOneWidget);
  await tester.enterText(find.byType(TextFormField).at(0), '$prenom $nom');
  await tester.enterText(find.byType(TextField).at(1), contact);
  await tester.enterText(find.byType(TextFormField).at(1), motDePasse);
  await tester.ensureVisible(find.byKey(const Key('age_13_plus')));
  await tester.tap(find.byKey(const Key('age_13_plus')));
  await tester.pump();
  await tester.ensureVisible(find.text('Rejoindre'));
  await tester.pump();
  await tester.tap(find.text('Rejoindre'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  group('Inscription fidèle (e-mail ou téléphone)', () {
    testWidgets('téléphone seul : envoie le téléphone sans e-mail', (
      tester,
    ) async {
      final api = FauxApiService();
      final etat = await _pomper(tester, api: api);
      await _remplir(
        tester,
        code: 'ESC-F-0001',
        nom: 'Laurent',
        prenom: 'Katia',
        contact: '+225 07 07 07 07 07',
      );
      expect(etat.isLoggedIn, isTrue);
      expect(etat.user?.fullName, 'Katia Laurent');
      expect(etat.user?.phone, '+225 07 07 07 07 07');
      expect(etat.user?.email, isNull);
    });

    testWidgets('e-mail seul : envoie l’e-mail sans téléphone', (tester) async {
      final api = FauxApiService();
      final etat = await _pomper(tester, api: api);
      await _remplir(
        tester,
        code: 'ESC-F-0001',
        nom: 'Laurent',
        prenom: 'Katia',
        contact: 'katia@example.ci',
      );
      expect(etat.isLoggedIn, isTrue);
      expect(etat.user?.fullName, 'Katia Laurent');
      expect(etat.user?.email, 'katia@example.ci');
      expect(etat.user?.phone, isNull);
    });

    testWidgets('sans confirmation 13 ans : inscription bloquée', (
      tester,
    ) async {
      final api = FauxApiService();
      final etat = await _pomper(tester, api: api);
      await tester.enterText(find.byType(TextField).first, 'ESC-F-0001');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grâce Divine — Plateau'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grâce Divine — Plateau').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Katia Laurent');
      await tester.enterText(find.byType(TextField).at(1), 'katia@example.ci');
      await tester.enterText(find.byType(TextFormField).at(1), 'Test1234!');
      await tester.ensureVisible(find.text('Rejoindre'));
      await tester.tap(find.text('Rejoindre'));
      await tester.pump();
      expect(etat.isLoggedIn, isFalse);
      expect(find.text('Compte réservé aux 13 ans et plus.'), findsOneWidget);
    });

    testWidgets('confirmation 13 ans visible aux trois largeurs', (
      tester,
    ) async {
      for (final taille in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1440, 1000),
      ]) {
        final api = FauxApiService();
        final etat = await _pomper(tester, api: api, taille: taille);
        await tester.enterText(find.byType(TextField).first, 'ESC-F-0001');
        await tester.tap(find.text('Continuer'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Grâce Divine — Plateau'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Grâce Divine — Plateau').last);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('age_13_plus')), findsOneWidget);
        expect(find.text('J’ai 13 ans ou plus'), findsOneWidget);
        await tester.ensureVisible(find.text('Rejoindre'));
        await tester.tap(find.text('Rejoindre'));
        await tester.pump();
        expect(etat.isLoggedIn, isFalse);
        expect(find.text('Compte réservé aux 13 ans et plus.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('code invalide : affiche le message du serveur', (
      tester,
    ) async {
      final api = FauxApiService();
      final etat = await _pomper(tester, api: api);
      await _remplir(
        tester,
        code: 'ESC-F-9999',
        nom: 'Laurent',
        prenom: 'Katia',
        contact: 'katia@example.ci',
      );
      expect(etat.isLoggedIn, isFalse);
      expect(find.text('Aucune organisation trouvée.'), findsOneWidget);
    });
  });
}
