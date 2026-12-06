import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/messagerie_conversation_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/modules_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Design couleurs messagerie (16 nov. 2026, référence Projection) :
/// héros fidèle en dégradé violet, identité propre de la messagerie,
/// entrée visible admin (bouton en en-tête, seule entrée depuis le
/// 1er déc. 2026) et fidèle (bouton en haut à droite de l’accueil,
/// façon Messenger), badge de non lus des deux côtés.
/// La carte « Mes annexes » à bordure or a été retirée de la grille
/// Modules (T5b, 30 nov. 2026) : elle part au tiroir (T6). Données
/// EXEMPLE uniquement, jamais réelles.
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

Future<(AppState, FauxApiService)> _pomper(
  WidgetTester tester,
  Widget ecran,
) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  final etat = _EtatFaux(api);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
  return (etat, api);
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
  // L'accueil n'attend plus le chargement des lectures de messagerie
  // (carte Messagerie retirée, 21 nov. 2026) : la pastille de l'onglet
  // charge seule, avec un délai de 2 s. On avance l'horloge factice
  // pour que ce chargement se termine, sinon un minuteur reste en
  // attente en fin de test.
  await tester.pump(const Duration(seconds: 3));
  // L'accueil déborde dans l'environnement de test (police de test
  // plus large que la vraie) : on purge ces débordements antérieurs,
  // la vérification finale garde les erreurs de l'interaction.
  while (tester.takeException() != null) {}
}

/// Libellé d'onglet dans la barre du bas.
Finder _onglet(String libelle) => find.descendant(
  of: find.byType(NavigationBar),
  matching: find.text(libelle),
);

/// Fait défiler la grille Modules jusqu'à faire apparaître [cible].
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

/// Sème une conversation directe avec un message, avant d'afficher
/// l'écran (il ne charge qu'une fois, à l'ouverture).
Future<(FauxApiService, ConversationMessagerie)> _semerConversation(
  WidgetTester tester,
) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  late ConversationMessagerie conversation;
  await tester.runAsync(() async {
    conversation = await api.creerConversationMessagerie(
      type: 'directe',
      participantMemberIds: ['demo-m-002'],
    );
    await api.envoyerMessageConversation(
      conversation.id,
      content: 'Shalom, bienvenue !',
    );
  });
  return (api, conversation);
}

/// Pastille or à bordure blanche (badge de non lus, tuile fidèle).
Finder _pastilleOr() => find.byWidgetPredicate((w) {
  if (w is! Container) return false;
  final decoration = w.decoration;
  if (decoration is! BoxDecoration) return false;
  if (decoration.color != PaletteMembre.or) return false;
  final border = decoration.border;
  return border is Border && border.top.color == Colors.white;
});

/// Liseré or 3 px sous la barre de la messagerie.
/// Liseré or 3 px sous la barre de la messagerie. La liste admin
/// (maquette ESC, T1 couleurs) le porte en or de la maquette, la
/// conversation le garde en or du logo.
Finder _lisereOr([Color or = AppTheme.or]) =>
    find.byWidgetPredicate((w) => w is Container && w.color == or);

