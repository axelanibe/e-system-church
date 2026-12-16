import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/maquette/accueil_maquette.dart';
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
  group('Accueil maquette, carte culte', () {
    testWidgets('carte bleue, état vide honnête', (tester) async {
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
      expect(find.text('Aucun culte programmé'), findsOneWidget);
      expect(find.byType(BlocGrisEsc), findsNothing);
      final degrade = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final decoration = w.decoration;
        return decoration is BoxDecoration && decoration.gradient != null;
      });
      expect(degrade, findsNothing);
      final titre = tester.widget<Text>(find.text('PROCHAIN CULTE'));
      expect(titre.style?.color, isNot(PaletteEsc.texte));
      expect(titre.style?.fontWeight, FontWeight.w700);
    });
  });

  group('Chiffres lot 1 — aucune cellule accueil', () {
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

    testWidgets('aucune cellule chiffres sur l’accueil admin', (tester) async {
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

      // Lot 1 : les chiffres vivent sur les pastilles des
      // icônes, aucune cellule sur l'accueil.
      expect(find.byType(ChiffresEsc), findsNothing);
      expect(find.text('Chiffres de mon église'), findsNothing);
      for (final action in ['Nouveau membre', 'Publier', 'Radar', 'Actes']) {
        expect(find.text(action), findsOneWidget, reason: action);
      }
      // Chiffre compact et action rapide, groupe A.
      expect(find.text('Membres'), findsNWidgets(2));
      expect(find.text('Nouveau culte'), findsNothing);
      expect(find.text('Cartes'), findsNothing);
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
