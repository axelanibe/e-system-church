import 'package:esystem_church/utils/plateforme.dart';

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
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  group('Paramètres maquette, six entrées', () {
    testWidgets('Six entrées, aucun onglet', (tester) async {
      await _pomper(tester, const SettingsScreen());
      for (final entree in [
        'Verrouillage de sécurité',
        'Double authentification',
        'Carte de paiement',
        'Sauvegarde',
        'À propos',
        'Supprimer mon compte',
      ]) {
        expect(find.text(entree), findsOneWidget, reason: entree);
      }
      for (final retiree in [
        'Église',
        'Rôles et responsables',
        'Outils',
        'Mot de passe',
      ]) {
        expect(find.text(retiree), findsNothing, reason: retiree);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Accès direct Église : le formulaire des paramètres', (
      tester,
    ) async {
      await _pomper(tester, const SettingsScreen(ongletInitial: 1));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Paramètres de l’église'), findsOneWidget);
      expect(find.text('Enregistrer les paramètres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Accès direct Clés API : accordéons fermés par défaut', (
      tester,
    ) async {
      await _pomper(tester, const SettingsScreen(ongletInitial: 2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Comptes marchands'), findsOneWidget);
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

    testWidgets(
      'Accès direct Rôles et responsables : rôles, application, version',
      (tester) async {
        await _pomper(tester, const SettingsScreen(ongletInitial: 3));
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text('Rôles et responsables'), findsWidgets);
        expect(find.text('Application'), findsOneWidget);
        // Langue, entrée unique dans Sécurité, doublon retiré ici.
        expect(find.text('Langue et données'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Sauvegarde : sauvegardes directes', (tester) async {
      await _pomper(tester, const SettingsScreen());
      await tester.ensureVisible(find.text('Sauvegarde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sauvegarde'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Consultations débranchées au lot 5, sauvegardes directes.
      await tester.pumpAndSettle();
      expect(find.text('Consultations sensibles'), findsNothing);
      expect(find.text('Sauvegarde'), findsWidgets);
      expect(find.text('Automatique'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
