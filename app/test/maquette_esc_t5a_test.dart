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
  group('Accueil lot 2 : Culte du jour, chiffres, actions', () {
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
            home: Scaffold(body: DashboardScreen(onAller: (_) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Culte du jour : données de démo datées, aucun culte
      // aujourd’hui, donc l’état vide honnête en bloc gris.
      expect(find.text('Culte du jour'), findsOneWidget);
      expect(find.text('Aucun culte programmé aujourd’hui'), findsOneWidget);
      expect(find.text('Prochain culte'), findsNothing);

      // Chiffres réels en quatre cellules, actions rapides,
      // bouton bleu bas. La synthèse financière vit dans
      // l’onglet Finances, pas sur l’accueil.
      expect(find.text('Chiffres de mon église'), findsOneWidget);
      expect(find.text('Synthèse financière'), findsNothing);
      expect(find.text('Actions rapides'), findsOneWidget);
      expect(find.text('Nouveau culte'), findsOneWidget);
      expect(find.text('Scanner les présences'), findsOneWidget);

      // Aucun bloc À traiter sur l’accueil, une ligne discrète
      // au maximum, premier élément et compteur réel, lot 5.
      expect(find.text('À traiter'), findsOneWidget);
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

      expect(find.text('Tous'), findsOneWidget);
      expect(find.text('Départements'), findsOneWidget);
      expect(find.text('Familles'), findsOneWidget);
      expect(find.text('Cellules'), findsOneWidget);
      expect(find.text('Anniversaires'), findsNothing);
      expect(find.text('Check-in Enfants'), findsNothing);

      await tester.tap(find.text('Cellules'));
      await tester.pumpAndSettle();
      expect(find.text('Cellule Cocody'), findsOneWidget);
    });
  });

  group('Finances : outils et suivis en lignes plates', () {
    testWidgets('les outils sont visibles sans accordéon', (tester) async {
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

      // Lot 4 : plus d’accordéon, plus de ligne Budget & caisse.
      // Le budget vit dans la section Dépenses. Église courante
      // nulle ici, Finances des annexes reste masquée.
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
      // Campagnes débranchées au lot 5.
      expect(find.text('Campagnes de collecte'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Attestations annuelles'),
        400,
        scrollable: scrollVertical.first,
      );
      expect(find.text('Promesses de don'), findsWidgets);
      expect(find.text('Attestations annuelles'), findsOneWidget);
      expect(find.text('Budget & caisse'), findsNothing);
      expect(find.text('État des comptes marchands'), findsNothing);
      expect(find.text('Finances des annexes'), findsNothing);
    });
  });
}
