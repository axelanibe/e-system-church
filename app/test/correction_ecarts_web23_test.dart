import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/dashboard_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:esystem_church/widgets/selecteur_eglise_entete.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Correction des 5 écarts du build web23, mesurés en ligne le
/// 5 déc. 2026 (profil propre, admin-mere-test) :
/// 1. héros Culte du jour sans dégradé quand aucun culte ;
/// 2. cartes KPI sans icône (StatCard ignorait son paramètre) ;
/// 3. ville absente du sélecteur en en-tête (le serveur ne la
///    renvoyait pas dans les réponses de connexion) ;
/// 4. tuiles Modules sans icône (l'icône était écartée) ;
/// 5. initiales de l'église peintes par-dessus son logo
///    (couvert par logo_eglise_test.dart, premier plan).
void main() {
  group('Culte du jour — bloc gris lot 2', () {
    testWidgets('bloc gris, titre noir, état vide honnête', (tester) async {
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: 'demo1234',
        ),
      );
      tester.view.physicalSize = const Size(390, 1600);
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
            home: Scaffold(body: DashboardScreen(onAller: (_) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Les cultes factices sont tous en novembre : aucun culte
      // aujourd'hui, l'état vide honnête s'affiche en bloc gris.
      expect(find.text('Aucun culte programmé aujourd’hui'), findsOneWidget);
      expect(find.byType(BlocGrisEsc), findsOneWidget);
      final degrade = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final decoration = w.decoration;
        return decoration is BoxDecoration && decoration.gradient != null;
      });
      expect(degrade, findsNothing);
      final titre = tester.widget<Text>(find.text('Culte du jour'));
      expect(titre.style?.color, PaletteEsc.texte);
    });
  });

  group('Chiffres lot 2 — quatre cellules égales', () {
    testWidgets('StatCard montre son icône en pastille', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StatCard(
              label: 'Membres',
              value: '4',
              icon: Icons.people_outline,
              color: PaletteAdmin.violet,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.people_outline), findsOneWidget);
      expect(find.text('MEMBRES'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('les 4 cellules du tableau de bord sont présentes', (
      tester,
    ) async {
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: 'demo1234',
        ),
      );
      tester.view.physicalSize = const Size(390, 1600);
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
            home: Scaffold(body: DashboardScreen(onAller: (_) {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Lot 2 : chiffres réels en quatre cellules égales, sans
      // icône ni pastille.
      expect(find.byType(ChiffresEsc), findsOneWidget);
      for (final libelle in ['Membres', 'Présences', 'Visiteurs', 'Nouveaux']) {
        expect(
          find.descendant(
            of: find.byType(ChiffresEsc),
            matching: find.text(libelle),
          ),
          findsOneWidget,
          reason: libelle,
        );
      }
    });
  });

  group('Sélecteur d’église — ville lue de la réponse', () {
    test('Church.fromJson lit la ville', () {
      final eglise = Church.fromJson({
        'id': 'eglise-1',
        'code': 'ESC-9694',
        'name': 'Ministère Évangélique Charismatique',
        'parent_church_id': null,
        'city': 'Bingerville',
        'status': 'active',
      });
      expect(eglise.city, 'Bingerville');
      expect(
        libelleCodeVilleEglise(code: eglise.code, ville: eglise.city),
        'ESC-9694 · Bingerville',
      );
    });
  });
}

/// État admin factice, comme dans les tests d'écrans T10-T12.
class _EtatFaux extends AppState {
  _EtatFaux(this._api) : eglise = null;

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
