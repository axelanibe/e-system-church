import 'faux_api_service.dart';
import 'faux_donnees.dart';

import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/screens/carte_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/rendez_vous_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Corrections de l'espace fidèle d'après la projection (18 nov. 2026) :
/// bouton « Je serai présent » sur Prochain culte, page Carte sans
/// titre avec la note de la projection, page rendez-vous avec le nom
/// du pasteur et « Retour au menu ». Lot 3b (21 nov.) : sans culte
/// daté à venir, la carte est masquée et un état vide explicite
/// s'affiche (le bouton désactivé de la PR #143 ne l'est plus) ;
/// confirmé, le bouton devient pastille verte « Présence confirmée »
/// + « Annuler ».
/// La tuile Messagerie des accès rapides n'est pas touchée ici.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise});

  final ApiService _api;
  final Church? eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise ?? super.church;
}

const _eglisePlateau = Church(
  id: DemoIds.plateau,
  code: 'GD-PLAT',
  name: 'Grâce Divine — Plateau',
  status: 'active',
);

const _culteAvenir = Culte(
  id: 'test-culte-avenir',
  titre: 'Culte EXEMPLE',
  dateHeure: '2027-01-04T09:00',
  lieu: 'Temple EXEMPLE',
  orateur: 'Pasteur EXEMPLE',
);

Future<FauxApiService> _connecter(
  WidgetTester tester, {
  String identifiant = DemoAccounts.membreEmail,
}) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: identifiant, password: 'demo1234'),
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
  FauxApiService api, {
  Church? eglise,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, eglise: eglise),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  // Pompes manuelles, pas pumpAndSettle : le compte à rebours de
  // Prochain culte tourne sur un minuteur périodique. La pompe de 3 s
  // laisse aussi finir le chargement différé des non lus de la
  // messagerie (latence de 120 ms), sinon un minuteur reste en
  // attente à la fin du test.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Démonte l'écran pompé : annule le minuteur périodique du compte
/// à rebours, sinon le test échoue (« Timer is still pending »).
Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Prochain culte : bouton Je serai présent', () {
    testWidgets('sans culte daté à venir : carte masquée, état vide', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([]);
      // Sans activité non plus : le seul « Je serai présent » de
      // l'écran serait celui des activités.
      api.definirActivites([]);
      await _pomper(tester, const FideleHomeScreen(), api);
      // Titre de section toujours présent, état vide honnête.
      expect(find.text('Prochain culte'), findsOneWidget);
      expect(find.text('Je serai présent'), findsNothing);
      expect(find.text('Aucun culte'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('culte sans date : carte masquée aussi', (tester) async {
      final api = await _connecter(tester);
      api.definirActivites([]);
      api.definirCultes([
        const Culte(
          id: 'test-culte-sans-date',
          titre: 'Culte sans date EXEMPLE',
          dateHeure: '',
          lieu: 'Temple EXEMPLE',
        ),
      ]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Prochain culte'), findsOneWidget);
      expect(find.text('Culte sans date EXEMPLE'), findsNothing);
      expect(find.text('Aucun culte'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });

    testWidgets('avec un culte à venir : bouton actif, appui confirme puis '
        'Annuler annule', (tester) async {
      final api = await _connecter(tester);
      api.definirActivites([]);
      api.definirCultes([_culteAvenir]);
      await _pomper(tester, const FideleHomeScreen(), api);
      expect(find.text('Culte EXEMPLE'), findsOneWidget);
      // Bouton secondaire gris du lot 2, jamais un second bleu.
      final bouton = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Je serai présent'),
      );
      expect(bouton.onPressed, isNotNull);
      await tester.ensureVisible(find.text('Je serai présent'));
      await tester.tap(find.text('Je serai présent'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Présence confirmée'), findsOneWidget);
      expect(find.text('Annuler'), findsOneWidget);
      expect(find.text('Je serai présent'), findsNothing);
      await tester.tap(find.text('Annuler'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Je serai présent'), findsOneWidget);
      expect(find.text('Présence confirmée'), findsNothing);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });
  });

  group('Page Carte : visuel seul avec la note', () {
    testWidgets('visuel seul, titre Carte, actions groupe D', (tester) async {
      final api = await _connecter(tester);
      await _pomper(tester, const CarteFideleScreen(), api);
      expect(find.textContaining('Présentez ce QR'), findsNothing);
      expect(find.byKey(const Key('carte-retournement')), findsOneWidget);
      expect(find.byKey(const Key('carte-recto-bleu-profond')), findsOneWidget);
      expect(find.text('Carte'), findsWidgets);
      expect(find.text('Retourner'), findsOneWidget);
      expect(find.text('Scanner'), findsOneWidget);
      expect(find.text('Partager'), findsOneWidget);
      expect(find.text('Imprimer'), findsOneWidget);
      expect(find.text('Télécharger ma carte'), findsNothing);
      expect(find.text('Recto'), findsNothing);
      expect(find.text('Verso'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('coquille fidèle : en-tête présent sur l’onglet Carte', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: const MaterialApp(home: FideleShell(ongletInitial: 2)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MaquetteEntete), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('coquille fidèle : en-tête présent sur l’onglet Accueil', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: const MaterialApp(home: FideleShell(ongletInitial: 0)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MaquetteEntete), findsOneWidget);
      expect(find.bySemanticsLabel('Accueil'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _demonter(tester);
    });
  });

  group('Prendre rendez-vous : pasteur et retour visible', () {
    testWidgets('nom du pasteur affiché, retour AppBar fonctionne', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
              value: _EtatFaux(api, eglise: _eglisePlateau),
            ),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const RendezVousScreen(),
                      ),
                    ),
                    child: const Text('Ouvrir l’écran'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir l’écran'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Rendez-vous'), findsOneWidget);
      expect(find.text('Mes rendez-vous'), findsOneWidget);
      // Formulaire replié, le pasteur paraît à l'ouverture.
      expect(find.text('Pasteur de mon église'), findsNothing);
      await tester.tap(find.text('Nouveau rendez-vous'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Pasteur de mon église'), findsOneWidget);
      expect(find.text('Pasteur Emmanuel Aka'), findsOneWidget);
      expect(
        find.text('Le rendez-vous se fait avec le pasteur de votre église.'),
        findsNothing,
      );
      await tester.tap(find.text('Retour').last);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Ouvrir l’écran'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
