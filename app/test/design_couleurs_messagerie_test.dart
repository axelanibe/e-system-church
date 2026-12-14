import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/messagerie_conversation_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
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
Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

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
      child: MaterialApp(
        home: Scaffold(
          body: FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        ),
      ),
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
      // Pastille bleue maison du lot 1, pas le Badge Material.
      expect(find.text('3'), findsOneWidget);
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
      expect(find.text('3'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Entrée visible admin', () {
    testWidgets('Bouton en-tête Messagerie : il ouvre la liste', (
      tester,
    ) async {
      await _pomperAccueil(tester);
      expect(_onglet('Messagerie'), findsNothing);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Messagerie')));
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

    testWidgets('Menu : aucune entrée Messagerie en double', (tester) async {
      await _pomperAccueil(tester);
      await tester.tap(_onglet('Menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // La Messagerie vit en en-tête seulement, aucune entrée Menu.
      expect(find.text('Messagerie'), findsNothing);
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
      expect(find.byTooltip('Nouveau message'), findsOneWidget);
      expect(find.text('Non lues'), findsOneWidget);
      expect(find.text('Nouvelle conversation'), findsWidgets);
      // Lot 4 maquette exacte : filtre actif bleu, texte blanc,
      // disposition messagerie de référence.
      final puce = tester.widget<Material>(
        find
            .ancestor(of: find.text('Toutes'), matching: find.byType(Material))
            .first,
      );
      expect(puce.color, PaletteEsc.bleu);
      expect(_lisereOr(PaletteAdmin.or), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Conversation : avatar gris, aperçu gras, sans pastille de type',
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
        // Lot 6 : rond gris, initiales noires, sans dégradé.
        expect(
          find.byWidgetPredicate((w) {
            if (w is! Container) return false;
            final decoration = w.decoration;
            if (decoration is! BoxDecoration) return false;
            return decoration.shape == BoxShape.circle &&
                decoration.color == PaletteEsc.boutonSecondaire &&
                decoration.gradient == null;
          }),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Identité messagerie, conversation', () {
    testWidgets('Aucun liseré, horodatage gris', (tester) async {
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
      expect(_lisereOr(PaletteAdmin.or), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.style?.color == PaletteEsc.texteSecondaire,
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Accueil fidèle lot 2', () {
    testWidgets('salutation sobre, devise en gris, aucun dégradé', (
      tester,
    ) async {
      await _pomperFidele(tester);
      expect(find.textContaining('Bonjour'), findsOneWidget);
      final devise = tester.widget<Text>(find.text('Tu es un don de Dieu'));
      expect(devise.style?.color, PaletteEsc.texteSecondaire);
      expect(
        find.byWidgetPredicate((w) {
          if (w is! Container) return false;
          final decoration = w.decoration;
          return decoration is BoxDecoration && decoration.gradient != null;
        }),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Messagerie retirée de l’accueil, sans doublon', (
      tester,
    ) async {
      await _pomperFidele(tester);
      // La messagerie vit dans l’onglet Clavardage, pas
      // dans le contenu de l’accueil.
      expect(find.byTooltip('Messagerie'), findsNothing);
      expect(find.text('Messagerie'), findsNothing);
      expect(find.text('Message à mon église'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
