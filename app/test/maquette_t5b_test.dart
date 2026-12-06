import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/modules_screen.dart';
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

void main() {
  group('Modules T5b', () {
    testWidgets('Épinglés et 2 groupes, sans Mes annexes', (tester) async {
      await _pomper(tester, const ModulesScreen());
      // Titres de section en capitales, comme la maquette (CSS
      // uppercase sur « Modules épinglés » et les noms de groupes).
      expect(find.text('MODULES ÉPINGLÉS'), findsOneWidget);
      expect(find.text('Accès rapide'), findsOneWidget);
      // Les épinglés n'apparaissent qu'une fois (refonte
      // Charismatic OS) : en tête, jamais aussi dans leur groupe.
      for (final titre in ['Cultes en direct', 'Suivi pastoral', 'Prières']) {
        expect(find.text(titre), findsOneWidget);
      }
      // 2 groupes (correction web27, point F) : « Administration &
      // annexes » a quitté Services pour le tiroir, avec
      // Gouvernance, Patrimoine, Actes & certificats et Messages
      // admin.
      for (final groupe in [
        'CULTES, VIE & FORMATION',
        'SUIVI & ACCOMPAGNEMENT',
      ]) {
        await _defilerJusqua(tester, find.text(groupe));
        // « Rapports de culte » (T3) va dans « Cultes, vie &
        // formation » : à vérifier avant de descendre plus bas,
        // le défilement du test ne remonte pas.
        if (groupe == 'CULTES, VIE & FORMATION') {
          await _defilerJusqua(tester, find.text('Rapports de culte'));
        }
      }
      // « Rendez-vous », dernière tuile, révèle toute la grille.
      await _defilerJusqua(tester, find.text('Rendez-vous'));
      expect(find.text('Mes annexes'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('La recherche filtre épinglés et groupes', (tester) async {
      await _pomper(tester, const ModulesScreen());
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Rechercher un module',
        ),
        'prière',
      );
      await tester.pump();
      expect(find.text('Prières'), findsOneWidget);
      expect(find.text('Cultes en direct'), findsNothing);
      expect(find.text('Gouvernance'), findsNothing);
      expect(find.text('CULTES, VIE & FORMATION'), findsNothing);
      // « Prières » n'est plus que dans les épinglés (refonte) : son
      // groupe ne correspond plus, il se masque.
      expect(find.text('MODULES ÉPINGLÉS'), findsOneWidget);
      expect(find.text('SUIVI & ACCOMPAGNEMENT'), findsNothing);
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Rechercher un module',
        ),
        'zzzintrouvable',
      );
      await tester.pump();
      expect(
        find.text('Aucun module ne correspond à votre recherche.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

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
      expect(find.text('Inactif'), findsOneWidget);
      expect(find.text('BIENS & LISTES CONFIGURABLES'), findsOneWidget);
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

    testWidgets('Accès sensibles & sauvegardes : choix entre les deux écrans', (
      tester,
    ) async {
      await _pomper(tester, const SettingsScreen());
      await tester.ensureVisible(find.text('Accès sensibles & sauvegardes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accès sensibles & sauvegardes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Consultations sensibles'), findsOneWidget);
      expect(find.text('Sauvegardes'), findsOneWidget);
      await tester.tap(find.text('Sauvegardes'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Sauvegardes'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
