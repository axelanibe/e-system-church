import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/dashboard_screen.dart';
import 'package:esystem_church/screens/modules_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:esystem_church/widgets/selecteur_eglise_entete.dart';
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
  group('Héros Culte du jour — dégradé même sans culte', () {
    testWidgets('dégradé violet et textes blancs, état vide',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      // Les cultes factices sont tous en novembre : aucun culte
      // aujourd'hui, l'état vide s'affiche.
      expect(find.text('Aucun culte programmé aujourd’hui'),
          findsOneWidget);
      expect(find.text('Aucun culte'), findsOneWidget);
      // Le héros est en dégradé violet, même sans culte.
      final hero = find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final decoration = w.decoration;
        if (decoration is! BoxDecoration) return false;
        final gradient = decoration.gradient;
        return gradient is LinearGradient &&
            gradient.colors.contains(PaletteAdmin.violet) &&
            gradient.colors.contains(PaletteAdmin.violetSecondaire);
      });
      expect(hero, findsOneWidget);
      // Titre blanc sur le dégradé, lisible.
      final titre = tester.widget<Text>(find.text('Culte du jour'));
      expect(titre.style?.color, Colors.white);
    });
  });

  group('Cartes KPI — icône affichée', () {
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

    testWidgets('les 4 cartes du tableau de bord ont leur icône',
        (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      // Lot icônes maquette Refonte UI (web29) : les 4 KPI portent
      // l'icône Lucide de la maquette (users, user-check, sparkles,
      // heart), plus aucune MaterialIcons.
      for (final nom in [
        'users',
        'user-check',
        'sparkles',
        'heart',
      ]) {
        expect(
          find.byWidgetPredicate((w) => w is IconeLucide && w.nom == nom),
          findsWidgets,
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

  group('Modules — icône sur chaque tuile', () {
    testWidgets('icônes visibles, épinglés et groupes', (tester) async {
      final api = FauxApiService();
      await tester.runAsync(() => api.login(
            identifiant: DemoAccounts.adminEmail,
            password: 'demo1234',
          ));
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
                value: _EtatFaux(api, eglise: DemoSeed().plateau)),
            ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales()),
          ],
          child: const MaterialApp(
            home: ModulesScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Une tuile par section, épinglés et groupes : chaque tuile
      // porte son icône Lucide de la maquette, jamais un
      // MaterialIcons de remplacement (règle du 6 déc. 2026).
      // 6 déc. 2026, point F : Gouvernance, Patrimoine, Actes &
      // certificats et Messages admin ont quitté Services pour le
      // tiroir ; Services garde 9 tuiles, la liste ci-dessous les
      // couvre toutes.
      for (final (titre, icone) in [
        ('Cultes en direct', 'video'),
        ('Départements', 'users-round'),
        ('Activités', 'calendar-days'),
        ('Suivi pastoral', 'heart-handshake'),
        ('Serviteurs', 'calendar-check'),
        ('Prières', 'flame'),
        ('Témoignages', 'message-square-heart'),
        ('Rapports de culte', 'file-text'),
        ('Rendez-vous', 'clock'),
      ]) {
        await _defilerJusqua(tester, find.text(titre));
        expect(find.text(titre), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is IconeLucide && w.nom == icone,
          ),
          findsOneWidget,
        );
      }
    });
  });
}

/// État admin factice, comme dans les tests d'écrans T10-T12.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise});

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
