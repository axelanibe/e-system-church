import 'package:esystem_church/screens/dashboard_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// État admin factice, comme dans les tests d'écrans T10-T12.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get canManageMembers => true;

  @override
  bool get isAdmin => true;
}

Future<FauxApiService> _apiConnecte(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(() => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ));
  return api;
}

void _tailleTelephone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('T5a — Accueil : Culte du jour, Résumé financier, À traiter', () {
    testWidgets('les trois blocs de la maquette sont présents',
        (tester) async {
      final api = await _apiConnecte(tester);
      _tailleTelephone(tester);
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

      // Culte du jour : données de démo datées, aucun culte
      // aujourd’hui, donc l’état vide de la maquette.
      expect(find.text('Culte du jour'), findsOneWidget);
      expect(find.text('Aucun culte programmé aujourd’hui'),
          findsOneWidget);
      expect(find.text('Aucun culte'), findsOneWidget);
      // L’ancienne carte « Prochain culte » n’existe plus.
      expect(find.text('Prochain culte'), findsNothing);

      // Résumé financier, avec le lien vers l’onglet Finances.
      expect(find.text('RÉSUMÉ FINANCIER'), findsOneWidget);
      expect(find.text('Voir Finances →'), findsOneWidget);
      expect(find.text('Entrées'), findsOneWidget);
      expect(find.text('Sorties'), findsOneWidget);
      expect(find.text('Cotisations du mois'), findsOneWidget);
      expect(find.text('Caisse'), findsOneWidget);
      expect(find.text('CONTRIBUTIONS DU JOUR'), findsNothing);

      // À traiter (refonte Charismatic OS) : l'ancienne section
      // « En attente & À suivre » devient « À traiter », seules les
      // lignes avec un compteur non nul s'affichent. Données de démo :
      // 1 prière nouvelle, 1 adhésion, NCC manquant, radar vide.
      expect(find.text('À TRAITER'), findsOneWidget);
      expect(find.text('EN ATTENTE & À SUIVRE'), findsNothing);
      expect(find.text('Nouvelles demandes de prière'), findsOneWidget);
      expect(find.text('Demandes d’adhésion'), findsOneWidget);
      expect(find.text('NCC manquant'), findsOneWidget);
      expect(find.text('3 alertes'), findsOneWidget);
      expect(find.text('Absences, anniversaires & nouveaux'),
          findsNothing);
      expect(find.text('MEMBRES À SUIVRE'), findsNothing);
      expect(find.text('DEMANDES EN ATTENTE'), findsNothing);
      // Données de démo : des prières en attente, donc pas de
      // pastille « Tout à jour ».
      expect(find.text('Tout à jour'), findsNothing);
    });
  });

  group('T5a — Membres : onglet Cellules', () {
    testWidgets('5 onglets, Cellules affiche l’état vide honnête',
        (tester) async {
      final api = await _apiConnecte(tester);
      _tailleTelephone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppState>.value(
            value: _EtatFaux(api),
            child: const MembresScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Liste'), findsOneWidget);
      expect(find.text('Fiche'), findsOneWidget);
      expect(find.text('Familles'), findsOneWidget);
      expect(find.text('Cellules'), findsOneWidget);
      expect(find.text('Anniversaires'), findsOneWidget);

      await tester.ensureVisible(find.text('Cellules'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cellules'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune cellule.'), findsOneWidget);
      expect(
          find.text(
              'Les cellules de maison et groupes de proximité apparaîtront ici.'),
          findsOneWidget);
    });
  });

  group('T5a — Finances : accordéon Outils & suivis annexes', () {
    testWidgets('l’accordéon ouvre les 9 écrans existants',
        (tester) async {
      final api = await _apiConnecte(tester);
      _tailleTelephone(tester);
      await tester.pumpWidget(MaterialApp(
        home: ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api),
          child: const FinancesScreen(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      // Annexe de démo (pas une mère) : 8 lignes, « Finances des
      // annexes » est masquée. L’accordéon ne construit ses
      // enfants que déplié (maintainState faux par défaut).
      expect(find.text('Outils & suivis annexes (8)'), findsOneWidget);
      expect(find.text('Campagnes de collecte'), findsNothing);

      await tester.tap(find.text('Outils & suivis annexes (8)'));
      await tester.pumpAndSettle();
      expect(find.text('Campagnes de collecte'), findsOneWidget);
      expect(find.text('Promesses de don'), findsOneWidget);
      expect(find.text('Dons en nature'), findsOneWidget);
      expect(find.text('Transparence financière'), findsOneWidget);
      expect(find.text('Budget & caisse'), findsOneWidget);
      expect(find.text('Dépenses'), findsWidgets);
      expect(find.text('État des comptes marchands'), findsOneWidget);
      expect(find.text('Attestations annuelles'), findsOneWidget);
      expect(find.text('Finances des annexes'), findsNothing);
    });
  });
}
