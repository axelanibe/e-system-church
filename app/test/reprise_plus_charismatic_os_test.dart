import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/depot_sycebnl.dart';
import 'package:esystem_church/screens/dashboard_screen.dart';
import 'package:esystem_church/screens/depot_sycebnl_screen.dart';
import 'package:esystem_church/screens/modules_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/champ_membre_choisir_creer.dart';
import 'package:esystem_church/widgets/selecteur_eglise_entete.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte Charismatic OS (maquette de référence seulement, chiffres
/// démo) : accueil admin recomposé, barre de progression du seuil
/// SYCEBNL, sélecteur d'église en en-tête admin, modules sans
/// doublon, bloc « Créer un membre » factorisé. Palette validée
/// #2D0A5E et or #E5A910, fond #F8F6FC, jamais la palette de la
/// maquette. Que des données réelles, rien d'inventé. L'église réelle
/// est ESC-9694 MINISTÈRE ÉVANGÉLIQUE CHARISMATIC, Bingerville.
void main() {
  group('Dépôt SYCEBNL — progression vers le seuil', () {
    DepotSycebnl depot({required int ressources, required int seuil}) =>
        DepotSycebnl(
          annee: 2026,
          ressources: ressources,
          seuil: seuil,
          requis: ressources >= seuil,
          echeance: '2027-05-30',
          suivi: null,
        );

    test('à zéro : 0 %, rien avant le seuil sauf le seuil entier', () {
      final d = depot(ressources: 0, seuil: 50000000);
      expect(d.progressionSeuil, 0);
      expect(d.pourcentageSeuil, 0);
      expect(d.resteAvantSeuil, 50000000);
    });

    test('12 000 000 sur 50 000 000 : 24 %, reste 38 000 000', () {
      final d = depot(ressources: 12000000, seuil: 50000000);
      expect(d.progressionSeuil, 0.24);
      expect(d.pourcentageSeuil, 24);
      expect(d.resteAvantSeuil, 38000000);
    });

    test('seuil atteint : 100 %, reste 0', () {
      final d = depot(ressources: 50000000, seuil: 50000000);
      expect(d.progressionSeuil, 1);
      expect(d.pourcentageSeuil, 100);
      expect(d.resteAvantSeuil, 0);
    });

    test('au-delà du seuil : plafonné à 100 %, reste 0', () {
      final d = depot(ressources: 60000000, seuil: 50000000);
      expect(d.progressionSeuil, 1);
      expect(d.pourcentageSeuil, 100);
      expect(d.resteAvantSeuil, 0);
    });

    test('seuil nul : 0 %, jamais de division par zéro', () {
      final d = depot(ressources: 1000, seuil: 0);
      expect(d.progressionSeuil, 0);
      expect(d.pourcentageSeuil, 0);
    });
  });

  group('Sélecteur d’église — libellé code et ville', () {
    test('code et ville réels : « ESC-9694 · Bingerville »', () {
      expect(
        libelleCodeVilleEglise(code: 'ESC-9694', ville: 'Bingerville'),
        'ESC-9694 · Bingerville',
      );
    });

    test('sans ville : code seul, jamais inventée', () {
      expect(
        libelleCodeVilleEglise(code: 'ESC-9694', ville: null),
        'ESC-9694',
      );
      expect(
        libelleCodeVilleEglise(code: 'ESC-9694', ville: '  '),
        'ESC-9694',
      );
    });
  });

  group('Accueil admin — compteur « À traiter »', () {
    test('aucune donnée : zéro alerte', () {
      expect(
        compterAlertesATraiter(
          prieresNouvelles: 0,
          alertesRadar: 0,
          liaisonsEnAttente: 0,
          rapportsTransferts: 0,
          anniversairesNouveaux: 0,
          nccManquant: false,
        ),
        0,
      );
    });

    test('NCC inconnu : ne compte pas, rien d’inventé', () {
      expect(
        compterAlertesATraiter(
          prieresNouvelles: 0,
          alertesRadar: 0,
          liaisonsEnAttente: 0,
          rapportsTransferts: 0,
          anniversairesNouveaux: 0,
          nccManquant: null,
        ),
        0,
      );
    });

    test('toutes les lignes s’additionnent', () {
      expect(
        compterAlertesATraiter(
          prieresNouvelles: 2,
          alertesRadar: 1,
          liaisonsEnAttente: 1,
          rapportsTransferts: 2,
          anniversairesNouveaux: 3,
          nccManquant: true,
        ),
        10,
      );
    });
  });

  group('Modules — un module épinglé, une seule fois', () {
    test('les épinglés sortent de leur groupe, le reste reste', () {
      expect(
        ciblesGroupeSansEpingle(
          ['departements', 'cultes', 'activites', 'bible', 'rapportsCulte'],
          ['cultes', 'pastoral', 'prieres'],
        ),
        ['departements', 'activites', 'bible', 'rapportsCulte'],
      );
      expect(
        ciblesGroupeSansEpingle(
          ['pastoral', 'serviteurs', 'prieres', 'temoignages', 'rendezVous'],
          ['cultes', 'pastoral', 'prieres'],
        ),
        ['serviteurs', 'temoignages', 'rendezVous'],
      );
      expect(
        ciblesGroupeSansEpingle(
          ['gouvernance', 'patrimoine'],
          ['cultes', 'pastoral', 'prieres'],
        ),
        ['gouvernance', 'patrimoine'],
      );
    });
  });

  group('Créer un membre — aide partagée', () {
    testWidgets('même appel API que le formulaire membre',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      final cree = await tester.runAsync(
        () => creerMembreSurPlace(api)(
          fullName: 'Test Création',
          phone: '0707070707',
        ),
      );
      expect(cree?.fullName, 'Test Création');
      expect(cree?.id, isNotEmpty);
    });
  });

  group('Accueil admin — recomposition Charismatic OS', () {
    testWidgets('actions rapides, À traiter, sections gardées',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DashboardScreen(onAller: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ordre maquette : héros, chiffres, résumé, actions, À traiter.
      expect(find.text('Culte du jour'), findsOneWidget);
      expect(find.text('CHIFFRES DE MON ÉGLISE'), findsOneWidget);
      expect(find.text('RÉSUMÉ FINANCIER'), findsOneWidget);
      // 4 actions rapides, chacune vers son écran existant.
      expect(find.text('Nouveau culte'), findsOneWidget);
      expect(find.text('Dîme / Don'), findsOneWidget);
      expect(find.text('Check-in'), findsOneWidget);
      expect(find.text('Nouvelle annonce'), findsOneWidget);
      // À traiter remplace En attente & À suivre, mêmes compteurs.
      expect(find.text('À TRAITER'), findsOneWidget);
      expect(find.text('EN ATTENTE & À SUIVRE'), findsNothing);
      // Démo : 1 prière nouvelle, 1 adhésion, NCC manquant, radar
      // vide. 3 alertes, pas d'état « tout est à jour ».
      expect(find.text('Nouvelles demandes de prière'), findsOneWidget);
      expect(find.text('Demandes d’adhésion'), findsOneWidget);
      expect(find.text('NCC manquant'), findsOneWidget);
      expect(find.text('Radar des absences'), findsNothing);
      expect(find.text('3 alertes'), findsOneWidget);
      expect(find.text('Tout est à jour'), findsNothing);
      // Sections gardées : mes annexes, annonces récentes.
      expect(find.text('MES ANNEXES'), findsOneWidget);
      expect(find.text('ANNONCES RÉCENTES'), findsOneWidget);
    });
  });

  group('Dépôt SYCEBNL — barre de progression', () {
    testWidgets('12 000 000 sur 50 000 000 : 24 % et reste affiché',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: DepotSycebnlScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('24 % du seuil'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        find.text('Reste 38 000 000 FCFA avant le seuil de dépôt.'),
        findsOneWidget,
      );
      // Le seuil, l'échéance et l'alerte NCC restent en place.
      expect(find.text('Seuil de dépôt : 50 000 000 FCFA'),
          findsOneWidget);
      expect(find.text('Renseigner le NCC'), findsOneWidget);
    });
  });

  group('En-tête admin — sélecteur d’église', () {
    testWidgets('nom, code et ville réels de l’église active',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api, eglise: DemoSeed().plateau)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SelecteurEgliseEnTete(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Grâce Divine — Plateau'), findsOneWidget);
      expect(find.text('GD-PLAT · Abidjan'), findsOneWidget);
    });

    testWidgets('sans ville : code seul', (tester) async {
      const sansVille = Church(
        id: 'demo-sans-ville',
        code: 'ESC-9694',
        name: 'Église sans ville',
        status: 'active',
      );
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api, eglise: sansVille)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SelecteurEgliseEnTete(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ESC-9694'), findsOneWidget);
    });

    testWidgets('toucher le sélecteur ouvre « Mes églises »',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api, eglise: DemoSeed().plateau)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SelecteurEgliseEnTete(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Grâce Divine — Plateau'));
      await tester.pumpAndSettle();
      expect(find.text('Mes églises'), findsOneWidget);
    });
  });

  group('Modules — chaque module une seule fois', () {
    testWidgets('épinglés et groupes, 16 titres uniques',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api, eglise: DemoSeed().plateau)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: ModulesScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Les 3 épinglés n'apparaissent qu'une fois, en tête.
      for (final titre in [
        'Cultes en direct',
        'Suivi pastoral',
        'Prières',
      ]) {
        expect(find.text(titre), findsOneWidget);
      }
      // Les 4 sections restent, la recherche aussi : on les fait
      // défiler, la liste ne construit que le visible.
      for (final section in [
        'MODULES ÉPINGLÉS',
        'CULTES, VIE & FORMATION',
        'SUIVI & ACCOMPAGNEMENT',
        'ADMINISTRATION & ANNEXES',
      ]) {
        await _defilerJusqua(tester, find.text(section));
        expect(find.text(section), findsOneWidget);
      }
      // Les 16 modules sont là, une fois chacun.
      for (final titre in [
        'Départements',
        'Activités',
        'Bible et école',
        'Rapports de culte',
        'Serviteurs',
        'Témoignages',
        'Rendez-vous',
        'Gouvernance',
        'Patrimoine',
        'Attestations d’actes',
        'Rapports d’annexe',
        'Messages admin',
        'Identité institutionnelle',
      ]) {
        await _defilerJusqua(tester, find.text(titre));
        expect(find.text(titre), findsOneWidget);
      }
    });
  });
}

/// État admin factice, comme dans les tests d'écrans T10-T12.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise});

  final ApiService _api;
  final Church? eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise ?? super.church;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get canManageMembers => true;

  @override
  bool get isAdmin => true;
}

/// Fait défiler jusqu'à faire apparaître [cible].
Future<void> _defilerJusqua(WidgetTester tester, Finder cible) async {
  for (var i = 0; i < 10; i++) {
    if (cible.evaluate().isNotEmpty) return;
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -400),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(cible, findsWidgets);
}
