import 'package:esystem_church/models/chaine_priere.dart';
import 'package:esystem_church/screens/chaine_priere_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

void main() {
  test('modèle programme 30 minutes et trous', () {
    final jour = ChainePriereJour.fromJson({
      'jour': '2026-12-14',
      'aujourd_hui': '2026-12-14',
      'heures_couvertes': 1,
      'mon_member_id': 'demo-m-001',
      'programme': {
        'id': 'p1',
        'theme': 'Intercession',
        'but': 'Pour les familles',
        'date_jour': '2026-12-14',
        'heure_debut': 6,
        'heure_fin': 8,
        'duree_minutes': 30,
        'publie': true,
      },
      'suivi': {
        'trous': [1, 2, 3],
      },
      'creneaux': [
        {
          'heure': 6,
          'minute': 0,
          'duree_minutes': 30,
          'member_id': 'demo-m-001',
          'prenom': 'Awa',
          'rappel_minutes': 15,
        },
        {
          'heure': 6,
          'minute': 30,
          'duree_minutes': 30,
          'member_id': null,
          'prenom': '',
        },
        {
          'heure': 7,
          'minute': 0,
          'duree_minutes': 30,
          'member_id': null,
          'prenom': '',
        },
        {
          'heure': 7,
          'minute': 30,
          'duree_minutes': 30,
          'member_id': null,
          'prenom': '',
        },
      ],
    });
    expect(jour.programme!.theme, 'Intercession');
    expect(jour.totalCreneaux, 4);
    expect(jour.trous, 3);
    expect(libelleCreneauPriere(6, 30, 30), '6 h 30 – 7 h');
  });

  testWidgets('programme, calendrier, rappel et déplacement à 390px', (
    tester,
  ) async {
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.membreEmail,
        password: 'demo1234',
      ),
    );
    final aujourdhui = DateTime.now();
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await tester.runAsync(
      () => api.creerProgrammeChainePriere(
        theme: 'Intercession',
        but: 'Pour les familles',
        dateDebut: iso(aujourdhui),
        dateFin: iso(aujourdhui.add(const Duration(days: 2))),
        heureDebut: 6,
        heureFin: 8,
        dureeMinutes: 30,
        publie: true,
      ),
    );
    api.definirChainePriere([
      CreneauPriere(heure: 6, minute: 0, memberId: 'demo-m-001', prenom: 'Awa'),
    ]);
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ChainePriereContenu())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Intercession'), findsOneWidget);
    expect(find.text('Pour les familles'), findsOneWidget);
    expect(find.text('1/4 couvertes'), findsOneWidget);
    expect(find.text('3 libres'), findsOneWidget);
    expect(find.byKey(Key('jour-chaine-${iso(aujourdhui)}')), findsOneWidget);
    // Rappel 15 minutes, un toucher.
    await tester.tap(find.text('15 min'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    // Déplacement vers 6 h 30, confirmation requise.
    await tester.tap(find.byKey(const Key('deplacer-creneau')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('prendre-6-30')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Déplacer mon heure'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmer-chaine-priere')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    // Tuile mon heure et segment Mon heure.
    expect(find.text('Mon heure'), findsNWidgets(2));
    expect(find.text('Mon heure, 6 h 30 – 7 h'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
