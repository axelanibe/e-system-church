import 'package:esystem_church/maquette/accueil_maquette.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

void main() {
  group('Accueil admin maquette', () {
    testWidgets('carte culte, actions maquette, aucun doublon', (tester) async {
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        ),
      );
      tester.view.physicalSize = const Size(390, 844);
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

      expect(find.text('PROCHAIN CULTE'), findsOneWidget);
      expect(find.text('Chiffres de mon église'), findsNothing);
      for (final libelle in [
        'Nouveau membre',
        'Publier',
        'Radar',
        'Rendez-vous',
        'Actes',
      ]) {
        expect(find.text(libelle), findsOneWidget, reason: libelle);
      }
      expect(find.text('Membres'), findsNWidgets(2));
      expect(find.text('Nouveau culte'), findsNothing);
      expect(find.text('Annonce'), findsNothing);
      expect(find.text('7 jours'), findsNothing);
      expect(find.text('À surveiller'), findsNothing);
      expect(find.text('À traiter'), findsNothing);
      expect(find.text('Cartes'), findsNothing);
      expect(find.text('Scanner les présences'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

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
