import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/short_drawer.dart';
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

/// Titre du corps de la Messagerie : le texte « Messagerie » existe
/// deux fois (AppBar et corps), on prend celui sous l'AppBar.
Element _titreCorps(WidgetTester tester) {
  final titres = find.text('Messagerie').evaluate().toList();
  titres.sort(
    (a, b) =>
        tester.getTopLeft(find.byWidget(a.widget)).dy.compareTo(
          tester.getTopLeft(find.byWidget(b.widget)).dy,
        ),
  );
  return titres.last;
}

void main() {
  group('Messagerie, titre et compteur en ligne', () {
    for (final largeur in [390.0, 1920.0]) {
      for (final admin in [false, true]) {
        testWidgets(
          '${admin ? 'admin' : 'membre'} ${largeur.toInt()} px',
          (tester) async {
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
            final titre = _titreCorps(tester);
            final rectTitre = tester.getRect(find.byWidget(titre.widget));
            final rectCompteur = tester.getRect(
              find.textContaining('conversations'),
            );
            // Une seule ligne : même centre vertical, compteur à
            // droite du titre, ni l'un ni l'autre écrasé en
            // colonne lettre par lettre.
            expect(
              (rectTitre.center.dy - rectCompteur.center.dy).abs(),
              lessThan(3),
            );
            expect(rectCompteur.left, greaterThan(rectTitre.left));
            expect(rectTitre.width, greaterThan(50));
            expect(rectCompteur.width, greaterThan(50));
            // Une ligne : le titre tient sur une ligne, pas deux.
            expect(rectTitre.height, lessThanOrEqualTo(22));
            // Pas de vide au-dessus de la carte : la carte
            // blanche (recherche) suit l'en-tête de près.
            final carte = tester.getRect(
              find
                  .ancestor(
                    of: find.byType(TextField).first,
                    matching: find.byWidgetPredicate(
                      (w) =>
                          w is Container &&
                          w.decoration is BoxDecoration &&
                          (w.decoration as BoxDecoration).color ==
                              Colors.white,
                    ),
                  )
                  .first,
            );
            expect(carte.top - rectTitre.top, lessThan(100));
            expect(find.text('+ Nouveau'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('Tiroir admin, en-tête blanche', () {
    testWidgets('fond blanc sur la zone d’en-tête', (tester) async {
      final api = await _connecter(tester);
      final cle = GlobalKey<ScaffoldState>();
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
            home: Scaffold(
              key: cle,
              drawer: TiroirCourt(onAller: (_) {}),
              body: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();
      cle.currentState!.openDrawer();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.widget<Drawer>(find.byType(Drawer)).backgroundColor,
        Colors.white,
      );
      // La zone d'en-tête (avatar, nom, Église mère) porte son
      // propre fond blanc, elle ne dépend plus du tiroir.
      final entete = tester.widget<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.padding == const EdgeInsets.fromLTRB(16, 48, 16, 16),
        ),
      );
      expect(entete.color, Colors.white);
      // Les cartes de section restent blanches.
      final cartes = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == Colors.white &&
            (w.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(16),
      );
      expect(cartes, findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('Mon abonnement, violet #2D0A5E', () {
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
      expect(
        (barre.decoration as BoxDecoration).color,
        PaletteAdmin.violet,
      );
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
      expect(
        (bandeau.decoration as BoxDecoration).color,
        PaletteAdmin.violet,
      );
      // Plus aucun fond #2A0059 sur l'écran.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color ==
                  AppTheme.violetProfond,
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
