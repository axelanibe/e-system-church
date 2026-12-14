import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Correction des 3 restes de web21 (base 50fb47cf) :
/// 1. en-tête de la Messagerie, titre et compteur sur une seule
/// ligne, membre et admin, à 390 px comme à 1920 px ;
/// 2. zone d'en-tête du tiroir admin blanche (en-têtes blancs, S1) ;
/// 3. Mon abonnement, barre « 1 an » sélectionnée et bandeau
/// IMPORTANT en #2D0A5E. Données EXEMPLE uniquement, jamais réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.admin = true});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => admin;

  @override
  Church? get church => const Church(
    id: 'demo-plateau',
    code: 'GD-PLAT',
    name: 'Grâce Divine — Plateau',
    city: 'Abidjan',
    status: 'active',
  );
}

Future<FauxApiService> _connecter(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran, {
  bool admin = true,
  ThemeData? theme,
}) async {
  final api = await _connecter(tester);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, admin: admin),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: theme, home: ecran),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('Messagerie, titre et compteur lot 6', () {
    for (final largeur in [390.0, 1920.0]) {
      for (final admin in [false, true]) {
        testWidgets('${admin ? 'admin' : 'membre'} ${largeur.toInt()} px', (
          tester,
        ) async {
          tester.view.physicalSize = Size(largeur, 1080);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await _pomper(
            tester,
            const MessagerieListeScreen(),
            admin: admin,
            theme:
                admin
                    ? AppTheme.themeAdmin(AppTheme.theme)
                    : AppTheme.themeMembre(AppTheme.theme),
          );
          expect(find.text('Messagerie'), findsWidgets);
          expect(find.textContaining('conversations'), findsOneWidget);
          expect(find.byTooltip('Nouveau message'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Menu admin, fond blanc', () {
    testWidgets('fond blanc, aucun tiroir', (tester) async {
      final api = await _connecter(tester);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.themeAdmin(AppTheme.theme),
            home: const Scaffold(body: MaquetteMenu()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Gouvernance'), findsOneWidget);
      expect(find.text('Conseil'), findsOneWidget);
      expect(find.text('Mes annexes'), findsOneWidget);
      expect(find.text('Mon église'), findsNothing);
      expect(find.text('À traiter'), findsNothing);
      expect(find.text('Messages admin'), findsNothing);
      expect(find.text('Serviteurs'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Mon abonnement, identité lot 1', () {
    testWidgets('barre 1 an et bandeau IMPORTANT', (tester) async {
      await _pomper(tester, const AbonnementScreen());
      // Deux fonds violets #2D0A5E sur l'écran : la barre de
      // durée sélectionnée (« 1 an », durée par défaut) et le
      // bandeau IMPORTANT. Rien d'autre ne porte ce fond.
      final violets = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == PaletteAdmin.violet,
      );
      expect(violets, findsNWidgets(2));
      final barre = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('1 an'),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Container &&
                    w.decoration is BoxDecoration &&
                    (w.decoration as BoxDecoration).color ==
                        PaletteAdmin.violet,
              ),
            )
            .first,
      );
      expect((barre.decoration as BoxDecoration).color, PaletteAdmin.violet);
      final bandeau = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('IMPORTANT'),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Container &&
                    w.decoration is BoxDecoration &&
                    (w.decoration as BoxDecoration).color ==
                        PaletteAdmin.violet,
              ),
            )
            .first,
      );
      expect((bandeau.decoration as BoxDecoration).color, PaletteAdmin.violet);
      // Plus aucun fond #2A0059 sur l'écran.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == const Color(0xFF2A0059),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
