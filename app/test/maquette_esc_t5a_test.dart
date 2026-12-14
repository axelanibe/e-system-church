import 'package:esystem_church/maquette/accueil_maquette.dart';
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
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

void _tailleTelephone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('Accueil lot 1 : Culte du jour, actions, activités', () {
    testWidgets('les blocs de la vitrine sont présents', (tester) async {
      final api = await _apiConnecte(tester);
      _tailleTelephone(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MaquetteAccueil(
                onAller: (_) {},
                onAllerCultes: (_) {},
                maintenant: DateTime(2026, 12, 14),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Culte du jour : données de démo datées, aucun culte
      // aujourd’hui, donc l’état vide honnête en bloc gris.
      expect(find.text('PROCHAIN CULTE'), findsOneWidget);
      expect(find.text('Aucun culte programmé'), findsOneWidget);

      // Lot 1 : aucune cellule chiffres, actions concrètes,
      // aucun gros bouton scanner, Radar, Actes et Cartes
      // dans le Menu seulement.
      expect(find.text('Chiffres de mon église'), findsNothing);
      expect(find.text('Synthèse financière'), findsNothing);
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Nouveau membre'), findsOneWidget);
      expect(find.text('Scanner les présences'), findsNothing);
      expect(find.text('À traiter'), findsNothing);
      for (final libelle in ['Radar', 'Actes', 'Membres']) {
        expect(find.text(libelle), findsOneWidget, reason: libelle);
      }
      expect(find.text('Cartes'), findsNothing);
      expect(find.text('Tout à jour'), findsNothing);
    });
  });

  group('Lot 3 — Membres : segment Cellules', () {
    testWidgets('4 segments, Cellules affiche les cellules réelles', (
      tester,
    ) async {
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

      expect(find.text('Tous'), findsWidgets);
      expect(find.text('Départements'), findsWidgets);
      expect(find.text('Familles'), findsWidgets);
      expect(find.text('Cellules'), findsWidgets);
      expect(find.text('Anniversaires'), findsNothing);
      expect(find.text('Check-in Enfants'), findsNothing);

      await tester.tap(find.text('Cellules').first);
      await tester.pumpAndSettle();
      expect(find.text('Cellule Cocody'), findsOneWidget);
    });
  });

  group('Finances : outils et suivis en lignes plates', () {
    testWidgets('les outils sont repliés, Voir les outils les ouvre', (
      tester,
    ) async {
      final api = await _apiConnecte(tester);
      _tailleTelephone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppState>.value(
            value: _EtatFaux(api),
            child: const FinancesScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Outils repliés. Transparence, Finances des annexes et
      // Attestations annuelles retirées des outils.
      final scrollVertical = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Outils et suivis'),
        400,
        scrollable: scrollVertical.first,
      );
      expect(find.text('Outils et suivis'), findsOneWidget);
      await tester.tap(find.text('Voir les outils'));
      await tester.pump();
      // Campagnes débranchées au lot 5.
      expect(find.text('Campagnes de collecte'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Rapport financier'),
        400,
        scrollable: scrollVertical.first,
      );
      expect(find.text('Promesses de don'), findsWidgets);
      expect(find.text('Dons en nature'), findsOneWidget);
      expect(find.text('Attestations annuelles'), findsNothing);
      expect(find.text('Transparence financière'), findsNothing);
      expect(find.text('Budget & caisse'), findsNothing);
      expect(find.text('État des comptes marchands'), findsNothing);
      expect(find.text('Finances des annexes'), findsNothing);
    });
  });
}
