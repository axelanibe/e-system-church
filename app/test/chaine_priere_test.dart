import 'package:esystem_church/models/chaine_priere.dart';
import 'package:esystem_church/screens/chaine_priere_screen.dart';
import 'package:esystem_church/screens/prieres_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/fidele_home_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Chaîne de prière (lot 3d, migration 042) : 24 créneaux d'une heure,
/// compteur d'heures couvertes, prise et libération d'un créneau,
/// jours passés en lecture seule, 3e onglet de l'écran Prières.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;
}

String _jourIso(DateTime jour) =>
    '${jour.year}-${jour.month.toString().padLeft(2, '0')}-${jour.day.toString().padLeft(2, '0')}';

Future<FauxApiService> _connecter(
  WidgetTester tester, {
  String identifiant = DemoAccounts.membreEmail,
}) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: identifiant, password: 'demo1234'),
  );
  // Hauteur 3400 : les 24 créneaux tiennent dans la fenêtre, le
  // ListView paresseux les construit tous — sinon les lignes hors
  // écran n'existent pas pour les finders (7 lignes sur 1200 px,
  // 21 sur 2600 px). Ne pas faire défiler la liste dans ces tests :
  // l'en-tête (compteur) sortirait du cache et serait démonté.
  tester.view.physicalSize = const Size(390, 3400);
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
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('Modèle : 24 créneaux, compteur, moments', () {
    test('réponse vide : 24 créneaux libres, 0 couverte', () {
      final jour = ChainePriereJour.fromJson({
        'jour': '2026-11-22',
        'aujourd_hui': '2026-11-22',
        'heures_couvertes': 0,
        'mon_member_id': 'demo-m-001',
        'creneaux': [],
      });
      expect(jour.creneaux.length, nbCreneauxPriere);
      expect(jour.heuresCouvertes, 0);
      expect(jour.monCreneau, isNull);
      expect(jour.estPasse, isFalse);
      expect(jour.estAujourdHui, isTrue);
      expect(jour.creneaux.every((c) => c.estLibre), isTrue);
      expect(jour.creneaux.first.heure, 0);
      expect(jour.creneaux.last.heure, 23);
    });

    test('réponse avec 3 créneaux : compteur, prénoms, mon créneau', () {
      final jour = ChainePriereJour.fromJson({
        'jour': '2026-11-22',
        'aujourd_hui': '2026-11-22',
        'heures_couvertes': 3,
        'mon_member_id': 'demo-m-001',
        'creneaux': [
          {'heure': 2, 'member_id': 'demo-m-007', 'prenom': 'Kofi'},
          {'heure': 8, 'member_id': 'demo-m-001', 'prenom': 'Awa'},
          {'heure': 20, 'member_id': 'demo-m-012', 'prenom': 'Yao'},
        ],
      });
      expect(jour.heuresCouvertes, 3);
      expect(heuresCouvertesPriere(jour.creneaux), 3);
      expect(jour.monCreneau?.heure, 8);
      expect(jour.creneaux[2].prenom, 'Kofi');
      expect(jour.creneaux[2].estMien('demo-m-001'), isFalse);
      expect(jour.creneaux[8].estMien('demo-m-001'), isTrue);
      expect(jour.creneaux[20].prenom, 'Yao');
    });

    test('libellés et moments', () {
      expect(libelleCreneauPriere(8), '8 h – 9 h');
      expect(libelleCreneauPriere(23), '23 h – 0 h');
      expect(momentChaine(2), MomentChaine.nuit);
      expect(momentChaine(8), MomentChaine.matin);
      expect(momentChaine(14), MomentChaine.apresMidi);
      expect(momentChaine(20), MomentChaine.soir);
      expect(libelleMomentChaine(MomentChaine.nuit), 'Nuit • 0 h – 6 h');
      expect(
        libelleDateChaine(DateTime(2026, 11, 22)),
        'dimanche 22 nov. 2026',
      );
      expect(
        libelleRelatifChaine(DateTime(2026, 11, 22), DateTime(2026, 11, 22)),
        'Aujourd’hui',
      );
      expect(
        libelleRelatifChaine(DateTime(2026, 11, 23), DateTime(2026, 11, 22)),
        'Demain',
      );
      expect(estJourPasseChaine('2026-11-21', '2026-11-22'), isTrue);
      expect(estJourPasseChaine('2026-11-22', '2026-11-22'), isFalse);
      expect(estJourPasseChaine('2026-11-23', '2026-11-22'), isFalse);
    });

    test('filtre par moment', () {
      final creneaux = creneauxPriereDepuisReponse({
        'creneaux': [
          {'heure': 2, 'member_id': 'demo-m-007', 'prenom': 'Kofi'},
          {'heure': 8, 'member_id': 'demo-m-001', 'prenom': 'Awa'},
          {'heure': 20, 'member_id': 'demo-m-012', 'prenom': 'Yao'},
        ],
      });
      expect(creneauxFiltresChaine(creneaux, null).length, 24);
      final matin = creneauxFiltresChaine(creneaux, MomentChaine.matin);
      expect(matin.map((c) => c.heure), [6, 7, 8, 9, 10, 11]);
      expect(initialesDepuisPrenom('Kofi'), 'KO');
      expect(initialesDepuisPrenom(''), '');
    });
  });

  group('Écran : compteur, états, prise et libération', () {
    testWidgets('chaîne vide : compteur 0 / 24 et état vide explicite', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await _pomper(tester, const ChainePriereScreen(), api);
      expect(find.text('0/24 couvertes'), findsOneWidget);
      expect(find.text('24 libres'), findsOneWidget);
      expect(find.text('Aujourd’hui'), findsOneWidget);
      // Titre une seule fois, barre seule, carte sans redite.
      expect(find.text('Chaîne de prière'), findsOneWidget);
      // Segments une ligne, aucune recherche doublée.
      expect(find.text('Tous'), findsOneWidget);
      expect(find.text('Libres'), findsOneWidget);
      expect(find.text('Couvertes'), findsOneWidget);
      expect(find.text('Rechercher'), findsNothing);
      expect(find.text('Libre'), findsNWidgets(24));
      expect(find.text('Prendre'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('3 créneaux pris : compteur, prénoms, votre créneau', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirChainePriere([
        CreneauPriere(heure: 2, memberId: 'demo-m-007', prenom: 'Kofi'),
        CreneauPriere(heure: 8, memberId: 'demo-m-001', prenom: 'Awa'),
        CreneauPriere(heure: 20, memberId: 'demo-m-012', prenom: 'Yao'),
      ]);
      await _pomper(tester, const ChainePriereScreen(), api);
      expect(find.text('3/24 couvertes'), findsOneWidget);
      expect(find.text('21 libres'), findsOneWidget);
      expect(find.text('Kofi'), findsOneWidget);
      expect(find.text('Yao'), findsOneWidget);
      // Tuile mon heure et segment Mon heure.
      expect(find.text('Mon heure'), findsNWidgets(2));
      expect(find.text('Mon heure, 8 h – 9 h'), findsOneWidget);
      expect(find.text('Couvert'), findsNothing);
      expect(find.text('Libérer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('grille des heures : aucun filtre Matin', (tester) async {
      final api = await _connecter(tester);
      api.definirChainePriere([
        CreneauPriere(heure: 2, memberId: 'demo-m-007', prenom: 'Kofi'),
        CreneauPriere(heure: 8, memberId: 'demo-m-001', prenom: 'Awa'),
        CreneauPriere(heure: 20, memberId: 'demo-m-012', prenom: 'Yao'),
      ]);
      await _pomper(tester, const ChainePriereScreen(), api);
      expect(find.text('Matin'), findsNothing);
      expect(find.text('2 h 00'), findsOneWidget);
      expect(find.text('8 h 00'), findsOneWidget);
      expect(find.text('20 h 00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('prendre un créneau : un toucher, compteur à 1', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await _pomper(tester, const ChainePriereScreen(), api);
      await tester.tap(find.byKey(const Key('prendre-8-0')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('1/24 couvertes'), findsOneWidget);
      expect(find.text('Mon heure'), findsNWidgets(2));
      expect(find.text('Créneau pris. Merci !'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('libérer son créneau : un toucher, compteur à 2', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirChainePriere([
        CreneauPriere(heure: 2, memberId: 'demo-m-007', prenom: 'Kofi'),
        CreneauPriere(heure: 8, memberId: 'demo-m-001', prenom: 'Awa'),
        CreneauPriere(heure: 20, memberId: 'demo-m-012', prenom: 'Yao'),
      ]);
      await _pomper(tester, const ChainePriereScreen(), api);
      // Annuler la confirmation garde la réservation.
      await tester.tap(find.byKey(const Key('liberer-8-0')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Libérer mon heure'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('3/24 couvertes'), findsOneWidget);
      // Confirmer libère.
      await tester.tap(find.byKey(const Key('liberer-8-0')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('confirmer-chaine-priere')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('2/24 couvertes'), findsOneWidget);
      // Segment Mon heure seul, plus de tuile ni de carte.
      expect(find.text('Mon heure'), findsOneWidget);
      expect(find.text('Créneau libéré.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('jour passé : lecture seule, aucun bouton', (tester) async {
      final api = await _connecter(tester);
      final aujourdHui = DateTime.now();
      final hier = aujourdHui.subtract(const Duration(days: 1));
      api.definirChainePriere(
        [CreneauPriere(heure: 8, memberId: 'demo-m-007', prenom: 'Kofi')],
        jour: _jourIso(hier),
        aujourdHui: _jourIso(aujourdHui),
      );
      await _pomper(tester, ChainePriereScreen(jourInitial: hier), api);
      expect(find.text('Jour passé'), findsOneWidget);
      expect(find.text('Kofi'), findsOneWidget);
      expect(find.text('Prendre'), findsNothing);
      expect(find.text('Libérer'), findsNothing);
      expect(find.text('Déplacer ici'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Smart : segments, déplacement confirmé, accueil', () {
    testWidgets('segment Libres masque les heures couvertes', (tester) async {
      final api = await _connecter(tester);
      api.definirChainePriere([
        CreneauPriere(heure: 2, memberId: 'demo-m-007', prenom: 'Kofi'),
        CreneauPriere(heure: 8, memberId: 'demo-m-001', prenom: 'Awa'),
      ]);
      await _pomper(tester, const ChainePriereScreen(), api);
      await tester.tap(find.text('Libres'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Kofi'), findsNothing);
      expect(find.text('Déplacer ici'), findsNWidgets(22));
      await tester.tap(find.text('Mon heure'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('8 h 00'), findsOneWidget);
      expect(find.text('2 h 00'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('toucher une heure libre avec réservation déplace '
        'après confirmation', (tester) async {
      final api = await _connecter(tester);
      api.definirChainePriere([
        CreneauPriere(heure: 8, memberId: 'demo-m-001', prenom: 'Awa'),
      ]);
      await _pomper(tester, const ChainePriereScreen(), api);
      await tester.tap(find.byKey(const Key('prendre-9-0')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Déplacer mon heure'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Mon heure, 8 h – 9 h'), findsOneWidget);
      await tester.tap(find.byKey(const Key('prendre-9-0')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('confirmer-chaine-priere')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Mon heure, 9 h – 10 h'), findsOneWidget);
      expect(find.text('Créneau déplacé.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('carte accueil sans thème serveur, 24 libres '
        'en pastille, carte entière touchable', (tester) async {
      final api = await _connecter(tester);
      await _pomper(
        tester,
        const FideleHomeContenu(titreOutils: 'Outils'),
        api,
      );
      expect(find.text('Chaîne de prière'), findsOneWidget);
      expect(find.text('24 libres'), findsOneWidget);
      expect(find.text('0/24 couvertes'), findsOneWidget);
      await tester.tap(find.byKey(const Key('carte-chaine-priere-accueil')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Tous'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('carte accueil thème et but réels en titre', (tester) async {
      final api = await _connecter(tester);
      final aujourdhui = DateTime.now();
      await tester.runAsync(
        () => api.creerProgrammeChainePriere(
          theme: 'Intercession',
          but: 'Pour les familles',
          dateDebut: _jourIso(aujourdhui),
          dateFin: _jourIso(aujourdhui),
          heureDebut: 6,
          heureFin: 8,
          dureeMinutes: 30,
          publie: true,
        ),
      );
      await _pomper(
        tester,
        const FideleHomeContenu(titreOutils: 'Outils'),
        api,
      );
      expect(find.text('CHAÎNE DE PRIÈRE'), findsOneWidget);
      expect(find.text('Intercession'), findsOneWidget);
      expect(find.text('Pour les familles'), findsOneWidget);
      expect(find.text('6 h à 8 h'), findsOneWidget);
      expect(find.text('4 libres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Onglet Prière : chaîne de prière', () {
    testWidgets('segment Chaîne, la chaîne s’ouvre depuis Prière', (
      tester,
    ) async {
      final api = await _connecter(tester);
      await _pomper(tester, const PrieresScreen(), api);
      expect(find.text('Prière'), findsOneWidget);
      expect(find.text('Demandes'), findsWidgets);
      expect(find.text('Messages internes'), findsNothing);
      await tester.tap(find.text('Chaîne'));
      // 3 pompes : animation du changement d'onglet (~300 ms) puis
      // chargement de la chaîne (latence de 120 ms).
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('0/24 couvertes'), findsOneWidget);
      expect(find.text('24 libres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
