import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/screens/assistant_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Refonte lots 1, 5 et 6 : aucun hamburger, aucun bouton
/// flottant. Cinq onglets fidèle, Menu complet, messagerie en
/// en-tête et onglet Clavardage, assistant dans le Menu.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isMembre => true;
}

const _culteAvenir = Culte(
  id: 'test-culte-avenir',
  titre: 'Culte EXEMPLE',
  dateHeure: '2027-01-04T09:00',
  lieu: 'Temple EXEMPLE',
  orateur: 'Pasteur EXEMPLE',
);

Future<FauxApiService> _connecter(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () =>
        api.login(identifiant: DemoAccounts.membreEmail, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  // Pompes manuelles, pas pumpAndSettle : le compte à rebours tourne
  // sur un minuteur périodique.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Démonte l’écran pompé : annule le minuteur périodique du compte
/// à rebours, sinon le test échoue (« Timer is still pending »).
Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
}

/// Ouvre l'onglet Menu, cinquième onglet de la coquille fidèle.
Future<void> _ouvrirMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Barre du bas : 5 onglets, Clavardage et Menu', () {
    testWidgets('Accueil, Bible, Carte, Clavardage, Menu ; ni Plus', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 0), api);
      for (final libelle in [
        'Accueil',
        'Bible',
        'Carte',
        'Clavardage',
        'Menu',
      ]) {
        expect(find.byKey(ValueKey('onglet-$libelle')), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Accueil'), findsOneWidget);
      expect(find.text('Accueil'), findsNothing);
      expect(find.text('Plus'), findsNothing);
      expect(find.text('Messages'), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('l’onglet Clavardage ouvre la liste, fil église en tête', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 3), api);
      expect(find.text('Clavardage'), findsWidgets);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.byTooltip('Nouveau message'), findsOneWidget);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Menu fidèle, aucun hamburger', () {
    testWidgets('identité réelle et entrées uniques du Menu', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 0), api);
      expect(find.byTooltip('Menu'), findsNothing);
      expect(find.byType(Drawer), findsNothing);
      await _ouvrirMenu(tester);
      expect(find.text('Awa Koné'), findsWidgets);
      expect(find.text('Notes'), findsNothing);
      for (final entree in ['Mon église', 'Ma cellule', 'Témoignages']) {
        expect(find.text(entree), findsOneWidget, reason: entree);
      }
      await tester.ensureVisible(find.text('Paramètres', skipOffstage: false));
      await tester.pumpAndSettle();
      for (final entree in [
        'Calendrier',
        'Assistant',
        'Paramètres',
        'Offrir l’abonnement',
        'Prière',
      ]) {
        expect(find.text(entree), findsOneWidget, reason: entree);
      }
      // Se déconnecter vit en Paramètres, jamais doublé au Menu.
      // Chaîne de prière et Mes cotisations vivent ailleurs.
      expect(find.text('Se déconnecter'), findsNothing);
      expect(find.text('Chaîne de prière'), findsNothing);
      expect(find.text('Mes cotisations'), findsNothing);
      for (final absent in [
        'À traiter',
        'Prendre rendez-vous',
        'Transparence financière',
        'À propos',
      ]) {
        expect(find.text(absent), findsNothing, reason: absent);
      }
      // Aucun doublon avec les onglets Bible, Carte, Clavardage.
      expect(find.text('Messagerie'), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('recherche pilule du Menu présente', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 4), api);
      expect(find.textContaining('Rechercher'), findsWidgets);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Messagerie façon Messenger', () {
    testWidgets('onglet Clavardage seul, ouvre la liste', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 0), api);
      expect(find.byTooltip('Messagerie'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('onglet-Clavardage')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Rechercher'), findsWidgets);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Assistant automatisé', () {
    testWidgets('aucun flottant, assistant dans le Menu', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(tester, const FideleShell(ongletInitial: 0), api);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byTooltip('ESC assistant'), findsNothing);
      await _ouvrirMenu(tester);
      await tester.scrollUntilVisible(
        find.text('Assistant'),
        200,
        scrollable:
            find
                .descendant(
                  of: find.byType(MenuFideleScreen),
                  matching: find.byType(Scrollable),
                )
                .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assistant'));
      await tester.pumpAndSettle();
      expect(find.text('Assistant'), findsWidgets);
      expect(find.text('Réponses automatiques'), findsOneWidget);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('prochain culte réel, carte, question inconnue', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      await _pomper(tester, const AssistantFideleScreen(), api);
      expect(find.text('Réponses automatiques'), findsOneWidget);
      await tester.tap(find.text('Quel est le prochain culte ?'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Culte EXEMPLE'), findsOneWidget);
      expect(find.textContaining('Temple EXEMPLE'), findsOneWidget);
      await tester.tap(find.text('Comment avoir ma carte de membre ?'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('onglet Membre'), findsOneWidget);
      expect(find.textContaining('onglet Membre'), findsWidgets);
      final champ = find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Écrire une question…',
      );
      await tester.enterText(champ, 'Quel temps fera-t-il demain ?');
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text(
          'Je ne sais pas répondre, écrivez à votre église dans '
          'Clavardage.',
        ),
        findsOneWidget,
      );
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    test('réponses prédéfinies pures : sans culte, sans invention', () {
      expect(
        reponseAssistant('quel est le prochain culte ?'),
        'Aucun culte à venir pour le moment.',
      );
      expect(
        reponseAssistant(
          'quel est le prochain culte ?',
          prochainCulte: _culteAvenir,
        ),
        contains('Culte EXEMPLE'),
      );
      expect(
        reponseAssistant('parlez-moi des impôts'),
        'Je ne sais pas répondre, écrivez à votre église dans '
        'Clavardage.',
      );
    });
  });
}
