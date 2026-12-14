import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// T5b, maquette admin ESC (30 nov. 2026) : Modules (épinglés,
/// 3 groupes, recherche, carte Mes annexes retirée de la grille)
/// et Réglages en 4 onglets. Aucun appel réseau : le faux service
/// sert des listes vides.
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
  bool get isAdmin => true;

  @override
  Church? get church => DemoSeed().plateau;
}

Future<void> _pomper(WidgetTester tester, Widget ecran) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('Réglages T5b, 4 onglets', () {
    testWidgets('Les 4 onglets et la Sécurité par défaut', (tester) async {
      await _pomper(tester, const SettingsScreen());
      for (final onglet in ['Sécurité', 'Église', 'Clés API', 'Rôles']) {
        expect(find.text(onglet), findsOneWidget);
      }
      expect(find.text('Double authentification'), findsOneWidget);
      expect(find.text('Journal d’audit'), findsOneWidget);
      expect(find.text('Mot de passe'), findsOneWidget);
      // État réel de la 2FA (faux service : désactivée).
      expect(find.text('Inactif'), findsNWidgets(2));
      expect(find.text('LISTES CONFIGURABLES'), findsOneWidget);
      expect(find.text('Biens de l’église'), findsNothing);
      expect(find.text('Accès sensibles & sauvegardes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Onglet Église : le formulaire des paramètres', (tester) async {
      await _pomper(tester, const SettingsScreen());
      await tester.tap(find.text('Église'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('PARAMÈTRES DE L’ÉGLISE'), findsOneWidget);
      expect(find.text('Enregistrer les paramètres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Onglet Clés API : accordéons fermés par défaut', (
      tester,
    ) async {
      await _pomper(tester, const SettingsScreen());
      await tester.tap(find.text('Clés API'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('CLÉS MARCHANDES ET API'), findsOneWidget);
      expect(find.text('Enregistrer les clés'), findsOneWidget);
      // Les 4 accordéons, dans l'ordre de la maquette.
      for (final nom in [
        'MTN MoMo',
        'Orange Money',
        'Wave',
        'Fournisseur de notifications',
      ]) {
        expect(find.text(nom), findsOneWidget);
      }
      // Ouvrir l'accordéon MTN montre ses champs et accepte la saisie.
      await tester.tap(find.text('MTN MoMo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField && w.decoration?.labelText == 'Clé d’abonnement',
        ),
        'cle-test',
      );
      await tester.pump();
      expect(find.text('Clé d’abonnement'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Onglet Rôles : rôles, application, version', (tester) async {
      await _pomper(tester, const SettingsScreen());
      // TabBar défilante (correction web27, point M) : « Rôles »,
      // 4e onglet, n'est visible qu'après défilement de la barre.
      // Le libellé existe aussi dans le contenu : on cible l'onglet
      // dans la TabBar.
      final ongletRoles = find.descendant(
        of: find.byType(TabBar),
        matching: find.text('Rôles'),
      );
      // ensureVisible (pas scrollUntilVisible) : la TabBar défilante
      // a sa propre zone de défilement, imbriquée dans celle du
      // contenu, scrollUntilVisible y trouve deux ancêtres.
      await tester.ensureVisible(ongletRoles);
      await tester.pumpAndSettle();
      await tester.tap(ongletRoles);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('RÔLES'), findsOneWidget);
      expect(find.text('APPLICATION'), findsOneWidget);
      expect(find.text('Langue et données'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Accès sensibles & sauvegardes : sauvegardes directes', (
      tester,
    ) async {
      await _pomper(tester, const SettingsScreen());
      await tester.ensureVisible(find.text('Accès sensibles & sauvegardes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accès sensibles & sauvegardes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Consultations débranchées au lot 5, sauvegardes directes.
      await tester.pumpAndSettle();
      expect(find.text('Consultations sensibles'), findsNothing);
      expect(find.text('Sauvegardes'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
