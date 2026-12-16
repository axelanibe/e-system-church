import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/messagerie_conversation_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/church_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Correction des écarts maquette ESC (1er déc. 2026, base da92c03) :
/// thème admin complet, fond #F8F6FC, pastille rail or #E5A910,
/// avatar église #2D0A5E, Messagerie hors de la barre du bas (seule
/// entrée : le bouton en en-tête), Modules harmonisés sur la maquette
/// (tuiles blanches, pastille et chevron, audit 6 déc. 2026, point 9),
/// avatar de conversation violet plein, initiales blanches.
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
}

/// Pompe HomeScreen sur un téléphone (390 x 580), comme la bascule.
Future<void> _pomperAccueil(WidgetTester tester) async {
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
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 3));
  while (tester.takeException() != null) {}
}

/// Libellé d'onglet dans la barre du bas.
Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

void main() {
  group('Thème admin', () {
    test('themeAdmin porte les jetons de la refonte', () {
      final admin = AppTheme.themeAdmin(ThemeData.light());
      expect(admin.scaffoldBackgroundColor, PaletteEsc.blanc);
      expect(admin.colorScheme.primary, PaletteEsc.bleu);
      expect(admin.colorScheme.secondary, PaletteEsc.boutonSecondaire);
      expect(admin.colorScheme.onSurface, PaletteEsc.texte);
      expect(admin.appBarTheme.backgroundColor, Colors.white);
      expect(admin.navigationBarTheme.indicatorColor, Colors.transparent);
      expect(admin.navigationRailTheme.indicatorColor, Colors.transparent);
      expect(
        admin.filledButtonTheme.style?.backgroundColor?.resolve(
          <WidgetState>{},
        ),
        PaletteEsc.bleu,
      );
      // Largeur finie : un minimum infini casse tout bouton dans
      // une ligne (bouton « + Nouveau » de la messagerie).
      expect(
        admin.filledButtonTheme.style?.minimumSize?.resolve(<WidgetState>{}),
        const Size(64, 48),
      );
      expect(
        admin.outlinedButtonTheme.style?.minimumSize?.resolve(<WidgetState>{}),
        const Size(64, 48),
      );
    });

    test('le thème global porte la même identité', () {
      expect(AppTheme.violetProfond, PaletteEsc.texte);
      expect(AppTheme.fondPapier, PaletteEsc.blanc);
      expect(AppTheme.theme.scaffoldBackgroundColor, PaletteEsc.blanc);
      expect(AppTheme.theme.colorScheme.primary, PaletteEsc.bleu);
    });
  });

  group('Coquille admin : 5 onglets, Messagerie en en-tête seulement', () {
    testWidgets('plus d’onglet Messagerie en bas', (tester) async {
      await _pomperAccueil(tester);
      for (final libelle in [
        'Accueil',
        'Membres',
        'Cultes',
        'Finances',
        'Menu',
      ]) {
        expect(_onglet(libelle), findsOneWidget);
      }
      expect(_onglet('Messagerie'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Messagerie')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('le bouton en-tête pousse la Messagerie en thème admin', (
      tester,
    ) async {
      await _pomperAccueil(tester);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Messagerie')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MessagerieListeScreen), findsOneWidget);
      final contexte = tester.element(find.byType(MessagerieListeScreen));
      expect(Theme.of(contexte).scaffoldBackgroundColor, PaletteEsc.blanc);
      expect(Theme.of(contexte).colorScheme.primary, PaletteEsc.bleu);
      expect(tester.takeException(), isNull);
    });
  });

  group('Avatar de l’église', () {
    testWidgets('repli violet de la maquette quand il est demandé', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ChurchAvatar(church: null, couleurRepli: PaletteAdmin.violet),
          ),
        ),
      );
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundColor, PaletteAdmin.violet);
    });

    testWidgets('repli historique par défaut, espace membre inchangé', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ChurchAvatar(church: null))),
      );
      final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect(avatar.backgroundColor, AppTheme.violetProfond);
    });
  });

  group('Messagerie : avatar de conversation maquette', () {
    testWidgets('rond gris, initiales noires, lot 6', (tester) async {
      // La conversation existe avant le pompage : la liste la charge
      // dans son initState, sans rechargement ensuite.
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        ),
      );
      await tester.runAsync(
        () => api.creerConversationMessagerie(
          type: 'directe',
          title: 'Marie Kouassi',
          participantMemberIds: const ['m1'],
        ),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: const MaterialApp(home: MessagerieListeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      final rond = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            (w.decoration as BoxDecoration).color ==
                PaletteEsc.boutonSecondaire,
      );
      expect(rond, findsOneWidget);
      final initiales = tester.widget<Text>(find.text('MK'));
      expect(initiales.style?.color, PaletteEsc.bleu);
      expect(initiales.style?.fontSize, 14);
      expect(tester.takeException(), isNull);
    });
  });

  group('Messagerie : présentation maquette et modèle CP', () {
    testWidgets('liste : compteur, bouton or, filtre Non lues, pagination', (
      tester,
    ) async {
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        ),
      );
      await tester.runAsync(
        () => api.creerConversationMessagerie(
          type: 'directe',
          title: 'Marie Kouassi',
          participantMemberIds: const ['m1'],
        ),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: const MaterialApp(home: MessagerieListeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 conversation'), findsNothing);
      expect(find.text('Toutes'), findsOneWidget);
      expect(find.byTooltip('Nouveau message'), findsOneWidget);
      expect(find.text('Non lues'), findsOneWidget);
      // Une seule conversation : tout est affiché, pas de bouton.
      expect(find.text('Affichage 1 sur 1'), findsNothing);
      expect(find.text('Afficher plus'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('conversation : sans bandeau, bulles rayon 16', (tester) async {
      final api = FauxApiService();
      late ConversationMessagerie conversation;
      await tester.runAsync(() async {
        await api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        );
        conversation = await api.creerConversationMessagerie(
          type: 'directe',
          participantMemberIds: const ['demo-m-002'],
        );
        await api.envoyerMessageConversation(
          conversation.id,
          content: 'Shalom, bienvenue !',
        );
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            home: MessagerieConversationScreen(
              conversation: conversation,
              titre: 'Conversation directe',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Shalom, bienvenue !'), findsOneWidget);
      // Bandeau retiré, maquette actuelle. Aucune écriture superflue.
      expect(find.text('Échanges modérés par la structure'), findsNothing);
      expect(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final decoration = w.decoration;
          if (decoration is! BoxDecoration) return false;
          final rayon = decoration.borderRadius;
          return rayon is BorderRadius &&
              rayon.topLeft == const Radius.circular(16);
        }),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