/// Pompe l'accueil fidèle sur un téléphone (390 x 580), dans un
/// Scaffold : FideleHomeContenu est un contenu sans Scaffold ni
/// barre, la coquille fidèle fournit l'écran. Purge les débordements
/// de la police de test, plus large que la vraie, avant les
/// vérifications.
Future<(AppState, FauxApiService)> _pomperFidele(
  WidgetTester tester, {
  FauxApiService? api,
}) async {
  api ??= FauxApiService();
  await tester.runAsync(
    () => api!.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final etat = _EtatFaux(api);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: FideleHomeScreen())),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
  while (tester.takeException() != null) {}
  return (etat, api);
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Barre du bas avec badge', () {
    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.dashboard_outlined),
        label: 'Accueil',
      ),
      NavigationDestination(
        icon: Icon(Icons.chat_bubble_outline),
        label: 'Messagerie',
      ),
    ];

    testWidgets('Le badge affiche le nombre de non lus', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BarreDuBas(
              destinations: destinations,
              badges: const <int?>[null, 3],
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      expect(find.byType(Badge), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Sans badge, aucune pastille', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BarreDuBas(
              destinations: destinations,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Badge), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Entrée visible admin', () {
    testWidgets('Bouton en-tête Messagerie : il ouvre la liste', (
      tester,
    ) async {
      await _pomperAccueil(tester);
      expect(_onglet('Messagerie'), findsNothing);
      await tester.tap(find.byTooltip('Messagerie'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('0 conversations'), findsOneWidget);
      for (final filtre in [
        'Toutes',
        'Non lues',
        'Directes',
        'Groupes',
        'Pastorale',
      ]) {
        expect(find.text(filtre), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Grille Services : plus de carte Messagerie', (tester) async {
      await _pomperAccueil(tester);
      await tester.tap(_onglet('Services'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Ancre de défilement (correction web27, point F) : « Messages
      // admin » a quitté Services pour le tiroir ; « Rendez-vous »,
      // dernière tuile, révèle toute la grille.
      await _defilerJusqua(tester, find.text('Rendez-vous'));
      expect(
        find.descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.text('Messagerie'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Carte Mes annexes retirée de la grille (T5b)', () {
    testWidgets('Plus de carte Mes annexes dans Services', (tester) async {
      await _pomper(tester, const ModulesScreen());
      // Ancre de défilement (correction web27, point F) : « Actes &
      // certificats » a quitté Services pour le tiroir ; « Rendez-vous »,
      // dernière tuile, révèle toute la grille.
      await _defilerJusqua(tester, find.text('Rendez-vous'));
      // Décision d'Axel, 30 nov. 2026, 14 h 40 : la carte part au
      // tiroir (T6), joignable entre-temps par le tableau de bord.
      expect(find.text('Mes annexes'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Card &&
              w.shape is RoundedRectangleBorder &&
              (w.shape as RoundedRectangleBorder).side.color == AppTheme.or,
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Identité messagerie, liste', () {
    testWidgets('En-tête maquette et filtres, sans conversation', (
      tester,
    ) async {
      await _pomper(tester, const MessagerieListeScreen());
      await tester.pump(const Duration(milliseconds: 300));
      // Maquette ESC, vue Messagerie : titre, compteur, bouton or
      // « + Nouveau », carte blanche. Plus de bandeau dégradé.
      expect(find.text('0 conversations'), findsOneWidget);
      expect(find.text('+ Nouveau'), findsOneWidget);
      expect(find.text('Non lues'), findsOneWidget);
      expect(find.text('Nouvelle conversation'), findsWidgets);
      final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip).first);
      expect(chip.selected, isTrue);
      // Maquette ESC (T1 couleurs) : le filtre actif de la liste
      // admin prend le violet de la maquette, pas celui du logo.
      expect(chip.selectedColor, PaletteAdmin.violet);
      expect(_lisereOr(PaletteAdmin.or), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Conversation : avatar violet plein, aperçu gras, sans pastille de type',
      (tester) async {
        final (api, _) = await _semerConversation(tester);
        final etat = _EtatFaux(api);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AppState>.value(value: etat),
              ChangeNotifierProvider<PreferencesLocales>.value(
                value: PreferencesLocales(),
              ),
            ],
            child: const MaterialApp(home: MessagerieListeScreen()),
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        // Pastille or du nombre de non lus (modèle CP).
        expect(find.text('1'), findsOneWidget);
        // Façon Messenger : l’aperçu suffit, plus de pastille de type.
        expect(find.text('Directe'), findsNothing);
        expect(find.text('Shalom, bienvenue !'), findsOneWidget);
        // Maquette ESC, vue Messagerie : rond violet plein, initiales
        // blanches, sans dégradé.
        expect(
          find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final decoration = w.decoration;
            if (decoration is! BoxDecoration) return false;
            return decoration.shape == BoxShape.circle &&
                decoration.color == PaletteAdmin.violet &&
                decoration.gradient == null;
          }),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Identité messagerie, conversation', () {
    testWidgets('Liseré or et horodatage or foncé', (tester) async {
      final (api, conversation) = await _semerConversation(tester);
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
      expect(_lisereOr(PaletteAdmin.or), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.style?.color == PaletteAdmin.ambre,
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Accueil fidèle', () {
    testWidgets('Héros en dégradé violet royal, textes blancs', (tester) async {
      await _pomperFidele(tester);
      expect(find.textContaining('Bonjour'), findsOneWidget);
      // La salutation porte la devise en or, le héros porte le nom
      // en blanc sur le dégradé violet royal. La connexion de ce
      // test est admin, donc sans matricule : on ne l'attend pas ici.
      expect(find.text('Tu es un don de Dieu'), findsWidgets);
      expect(find.text('Admin Grâce Divine'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final decoration = w.decoration;
          if (decoration is! BoxDecoration) return false;
          final gradient = decoration.gradient;
          return gradient is LinearGradient &&
              gradient.colors.contains(PaletteMembre.violetRoyal) &&
              gradient.colors.contains(PaletteMembre.accent);
        }),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bouton Messagerie, sans doublon P1', (tester) async {
      await _pomperFidele(tester);
      expect(find.byTooltip('Messagerie'), findsOneWidget);
      expect(find.text('Message à mon église'), findsNothing);
      expect(_pastilleOr(), findsNothing);
      // Le bouton ouvre la nouvelle messagerie.
      await tester.tap(find.byTooltip('Messagerie'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('0 conversations'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Bouton Messagerie : pastille de non lus', (tester) async {
      final (api, _) = await _semerConversation(tester);
      await _pomperFidele(tester, api: api);
      expect(find.byTooltip('Messagerie'), findsOneWidget);
      // Une conversation non lue : la pastille or « 1 » sur le bouton
      // (et sur la cloche, même compte).
      expect(find.text('1'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
